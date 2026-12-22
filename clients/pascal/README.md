# Pascal Client for zCaption-LF

Six units connect a Free Pascal / Delphi-style program to the LingoFuse caption service (`App Caption`, endpoint `ipc:caption`). They are FPC 3.2.2 compatible (mode objfpc). The same files are copied into `demos/common/` together with the LingoFuse bindings so every demo project builds on its own.

## Unit layering

- `Caption.Types.pas` — records: `TCAPTIONResult`, `TCAPTIONModelInfo`, `TCAPTIONModelList`, `TCAPTIONServiceInfo`, `TCAPTIONServiceConfig`.
- `Caption.Json.pas` — parsing helpers over `TZ_JsonObject` (parses the success/error envelope into the records above).
- `Caption.Protocol.pas` — API names (`caption.info`, `caption.health`, `caption.list_models`, `caption.caption`, `caption.ping`, `caption.bye`, `caption.shutdown`) and envelope builders.
- `Caption.Client.pas` — `TCaptionClient`: LingoFuse transport, request sequence numbers, raw JSON and typed calls (`Info`, `ListModels`, `Caption`, `Ping`, `Bye`, `Shutdown`).
- `Caption.Service.Manager.pas` — `TCAPTIONServiceManager`: probes `ipc:caption`, attaches to a running service or starts `caption_lf_service.py` from `config/service.json`, reads service logs, and stops the service on request.
- `Caption.Facade.pas` — `TCaptionFacade`: the smallest entry point — `EnsureService`, `ServiceAlive`, `Info`, `Models`, `Describe`, `DescribeEx`, `LastMessage`.
- `lf/lingofuse_import.pas`, `lf/lingofuse_helper.pas` — the LingoFuse Pascal interface (from the LingoFuse project, MIT).

## Example

```pascal
uses
  Caption.Facade, Caption.Types;

var
  F: TCaptionFacade;
  R: TCAPTIONResult;
begin
  F := TCaptionFacade.Create(ExeDir, 'ipc:caption', True);
  try
    if not F.EnsureService then
    begin
      WriteLn('service unavailable: ', F.LastMessage);
      Halt(1);
    end;
    // Uses the default model (florence-2-base) and task (caption).
    WriteLn(F.Describe('park_dog.jpg', '', ''));
    // Or ask for the detailed sentence and inspect timings:
    R := F.DescribeEx('park_dog.jpg', 'florence-2-base', 'detailed');
    if R.Ok then
      WriteLn(R.Caption);
  finally
    F.Free;   // detaches only; the shared service keeps running
  end;
end;
```

`Describe(ImagePath, Model, Task)` returns the caption text or an empty string on failure (`LastMessage` holds the reason). `DescribeEx` returns a `TCAPTIONResult` with `Ok`, `Caption`, `Model`, `Task`, `Device`, `ImageWidth`, `ImageHeight`, `MaxNewTokens`, `ElapsedMs`, `WallMs`, `ErrorCode`, `ErrorMessage`.

## Notes

- Relative image paths: `TCaptionClient` sends the path mostly as given; the service resolves relative paths against its own working directory. Pass an absolute path unless you control both working directories.
- `TCaptionFacade.Create(BaseDir, Endpoint, AutoStart)`: `BaseDir` is the repository root (used to find `config/service.json` and `scripts`); `AutoStart=True` launches the service when the probe fails. Initial probe timeout is 4,000 ms, then 1,500 ms liveness and 2,500 ms attach checks to avoid double-starting a healthy service.
- `Caption.Client` targets the same JSON envelope documented in `docs/API.md`; adding a new method only needs a string constant in `Caption.Protocol.pas` and a `CallRaw` wrapper.
- Delphi compatibility: the units avoid platform-specific RTL only in the LCL demos; the client units themselves compile with FPC and follow Delphi-compatible types. Delphi compilation is not verified in this release.
- Compile smoke test (from the repository root, FPC 3.2.2 on `PATH`):

```powershell
fpc -Mobjfpc -Sh -Fu"clients\pascal" -Fu"clients\pascal\lf" -FU"Temp\dcu\client" clients\pascal\Caption.Facade.pas
```