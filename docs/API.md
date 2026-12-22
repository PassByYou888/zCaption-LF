# zCaption-LF API Reference (Protocol v1)

The service registers in LingoFuse as App `Caption` on endpoint `ipc:caption` (both configurable in `config/service.json`). Every call transports UTF-8 JSON text through the LingoFuse data handle; the Python binding uses `write_json` / `read_json`, the Pascal client uses `WriteStringBytes` / `ReadStringBytes`.

## Request and response envelope

Request body:

```json
{"v": 1, "seq": 7, "data": {"model": "florence-2-base", "image": "demos/assets/park_dog.jpg", "task": "caption"}}
```

`v` and `seq` are optional. A bare parameter object is also accepted as the request body; the service detects the `data` key to distinguish the two forms.

Success envelope:

```json
{
  "ok": true,
  "v": 1,
  "api": "caption.caption",
  "data": {"caption": "A woman walking her dogs through the woods.", "model": "florence-2-base", "task": "caption", "device": "cpu", "elapsed_ms": 2795.7, "wall_ms": 3035.1, "image_width": 1280, "image_height": 853, "max_new_tokens": 96},
  "meta": {"elapsed_ms": 3053.847, "uid": "50ac61d5b54a67f6", "ts": 1797949941, "api": "caption.caption"}
}
```

Failure envelope:

```json
{"ok": false, "v": 1, "api": "caption.caption", "error": {"code": "IMAGE_NOT_FOUND", "message": "image not found: ..."}, "meta": {"elapsed_ms": 1.2, "uid": "", "ts": 1797949941, "api": "caption.caption"}}
```

`error.message` is safe to show to the user; `error.detail` (optional, truncated to 1,500 characters) is for operators.

## Methods

### caption.info

No parameters. Returns the service summary.

- `service` — `"zCaption-LF"`
- `version` — service version, for this release `"0.2.0"`
- `protocol` — `1`
- `app` — LingoFuse application name (`"Caption"`)
- `default_model` — `"ofa-cn-base"`
- `models_total` — number of configured model entries (7)
- `models_ready` — list of model ids whose worker is currently loaded (for example `["ofa-cn-base"]`)
- `uptime_s`, `caption_count`, `fail_count` — runtime counters
- `python` — worker host Python version string

### caption.health

Same fields as `caption.info`, plus `models`: an object keyed by model id with the status row of each model (see `caption.list_models`).

### caption.list_models

No parameters. Returns `{"models": [...], "default": "ofa-cn-base"}`. Each row contains:

- `id` — `florence-2-base`, `florence-2-large`, `blip-base`, `blip-large`, `ofa-cn-base`, `ofa-cn-large`, `mplug-cn-base`
- `title`, `upstream`, `license`, `languages`, `tasks`, `device`, `notes`
- `enabled` — whether the model is allowed to run (all seven entries are enabled)
- `python_ok` — worker Python path exists
- `model_ok` — all required model files are present
- `running` — worker process is alive
- `status` — one of `ready`, `stopped`, `disabled`, `python_missing`, `model_incomplete`
- `load_s` — worker load time in seconds when running, otherwise `null`

### caption.caption

Parameters:

- `image` (required, string) — path to a local image readable by Pillow (JPEG, PNG, BMP, WEBP, and other Pillow formats). Relative paths are resolved against the service process working directory. The Pascal client expands short paths before sending; passing a relative path that exists for both sides is fine when both share the same working directory.
- `model` (optional, string) — model id or alias. Defaults to `default_model` (`ofa-cn-base`). Aliases include `florence2`, `florence`, `florence-2`, `blip`, `blip-large-en`, `ofa-cn`, `ofa-cn-large-zh`, `mplug`, `mplug-cn`, `mplug-zh`.
- `task` (optional, string) — `caption` (default), `detailed`, `more_detailed`. Florence-2 supports all three; BLIP, OFA-CN and mPLUG models support `caption` only.
- `max_new_tokens` (optional, integer) — output length cap clamped to 8..512; defaults come from `config/service.json` (96 for Florence-2, 40 for BLIP and OFA-CN).

Result `data` fields:

- `caption` — the generated sentence(s), English for Florence-2/BLIP, Chinese for OFA-CN and mPLUG
- `model`, `task`, `device` — resolved values (`device` is `cpu` in verified runs)
- `elapsed_ms` — model inference time inside the worker
- `wall_ms` — full service-side round trip, including a cold model load if this was the first call
- `image_width`, `image_height` — source image dimensions
- `max_new_tokens` — effective cap
- `language`, `num_beams` — optional fields returned by the OFA-CN or mPLUG worker (`"zh"` and the effective beam count where applicable)


If a model worker is stopped, the service starts it on demand. The first call after service start includes model loading time; `ofa-cn-base` normally becomes ready during preload.

### caption.ping

Returns `{"pong": true, "uptime_s": <number>}`. Useful for cheap liveness checks.

### caption.bye

Parameters: optional `reason`. Releases the caller's LingoFuse handle; the service keeps running. Returns `{"ok": true, ...}` and the connection is closed cleanly.

### caption.shutdown

Parameters: optional `reason`. Stops all model workers and exits the service process. The reply may be interrupted by process exit; treat the connection closing as success. Pascal `TCaptionClient.Shutdown` ignores the post-shutdown transport error.

## Error codes

- `BAD_REQUEST` — malformed JSON, wrong parameter type, unknown model alias resolution failure
- `UNKNOWN_API` — unknown method name
- `UNKNOWN_MODEL` — model id/alias not found
- `MODEL_DISABLED` — model exists but `enabled: false` in a custom configuration
- `MODEL_NOT_READY` — worker exists but cannot accept calls yet
- `MODEL_MISSING` — required model files are absent from the model directory
- `MODEL_LOAD_FAILED` — worker failed to start or the model failed to load
- `IMAGE_EMPTY` — missing or empty `image` parameter
- `IMAGE_NOT_FOUND` — path does not exist or cannot be stat-ed
- `IMAGE_TOO_LARGE` — file size exceeds `max_image_bytes` (default 33,554,432 bytes)
- `IMAGE_UNREADABLE` — zero-byte file or Pillow cannot decode the image
- `UNSUPPORTED_TASK` — task not supported by the selected model (for example `detailed` with BLIP)
- `INFERENCE_FAILED` — model execution failed, including out-of-memory
- `INTERNAL` — unhandled service error

## Pascal client mapping

- `TCaptionClient.Info` → `caption.info`
- `TCaptionClient.ListModels` → `caption.list_models`
- `TCaptionClient.Caption(ImagePath, Model, Task, MaxNewTokens)` → `caption.caption`, returns `TCAPTIONResult`
- `TCaptionFacade.Describe(ImagePath, Model, Task)` → one call returning the caption text; empty text on failure, error text in `LastMessage`
- `TCaptionFacade.EnsureService` → attaches to an existing `ipc:caption` service or launches `caption_lf_service.py` using `config/service.json`, then waits for readiness (probe timeouts: 4,000 ms initial attach, 1,500 ms liveness, 2,500 ms attach)
- `TCaptionFacade.Models` → `caption.list_models` as `TCAPTIONModelList`

See `clients/pascal/README.md` for unit layering and a code example.