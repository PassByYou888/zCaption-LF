unit Caption.Facade;
{ ============================================================================
  Caption.Facade - one-call convenience layer for application code.

      Facade := TCaptionFacade.Create('');            // auto-detect service
      try
        if Facade.StartService(Msg) then
          Memo.Text := Facade.Describe('<data-root>\assets\park_dog.jpg', 'florence-2-base', 'caption');
      finally
        Facade.Free;                                    // stops a service it started
      end;

  The facade pairs a TCAPTIONServiceManager (process lifecycle) with a
  TCaptionClient (RPC). AutoStart=True makes sure the service runs before the
  first request; AutoStart=False only attaches to an already running service.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Caption.Types, Caption.Json, Caption.Protocol, Caption.Client, Caption.Service.Manager;

type
  TCaptionFacade = class(TCore_Object)
  private
    FManager: TCAPTIONServiceManager;
    FClient: TCaptionClient;
    FAutoStart: Boolean;
    FLastMessage: TPascalString;
    function EnsureService: Boolean;
  public
    constructor Create(const BaseDir: string = ''; const Endpoint: string = CAPTION_DEFAULT_ENDPOINT;
      AutoStart: Boolean = True);
    destructor Destroy; override;

    function StartService(out Msg: TPascalString): Boolean;
    function ServiceAlive: Boolean;
    function Info: TCAPTIONServiceInfo;
    function Models: TCAPTIONModelList;
    function DescribeEx(const ImagePath: string; const Model: string = '';
      const Task: string = ''; MaxNewTokens: Integer = 0): TCAPTIONResult;
    function Describe(const ImagePath: string; const Model: string = '';
      const Task: string = ''): TPascalString;

    property Client: TCaptionClient read FClient;
    property Manager: TCAPTIONServiceManager read FManager;
    property LastMessage: TPascalString read FLastMessage;
    property AutoStart: Boolean read FAutoStart write FAutoStart;
  end;

implementation

constructor TCaptionFacade.Create(const BaseDir, Endpoint: string; AutoStart: Boolean);
var
  cfg: TCAPTIONServiceConfig;
begin
  inherited Create;
  FAutoStart := AutoStart;
  if BaseDir <> '' then
    cfg := CAPTIONDefaultServiceConfig(BaseDir, Endpoint)
  else
    cfg := CAPTIONDefaultServiceConfig('', Endpoint);
  FManager := TCAPTIONServiceManager.Create(cfg);
  FClient := TCaptionClient.Create(cfg.Endpoint, CAPTION_SERVICE_APP_NAME);
end;

destructor TCaptionFacade.Destroy;
begin
  if FClient <> nil then
    DisposeObject(FClient);
  if FManager <> nil then
    DisposeObject(FManager);
  inherited Destroy;
end;

function TCaptionFacade.EnsureService: Boolean;
var
  msg: TPascalString;
begin
  if FClient.Connected then
    begin
      if FManager.IsAlive then
        Exit(True);
      FClient.Disconnect;
    end;
  Result := StartService(msg);
end;

function TCaptionFacade.StartService(out Msg: TPascalString): Boolean;
begin
  if FAutoStart then
    begin
      Result := FManager.EnsureRunning(Msg);
      FLastMessage := Msg;
      Exit;
    end;
  Result := FManager.Attach(Msg);
  FLastMessage := Msg;
end;

function TCaptionFacade.ServiceAlive: Boolean;
begin
  Result := FManager.IsAlive;
end;

function TCaptionFacade.Info: TCAPTIONServiceInfo;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.Info;
  if not Result.Ok then
    FLastMessage := Result.ErrorCode + ': ' + Result.ErrorMessage;
end;

function TCaptionFacade.Models: TCAPTIONModelList;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.ListModels;
end;

function TCaptionFacade.DescribeEx(const ImagePath, Model, Task: string;
  MaxNewTokens: Integer): TCAPTIONResult;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False;
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.Caption(ImagePath, Model, Task, MaxNewTokens);
end;

function TCaptionFacade.Describe(const ImagePath, Model, Task: string): TPascalString;
var
  r: TCAPTIONResult;
begin
  r := DescribeEx(ImagePath, Model, Task);
  if r.Ok then
    begin
      FLastMessage := r.Caption;
      Result := r.Caption;
    end
  else
    begin
      FLastMessage := r.ErrorCode + ': ' + r.ErrorMessage;
      Result := '';
    end;
end;

end.