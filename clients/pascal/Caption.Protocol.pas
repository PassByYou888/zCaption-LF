unit Caption.Protocol;
{ ============================================================================
  Caption.Protocol - request builders and response parsers for the
  zCaption-LF v1 JSON envelope (caption_lf_service.py, App "Caption", v1).

  Envelope (JSON objects, shown here without braces):
      success  ok=true, v=1, api, data, meta
      failure  ok=false, v=1, api, error.code, error.message, meta
  Parsers never raise: a malformed payload fills Ok=False with an error text.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Caption.Types, Caption.Json;

function CAPWrapRequest(const Params: TZ_JsonObject; Seq: Integer = 0): TZ_JsonObject;
function CAPBuildCaptionRequest(const ImagePath: TPascalString; const Model: string = '';
  const Task: string = ''; MaxNewTokens: Integer = 0; Seq: Integer = 0): TZ_JsonObject;

function CAPEnvelopeOk(root: TZ_JsonObject): Boolean;
procedure CAPReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
procedure CAPErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);

function CAPParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCAPTIONServiceInfo;
function CAPParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TCAPTIONModelList;
function CAPParseCaption(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TCAPTIONResult;

implementation

{ ---------------------------------------------------------------- builders }

function CAPWrapRequest(const Params: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  inner: TZ_JsonString;
  dataObj: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
  Result.I['v'] := CAPTION_PROTOCOL_VERSION;
  Result.I['seq'] := Seq;
  if Params = nil then
    Exit;
  inner := Params.ToJSONString(False);
  dataObj := Result.O['data'];
  dataObj.ParseText(inner, True);
end;

function CAPBuildCaptionRequest(const ImagePath: TPascalString; const Model: string;
  const Task: string; MaxNewTokens: Integer; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
begin
  params := TZ_JsonObject.Create;
  try
    CAPSetS(params, 'image', ImagePath);
    if Model <> '' then
      CAPSetS(params, 'model', Model);
    if Task <> '' then
      CAPSetS(params, 'task', Task);
    if MaxNewTokens > 0 then
      CAPSetI(params, 'max_new_tokens', MaxNewTokens);
    Result := CAPWrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

{ ---------------------------------------------------------------- envelope }

function CAPEnvelopeOk(root: TZ_JsonObject): Boolean;
begin
  Result := (root <> nil) and CAPGetB(root, 'ok', False);
end;

procedure CAPReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
var
  err: TZ_JsonObject;
begin
  Code := '';
  Msg := '';
  if root = nil then
    Exit;
  err := CAPObj(root, 'error');
  if err <> nil then
    begin
      Code := CAPGetS(err, 'code');
      Msg := CAPGetS(err, 'message');
    end
  else
    Msg := CAPGetS(root, 'message');
end;

procedure CAPErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);
begin
  Code := '';
  Msg := '';
  if Raw = '' then
    begin
      Code := 'NO_RESPONSE';
      Msg := 'service returned an empty response';
      Exit;
    end;
  Msg := Raw;
end;

{ ---------------------------------------------------------------- parsers }

function CAPParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCAPTIONServiceInfo;
var
  data, modelObj: TZ_JsonObject;
  arr: TZ_JsonArray;
  i, n: Integer;
  child: TZ_JsonObject;
  id: TPascalString;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := CAPEnvelopeOk(root);
  if not Result.Ok then
    begin
      CAPReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CAPObj(root, 'data');
  if data = nil then
    Exit;
  Result.Service := CAPGetS(data, 'service');
  Result.Version := CAPGetS(data, 'version');
  Result.Protocol := CAPGetI(data, 'protocol', 0);
  Result.App := CAPGetS(data, 'app');
  Result.DefaultModel := CAPGetS(data, 'default_model');
  Result.Endpoint := CAPGetS(data, 'endpoint');
  Result.ModelsTotal := CAPGetI(data, 'models_total', 0);
  Result.CaptionCount := CAPGetI(data, 'caption_count', 0);
  Result.FailCount := CAPGetI(data, 'fail_count', 0);
  Result.UptimeS := CAPGetF(data, 'uptime_s', 0);

  modelObj := CAPObj(data, 'models');
  if modelObj <> nil then
    begin
      n := modelObj.Count;
      SetLength(Result.ModelIds, n);
      SetLength(Result.ModelStatuses, n);
      SetLength(Result.ModelTitles, n);
      for i := 0 to n - 1 do
        begin
          id := TPascalString(modelObj.Names[i]);
          Result.ModelIds[i] := id;
          child := nil;
          try
            child := modelObj.O[string(modelObj.Names[i])];
          except
            child := nil;
          end;
          if child <> nil then
            begin
              Result.ModelStatuses[i] := CAPGetS(child, 'status');
              Result.ModelTitles[i] := CAPGetS(child, 'title');
            end;
        end;
    end
  else
    begin
      arr := CAPArr(data, 'models_ready');
      if arr <> nil then
        begin
          SetLength(Result.ModelIds, arr.Count);
          SetLength(Result.ModelStatuses, arr.Count);
          SetLength(Result.ModelTitles, arr.Count);
          for i := 0 to arr.Count - 1 do
            begin
              Result.ModelIds[i] := TPascalString(arr.S[i]);
              Result.ModelStatuses[i] := 'ready';
              Result.ModelTitles[i] := '';
            end;
        end;
    end;
end;

function CAPParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TCAPTIONModelList;
var
  data: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
  item: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := CAPEnvelopeOk(root);
  if not Result.Ok then
    begin
      CAPReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CAPObj(root, 'data');
  if data = nil then
    Exit;
  Result.DefaultModel := CAPGetS(data, 'default');
  arr := CAPArr(data, 'models');
  if arr = nil then
    Exit;
  SetLength(Result.Models, arr.Count);
  for i := 0 to arr.Count - 1 do
    begin
      item := nil;
      try
        if arr.O[i] <> nil then
          item := arr.O[i];
      except
        item := nil;
      end;
      if item = nil then
        Continue;
      Result.Models[i].Id := CAPGetS(item, 'id');
      Result.Models[i].Title := CAPGetS(item, 'title');
      Result.Models[i].Upstream := CAPGetS(item, 'upstream');
      Result.Models[i].License := CAPGetS(item, 'license');
      Result.Models[i].Device := CAPGetS(item, 'device');
      Result.Models[i].Status := CAPGetS(item, 'status');
      Result.Models[i].Notes := CAPGetS(item, 'notes');
      Result.Models[i].Enabled := CAPGetB(item, 'enabled', False);
      Result.Models[i].PythonOk := CAPGetB(item, 'python_ok', False);
      Result.Models[i].ModelOk := CAPGetB(item, 'model_ok', False);
      Result.Models[i].Running := CAPGetB(item, 'running', False);
      Result.Models[i].Languages := CAPGetStrArray(item, 'languages');
      Result.Models[i].Tasks := CAPGetStrArray(item, 'tasks');
      Result.Models[i].ParamCount := Length(Result.Models[i].Languages);
    end;
end;

function CAPParseCaption(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TCAPTIONResult;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  Result.Task := CAPTION_TASK_CAPTION;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := CAPEnvelopeOk(root);
  if not Result.Ok then
    begin
      CAPReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CAPObj(root, 'data');
  if data = nil then
    begin
      Result.Ok := False;
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Caption := CAPGetS(data, 'caption');
  Result.Model := CAPGetS(data, 'model');
  Result.Task := CAPGetS(data, 'task', Result.Task);
  Result.Device := CAPGetS(data, 'device');
  Result.ImageWidth := CAPGetI(data, 'image_width', 0);
  Result.ImageHeight := CAPGetI(data, 'image_height', 0);
  Result.MaxNewTokens := CAPGetI(data, 'max_new_tokens', 0);
  Result.ElapsedMs := CAPGetF(data, 'elapsed_ms', 0);
  if CAPGetF(data, 'wall_ms', 0) > 0 then
    Result.WallMs := CAPGetF(data, 'wall_ms', WallMs);
end;

end.