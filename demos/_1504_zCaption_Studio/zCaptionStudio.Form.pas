unit zCaptionStudio.Form;

{ zCaption Studio - single-window LCL showcase for the zCaption-LF service.

  Left: the photo being described (real JPEG decoded by LCL TBitmap).
  Right: model chips (Florence-2-base / BLIP-base / OFA-CN-base Chinese) and granularity chips, a big "Describe" button, the caption
  sentence, timing stats and a JSON export button.
  Everything is custom painted (dark card UI) so PrintWindow captures the
  whole window identically to what the user sees.

  --auto mode: opens with --image / --model / --task, waits for the caption,
  writes <name>_result.json + <name>_run.log and captures <name>_screen.png,
  then exits with code 0 on success. }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Types, Math, Controls, Forms, Graphics, Dialogs, ExtCtrls, StdCtrls, Buttons,
  Windows, FPImage, FPReadJPEG, FPReadPNG, FPReadBMP,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Caption.Types, Caption.Json, Caption.Client, Caption.Service.Manager, Caption.Facade,
  CaptionDemo.Kit;

type
  TStudioJob = class(TThread)
  public
    BaseDir, Endpoint, ImagePath, Model, Task: string;
    MaxTokens: Integer;
    Res: TCAPTIONResult;
    Info: TCAPTIONServiceInfo;
    ServiceMsg: string;
    ServiceReadyMs: Int64;
    Facade: TCaptionFacade;
    DoneFlag: Boolean;
    procedure Execute; override;
  end;

  TzCaptionStudioForm = class(TForm)
  published
    PanelHeader: TPanel;
    LblTitle: TLabel;
    LblService: TLabel;
    PanelLeft: TPanel;
    ImgPreview: TImage;
    LblImage: TLabel;
    BtnOpen: TButton;
    BtnSample0: TButton;
    BtnSample1: TButton;
    PanelRight: TPanel;
    LblModel: TLabel;
    LblTask: TLabel;
    LblStatus: TLabel;
    BtnModel0: TSpeedButton;
    BtnModel1: TSpeedButton;
    BtnModel2: TSpeedButton;
    BtnTask0: TSpeedButton;
    BtnTask1: TSpeedButton;
    BtnTask2: TSpeedButton;
    BtnRun: TButton;
    MemoResult: TMemo;
    BtnSave: TButton;
    TimerAuto: TTimer;
    procedure BtnOpenClick(Sender: TObject);
    procedure SampleClick(Sender: TObject);
    procedure ModelChipClick(Sender: TObject);
    procedure TaskChipClick(Sender: TObject);
    procedure BtnRunClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure DoShow(Sender: TObject);
    procedure DoTimer(Sender: TObject);
    procedure DoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DoDestroy(Sender: TObject);
  private
    FAuto: Boolean;
    FShotPath, FJsonPath, FLogPath: string;
    FBaseDir, FEndpoint: string;
    FImagePath: string;
    FBmp: Graphics.TBitmap;
    FBmpLoaded: Boolean;
    FModelIdx, FTaskIdx: Integer;
    FBusy: Boolean;
    FJob: TStudioJob;
    FFacade: TCaptionFacade;
    FHasResult: Boolean;
    FResultOk: Boolean;
    FResult: TCAPTIONResult;
    FServiceTitle: string;
    FServiceReady: Boolean;
    FStatus, FLog: string;
    FStatusErr: Boolean;
    FTimer: TTimer;
    FAutoStage: Integer;
    FAutoWait: Integer;
    FExitCode: Integer;
    FShotDetail: string;
    // hit rectangles
    RCloseBtn, RMinBtn, ROpenBtn, RSample0, RSample1: TRect;
    RModelChip: array[0..2] of TRect;
    RTaskChip: array[0..2] of TRect;
    RRunBtn, RSaveBtn, RImgBox, RResultBox: TRect;
    // ui state for click feedback
    FHoverRun: Boolean;
    procedure BuildLayout;
    procedure UpdateUI;
    procedure BindEvents;
    procedure LoadImageFile(const APath: string; out Err: string);
    procedure PickSample(Idx: Integer);
    procedure StartJob;
    procedure FinishJob;
    procedure AutoAdvance;
    procedure SaveResultJson(const ExtraShot: string);
    procedure FlushLog;
    procedure DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DoPaint(Sender: TObject);
    procedure DrawHeader;
    procedure DrawImagePanel;
    procedure DrawControlPanel;
    procedure DrawButton(const R: TRect; const Label_: string; AEnabled, Primary: Boolean);
    procedure DrawChip(const R: TRect; const Label_: string; IsActive, AEnabled: Boolean);
    function ModelId: string;
    function TaskId: string;
    function TaskAllowed(Idx: Integer): Boolean;
    function ImageCaption: string;
    function TryLoadImage(const APath: string; out Err: string): Boolean;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  GDemoExitCode: Integer = 1;

implementation

{$R *.lfm}

function PickStr(Cond: Boolean; const A, B: string): string;
begin
  if Cond then Result := A else Result := B;
end;

function FileSizeOfFile(const Path: string): Int64;
var
  fs: TFileStream;
begin
  Result := 0;
  try
    fs := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Result := fs.Size;
    finally
      fs.Free;
    end;
  except
    Result := 0;
  end;
end;

{ ======================================================================= job }

procedure TStudioJob.Execute;
var
  msg: TPascalString;
  t0: UInt64;
begin
  DoneFlag := False;
  ServiceMsg := '';
  try
    Facade := TCaptionFacade.Create(BaseDir, Endpoint, True);
    t0 := GetTickCount64;
    if not Facade.StartService(msg) then
      begin
        ServiceMsg := msg.Text;
        DoneFlag := True;
        Exit;
      end;
    ServiceReadyMs := Int64(GetTickCount64 - t0);
    ServiceMsg := msg.Text;
    Info := Facade.Client.Info;
    Res := Facade.Client.Caption(ImagePath, Model, Task, MaxTokens, CAPTION_TIMEOUT_CAPTION_MS);
  except
    on E: Exception do
      begin
        Res.Ok := False;
        Res.ErrorCode := 'EXCEPTION';
        Res.ErrorMessage := E.Message;
      end;
  end;
  DoneFlag := True;
end;

{ ===================================================================== form }

function LoadBitmapFCL(const APath: string; Bmp: Graphics.TBitmap; out W, H: Integer; out Err: string): Boolean;
var
  img: TFPMemoryImage;
  jr: TFPReaderJPEG;
  pr: TFPReaderPNG;
  br: TFPReaderBMP;
  x, y: Integer;
  col: TFPColor;
  p: PByte;
  ext: string;
begin
  Result := False;
  Err := '';
  W := 0;
  H := 0;
  img := TFPMemoryImage.Create(0, 0);
  try
    ext := LowerCase(ExtractFileExt(APath));
    try
      if (ext = '.jpg') or (ext = '.jpeg') then
        begin
          jr := TFPReaderJPEG.Create;
          try
            img.LoadFromFile(APath, jr);
          finally
            jr.Free;
          end;
        end
      else if ext = '.png' then
        begin
          pr := TFPReaderPNG.Create;
          try
            img.LoadFromFile(APath, pr);
          finally
            pr.Free;
          end;
        end
      else
        begin
          br := TFPReaderBMP.Create;
          try
            img.LoadFromFile(APath, br);
          finally
            br.Free;
          end;
        end;
    except
      on E: Exception do
        begin
          Err := 'Image decode failed: ' + E.Message;
          Exit;
        end;
    end;
    W := img.Width;
    H := img.Height;
    if (W <= 0) or (H <= 0) then
      begin
        Err := 'Invalid image size';
        Exit;
      end;
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(W, H);
    for y := 0 to H - 1 do
      begin
        p := PByte(Bmp.ScanLine[y]);
        for x := 0 to W - 1 do
          begin
            col := img.Colors[x, y];
            p[x * 3] := Byte(col.blue shr 8);
            p[x * 3 + 1] := Byte(col.green shr 8);
            p[x * 3 + 2] := Byte(col.red shr 8);
          end;
      end;
    Result := True;
  finally
    img.Free;
  end;
end;

constructor TzCaptionStudioForm.Create(AOwner: TComponent);
var
  base: string;
begin
  inherited Create(AOwner);
  FAuto := HasCmd('auto');
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FBaseDir := CmdValue('base', '');
  FEndpoint := CmdValue('endpoint', CAPTION_DEFAULT_ENDPOINT);
  FModelIdx := 0;
  FTaskIdx := 0;
  FBusy := False;
  FHasResult := False;
  FResultOk := False;
  FServiceReady := False;
  FServiceTitle := 'Connecting to service...';
  FExitCode := 1;
  FLog := '';
  FAutoStage := 0;
  FAutoWait := 0;
  FBmp := Graphics.TBitmap.Create;
  FBmpLoaded := False;
  FImagePath := CmdValue('image', '');
  if FImagePath = '' then
    begin
      base := CapExeDir + 'assets\park_dog.jpg';
      if not FileExists(base) then
        base := CapExeDir + 'park_dog.jpg';
      if FileExists(base) then
        FImagePath := base;
    end;
  if CmdValue('model', '') <> '' then
    begin
      if SameText(CmdValue('model', ''), 'blip-base') or SameText(CmdValue('model', ''), 'blip') then
        FModelIdx := 1
      else if SameText(CmdValue('model', ''), 'ofa-cn-base') or SameText(CmdValue('model', ''), 'ofa-cn') or
              SameText(CmdValue('model', ''), 'ofa') then
        FModelIdx := 2
      else
        FModelIdx := 0;
    end;
  if CmdValue('task', '') <> '' then
    begin
      if SameText(CmdValue('task', ''), 'detailed') then FTaskIdx := 1
      else if SameText(CmdValue('task', ''), 'more_detailed') then FTaskIdx := 2
      else FTaskIdx := 0;
    end;
  if (FModelIdx > 0) and (FTaskIdx > 0) then
    FTaskIdx := 0;
  AppendLogLine(FLog, 'constructor begin');
  FTimer := TimerAuto;
  if FImagePath <> '' then
    begin
      base := '';
      LoadImageFile(FImagePath, base);
    end;
  AppendLogLine(FLog, 'constructor done; image=' + FImagePath + ' bmp=' + BoolWord(FBmpLoaded));
  FlushLog;
end;

procedure TzCaptionStudioForm.BuildLayout;
var
  i: Integer;
begin
  RCloseBtn := MakeRect(1224, 22, 1256, 54);
  RMinBtn := MakeRect(1186, 22, 1218, 54);
  RImgBox := MakeRect(56, 178, 680, 626);
  ROpenBtn := MakeRect(56, 686, 236, 740);
  RSample0 := MakeRect(252, 686, 468, 740);
  RSample1 := MakeRect(480, 686, 680, 740);
  RModelChip[0] := MakeRect(748, 172, 902, 222);
  RModelChip[1] := MakeRect(912, 172, 1046, 222);
  RModelChip[2] := MakeRect(1056, 172, 1220, 222);
  for i := 0 to 2 do
    RTaskChip[i] := MakeRect(748 + i * 162, 272, 748 + i * 162 + 148, 322);
  RRunBtn := MakeRect(748, 352, 1220, 414);
  RResultBox := MakeRect(748, 438, 1220, 692);
  RSaveBtn := MakeRect(1064, 780, 1220, 822);

  FTimer := ExtCtrls.TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 100;
  FTimer.OnTimer := @DoTimer;
end;

procedure TzCaptionStudioForm.BindEvents;
begin
  { Events are bound in the .lfm design file; nothing is installed at run time. }
end;

procedure TzCaptionStudioForm.UpdateUI;
begin
  if BtnModel0 = nil then Exit;
  BtnModel0.Down := FModelIdx = 0;
  BtnModel1.Down := FModelIdx = 1;
  BtnModel2.Down := FModelIdx = 2;
  BtnTask0.Down := FTaskIdx = 0;
  BtnTask1.Down := FTaskIdx = 1;
  BtnTask2.Down := FTaskIdx = 2;
  if (FModelIdx = 0) then BtnModel0.Font.Style := [fsBold] else BtnModel0.Font.Style := [];
  if (FModelIdx = 1) then BtnModel1.Font.Style := [fsBold] else BtnModel1.Font.Style := [];
  if (FModelIdx = 2) then BtnModel2.Font.Style := [fsBold] else BtnModel2.Font.Style := [];
  if (FTaskIdx = 0) then BtnTask0.Font.Style := [fsBold] else BtnTask0.Font.Style := [];
  if (FTaskIdx = 1) then BtnTask1.Font.Style := [fsBold] else BtnTask1.Font.Style := [];
  if (FTaskIdx = 2) then BtnTask2.Font.Style := [fsBold] else BtnTask2.Font.Style := [];
  BtnTask1.Enabled := TaskAllowed(1);
  BtnTask2.Enabled := TaskAllowed(2);
  BtnRun.Enabled := not FBusy;
  BtnOpen.Enabled := not FBusy;
  BtnSample0.Enabled := not FBusy;
  BtnSample1.Enabled := not FBusy;
  BtnSave.Enabled := FHasResult;
  LblService.Caption := FServiceTitle;
  LblStatus.Caption := FStatus;
  if FStatusErr then
    LblStatus.Font.Color := clRed
  else
    LblStatus.Font.Color := clWhite;
  if FBmpLoaded and (ImgPreview <> nil) then
    ImgPreview.Picture.Assign(FBmp);
  if FImagePath <> '' then
    LblImage.Caption := ExtractFileName(FImagePath)
  else
    LblImage.Caption := 'No image loaded';
  if FBusy then
    MemoResult.Text := 'Running ' + ModelId + ' / ' + TaskId + ' ...'
  else if FHasResult and FResultOk then
    MemoResult.Text := FResult.Caption.Text
  else
    MemoResult.Text := '';
end;

procedure TzCaptionStudioForm.BtnOpenClick(Sender: TObject);
var
  dlg: TOpenDialog;
  err: string;
begin
  if FBusy then Exit;
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := 'Images (*.jpg;*.jpeg;*.png;*.bmp)|*.jpg;*.jpeg;*.png;*.bmp|All files (*.*)|*.*';
    dlg.Options := [ofFileMustExist];
    if (FImagePath <> '') and (ExtractFileDir(FImagePath) <> '') then
      dlg.InitialDir := ExtractFileDir(FImagePath);
    if dlg.Execute then
      begin
        LoadImageFile(dlg.FileName, err);
        if err <> '' then
          begin
            FStatus := err;
            FStatusErr := True;
            UpdateUI;
          end;
      end;
  finally
    dlg.Free;
  end;
end;

procedure TzCaptionStudioForm.SampleClick(Sender: TObject);
begin
  if FBusy then Exit;
  PickSample((Sender as TComponent).Tag);
end;

procedure TzCaptionStudioForm.ModelChipClick(Sender: TObject);
var
  idx: Integer;
begin
  if FBusy then Exit;
  idx := (Sender as TComponent).Tag;
  if FModelIdx <> idx then
    begin
      FModelIdx := idx;
      if not TaskAllowed(FTaskIdx) then FTaskIdx := 0;
      UpdateUI;
    end;
end;

procedure TzCaptionStudioForm.TaskChipClick(Sender: TObject);
var
  idx: Integer;
begin
  if FBusy then Exit;
  idx := (Sender as TComponent).Tag;
  if TaskAllowed(idx) then
    begin
      FTaskIdx := idx;
      UpdateUI;
    end;
end;

procedure TzCaptionStudioForm.BtnRunClick(Sender: TObject);
begin
  StartJob;
end;

procedure TzCaptionStudioForm.BtnSaveClick(Sender: TObject);
begin
  if FHasResult then
    begin
      SaveResultJson('manual save');
      FStatus := 'Result saved: ' + FJsonPath;
      FStatusErr := False;
      UpdateUI;
    end;
end;

function TzCaptionStudioForm.ModelId: string;
begin
  case FModelIdx of
    1: Result := 'blip-base';
    2: Result := 'ofa-cn-base';
  else
    Result := 'florence-2-base';
  end;
end;

function TzCaptionStudioForm.TaskId: string;
begin
  case FTaskIdx of
    1: Result := 'detailed';
    2: Result := 'more_detailed';
  else
    Result := 'caption';
  end;
end;

function TzCaptionStudioForm.TaskAllowed(Idx: Integer): Boolean;
begin
  if FModelIdx > 0 then
    Result := Idx = 0
  else
    Result := Idx in [0..2];
end;

function TzCaptionStudioForm.ImageCaption: string;
begin
  if FHasResult and FResultOk then
    Result := FResult.Caption.Text
  else
    Result := '';
end;

procedure TzCaptionStudioForm.LoadImageFile(const APath: string; out Err: string);
var
  w, h: Integer;
begin
  Err := '';
  if not FileExists(APath) then
    begin
      Err := 'Image not found: ' + APath;
      Exit;
    end;
  if not LoadBitmapFCL(APath, FBmp, w, h, Err) then
    begin
      FBmpLoaded := False;
      FStatus := Err;
      FStatusErr := True;
      UpdateUI;
      Exit;
    end;
  FBmpLoaded := True;
  FImagePath := APath;
  AppendLogLine(FLog, 'image loaded: ' + APath + ' (' + IntToStr(w) + 'x' + IntToStr(h) + ')');
  FStatus := 'Image loaded. Click Describe to run captioning.';
  FStatusErr := False;
  UpdateUI;
end;

function TzCaptionStudioForm.TryLoadImage(const APath: string; out Err: string): Boolean;
begin
  LoadImageFile(APath, Err);
  Result := Err = '';
end;

procedure TzCaptionStudioForm.PickSample(Idx: Integer);
var
  p, err: string;
begin
  if Idx = 0 then p := CapExeDir + 'assets\park_dog.jpg' else p := CapExeDir + 'assets\small_dog.jpg';
  if not FileExists(p) then p := CapExeDir + ExtractFileName(p);
  if not TryLoadImage(p, err) then
    begin
      FStatus := err;
      FStatusErr := True;
      UpdateUI;
    end;
end;

procedure TzCaptionStudioForm.StartJob;
var
  p, err: string;
begin
  if FBusy then Exit;
  if FImagePath = '' then
    begin
      p := CapExeDir + 'assets\park_dog.jpg';
      if not FileExists(p) then p := CapExeDir + 'park_dog.jpg';
      if not TryLoadImage(p, err) then
        begin
          FStatus := 'Please choose an image first';
          FStatusErr := True;
          UpdateUI;
          Exit;
        end;
    end;
  FBusy := True;
  FHasResult := False;
  FResultOk := False;
  FStatus := 'Running ' + ModelId + ' / ' + TaskId + ' (first model load may take a while)...';
  FStatusErr := False;
  AppendLogLine(FLog, 'request: model=' + ModelId + ' task=' + TaskId + ' image=' + FImagePath);
  FJob := TStudioJob.Create(True);
  FJob.BaseDir := FBaseDir;
  FJob.Endpoint := FEndpoint;
  FJob.ImagePath := FImagePath;
  FJob.Model := ModelId;
  FJob.Task := TaskId;
  FJob.MaxTokens := 0;
  FJob.DoneFlag := False;
  FJob.Facade := nil;
  FJob.Start;
  FTimer.Enabled := True;
  FlushLog;
  UpdateUI;
end;

procedure TzCaptionStudioForm.DoTimer(Sender: TObject);
begin
  if FJob <> nil then
    begin
      if FJob.DoneFlag then
        begin
          FTimer.Enabled := False;
          FinishJob;
        end;
      Exit;
    end;
  if FAuto and (FAutoStage = 1) then
    begin
      FTimer.Enabled := False;
      AutoAdvance;
    end;
end;

procedure TzCaptionStudioForm.FinishJob;
var
  job: TStudioJob;
  ok: Boolean;
begin
  job := FJob;
  FJob := nil;
  if job = nil then Exit;
  try
    job.WaitFor;
    // take ownership of the facade (keeps the service and its mesh alive)
    if FFacade = nil then
      FFacade := job.Facade
    else if job.Facade <> nil then
      job.Facade.Free;
    job.Facade := nil;
    FResult := job.Res;
    FBusy := False;
    if job.ServiceMsg <> '' then
      FServiceReady := True;
    FServiceTitle := 'v' + string(job.Info.Version.Text) + ' connected';
    AppendLogLine(FLog, 'service: ' + job.ServiceMsg);
    if job.Info.Ok then
      AppendLogLine(FLog, 'info: ' + job.Info.Summary.Text);
    FHasResult := True;
    FResultOk := FResult.Ok;
    if FResult.Ok then
      begin
        FStatus := 'Done: ' + FResult.Model.Text + ' in ' + FormatSec(FResult.ElapsedMs);
        FStatusErr := False;
        AppendLogLine(FLog, 'caption[' + FResult.Model.Text + ' / ' + FResult.Task.Text + ']: ' + FResult.Caption.Text);
        AppendLogLine(FLog, 'timing: infer=' + FormatSec(FResult.ElapsedMs) + ' wall=' + FormatSec(FResult.WallMs));
      end
    else
      begin
        ok := (FResult.ErrorCode = 'SERVICE_NOT_RUNNING') or (FResult.ErrorCode = 'SERVICE_START_FAILED');
        FStatus := 'Error: ' + FResult.ErrorCode + ' · ' + FResult.ErrorMessage;
        if not FResult.Ok and (job.ServiceMsg <> '') and (not FServiceReady) then
          FStatus := 'Error: ' + job.ServiceMsg;
        FStatusErr := True;
        AppendLogLine(FLog, 'caption failed: ' + FResult.ErrorCode + ': ' + FResult.ErrorMessage);
        if not FServiceReady then
          FServiceReady := job.ServiceMsg <> '';
      end;
  finally
    job.Free;
  end;
  FlushLog;
  UpdateUI;
  if FAuto then
    begin
      FAutoStage := 1;
      FAutoWait := 0;
      FTimer.Enabled := True;
    end;
end;

procedure TzCaptionStudioForm.AutoAdvance;
begin
  if FAutoStage = 1 then
    begin
      UpdateUI;
      Update;
      Application.ProcessMessages;
      Sleep(250);
      UpdateUI;
      Update;
      Application.ProcessMessages;
      Sleep(150);
      if CapCaptureForm(Self, FShotPath, FShotDetail) then
        AppendLogLine(FLog, 'screen captured: ' + FShotPath + ' [' + FShotDetail + ']')
      else
        AppendLogLine(FLog, 'screen capture failed: ' + FShotDetail);
      SaveResultJson(FShotDetail);
      if FResultOk then FExitCode := 0 else FExitCode := 1;
      GDemoExitCode := FExitCode;
      Close;
    end
    else if FAutoStage = 2 then
      begin
        // fallback: never hang the auto run
        AppendLogLine(FLog, 'auto timeout');
        GDemoExitCode := 1;
        Close;
      end;
end;

procedure TzCaptionStudioForm.DoShow(Sender: TObject);
begin
  AppendLogLine(FLog, 'zCaption Studio shown; auto=' + BoolWord(FAuto));
  FlushLog;
  if FAuto then
    begin
      FAutoStage := 0;
      StartJob;
      if not FBusy then
        begin
          AppendLogLine(FLog, 'auto run could not start a request');
          GDemoExitCode := 1;
          Close;
        end;
    end;
end;

procedure TzCaptionStudioForm.DoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
end;

procedure TzCaptionStudioForm.DoDestroy(Sender: TObject);
var
  i: Integer;
  raw: RawByteString;
  fs: TFileStream;
begin
  FTimer.Enabled := False;
  if FJob <> nil then
    begin
      try
        FJob.WaitFor;
        FFacade := FJob.Facade;
        FJob.Facade := nil;
      except
      end;
      FJob.Free;
      FJob := nil;
    end;
  if FFacade <> nil then
    begin
      FFacade.Free;
      FFacade := nil;
    end;
  FBmp.Free;
  if FLog <> '' then
    begin
      try
        raw := RawByteString(FLog);
        fs := TFileStream.Create(FLogPath, fmCreate);
        try
          if Length(raw) > 0 then fs.WriteBuffer(raw[1], Length(raw));
        finally
          fs.Free;
        end;
      except
      end;
    end;
  GDemoExitCode := FExitCode;
end;

procedure TzCaptionStudioForm.FlushLog;
begin
  try
    WriteFileTextUtf8(FLogPath, FLog);
  except
  end;
end;

procedure TzCaptionStudioForm.SaveResultJson(const ExtraShot: string);
var
  rootObj, dataObj, shotObj: TZ_JsonObject;
  js: TZ_JsonString;
  bytes: TBytes;
begin
  rootObj := TZ_JsonObject.Create;
  try
    rootObj.B['ok'] := FResultOk;
    rootObj.S['image'] := FImagePath;
    rootObj.S['caption'] := ImageCaption;
    rootObj.S['status'] := FStatus;
    dataObj := rootObj.O['data'];
    dataObj.S['model'] := FResult.Model.Text;
    dataObj.S['task'] := FResult.Task.Text;
    dataObj.S['device'] := FResult.Device.Text;
    dataObj.F['elapsed_ms'] := FResult.ElapsedMs;
    dataObj.F['wall_ms'] := FResult.WallMs;
    dataObj.I['image_width'] := FResult.ImageWidth;
    dataObj.I['image_height'] := FResult.ImageHeight;
    dataObj.I['max_new_tokens'] := FResult.MaxNewTokens;
    dataObj.S['error_code'] := FResult.ErrorCode.Text;
    dataObj.S['error_message'] := FResult.ErrorMessage.Text;
    shotObj := rootObj.O['evidence'];
    shotObj.S['screenshot'] := FShotPath;
    shotObj.S['screenshot_detail'] := ExtraShot;
    shotObj.S['service'] := FServiceTitle;
    js := rootObj.ToJSONString(True);
    bytes := js.Bytes;
    if Length(bytes) > 0 then
      WriteFileBytes(FJsonPath, bytes);
    AppendLogLine(FLog, 'result json: ' + FJsonPath + ' ok=' + BoolWord(FResultOk));
    WriteFileTextUtf8(FLogPath, FLog);
  finally
    DisposeObject(rootObj);
  end;
end;

procedure TzCaptionStudioForm.DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  h: Boolean;
begin
  h := RectHas(RRunBtn, X, Y) and (not FBusy);
  if h <> FHoverRun then
    begin
      FHoverRun := h;
      UpdateUI;
    end;
end;

procedure TzCaptionStudioForm.DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  dlg: TOpenDialog;
  p, err: string;
  i: Integer;
begin
  if Button <> mbLeft then Exit;
  if RectHas(RCloseBtn, X, Y) then
    begin
      FExitCode := 0;
      Close;
      Exit;
    end;
  if RectHas(RMinBtn, X, Y) then
    begin
      WindowState := wsMinimized;
      Exit;
    end;
  if FBusy then Exit;
  if RectHas(ROpenBtn, X, Y) then
    begin
      dlg := TOpenDialog.Create(Self);
      try
        dlg.Filter := 'Images (*.jpg;*.jpeg;*.png;*.bmp)|*.jpg;*.jpeg;*.png;*.bmp|All files (*.*)|*.*';
        dlg.Options := [ofFileMustExist];
        if (FImagePath <> '') and (ExtractFileDir(FImagePath) <> '') then
          dlg.InitialDir := ExtractFileDir(FImagePath);
        if dlg.Execute then
          begin
            LoadImageFile(dlg.FileName, err);
            if err <> '' then
              FStatus := err;
          end;
      finally
        dlg.Free;
      end;
      Exit;
    end;
  if RectHas(RSample0, X, Y) then begin PickSample(0); Exit; end;
  if RectHas(RSample1, X, Y) then begin PickSample(1); Exit; end;
  for i := 0 to 2 do
    if RectHas(RModelChip[i], X, Y) then
      begin
        if FModelIdx <> i then
          begin
            FModelIdx := i;
            if not TaskAllowed(FTaskIdx) then FTaskIdx := 0;
            UpdateUI;
          end;
        Exit;
      end;
  for i := 0 to 2 do
    if RectHas(RTaskChip[i], X, Y) then
      begin
        if TaskAllowed(i) and (FTaskIdx <> i) then
          begin
            FTaskIdx := i;
            UpdateUI;
          end;
        Exit;
      end;
  if RectHas(RRunBtn, X, Y) then
    begin
      StartJob;
      Exit;
    end;
  if RectHas(RSaveBtn, X, Y) then
    begin
      if FHasResult then
        begin
          SaveResultJson('manual save');
          FStatus := 'Result saved: ' + FJsonPath;
          FStatusErr := False;
          UpdateUI;
        end;
      Exit;
    end;
end;

{ ================================================================ painting }

procedure TzCaptionStudioForm.DrawHeader;
var
  st: string;
  stW: Integer;
  pill: TRect;
begin
  FillGradientV(Canvas, MakeRect(0, 0, ClientWidth, 104), C32(17, 30, 60), C32(8, 12, 25));
  DrawTextAt(Canvas, 36, 20, 'zCaption Studio', 24, C32(240, 246, 255), True);
  DrawTextAt(Canvas, 38, 64, 'Image → one-sentence caption · local vision model · LingoFuse service ipc:caption · Pascal / LCL', 12, C32(126, 170, 210));
  // service pill
  pill := MakeRect(892, 28, 1172, 68);
  FillRoundRect(Canvas, pill, 18, C32(12, 24, 44), C32(40, 74, 112), 1);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := C32(52, 211, 190);
  Canvas.Pen.Style := psClear;
  Canvas.Ellipse(908, 42, 922, 56);
  Canvas.Pen.Style := psSolid;
  st := Ellipsize(Canvas, FServiceTitle, 210);
  DrawTextAt(Canvas, 932, 38, st, 11, C32(196, 222, 240));
  // min / close
  FillRoundRect(Canvas, RMinBtn, 10, C32(20, 34, 58), C32(40, 66, 104), 1);
  FillRoundRect(Canvas, RCloseBtn, 10, C32(20, 34, 58), C32(40, 66, 104), 1);
  DrawTextAt(Canvas, RMinBtn.Left + 9, RMinBtn.Top + 2, '—', 15, C32(196, 216, 240));
  DrawTextAt(Canvas, RCloseBtn.Left + 10, RCloseBtn.Top + 2, '✕', 15, C32(196, 216, 240));
end;

procedure TzCaptionStudioForm.DrawImagePanel;
var
  r: TRect;
  fname: string;
  info: string;
  iw, ih: Integer;
  availW, availH: Integer;
  sc: Double;
  dw, dh, dx, dy: Integer;
  destR: TRect;
begin
  DrawCard(Canvas, MakeRect(32, 120, 704, 828), 24, C32(14, 21, 40), C32(34, 56, 94), True);
  DrawTextAt(Canvas, 56, 136, 'Input image', 15, C32(236, 244, 255), True);
  FillRoundRect(Canvas, RImgBox, 16, C32(9, 15, 29), C32(34, 56, 94), 1);

  if FBmpLoaded then
    begin
      iw := FBmp.Width;
      ih := FBmp.Height;
      availW := (RImgBox.Right - RImgBox.Left) - 24;
      availH := (RImgBox.Bottom - RImgBox.Top) - 24;
      sc := Math.Min(Double(availW) / Double(iw), Double(availH) / Double(ih));
      dw := Max(1, Round(iw * sc));
      dh := Max(1, Round(ih * sc));
      dx := RImgBox.Left + ((RImgBox.Right - RImgBox.Left) - dw) div 2;
      dy := RImgBox.Top + ((RImgBox.Bottom - RImgBox.Top) - dh) div 2;
      destR := MakeRect(dx, dy, dx + dw, dy + dh);
      Canvas.StretchDraw(destR, FBmp);
      Canvas.Brush.Style := bsClear;
      Canvas.Pen.Style := psSolid;
      Canvas.Pen.Color := C32(52, 82, 122);
      Canvas.Pen.Width := 1;
      Canvas.Rectangle(dx - 1, dy - 1, dx + dw + 1, dy + dh + 1);
      fname := ExtractFileName(FImagePath);
      DrawTextAt(Canvas, 56, 640, fname, 13, C32(236, 244, 255), True);
      info := FormatBytes(FileSizeOfFile(FImagePath)) + '  ·  ' + IntToStr(iw) + ' × ' + IntToStr(ih) + ' px  ·  real photo';
      DrawTextAt(Canvas, 56, 664, info, 11, C32(138, 158, 190));
    end
  else
    begin
      DrawTextAt(Canvas, RImgBox.Left + 190, RImgBox.Top + 196, 'No image loaded', 16, C32(138, 158, 190), True);
      DrawTextAt(Canvas, RImgBox.Left + 136, RImgBox.Top + 228, 'Click Open image below or pick a sample', 12, C32(104, 126, 160));
    end;

  // buttons
  DrawButton(ROpenBtn, 'Open image...', not FBusy, False);
  DrawChip(RSample0, 'Sample: park dogs', (FImagePath <> '') and (Pos('park_dog', FImagePath) > 0), True);
  DrawChip(RSample1, 'Sample: small dog', (FImagePath <> '') and (Pos('small_dog', FImagePath) > 0), True);
  DrawTextAt(Canvas, 56, 766, 'Use: pick a local photo; the vision model writes one English or Chinese caption (no OCR).', 12, C32(122, 148, 182));
  DrawTextAt(Canvas, 56, 790, 'Sample photos: Pexels License (Blue Bird / Anastasiya Badun).', 12, C32(104, 126, 160));
end;

procedure TzCaptionStudioForm.DrawButton(const R: TRect; const Label_: string; AEnabled, Primary: Boolean);
var
  tw: Integer;
  fillA, fillB: TColor;
begin
  if Primary then
    begin
      if (not AEnabled) then
        begin
          fillA := C32(22, 42, 60);
          fillB := C32(20, 36, 54);
        end
      else if FHoverRun then
        begin
          fillA := C32(46, 214, 214);
          fillB := C32(56, 144, 244);
        end
      else
        begin
          fillA := C32(32, 182, 204);
          fillB := C32(48, 120, 232);
        end;
      FillGradientH(Canvas, R, fillA, fillB);
      Canvas.Brush.Style := bsClear;
      Canvas.Pen.Style := psSolid;
      Canvas.Pen.Width := 1;
      Canvas.Pen.Color := C32(118, 208, 240);
      Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 32, 32);
    end
  else
    FillRoundRect(Canvas, R, 14, C32(15, 26, 46), C32(48, 78, 118), 1);
  Canvas.Font.Name := 'Microsoft YaHei UI';
  Canvas.Font.Size := 13;
  Canvas.Font.Style := [fsBold];
  if not AEnabled then
    Canvas.Font.Color := C32(92, 112, 140)
  else if Primary then
    Canvas.Font.Color := C32(248, 252, 255)
  else
    Canvas.Font.Color := C32(214, 230, 248);
  Canvas.Brush.Style := bsClear;
  tw := Canvas.TextWidth(Label_);
  Canvas.TextOut(R.Left + (R.Right - R.Left - tw) div 2, R.Top + ((R.Bottom - R.Top) - Canvas.TextHeight('Ag')) div 2, Label_);
end;

procedure TzCaptionStudioForm.DrawChip(const R: TRect; const Label_: string; IsActive, AEnabled: Boolean);
var
  tw: Integer;
  txtCol: TColor;
begin
  if IsActive then
    begin
      FillRoundRect(Canvas, R, 14, C32(21, 58, 84), C32(72, 214, 214), 1);
      txtCol := C32(126, 236, 232);
    end
  else if AEnabled then
    begin
      FillRoundRect(Canvas, R, 14, C32(12, 22, 40), C32(38, 62, 96), 1);
      txtCol := C32(186, 204, 228);
    end
  else
    begin
      FillRoundRect(Canvas, R, 14, C32(10, 17, 30), C32(24, 36, 56), 1);
      txtCol := C32(84, 100, 124);
    end;
  Canvas.Font.Name := 'Microsoft YaHei UI';
  Canvas.Font.Size := 11;
  Canvas.Font.Style := [];
  Canvas.Font.Color := txtCol;
  Canvas.Brush.Style := bsClear;
  tw := Canvas.TextWidth(Label_);
  Canvas.TextOut(R.Left + (R.Right - R.Left - tw) div 2, R.Top + ((R.Bottom - R.Top) - Canvas.TextHeight('Ag')) div 2, Label_);
end;

procedure TzCaptionStudioForm.DrawControlPanel;
var
  i: Integer;
  y: Integer;
  labels: array[0..2] of string;
  r: TRect;
  capText, st: string;
  vals: array[0..2] of string;
  titles: array[0..2] of string;
  cardW: Integer;
begin
  DrawCard(Canvas, MakeRect(720, 120, 1248, 828), 24, C32(14, 21, 40), C32(34, 56, 94), True);
  DrawTextAt(Canvas, 748, 132, 'Caption settings', 15, C32(236, 244, 255), True);
  DrawChip(RModelChip[0], 'Florence-2-base', FModelIdx = 0, True);
  DrawChip(RModelChip[1], 'BLIP-base', FModelIdx = 1, True);
  DrawChip(RModelChip[2], 'OFA-CN-base', FModelIdx = 2, True);
  DrawTextAt(Canvas, 748, 252, 'GRANULARITY · TASK', 10, C32(110, 150, 186));

  labels[0] := 'caption';
  labels[1] := 'detailed';
  labels[2] := 'more detailed';
  for i := 0 to 2 do
    DrawChip(RTaskChip[i], labels[i], (FTaskIdx = i) and TaskAllowed(i), TaskAllowed(i));

  DrawButton(RRunBtn, PickStr(FBusy, 'Running...', 'Describe  ▶'), not FBusy, True);

  // result card
  FillRoundRect(Canvas, RResultBox, 18, C32(9, 15, 29), C32(34, 56, 94), 1);
  DrawTextAt(Canvas, 772, 452, 'CAPTION RESULT', 10, C32(72, 196, 204), True);

  if FBusy then
    begin
      DrawTextAt(Canvas, 772, 492, 'Loading model and running inference...', 17, C32(156, 182, 214), True);
      DrawTextAt(Canvas, 772, 532, 'Local inference: no upload, no cloud service.', 12, C32(112, 136, 170));
    end
  else if FHasResult and FResultOk then
    begin
      capText := ImageCaption;
      if Length(capText) > 170 then
        begin
          // longer "more_detailed" text fits at a slightly smaller size
          DrawWrappedText(Canvas, MakeRect(772, 482, 1196, 676), capText, 15, C32(240, 248, 255), True, 0);
        end
      else
        DrawWrappedText(Canvas, MakeRect(772, 486, 1196, 676), capText, 20, C32(240, 248, 255), True, 0);
    end
  else if FHasResult and (not FResultOk) then
    begin
      DrawWrappedText(Canvas, MakeRect(772, 482, 1196, 676), 'Caption failed. See the status line below.', 16, C32(255, 170, 150), True, 0);
    end
  else
    begin
      DrawWrappedText(Canvas, MakeRect(772, 486, 1196, 676), 'Click Describe to let the local model caption this photo.', 16, C32(138, 158, 190), False, 0);
    end;

  // stats cards
  cardW := 149;
  if FHasResult and FResultOk then
    begin
      vals[0] := FormatSec(FResult.ElapsedMs);
      vals[1] := FormatSec(FResult.WallMs);
      vals[2] := IntToStr(FResult.ImageWidth) + '×' + IntToStr(FResult.ImageHeight);
    end
  else
    begin
      vals[0] := '—'; vals[1] := '—'; vals[2] := '—';
    end;
  titles[0] := 'Inference'; titles[1] := 'Round trip'; titles[2] := 'Image size';
  for i := 0 to 2 do
    begin
      r := MakeRect(748 + i * 161, 706, 748 + i * 161 + 149, 768);
      FillRoundRect(Canvas, r, 14, C32(11, 19, 36), C32(32, 52, 84), 1);
      DrawTextAt(Canvas, r.Left + 14, r.Top + 8, titles[i], 10, C32(126, 152, 186));
      DrawTextAt(Canvas, r.Left + 14, r.Top + 30, vals[i], 13, C32(120, 232, 224), True);
    end;

  // status + save
  st := Ellipsize(Canvas, FStatus, 300);
  if FStatusErr then
    DrawTextAt(Canvas, 748, 790, st, 11, C32(255, 156, 142))
  else
    DrawTextAt(Canvas, 748, 790, st, 11, C32(132, 174, 170));
  DrawButton(RSaveBtn, 'Save JSON', FHasResult and (not FBusy), False);
end;

procedure TzCaptionStudioForm.DoPaint(Sender: TObject);
var
  y: Integer;
begin
  FillGradientV(Canvas, ClientRect, C32(9, 14, 28), C32(5, 9, 18));
  DrawHeader;
  DrawImagePanel;
  DrawControlPanel;
  y := ClientHeight - 26;
  DrawTextAt(Canvas, 36, y, 'zCaption-LF 0.2.0 · Pascal LCL Demo 1504 · service Python 3.11 + PyTorch (CPU)', 10, C32(84, 106, 138));
end;

end.