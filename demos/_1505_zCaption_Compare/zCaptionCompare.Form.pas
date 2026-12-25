unit zCaptionCompare.Form;

{ zCaption Compare - one photo, three captioning configurations side by side.

  Row 1: Florence-2-base  task=caption   (one sentence)
  Row 2: Florence-2-base  task=detailed  (richer sentence)
  Row 3: BLIP-base        task=caption   (classic captioner)

  The three calls run in sequence on a worker thread through the same Pascal
  client / LingoFuse mesh.  --auto runs all three, writes JSON/log and
  captures <name>_screen.png, then exits 0 when all rows succeeded. }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Types, Math, Controls, Forms, Graphics, Dialogs, ExtCtrls, StdCtrls,
  Windows, FPImage, FPReadJPEG, FPReadPNG, FPReadBMP,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Caption.Types, Caption.Json, Caption.Client, Caption.Service.Manager, Caption.Facade,
  CaptionDemo.Kit;

const
  ROW_COUNT = 3;

type
  TCompareJob = class(TThread)
  public
    BaseDir, Endpoint, ImagePath: string;
    Results: array[0..ROW_COUNT - 1] of TCAPTIONResult;
    Ready: array[0..ROW_COUNT - 1] of Boolean;
    Step: Integer;
    Info: TCAPTIONServiceInfo;
    ServiceMsg: string;
    Facade: TCaptionFacade;
    DoneFlag: Boolean;
    procedure Execute; override;
  end;

  TzCaptionCompareForm = class(TForm)
  published
    PanelHeader: TPanel;
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblStatus: TLabel;
    BtnRerun: TButton;
    PanelLeft: TPanel;
    LblImage: TLabel;
    ImgPreview: TImage;
    LblInfo: TLabel;
    BtnOpen: TButton;
    BtnSample0: TButton;
    BtnSample1: TButton;
    PanelRight: TPanel;
    LblCompare: TLabel;
    LblRow0: TLabel;
    MemoRow0: TMemo;
    LblRow1: TLabel;
    MemoRow1: TMemo;
    LblRow2: TLabel;
    MemoRow2: TMemo;
    TimerAuto: TTimer;
    procedure BtnOpenClick(Sender: TObject);
    procedure SampleClick(Sender: TObject);
    procedure BtnRerunClick(Sender: TObject);
    procedure DoShow(Sender: TObject);
    procedure DoTimer(Sender: TObject);
    procedure DoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DoDestroy(Sender: TObject);
  private
    FAuto: Boolean;
    FShotPath, FJsonPath, FLogPath: string;
    FBaseDir, FEndpoint, FImagePath: string;
    FBmp: Graphics.TBitmap;
    FBmpLoaded: Boolean;
    FJob: TCompareJob;
    FFacade: TCaptionFacade;
    FResults: array[0..ROW_COUNT - 1] of TCAPTIONResult;
    FReady: array[0..ROW_COUNT - 1] of Boolean;
    FServiceMsg: string;
    FInstances: Integer;
    FBusy: Boolean;
    FStatus, FLog: string;
    FStatusErr: Boolean;
    FExitCode: Integer;
    FShotDetail: string;
    FTimer: ExtCtrls.TTimer;
    FAutoStage: Integer;
    RCloseBtn, RMinBtn, ROpenBtn, RSample0, RSample1, RRerunBtn: TRect;
    RImgBox: TRect;
    RowRects: array[0..ROW_COUNT - 1] of TRect;
    FHoverRun: Boolean;
    procedure BuildLayout;
    procedure UpdateUI;
    procedure BindEvents;
    procedure LoadImageFile(const APath: string; out Err: string);
    function TryLoadImage(const APath: string; out Err: string): Boolean;
    procedure PickSample(Idx: Integer);
    procedure StartCompare;
    procedure FinishJob;
    procedure AutoAdvance;
    procedure SaveResultJson(const ExtraShot: string);
    procedure FlushLog;
    procedure DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DoPaint(Sender: TObject);
    procedure DrawHeader;
    procedure DrawPhotoPanel;
    procedure DrawRows;
    procedure DrawPillButton(const R: TRect; const Label_: string; Primary, Hovered: Boolean);
    function AllOk: Boolean;
    function RowTitle(Idx: Integer): string;
    function RowAccent(Idx: Integer): TColor;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  GDemoExitCode: Integer = 1;

implementation

{$R *.lfm}

const
  RowModels: array[0..ROW_COUNT - 1] of string = ('florence-2-base', 'florence-2-base', 'blip-base');
  RowTasks: array[0..ROW_COUNT - 1] of string = ('caption', 'detailed', 'caption');
  RowTitles: array[0..ROW_COUNT - 1] of string = (
    'Florence-2-base · caption',
    'Florence-2-base · detailed',
    'BLIP-base · caption');

{ ======================================================================= job }

procedure TCompareJob.Execute;
var
  i: Integer;
  msg: TPascalString;
begin
  DoneFlag := False;
  Step := 0;
  ServiceMsg := '';
  for i := 0 to ROW_COUNT - 1 do
    Ready[i] := False;
  try
    Facade := TCaptionFacade.Create(BaseDir, Endpoint, True);
    if not Facade.StartService(msg) then
      begin
        ServiceMsg := msg.Text;
        for i := 0 to ROW_COUNT - 1 do
          begin
            Results[i].Ok := False;
            Results[i].ErrorCode := 'SERVICE_NOT_RUNNING';
            Results[i].ErrorMessage := msg;
            Ready[i] := True;
          end;
        Step := ROW_COUNT;
        DoneFlag := True;
        Exit;
      end;
    ServiceMsg := msg.Text;
    Info := Facade.Client.Info;
    for i := 0 to ROW_COUNT - 1 do
      begin
        Results[i] := Facade.Client.Caption(ImagePath, RowModels[i], RowTasks[i], 0, CAPTION_TIMEOUT_CAPTION_MS);
        Ready[i] := True;
        Step := i + 1;
      end;
  except
    on E: Exception do
      begin
        for i := 0 to ROW_COUNT - 1 do
          if not Ready[i] then
            begin
              Results[i].Ok := False;
              Results[i].ErrorCode := 'EXCEPTION';
              Results[i].ErrorMessage := E.Message;
              Ready[i] := True;
            end;
        Step := ROW_COUNT;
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

function PickStr(Cond: Boolean; const A, B: string): string;
begin
  if Cond then Result := A else Result := B;
end;

constructor TzCaptionCompareForm.Create(AOwner: TComponent);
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
  FBusy := False;
  FInstances := 0;
  FExitCode := 1;
  FLog := '';
  FAutoStage := 0;
  FServiceMsg := '';
  FBmp := Graphics.TBitmap.Create;
  FBmpLoaded := False;
  FImagePath := CmdValue('image', '');
  if FImagePath = '' then
    begin
      base := CapExeDir + 'assets\park_dog.jpg';
      if not FileExists(base) then base := CapExeDir + 'park_dog.jpg';
      if FileExists(base) then FImagePath := base;
    end;
  FTimer := TimerAuto;
  if FImagePath <> '' then
    begin
      base := '';
      LoadImageFile(FImagePath, base);
    end;
  AppendLogLine(FLog, 'zCaption Compare ready; image=' + FImagePath + ' loaded=' + BoolWord(FBmpLoaded));
  FlushLog;
end;

procedure TzCaptionCompareForm.BuildLayout;
var
  i: Integer;
begin
  RCloseBtn := MakeRect(1224, 22, 1256, 54);
  RMinBtn := MakeRect(1186, 22, 1218, 54);
  RImgBox := MakeRect(52, 168, 384, 560);
  ROpenBtn := MakeRect(52, 630, 384, 682);
  RSample0 := MakeRect(52, 694, 212, 744);
  RSample1 := MakeRect(224, 694, 384, 744);
  RRerunBtn := MakeRect(1048, 130, 1248, 174);
  for i := 0 to ROW_COUNT - 1 do
    RowRects[i] := MakeRect(428, 186 + i * 212, 1248, 186 + i * 212 + 194);
  FTimer := ExtCtrls.TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 120;
  FTimer.OnTimer := @DoTimer;
end;

procedure TzCaptionCompareForm.BindEvents;
begin
  { Events are bound in the .lfm design file; nothing is installed at run time. }
end;

procedure TzCaptionCompareForm.UpdateUI;
var
  i: Integer;
  m: TMemo;
  meta, elapsed, body: string;

  procedure SetRow(Idx: Integer; M: TMemo);
  begin
    if M = nil then Exit;
    if FReady[Idx] then
      begin
        if FResults[Idx].Ok then
          begin
            elapsed := 'infer ' + FormatSec(FResults[Idx].ElapsedMs) + '  ·  wall ' + FormatSec(FResults[Idx].WallMs);
            meta := 'model=' + FResults[Idx].Model.Text + ' · task=' + FResults[Idx].Task.Text +
              ' · device=' + FResults[Idx].Device.Text + ' · image ' +
              IntToStr(FResults[Idx].ImageWidth) + 'x' + IntToStr(FResults[Idx].ImageHeight);
            M.Text := 'OK · ' + elapsed + LineEnding + string(FResults[Idx].Caption.Text) + LineEnding + meta;
          end
        else
          M.Text := 'Failed: ' + string(FResults[Idx].ErrorCode) + ' · ' + string(FResults[Idx].ErrorMessage);
      end
    else if FBusy then
      M.Text := 'Waiting / running...' + LineEnding + 'model=' + RowModels[Idx] + ' · task=' + RowTasks[Idx]
    else
      M.Text := 'Not run yet' + LineEnding + 'model=' + RowModels[Idx] + ' · task=' + RowTasks[Idx];
  end;

begin
  if BtnRerun = nil then Exit;
  BtnRerun.Enabled := not FBusy;
  if FBusy then BtnRerun.Caption := 'Running...' else BtnRerun.Caption := 'Run compare';
  BtnOpen.Enabled := not FBusy;
  BtnSample0.Enabled := not FBusy;
  BtnSample1.Enabled := not FBusy;
  LblStatus.Caption := FStatus;
  if FStatusErr then LblStatus.Font.Color := clRed else LblStatus.Font.Color := clWhite;
  if FBmpLoaded and (ImgPreview <> nil) then ImgPreview.Picture.Assign(FBmp);
  if FImagePath <> '' then
    LblInfo.Caption := ExtractFileName(FImagePath) + LineEnding + IntToStr(FBmp.Width) + ' x ' + IntToStr(FBmp.Height) + ' px'
  else
    LblInfo.Caption := 'No image loaded';
  SetRow(0, MemoRow0);
  SetRow(1, MemoRow1);
  SetRow(2, MemoRow2);
end;

procedure TzCaptionCompareForm.BtnOpenClick(Sender: TObject);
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

procedure TzCaptionCompareForm.SampleClick(Sender: TObject);
begin
  if FBusy then Exit;
  PickSample((Sender as TComponent).Tag);
end;

procedure TzCaptionCompareForm.BtnRerunClick(Sender: TObject);
begin
  if FBusy then Exit;
  if FImagePath = '' then
    begin
      FStatus := 'Please choose an image first';
      FStatusErr := True;
      UpdateUI;
    end
  else
    StartCompare;
end;

function TzCaptionCompareForm.RowTitle(Idx: Integer): string;
begin
  Result := RowTitles[Idx];
end;

function TzCaptionCompareForm.RowAccent(Idx: Integer): TColor;
begin
  case Idx of
    1: Result := C32(92, 156, 255);
    2: Result := C32(250, 190, 110);
  else
    Result := C32(72, 214, 204);
  end;
end;

function TzCaptionCompareForm.AllOk: Boolean;
var
  i: Integer;
begin
  Result := True;
  for i := 0 to ROW_COUNT - 1 do
    if not (FReady[i] and FResults[i].Ok) then
      Exit(False);
end;

procedure TzCaptionCompareForm.FlushLog;
begin
  try
    WriteFileTextUtf8(FLogPath, FLog);
  except
  end;
end;

procedure TzCaptionCompareForm.LoadImageFile(const APath: string; out Err: string);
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
  FStatus := 'Image loaded. Click Run compare again to rerun.';
  FStatusErr := False;
  UpdateUI;
end;

function TzCaptionCompareForm.TryLoadImage(const APath: string; out Err: string): Boolean;
begin
  LoadImageFile(APath, Err);
  Result := Err = '';
end;

procedure TzCaptionCompareForm.PickSample(Idx: Integer);
var
  p, err: string;
begin
  if FBusy then Exit;
  if Idx = 0 then p := CapExeDir + 'assets\park_dog.jpg' else p := CapExeDir + 'assets\small_dog.jpg';
  if not FileExists(p) then p := CapExeDir + ExtractFileName(p);
  if not TryLoadImage(p, err) then
    begin
      FStatus := err;
      FStatusErr := True;
      UpdateUI;
    end;
end;

procedure TzCaptionCompareForm.StartCompare;
var
  i: Integer;
begin
  if FBusy then Exit;
  FBusy := True;
  FReady[0] := False;
  FReady[1] := False;
  FReady[2] := False;
  FStatus := 'Running 3 configs on the same photo...';
  FStatusErr := False;
  AppendLogLine(FLog, 'compare start: image=' + FImagePath);
  FlushLog;
  FJob := TCompareJob.Create(True);
  FJob.BaseDir := FBaseDir;
  FJob.Endpoint := FEndpoint;
  FJob.ImagePath := FImagePath;
  FJob.Facade := nil;
  FJob.Step := 0;
  FJob.DoneFlag := False;
  FJob.Start;
  FTimer.Enabled := True;
  UpdateUI;
end;

procedure TzCaptionCompareForm.DoTimer(Sender: TObject);
var
  i: Integer;
begin
  if FJob <> nil then
    begin
      // mirror the worker's progress into the UI rows
      for i := 0 to FJob.Step - 1 do
        if (not FReady[i]) and FJob.Ready[i] then
          begin
            FResults[i] := FJob.Results[i];
            FReady[i] := True;
          end;
      if FJob.DoneFlag then
        begin
          FTimer.Enabled := False;
          FinishJob;
          Exit;
        end;
      UpdateUI;
      Exit;
    end;
  if FAuto and (FAutoStage = 1) then
    begin
      FTimer.Enabled := False;
      AutoAdvance;
    end;
end;

procedure TzCaptionCompareForm.FinishJob;
var
  job: TCompareJob;
  i: Integer;
begin
  job := FJob;
  FJob := nil;
  if job = nil then Exit;
  try
    job.WaitFor;
    for i := 0 to ROW_COUNT - 1 do
      begin
        FResults[i] := job.Results[i];
        FReady[i] := True;
      end;
    FServiceMsg := job.ServiceMsg;
    FInstances := FInstances + 1;
    if FFacade = nil then
      FFacade := job.Facade
    else if job.Facade <> nil then
      job.Facade.Free;
    job.Facade := nil;
    FBusy := False;
    AppendLogLine(FLog, 'service: ' + FServiceMsg);
    if job.Info.Ok then
      AppendLogLine(FLog, 'info: ' + job.Info.Summary.Text);
    for i := 0 to ROW_COUNT - 1 do
      if FResults[i].Ok then
        AppendLogLine(FLog, 'row' + IntToStr(i + 1) + ' [' + RowTitles[i] + ']: ' + FResults[i].Caption.Text +
          '  (infer=' + FormatSec(FResults[i].ElapsedMs) + ' wall=' + FormatSec(FResults[i].WallMs) + ')')
      else
        AppendLogLine(FLog, 'row' + IntToStr(i + 1) + ' FAILED: ' + FResults[i].ErrorCode + ': ' + FResults[i].ErrorMessage);
    if AllOk then
      begin
        FStatus := 'All 3 rows done - compare below';
        FStatusErr := False;
      end
    else
      begin
        FStatus := 'Some configs failed - see the row details';
        FStatusErr := True;
      end;
  finally
    job.Free;
  end;
  FlushLog;
  UpdateUI;
  if FAuto then
    begin
      FAutoStage := 1;
      FTimer.Enabled := True;
    end;
end;

procedure TzCaptionCompareForm.AutoAdvance;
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
      if AllOk then FExitCode := 0 else FExitCode := 1;
      GDemoExitCode := FExitCode;
      Close;
    end;
end;

procedure TzCaptionCompareForm.DoShow(Sender: TObject);
begin
  AppendLogLine(FLog, 'shown; auto=' + BoolWord(FAuto));
  FlushLog;
  if FAuto then
    StartCompare;
end;

procedure TzCaptionCompareForm.DoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
end;

procedure TzCaptionCompareForm.DoDestroy(Sender: TObject);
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
  FlushLog;
  GDemoExitCode := FExitCode;
end;

procedure TzCaptionCompareForm.SaveResultJson(const ExtraShot: string);
var
  rootObj, dataObj, shotObj: TZ_JsonObject;
  js: TZ_JsonString;
  bytes: TBytes;
  i: Integer;
  key: string;
  r: TCAPTIONResult;
begin
  rootObj := TZ_JsonObject.Create;
  try
    rootObj.B['ok'] := AllOk;
    rootObj.S['image'] := FImagePath;
    rootObj.S['status'] := FStatus;
    rootObj.S['service'] := FServiceMsg;
    for i := 0 to ROW_COUNT - 1 do
      begin
        r := FResults[i];
        key := 'row' + IntToStr(i + 1) + '_';
        dataObj := rootObj.O[key + 'data'];
        dataObj.B['ok'] := r.Ok and FReady[i];
        dataObj.S['title'] := RowTitles[i];
        dataObj.S['model'] := r.Model.Text;
        dataObj.S['task'] := r.Task.Text;
        dataObj.S['device'] := r.Device.Text;
        dataObj.S['caption'] := r.Caption.Text;
        dataObj.F['elapsed_ms'] := r.ElapsedMs;
        dataObj.F['wall_ms'] := r.WallMs;
        dataObj.I['image_width'] := r.ImageWidth;
        dataObj.I['image_height'] := r.ImageHeight;
        dataObj.S['error_code'] := r.ErrorCode.Text;
        dataObj.S['error_message'] := r.ErrorMessage.Text;
      end;
    shotObj := rootObj.O['evidence'];
    shotObj.S['screenshot'] := FShotPath;
    shotObj.S['screenshot_detail'] := ExtraShot;
    js := rootObj.ToJSONString(True);
    bytes := js.Bytes;
    if Length(bytes) > 0 then
      WriteFileBytes(FJsonPath, bytes);
  finally
    DisposeObject(rootObj);
  end;
  AppendLogLine(FLog, 'result json: ' + FJsonPath + ' ok=' + BoolWord(AllOk));
  FlushLog;
end;

procedure TzCaptionCompareForm.DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  h: Boolean;
begin
  h := (RectHas(RRerunBtn, X, Y) or RectHas(ROpenBtn, X, Y)) and (not FBusy);
  if h <> FHoverRun then
    begin
      FHoverRun := h;
      UpdateUI;
    end;
end;

procedure TzCaptionCompareForm.DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  dlg: TOpenDialog;
  err: string;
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
            if err <> '' then FStatus := err;
          end;
      finally
        dlg.Free;
      end;
      Exit;
    end;
  if RectHas(RSample0, X, Y) then begin PickSample(0); Exit; end;
  if RectHas(RSample1, X, Y) then begin PickSample(1); Exit; end;
  if RectHas(RRerunBtn, X, Y) then
    begin
      if FImagePath = '' then
        begin
          FStatus := 'Please choose an image first';
          FStatusErr := True;
          UpdateUI;
        end
      else
        StartCompare;
      Exit;
    end;
end;

{ ================================================================ painting }

procedure TzCaptionCompareForm.DrawHeader;
var
  st: string;
begin
  FillGradientV(Canvas, MakeRect(0, 0, ClientWidth, 104), C32(17, 30, 60), C32(8, 12, 25));
  DrawTextAt(Canvas, 36, 20, 'zCaption Compare', 24, C32(240, 246, 255), True);
  DrawTextAt(Canvas, 38, 64, 'One image · multi-model / multi-granularity compare · LingoFuse ipc:caption · Pascal / LCL', 12, C32(126, 170, 210));
  FillRoundRect(Canvas, RMinBtn, 10, C32(20, 34, 58), C32(40, 66, 104), 1);
  FillRoundRect(Canvas, RCloseBtn, 10, C32(20, 34, 58), C32(40, 66, 104), 1);
  DrawTextAt(Canvas, RMinBtn.Left + 9, RMinBtn.Top + 2, '—', 15, C32(196, 216, 240));
  DrawTextAt(Canvas, RCloseBtn.Left + 10, RCloseBtn.Top + 2, '✕', 15, C32(196, 216, 240));
  st := '3 real inference runs · local CPU model';
  DrawTextAt(Canvas, 36, 86, st, 10, C32(84, 106, 138));
end;

procedure TzCaptionCompareForm.DrawPillButton(const R: TRect; const Label_: string; Primary, Hovered: Boolean);
var
  tw: Integer;
  a, b: TColor;
begin
  if Primary then
    begin
      if Hovered then
        begin
          a := C32(46, 214, 214);
          b := C32(56, 144, 244);
        end
      else
        begin
          a := C32(32, 182, 204);
          b := C32(48, 120, 232);
        end;
      FillGradientH(Canvas, R, a, b);
      Canvas.Brush.Style := bsClear;
      Canvas.Pen.Style := psSolid;
      Canvas.Pen.Width := 1;
      Canvas.Pen.Color := C32(118, 208, 240);
      Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 26, 26);
    end
  else
    FillRoundRect(Canvas, R, 14, C32(15, 26, 46), C32(48, 78, 118), 1);
  Canvas.Font.Name := 'Microsoft YaHei UI';
  Canvas.Font.Size := 12;
  Canvas.Font.Style := [fsBold];
  if Primary then
    Canvas.Font.Color := C32(248, 252, 255)
  else
    Canvas.Font.Color := C32(214, 230, 248);
  Canvas.Brush.Style := bsClear;
  tw := Canvas.TextWidth(Label_);
  Canvas.TextOut(R.Left + (R.Right - R.Left - tw) div 2, R.Top + ((R.Bottom - R.Top) - Canvas.TextHeight('Ag')) div 2, Label_);
end;

procedure TzCaptionCompareForm.DrawPhotoPanel;
var
  iw, ih, availW, availH, dw, dh, dx, dy: Integer;
  sc: Double;
  destR: TRect;
  info: string;
begin
  DrawCard(Canvas, MakeRect(32, 120, 404, 828), 24, C32(14, 21, 40), C32(34, 56, 94), True);
  DrawTextAt(Canvas, 52, 136, 'Compare image', 15, C32(236, 244, 255), True);
  FillRoundRect(Canvas, RImgBox, 16, C32(9, 15, 29), C32(34, 56, 94), 1);
  if FBmpLoaded then
    begin
      iw := FBmp.Width;
      ih := FBmp.Height;
      availW := (RImgBox.Right - RImgBox.Left) - 20;
      availH := (RImgBox.Bottom - RImgBox.Top) - 20;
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
      DrawTextAt(Canvas, 52, 574, ExtractFileName(FImagePath), 13, C32(236, 244, 255), True);
      info := FormatBytes(FileSizeOfFile(FImagePath)) + '  ·  ' + IntToStr(iw) + ' × ' + IntToStr(ih) + ' px';
      DrawTextAt(Canvas, 52, 598, info, 11, C32(138, 158, 190));
    end
  else
    begin
      DrawTextAt(Canvas, 156, 340, 'No image loaded', 15, C32(138, 158, 190), True);
      DrawTextAt(Canvas, 52, 574, 'Please choose an image', 12, C32(138, 158, 190));
    end;
  DrawPillButton(ROpenBtn, 'Open image...', False, False);
  if (FImagePath <> '') and (Pos('park_dog', FImagePath) > 0) then
    FillRoundRect(Canvas, RSample0, 12, C32(21, 58, 84), C32(72, 214, 214), 1)
  else
    FillRoundRect(Canvas, RSample0, 12, C32(12, 22, 40), C32(38, 62, 96), 1);
  DrawTextAt(Canvas, RSample0.Left + 18, RSample0.Top + 10, 'Sample: park dogs', 11, C32(196, 220, 240));
  if (FImagePath <> '') and (Pos('small_dog', FImagePath) > 0) then
    FillRoundRect(Canvas, RSample1, 12, C32(21, 58, 84), C32(72, 214, 214), 1)
  else
    FillRoundRect(Canvas, RSample1, 12, C32(12, 22, 40), C32(38, 62, 96), 1);
  DrawTextAt(Canvas, RSample1.Left + 18, RSample1.Top + 10, 'Sample: small dog', 11, C32(196, 220, 240));
  DrawTextAt(Canvas, 52, 764, 'Use: run 3 configs on one photo.', 11, C32(122, 148, 182));
  DrawTextAt(Canvas, 52, 788, 'Sample photos: Pexels License, real scenes.', 11, C32(104, 126, 160));
end;

procedure TzCaptionCompareForm.DrawRows;
var
  i, y0: Integer;
  r, bar, badge: TRect;
  accent: TColor;
  st, meta: string;
  res: TCAPTIONResult;
  okNow: Boolean;
  elapsed: string;
  bodySize: Integer;
begin
  DrawTextAt(Canvas, 428, 136, 'Comparison', 16, C32(236, 244, 255), True);
  if FBusy then
    begin
      st := 'Running config ' + IntToStr(FInstances + 1) + '...';
    end
  else
    st := 'Completed ' + IntToStr(FInstances) + ' / ' + IntToStr(ROW_COUNT) + ' rows';
  if FStatusErr then
    DrawTextAt(Canvas, 562, 140, Ellipsize(Canvas, FStatus, 455), 11, C32(255, 156, 142))
  else
    DrawTextAt(Canvas, 562, 140, Ellipsize(Canvas, FStatus, 455), 11, C32(132, 174, 170));
  if FBusy then
    DrawPillButton(RRerunBtn, 'Running...', False, False)
  else
    DrawPillButton(RRerunBtn, 'Run compare  ▶', True, FHoverRun);

  for i := 0 to ROW_COUNT - 1 do
    begin
      r := RowRects[i];
      y0 := r.Top;
      accent := RowAccent(i);
      DrawCard(Canvas, r, 20, C32(14, 21, 40), C32(34, 56, 94), True);
      // accent bar on the left edge
      bar := MakeRect(r.Left + 1, r.Top + 18, r.Left + 6, r.Bottom - 18);
      FillRoundRect(Canvas, bar, 3, accent, accent, 0);
      // index badge
      badge := MakeRect(r.Left + 24, y0 + 16, r.Left + 58, y0 + 50);
      FillRoundRect(Canvas, badge, 10, C32(10, 18, 34), accent, 1);
      DrawTextAt(Canvas, badge.Left + 11, badge.Top + 7, IntToStr(i + 1), 13, accent, True);
      DrawTextAt(Canvas, r.Left + 72, y0 + 20, RowTitles[i], 14, C32(232, 242, 255), True);

      if FReady[i] then
        begin
          res := FResults[i];
          if res.Ok then
            begin
              elapsed := 'infer ' + FormatSec(res.ElapsedMs) + '  ·  wall ' + FormatSec(res.WallMs);
              DrawTextAt(Canvas, r.Right - 24 - TextWidthPx(Canvas, elapsed), y0 + 22, elapsed, 11, C32(120, 210, 208), True);
              bodySize := 17;
              if Length(res.Caption.Text) > 120 then bodySize := 13
              else if Length(res.Caption.Text) > 70 then bodySize := 15;
              DrawWrappedText(Canvas, MakeRect(r.Left + 26, y0 + 60, r.Right - 26, y0 + 150), res.Caption.Text,
                bodySize, C32(240, 248, 255), True, 0);
              meta := 'model=' + res.Model.Text + ' · task=' + res.Task.Text + ' · device=' + res.Device.Text +
                ' · image ' + IntToStr(res.ImageWidth) + '×' + IntToStr(res.ImageHeight);
              DrawTextAt(Canvas, r.Left + 26, y0 + 160, meta, 10, C32(118, 142, 176));
            end
          else
            begin
              elapsed := 'failed';
              DrawTextAt(Canvas, r.Right - 60, y0 + 22, elapsed, 11, C32(255, 156, 142), True);
              DrawWrappedText(Canvas, MakeRect(r.Left + 26, y0 + 64, r.Right - 26, y0 + 156),
                res.ErrorCode + ' · ' + res.ErrorMessage, 13, C32(255, 170, 150), True, 0);
            end;
        end
      else
        begin
          okNow := FBusy and (i = FInstances); // the row currently being computed (approx.)
          if FBusy and (i >= 0) then
            begin
              DrawTextAt(Canvas, r.Left + 26, y0 + 72, 'Waiting / running...', 14, C32(116, 140, 172), True);
              DrawTextAt(Canvas, r.Left + 26, y0 + 104, 'model=' + RowModels[i] + ' · task=' + RowTasks[i], 10, C32(96, 118, 150));
            end
          else
            begin
              DrawTextAt(Canvas, r.Left + 26, y0 + 72, 'Not run yet', 14, C32(116, 140, 172), True);
              DrawTextAt(Canvas, r.Left + 26, y0 + 104, 'model=' + RowModels[i] + ' · task=' + RowTasks[i], 10, C32(96, 118, 150));
            end;
        end;
    end;
end;

procedure TzCaptionCompareForm.DoPaint(Sender: TObject);
var
  y: Integer;
begin
  FillGradientV(Canvas, ClientRect, C32(9, 14, 28), C32(5, 9, 18));
  DrawHeader;
  DrawPhotoPanel;
  DrawRows;
  y := ClientHeight - 26;
  DrawTextAt(Canvas, 36, y, 'zCaption-LF 0.2.0 · Pascal LCL Demo 1505 · service Python 3.11 + PyTorch (CPU)', 10, C32(84, 106, 138));
end;

end.