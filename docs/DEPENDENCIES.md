# Dependencies and Runtime Layout

zCaption-LF separates the control plane from the model workers so the service itself stays dependency-free.

## 1. Control process (service and CLI tools)

- Python 3.10 or newer (development and verification used Python 3.13 on the host for `caption_lf_service.py` and Python 3.11 for workers).
- Standard library only for `caption_lf_service.py`, `src/captionlf/` except `workers/`, `scripts/download_models.py`, `tests/lf_client_smoke.py` (the smoke test additionally imports the bundled `vendor/lingofuse` binding).
- `vendor/lingofuse/` — unmodified Python binding for the LingoFuse native runtime.
- Native runtime DLLs (not in Git): `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`. Put them in `deploy/` (Python service and smoke test) and/or `Binary/` (Pascal demos). Use `scripts/fetch_runtime.ps1 -Source <dir>` or set `LINGOFUSE_BIN`.

## 2. Model worker process (Python 3.11)

Workers are started by the service as `python -X utf8 -m captionlf.workers.worker_main --model <model-id> --config <service.json>` with `PYTHONPATH=<repo>/src`; the worker resolves its adapter (`florence2`, `blip` or `ofa`) and model directory from the configuration. The interpreter path for each model is configured in `config/service.json` (`models.<id>.python`), defaulting to `${CAPTION_LAB_ROOT}/envs/florence/Scripts/python.exe` for the four runnable models and `${CAPTION_LAB_ROOT}/envs/ofa/Scripts/python.exe` for the disabled OFA-CN entries.

Verified package set (Python 3.11, Windows x64): `requirements/worker-caption-py311.txt`.

- PyTorch `2.16.0` and torchvision `0.29.2` — CPU wheels (`--index-url https://download.pytorch.org/whl/cpu`). CUDA wheels are untested.
- Transformers `4.46.3` with tokenizers `0.20.4` and safetensors `0.8.0`.
- `timm==1.0.32` and `einops==0.8.2` — required by Florence-2's remote code (`AutoProcessor` / `AutoModelForCausalLM` with `trust_remote_code=True`).
- Pillow `13.0.0` for image loading and dimension checks; numpy `2.2.6`; sentencepiece `0.2.3`; PyYAML `6.0.5`.

Why Python 3.11: Florence-2 remote code targets Transformers 4.46.x. A Python 3.14 / Transformers 5.x environment tried during development could not load Florence-2; BLIP and Florence-2 both run in the 3.11 environment.

OFA-CN entries are disabled in 0.1.0. The upstream OFA runtime (fairseq, timm, opencv and their dependencies) is not installed, so no `envs/ofa` environment is created by the setup steps.

## 3. Pascal side

- Lazarus 2.x with FPC 3.2.2, x86-64 Windows target (the release was compiled and linked with `lazbuild`).
- LCL, FCL-Image (`FPImage`, `FPReadJPEG`, `FPReadPNG`, `FPReadBMP`) for the two window demos.
- Z core library headers/units referenced through the compiler configuration (`Z.UPascalStrings`, `Z.Json`, `Z.UnicodeMixedLib`, `Z.Core`, `Z.Status`, `Z.Net` support units). The repository does not redistribute Z core source.
- Bundled LingoFuse Pascal bindings: `clients/pascal/lf/lingofuse_import.pas` and `lingofuse_helper.pas`; demo-local copies live in `demos/common/` together with the `Caption.*.pas` units.

## 4. Data-root layout

`CAPTION_LAB_ROOT` (or `data_root` in `config/service.json`, or `<repo>/data` by default) is the single root for large files:

- `<root>/models/Florence-2-base-ft/` ... — downloaded model directories (see `docs/MODELS.md`)
- `<root>/envs/florence/Scripts/python.exe` — Python 3.11 worker environment
- `<root>/repos/OFA/` — optional upstream OFA source (only for the disabled OFA-CN adapters)
- `<root>/assets/` — optional private test photos

The repository's own `demos/assets/` contains two small real photos used by the shipped demos so a fresh checkout can be smoke-tested without extra downloads.

## 5. Environment variables

- `CAPTION_LAB_ROOT` — data root; highest priority in `captionlf/config.py` and the model downloader.
- `CAPTION_LF_PYTHON` — optional interpreter used by `scripts/start_service.ps1` (otherwise it searches common Python install paths).
- `LINGOFUSE_BIN` — optional source directory for `scripts/fetch_runtime.ps1`.
- `LAZBUILD` — optional path for `scripts/build_pascal_demo.ps1`.
- `HF_HUB_OFFLINE=1` and `TRANSFORMERS_OFFLINE=1` — recommended so workers never attempt network access at runtime.
- `CAPTION_TEST_IMAGE` — optional default image path for `tests/lf_client_smoke.py`.

## 6. Format compatibility notes

- Config supports env expansion `${CAPTION_LAB_ROOT}` and `~` in paths; timestamps in result JSON are Unix seconds.
- Images are decoded by Pillow in the worker with EXIF transpose applied before captioning.
- The service exchanges compact UTF-8 JSON; non-ASCII captions (for example Chinese OFA output in the future) are preserved.
- `scripts/start_service.ps1` and the demos expect Windows PowerShell; the Python service and downloader are platform-neutral aside from LingoFuse DLL loading.