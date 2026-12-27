# Demo Guide

Three Pascal demos exercise the LingoFuse service over `ipc:caption` on real photos. They share the six `Caption.*.pas` client units and `demos/common/CaptionDemo.Kit.pas`; each demo project references `../common` through its `.lpi`, so it can be opened and built directly in Lazarus. The CLI and Studio demos can select the Chinese `ofa-cn-base` model, and every model id including `mplug-cn-base` can be passed through `--model`; Chinese captions are returned in UTF-8 and rendered by LCL without extra font setup.

Build all three:

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
.\scripts\build_pascal_demo.ps1
```

Runtime assumptions: the resident service is already listening on `ipc:caption` (the demos attach and, if needed, start `caption_lf_service.py` using `config/service.json`); the four DLLs are next to the executables in `Binary\`. Relative image paths are resolved against the repository root when the service is started by the manager, and against the current directory for the client's local existence check, so run from `Binary\` with `..\demos\assets\...` or from the repository root with `Binary\zCaption_CLI.exe --image=demos\assets\...`.

## 1503 — zCaption CLI

- Project: `demos/_1503_zCaption_CLI/zCaption_CLI.lpi` → `Binary/zCaption_CLI.exe`
- Purpose: console call; one model, one task, one image; prints the caption and timings; writes a result JSON and a run log.
- Typical invocation:
  ```powershell
  .\zCaption_CLI.exe --image=..\demos\assets\park_dog.jpg --model=florence-2-base --task=caption
  ```
- Options: `--image=<file>` (required), `--model=<id>` (default `ofa-cn-base`; use `ofa-cn-base`, `ofa-cn-large`, `mplug-cn-base` for Chinese, or an English id such as `florence-2-base` / `blip-base`), `--task=caption|detailed|more_detailed` (default `caption`), `--base=<repo root>`, `--endpoint=ipc:caption`, `--no-start` (attach only, never launch the service), `--info` (print service info and the model table), `--json=<path>`, `--log=<path>`.
- Observed on the verification machine (English, re-captured 2026-12-28): `A woman walking her dogs through the woods.` in 2.42 s inference / 2.44 s wall. The attached terminal-style evidence image is rendered from the real run log at `source-data/demo/1503_zCaption_CLI_run.log`.
- Observed Chinese run (re-captured 2026-12-28): `--model=ofa-cn-base --task=caption` → `带着狗狗去旅行`, inference 5.00 s / wall 5.04 s; result and log in `source-data/demo/1503_zCaption_CLI_zh_result.json` / `_zh_run.log`; terminal-style screenshot `demos/screenshots/1503_pascal_cli_zh.jpg`.
- Result shape: see `source-data/demo/1503_zCaption_CLI_result.json`.

## 1504 — zCaption Studio

- Project: `demos/_1504_zCaption_Studio/zCaption_Studio.lpi` → `Binary/zCaption_Studio.exe`
- Purpose: one-click LCL window. Left: photo card with **Open image...**, two sample buttons and the decoded photo preview. Right: **Caption settings** (model chips `Florence-2-base`, `BLIP-base`, `OFA-CN-base` and granularity chips `caption`, `detailed`, `more_detailed`; BLIP and OFA-CN allow `caption` only. Other configured models, including `mplug-cn-base`, can be requested through the CLI `--model` switch), **Describe** button, caption result card, metrics (inference, round trip, image size), **Save JSON** button and status line. All text is at least 12 pt; the window is 1280 x 860.
- Manual use: click a sample photo or **Open image...**, choose a granularity, click **Describe**; the sentence appears in the result card and the status line reports the model and timing.
- Automation switches: `--auto` (load sample, run the selected task, capture the window, save JSON, exit), `--image=<file>`, `--model=<id>`, `--task=caption|detailed|more_detailed` (default `caption`), `--shot=<png path>`, `--json=<path>`, `--log=<path>`, `--endpoint=...`.
- Observed (English, re-captured 2026-12-28): Park dogs photo, Florence-2-base, `caption`; caption `A woman walking her dogs through the woods.`, inference 2.61 s; screenshot `demos/screenshots/1504_pascal_studio.jpg`.
- Observed Chinese (re-captured 2026-12-28): `--auto --model=ofa-cn-base` → caption `带着狗狗去旅行`, inference 5.24 s, service v0.2.0 connected; screenshot `demos/screenshots/1504_pascal_studio_zh.jpg`; result/log in `source-data/demo/1504_zCaption_Studio_zh_result.json` / `_zh_run.log`.

## 1505 — zCaption Compare

- Project: `demos/_1505_zCaption_Compare/zCaption_Compare.lpi` → `Binary/zCaption_Compare.exe`
- Purpose: one photo, three rows, one click:
  1. Florence-2-base · `caption` (one short sentence)
  2. Florence-2-base · `detailed` (richer sentence)
  3. BLIP-base · `caption` (compact classic captioner)
  Each row shows its own status, timing and caption text; the left card keeps the photo visible for comparison.
- Manual use: choose an image, click **Run compare**; rows fill in one by one. Automation switches: `--auto`, `--image=`, `--shot=`, `--json=`, `--log=`, `--endpoint=`.
- Observed (re-captured 2026-12-28): three real rows in one `--auto` run (about 11.3 s inference in total; 2.41 s, 3.17 s, 5.75 s):
  - `A woman walking her dogs through the woods.` (Florence-2-base · caption)
  - `In this image we can see a woman standing on the ground...` (Florence-2-base · detailed)
  - `a woman walking two dogs in a field` (BLIP-base · caption)
- Screenshot: `demos/screenshots/1505_pascal_compare.jpg`; raw rows are in `source-data/demo/1505_zCaption_Compare_result.json`.

## Shared implementation notes

- `CaptionDemo.Kit.pas` supplies argument parsing (`CmdValue`), wrapped text drawing (`DrawWrappedText` via `DrawTextW`), JPEG/PNG/BMP loading with FCL-Image (`LoadBitmapFCL`), timing formatting and `CapCaptureForm` (Win32 `PrintWindow` into a `TBitmap`, saved as PNG).
- Both GUI demos run inference on a worker thread (`TStudioJob` / `TCompareJob`) and poll completion from a `TTimer`; this keeps the window responsive while the worker loads a model.
- A demo never shuts the shared service down on exit; it only detaches (`caption.bye`). Use `python tests/lf_client_smoke.py ipc:caption <photo> --shutdown-server` when you want to stop it.

## Photo credits

- `demos/assets/park_dog.jpg` — "A Young Woman Walking a Group of Dogs in a Park" by Blue Bird, Pexels photo 7210524 (https://www.pexels.com/photo/a-young-woman-walking-a-group-of-dogs-in-a-park-7210524/), 1280 x 853, Pexels License (free to use, attribution not required; credited here as a courtesy).
- `demos/assets/small_dog.jpg` — "A Person Walking a Small Dog on a Leash" by Anastasiya Badun, Pexels photo 18423161 (https://www.pexels.com/photo/a-person-walking-a-small-dog-on-a-leash-18423161/), Pexels License.

Both are real photographs, not AI-generated images.