unit Caption.Client;
{ ============================================================================
  Caption.Client - the Pascal side of the zCaption-LF image captioning service.

      Client := TCaptionClient.Create(CAPTION_DEFAULT_ENDPOINT, CAPTION_SERVICE_APP_NAME);
      try
        if Client.Connect then
          R := Client.Caption('<data-root>\assets\park_dog.jpg', 'florence-2-base', 'caption');
      finally
        Client.Free;
      end;

  Transport is the same proven pattern as TTS.Client / CTranslate2.Client /
  Laya.Client: LF.TDataHandle + WriteStringBytes(JSON) + CallApp +
  ReadStringBytes, a process-wide ref-counted mesh, and a serialising critical
  section.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  {$IFDEF MSWINDOWS}
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF},
  {$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  lingofuse_import, lingofuse_helper,
  Caption.Types, Caption.Json, Caption.Protocol;

type
  TCaptionClient = class(TCore_Object)
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FQuiet: Boolean;
    FWarm: Boolean;
    FSeq: Integer;
    FLastError: TPascalString;
    FLastRaw: TPascalString;
    FCallCount: Integer;
    FTimeoutCount: Integer;
    function NextSeq: Integer;
    function CallBytes(const Api: string; const ReqBytes: TBytes; TimeoutMs: UInt64): TPascalString;
  public
    constructor Create(const Endpoint: string = CAPTION_DEFAULT_ENDPOINT;
      const ServiceApp: string = CAPTION_SERVICE_APP_NAME);
    destructor Destroy; override;

    function Connect(SettleMs: Integer = 0): Boolean;
    procedure Sync;
    procedure Disconnect;
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;
    function ServicePresent(TimeoutMs: Integer = 800): Boolean;
    function Ping(TimeoutMs: UInt64 = CAPTION_TIMEOUT_INFO_MS): Boolean;

    function CallRaw(const Api: string; Request: TZ_JsonObject;
      TimeoutMs: UInt64 = CAPTION_TIMEOUT_CAPTION_MS): TPascalString;
    function CallRawText(const Api: string; const RequestJson: TPascalString;
      TimeoutMs: UInt64 = CAPTION_TIMEOUT_CAPTION_MS): TPascalString;

    function Info(TimeoutMs: UInt64 = CAPTION_TIMEOUT_INFO_MS): TCAPTIONServiceInfo;
    function ListModels(TimeoutMs: UInt64 = CAPTION_TIMEOUT_INFO_MS): TCAPTIONModelList;
    function Caption(const ImagePath: string; const Model: string = '';
      const Task: string = ''; MaxNewTokens: Integer = 0;
      TimeoutMs: UInt64 = CAPTION_TIMEOUT_CAPTION_MS): TCAPTIONResult;
    function Bye(const Reason: string = 'client done';
      TimeoutMs: UInt64 = CAPTION_TIMEOUT_FAST_MS): Boolean;
    function Shutdown: Boolean;

    property Connected: Boolean read FConnected;
    property Endpoint: string read FEndpoint;
    property ServiceApp: string read FServiceApp;
    property LastError: TPascalString read FLastError;
    property LastRaw: TPascalString read FLastRaw;
    property CallCount: Integer read FCallCount;
    property TimeoutCount: Integer read FTimeoutCount;
  end;

var
  { Process-wide mesh state (shared by every TCaptionClient in this process). }
  CAPTIONMeshPrepared: Boolean = False;
  CAPTIONMeshRefCount: Integer = 0;

implementation

const
  CAPTION_CONNECT_WAIT_MS = 5000;
  CAPTION_WARM_RETRIES = 24;
  CAPTION_WARM_RETRY_DELAY_MS = 250;

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := UInt64(GetTickCount64);
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

constructor TCaptionClient.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FQuiet := True;
  FWarm := True;
  FSeq := 0;
  FCallCount := 0;
  FTimeoutCount := 0;
end;

destructor TCaptionClient.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  DisposeObject(FLock);
  inherited Destroy;
end;

function TCaptionClient.NextSeq: Integer;
begin
  Inc(FSeq);
  Result := FSeq;
end;

function TCaptionClient.Connect(SettleMs: Integer): Boolean;
var
  t0: UInt64;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if CAPTIONMeshPrepared then
      begin
        Inc(CAPTIONMeshRefCount);
        FConnected := True;
        FWarm := False;
        Exit(True);
      end;

    LF.Set_Opt_Quiet(FQuiet);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(CAPTION_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + FEndpoint;
        FPreparedAttempt := False;
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed (service not running?): ' + FEndpoint;
        try
          LF.ExitMainThread;
        except
        end;
        try
          LF.Shutdown;
        except
        end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    CAPTIONMeshPrepared := True;
    CAPTIONMeshRefCount := 1;
    if SettleMs > 0 then
      begin
        t0 := NowMs64;
        while (NowMs64 - t0) < UInt64(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FWarm := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TCaptionClient.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TCaptionClient.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        if CAPTIONMeshRefCount > 1 then
          Dec(CAPTIONMeshRefCount)
        else
          begin
            try
              LF.ExitMainThread;
              LF.Shutdown;
            except
            end;
            CAPTIONMeshPrepared := False;
            CAPTIONMeshRefCount := 0;
          end;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function TCaptionClient.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCaptionClient.ServicePresent(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, CAPTION_API_INFO) then
      Exit(True);
    Sleep(40);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCaptionClient.Ping(TimeoutMs: UInt64): Boolean;
var
  r: TCAPTIONServiceInfo;
begin
  r := Info(TimeoutMs);
  Result := r.Ok;
end;

function TCaptionClient.CallBytes(const Api: string; const ReqBytes: TBytes;
  TimeoutMs: UInt64): TPascalString;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then
    Exit;

  isLeaving := SameText(Api, CAPTION_API_SHUTDOWN);
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := CAPTION_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(Api);
        try
          hnd.WriteStringBytes(ReqBytes);
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                if Length(resBytes) > 0 then
                  begin
                    Result.Bytes := resBytes;
                    FLastRaw := Result;
                    FLastError := '';
                    gotIt := True;
                  end;
              end;
          finally
            if res <> nil then
              res.Free;
          end;
        finally
          hnd.Free;
        end;
        if gotIt then
          begin
            FWarm := False;
            Break;
          end;
        if attempt < attempts then
          Sleep(CAPTION_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      begin
        Inc(FTimeoutCount);
        FLastError := 'call timed out or service vanished: ' + Api;
      end;
  finally
    FLock.Release;
  end;
end;

function TCaptionClient.CallRawText(const Api: string; const RequestJson: TPascalString;
  TimeoutMs: UInt64): TPascalString;
begin
  Result := CallBytes(Api, RequestJson.Bytes, TimeoutMs);
end;

function TCaptionClient.CallRaw(const Api: string; Request: TZ_JsonObject;
  TimeoutMs: UInt64): TPascalString;
begin
  Result := CallBytes(Api, CAPJsonBytes(Request), TimeoutMs);
end;

function TCaptionClient.Info(TimeoutMs: UInt64): TCAPTIONServiceInfo;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CAPNewObject;
  try
    raw := CallRaw(CAPTION_API_INFO, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CAPParseText(raw);
  try
    Result := CAPParseInfo(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCaptionClient.ListModels(TimeoutMs: UInt64): TCAPTIONModelList;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CAPNewObject;
  try
    raw := CallRaw(CAPTION_API_LIST_MODELS, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CAPParseText(raw);
  try
    Result := CAPParseModelList(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCaptionClient.Caption(const ImagePath: string; const Model: string;
  const Task: string; MaxNewTokens: Integer; TimeoutMs: UInt64): TCAPTIONResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  req := CAPBuildCaptionRequest(TPascalString(ImagePath), Model, Task, MaxNewTokens, NextSeq);
  try
    raw := CallRaw(CAPTION_API_CAPTION, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  wall := Double(NowMs64 - t0);
  root := CAPParseText(raw);
  try
    Result := CAPParseCaption(root, wall, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      CAPErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCaptionClient.Bye(const Reason: string; TimeoutMs: UInt64): Boolean;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  Result := False;
  req := CAPNewObject;
  try
    CAPSetS(req, 'reason', Reason);
    raw := CallRaw(CAPTION_API_BYE, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CAPParseText(raw);
  try
    Result := CAPEnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCaptionClient.Shutdown: Boolean;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  Result := False;
  req := CAPNewObject;
  try
    raw := CallRaw(CAPTION_API_SHUTDOWN, req, 5000);
  finally
    DisposeObject(req);
  end;
  root := CAPParseText(raw);
  try
    Result := CAPEnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

end.