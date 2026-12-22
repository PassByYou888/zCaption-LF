program zCaption_CLI;
{ ============================================================================
  _1503_zCaption_CLI - console demo for the zCaption-LF service (App "Caption").

  One photo in, one sentence out - through the Pascal client, LingoFuse IPC
  and a local captioning model (Florence-2 / BLIP).  No GUI, no extra DLLs
  beyond the four LingoFuse runtime DLLs next to the exe.

  Usage:
    _1503_zCaption_CLI.exe --image=..\demos\assets\park_dog.jpg
    _1503_zCaption_CLI.exe --image=photo.jpg --model=blip-base
    _1503_zCaption_CLI.exe --image=photo.jpg --model=florence-2-base --task=detailed
    _1503_zCaption_CLI.exe --info          only print service info + model table
    options: --base=<repo root>  --endpoint=ipc:caption  --no-start
             --json=<result.json>  --log=<run.log>

  The service is started automatically when not already running.  Exit code 0
  on success, 1 on a caption failure, 2 on bad arguments, 3 when the service
  is not reachable.
  ============================================================================ }
{$mode delphi}{$H+}

uses
  SysUtils, Classes, Windows,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Caption.Types, Caption.Json, Caption.Protocol, Caption.Client,
  Caption.Service.Manager, Caption.Facade;

var
  RunLog: TPascalString;

procedure SaveBytes(const Path: string; const Content: TPascalString);
var
  b: TBytes;
  fs: TFileStream;
begin
  b := Content.Bytes;
  fs := TFileStream.Create(Path, fmCreate);
  try
    if Length(b) > 0 then
      fs.WriteBuffer(b[0], Length(b));
  finally
    fs.Free;
  end;
end;

function U8(const S: TPascalString): RawByteString;
var
  b: TBytes;
begin
  b := S.Bytes;
  Result := '';
  if Length(b) > 0 then
    begin
      SetLength(Result, Length(b));
      Move(b[0], Result[1], Length(b));
    end;
end;

procedure Say(const S: TPascalString);
begin
  WriteLn(U8(S));
end;

procedure LogLine(const S: TPascalString);
begin
  RunLog := RunLog + S + #13#10;
  Say(S);
end;

function ArgValue(const AName, ADefault: string): string;
var
  i: Integer;
  a, prefix, value: string;
begin
  Result := ADefault;
  prefix := '--' + LowerCase(AName) + '=';
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if LowerCase(a) = '--' + LowerCase(AName) then
        begin
          if (i < ParamCount) and (Copy(ParamStr(i + 1), 1, 2) <> '--') then
            Exit(ParamStr(i + 1));
          Exit('1');
        end;
      if Copy(LowerCase(a), 1, Length(prefix)) = prefix then
        begin
          value := Copy(a, Length(prefix) + 1, MaxInt);
          Exit(value);
        end;
    end;
end;

function ArgFlag(const AName: string): Boolean;
var
  i: Integer;
  a, low: string;
begin
  Result := False;
  low := LowerCase(AName);
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if (LowerCase(a) = '--' + low) or
         (Copy(LowerCase(a), 1, Length(low) + 3) = '--' + low + '=') then
        Exit(True);
    end;
end;

function FileBytes(const Path: string): Int64;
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

procedure Main;
var
  ImagePath, Model, Task, BaseDir, Endpoint, JsonPath, LogPath, ExeDir, S: string;
  Facade: TCaptionFacade;
  Msg: TPascalString;
  Info: TCAPTIONServiceInfo;
  Models: TCAPTIONModelList;
  R: TCAPTIONResult;
  t0, t1: UInt64;
  outJson, dataObj, svcObj: TZ_JsonObject;
  js: TZ_JsonString;
  i: Integer;
  ok: Boolean;
  failCode: string;
begin
  ExeDir := ExtractFilePath(ParamStr(0));
  ImagePath := ArgValue('image', '');
  Model := ArgValue('model', '');
  Task := ArgValue('task', '');
  BaseDir := ArgValue('base', '');
  Endpoint := ArgValue('endpoint', CAPTION_DEFAULT_ENDPOINT);
  JsonPath := ArgValue('json', '');
  LogPath := ArgValue('log', '');
  if JsonPath = '' then
    JsonPath := ExeDir + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + '_result.json';
  if LogPath = '' then
    LogPath := ExeDir + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + '_run.log';
  if Task = '' then
    Task := CAPTION_TASK_CAPTION;

  ok := False;
  failCode := '';
  t1 := GetTickCount64;
  Facade := TCaptionFacade.Create(BaseDir, Endpoint, not ArgFlag('no-start'));
  try
    LogLine('zCaption-LF CLI demo, endpoint=' + Endpoint);
    if ArgFlag('info') then
      begin
        Info := Facade.Info;
        LogLine('service: ' + Info.Summary);
        Models := Facade.Models;
        if Models.Ok then
          for i := 0 to High(Models.Models) do
            LogLine('  model: ' + Models.Models[i].Summary);
        ok := Info.Ok;
        if not ok then
          failCode := 'INFO_FAILED';
      end
    else
      begin
        if ImagePath = '' then
          begin
            if FileExists(ExeDir + 'park_dog.jpg') then
              ImagePath := ExeDir + 'park_dog.jpg'
            else
              begin
                Say('usage: zCaption_CLI.exe --image=<photo.jpg> [--model=florence-2-base|blip-base|ofa-cn-base] [--task=caption]');
                ExitCode := 2;
                Exit;
              end;
          end;
        if not FileExists(ImagePath) then
          begin
            Say('image not found: ' + ImagePath);
            ExitCode := 2;
            Exit;
          end;
        LogLine('image: ' + ImagePath + ' (' + IntToStr(FileBytes(ImagePath)) + ' bytes)');
        LogLine('requested: model=' + Model + ' task=' + Task);

        t0 := GetTickCount64;
        if not Facade.StartService(Msg) then
          begin
            LogLine('service start failed: ' + Msg);
            failCode := 'SERVICE_NOT_RUNNING';
            ExitCode := CAPTION_EXIT_NOT_READY;
          end
        else
          LogLine('service ready in ' + IntToStr(GetTickCount64 - t0) + ' ms: ' + Msg);

        Info := Facade.Client.Info;
        if Info.Ok then
          LogLine('info: ' + Info.Summary)
        else
          LogLine('info failed: ' + Info.ErrorCode + ': ' + Info.ErrorMessage);

        Models := Facade.Client.ListModels;
        if Models.Ok then
          for i := 0 to High(Models.Models) do
            LogLine('  model: ' + Models.Models[i].Summary);

        R := Facade.Client.Caption(ImagePath, Model, Task, 0, CAPTION_TIMEOUT_CAPTION_MS);
        if R.Ok then
          begin
            ok := True;
            LogLine('caption[' + R.Model + ' / ' + R.Task + ']: ' + R.Caption);
            LogLine('inference ' + FormatFloat('0.00', R.ElapsedMs / 1000.0) + ' s, wall ' +
              FormatFloat('0.00', R.WallMs / 1000.0) + ' s, image ' +
              IntToStr(R.ImageWidth) + 'x' + IntToStr(R.ImageHeight) + ', device ' + R.Device);
          end
        else
          begin
            LogLine('caption failed: ' + R.ErrorCode + ': ' + R.ErrorMessage);
            failCode := R.ErrorCode;
            ExitCode := 1;
          end;
      end;
  finally
    Facade.Free;
  end;

  outJson := TZ_JsonObject.Create;
  try
    outJson.B['ok'] := ok;
    outJson.S['image'] := ImagePath;
    outJson.S['model'] := Model;
    outJson.S['task'] := Task;
    outJson.S['error_code'] := failCode;
    if ok and (not ArgFlag('info')) then
      begin
        outJson.S['caption'] := R.Caption.Text;
        dataObj := outJson.O['data'];
        dataObj.S['model'] := R.Model.Text;
        dataObj.S['task'] := R.Task.Text;
        dataObj.S['device'] := R.Device.Text;
        dataObj.F['elapsed_ms'] := R.ElapsedMs;
        dataObj.F['wall_ms'] := R.WallMs;
        dataObj.I['image_width'] := R.ImageWidth;
        dataObj.I['image_height'] := R.ImageHeight;
        dataObj.I['max_new_tokens'] := R.MaxNewTokens;
        svcObj := outJson.O['service'];
        svcObj.B['ok'] := Info.Ok;
        svcObj.S['version'] := Info.Version.Text;
        svcObj.S['endpoint'] := Info.Endpoint.Text;
        svcObj.S['default_model'] := Info.DefaultModel.Text;
        svcObj.S['summary'] := Info.Summary.Text;
      end;
    outJson.F['total_ms'] := GetTickCount64 - t1;
    js := outJson.ToJSONString(True);
    SaveBytes(JsonPath, js);
    LogLine('result json: ' + JsonPath);
    LogLine('run log: ' + LogPath + '  (' + BoolToStr(ok, True) + ')');
  finally
    DisposeObject(outJson);
  end;
  SaveBytes(LogPath, RunLog);
  if ok then ExitCode := 0;
end;

begin
  try
    Main;
  except
    on E: Exception do
      begin
        WriteLn('fatal: ' + E.Message);
        ExitCode := 1;
      end;
  end;
end.