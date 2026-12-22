unit Caption.Types;
{ ============================================================================
  Caption.Types - value types shared by every unit of the zCaption-LF Pascal
  interface (App "Caption", endpoint ipc:caption, protocol v1).

  Records are plain values; nothing here knows about LingoFuse, JSON or a GUI,
  so the unit compiles unchanged under Delphi and FPC/Lazarus.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings;

const
  { Default LingoFuse address published by caption_lf_service.py. }
  CAPTION_DEFAULT_ENDPOINT = 'ipc:caption';
  CAPTION_SERVICE_APP_NAME = 'Caption';
  CAPTION_PROTOCOL_VERSION = 1;
  CAPTION_SERVICE_VERSION  = '0.2.0';

  { API names (the App "Caption" registers exactly these). }
  CAPTION_API_INFO         = 'caption.info';
  CAPTION_API_HEALTH       = 'caption.health';
  CAPTION_API_LIST_MODELS  = 'caption.list_models';
  CAPTION_API_CAPTION      = 'caption.caption';
  CAPTION_API_PING         = 'caption.ping';
  CAPTION_API_BYE          = 'caption.bye';
  CAPTION_API_SHUTDOWN     = 'caption.shutdown';

  { Caption tasks understood by Florence-2; BLIP accepts only caption. }
  CAPTION_TASK_CAPTION        = 'caption';
  CAPTION_TASK_DETAILED       = 'detailed';
  CAPTION_TASK_MORE_DETAILED  = 'more_detailed';

  { Suggested client-side timeouts. }
  CAPTION_TIMEOUT_FAST_MS     = 15000;
  CAPTION_TIMEOUT_INFO_MS     = 15000;
  CAPTION_TIMEOUT_CAPTION_MS  = 600000;
  CAPTION_TIMEOUT_STARTUP_MS  = 300000;

  { Process exit code used by demos when the service cannot be reached. }
  CAPTION_EXIT_NOT_READY = 3;

type
  TCAPTIONStringArray = array of TPascalString;

  { One entry of caption.list_models. }
  TCAPTIONModelInfo = record
    Id: TPascalString;
    Title: TPascalString;
    Upstream: TPascalString;
    License: TPascalString;
    Device: TPascalString;
    Status: TPascalString;        // ready / stopped / disabled / python_missing / model_incomplete
    Notes: TPascalString;
    Languages: TCAPTIONStringArray;
    Tasks: TCAPTIONStringArray;
    Enabled: Boolean;
    PythonOk: Boolean;
    ModelOk: Boolean;
    Running: Boolean;
    ParamCount: Integer;
    function Summary: TPascalString;
    function SupportsTask(const TaskName: string): Boolean;
  end;

  TCAPTIONModelList = record
    Ok: Boolean;
    DefaultModel: TPascalString;
    Models: array of TCAPTIONModelInfo;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Count: Integer;
    function IndexOf(const ModelId: string): Integer;
    function StatusOf(const ModelId: string): TPascalString;
  end;

  { caption.info / caption.health summary. }
  TCAPTIONServiceInfo = record
    Ok: Boolean;
    Service: TPascalString;
    Version: TPascalString;
    Protocol: Integer;
    App: TPascalString;
    DefaultModel: TPascalString;
    Endpoint: TPascalString;
    ModelsTotal: Integer;
    CaptionCount: Integer;
    FailCount: Integer;
    UptimeS: Double;
    ModelIds: TCAPTIONStringArray;
    ModelStatuses: TCAPTIONStringArray;
    ModelTitles: TCAPTIONStringArray;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function ReadyCount: Integer;
    function Summary: TPascalString;
  end;

  { One caption.caption call. Ok=False carries ErrorCode/ErrorMessage. }
  TCAPTIONResult = record
    Ok: Boolean;
    Caption: TPascalString;
    Model: TPascalString;
    Task: TPascalString;
    Device: TPascalString;
    ImageWidth: Integer;
    ImageHeight: Integer;
    MaxNewTokens: Integer;
    ElapsedMs: Double;            // model inference time inside the worker
    WallMs: Double;               // full client round trip
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

implementation

function TCAPTIONModelInfo.Summary: TPascalString;
begin
  Result := Id + '  [' + Status + ']';
  if Title <> '' then
    Result := Result + '  ' + Title;
  if Device <> '' then
    Result := Result + '  device=' + Device;
end;

function TCAPTIONModelInfo.SupportsTask(const TaskName: string): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to High(Tasks) do
    if SameText(string(Tasks[i]), TaskName) then
      Exit(True);
end;

function TCAPTIONModelList.Count: Integer;
begin
  Result := Length(Models);
end;

function TCAPTIONModelList.IndexOf(const ModelId: string): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(Models) do
    if SameText(string(Models[i].Id), ModelId) then
      Exit(i);
end;

function TCAPTIONModelList.StatusOf(const ModelId: string): TPascalString;
var
  i: Integer;
begin
  i := IndexOf(ModelId);
  if i >= 0 then
    Result := Models[i].Status
  else
    Result := 'unknown';
end;

function TCAPTIONServiceInfo.ReadyCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(ModelStatuses) do
    if ModelStatuses[i] = 'ready' then
      Inc(Result);
end;

function TCAPTIONServiceInfo.Summary: TPascalString;
var
  i: Integer;
begin
  if not Ok then
    begin
      Result := 'INFO FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := 'zCaption-LF ' + Version + '  app=' + App + '  default=' + DefaultModel +
    '  models=' + IntToStr(ModelsTotal) + '  ready=' + IntToStr(ReadyCount) +
    '  captions=' + IntToStr(CaptionCount) + '  fail=' + IntToStr(FailCount);
  if Length(ModelIds) > 0 then
    begin
      Result := Result + '  [';
      for i := 0 to High(ModelIds) do
        begin
          if i > 0 then Result := Result + ', ';
          Result := Result + ModelIds[i] + ':' + ModelStatuses[i];
        end;
      Result := Result + ']';
    end;
end;

function TCAPTIONResult.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := '[' + Model + ' task=' + Task + ' device=' + Device + '] ' + Caption +
    '  (' + FormatFloat('0.00', ElapsedMs / 1000.0) + 's infer, ' +
    FormatFloat('0.00', WallMs / 1000.0) + 's wall)';
end;

end.