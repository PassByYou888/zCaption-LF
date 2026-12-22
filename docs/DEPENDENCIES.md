# Dependencies and Runtime Layout

zCaption-LF separates the control plane from the model workers so the service itself stays dependency-free.

## 1. Control process (service and CLI tools)

- Python 3.10 or newer (development and verification used Python 3.13 on the host for `caption_lf_service.py` and Python 3.11 for workers).
- Standard library only for `caption_lf_service.py`, `src/captionlf/` except `workers/`, `scripts/download_models.py`, `tests/lf_client_smoke.py` (the smoke test additionally imports the bundled `vendor/lingofuse` binding).
- `vendor/lingofuse/` — unmodified Python binding for the LingoFuse native runtime.
- Native runtime DLLs (not in Git): `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`. Put them in `deploy/` (Python service and smoke test) and/or `Binary/` (Pascal demos). Use `scripts/fetch_runtime.ps1 -Source <dir>` or set `LINGOFUSE_BIN`.

## 2. Model worker process (Python 3.11)

Workers are started by the service as `python -X utf8 -m captionlf.workers.worker_main --model <model-id> --config <service.json>` with `PYTHONPATH=<repo>/src`; the worker resolves its adapter (`florence2`, `blip`, `ofa` or `mplug`) and model directory from the configuration. The interpreter path for each model is configured in `config/service.json` (`models.<id>.python`): `${CAPTION_LAB_ROOT}/envs/florence/Scripts/python.exe` for the four English models, `${CAPTION_LAB_ROOT}/envs/ofa/Scripts/python.exe` for the two OFA-CN models and `${CAPTION_LAB_ROOT}/envs/mplug/Scripts/python.exe` for the Chinese mPLUG model.

Verified package set (Python 3.11, Windows x64): `requirements/worker-caption-py311.txt`.

- PyTorch `2.16.0` and torchvision `0.29.2` — CPU wheels (`--index-url https://download.pytorch.org/whl/cpu`). CUDA wheels are untested.
- Transformers `4.46.3` with tokenizers `0.20.4` and safetensors `0.8.0`.
- `timm==1.0.32` and `einops==0.8.2` — required by Florence-2's remote code (`AutoProcessor` / `AutoModelForCausalLM` with `trust_remote_code=True`).
- Pillow `13.0.0` for image loading and dimension checks; numpy `2.2.6`; sentencepiece `0.2.3`; PyYAML `6.0.5`.

Why Python 3.11: Florence-2 remote code targets Transformers 4.46.x. A Python 3.14 / Transformers 5.x environment tried during development could not load Florence-2; BLIP and Florence-2 both run in the 3.11 environment.

The Chinese OFA-CN models use the second Python 3.11 environment, `${CAPTION_LAB_ROOT}/envs/ofa`, with `requirements/worker-ofa-py311.txt`. Verified package set (Python 3.11, Windows x64, CPU wheels):

- `torch==2.16.0` and `torchvision==0.29.2` CPU wheels.
- `transformers==4.46.3`, `tokenizers==0.20.4`, `safetensors==0.8.0`, `huggingface_hub==0.36.2`, `timm==1.0.32`, `einops==0.8.2`.
- `ftfy==6.0.3`, `zhconv==1.4.3`, `omegaconf==2.3.1`, `hydra-core==1.3.8`, `antlr4-python3-runtime==4.9.3`, `numpy==2.4.6`, `pillow==13.0.0`, `tqdm==4.70.2`, `PyYAML==6.0.5`.

The upstream OFA source tree (Apache-2.0, `OFA-Sys/OFA`, verified commit `a36b91ce86ff105ac8d9e513aa88f42b85e33479`) must be cloned to `${CAPTION_LAB_ROOT}/repos/OFA`; it is not redistributed in this repository. A real fairseq installation is **not** required: `src/captionlf/workers/_ofa_compat.py` installs an inference-only fairseq compatibility shim into `sys.modules` before importing `models/ofa/ofa.py`, and the worker uses only the upstream OFA modeling code plus torch/torchvision/timm/transformers. Decoding defaults: prompt `图片描述了什么内容?`, `max_new_tokens` 40, `num_beams` 8, `no_repeat_ngram_size` 3.

The Chinese mPLUG base model uses a separate Python 3.11 environment, `${CAPTION_LAB_ROOT}/envs/mplug`, with `requirements/worker-mplug-py311.txt`. Verified package set: `torch==2.16.0` and `torchvision==0.29.2` CPU wheels, `transformers==4.46.3`, `tokenizers==0.20.4`, `safetensors==0.8.0`, `huggingface_hub==0.36.2`, `timm==1.0.32`, `einops==0.8.2`, `numpy==2.4.6`, `pillow==13.0.0`, `PyYAML==6.0.5`, `ftfy==6.0.3`, `modelscope==1.40.3`, `modelscope-hub==0.7.3`, `cryptography==51.0.1`, `addict==2.4.0`, `attrs==26.1.0`, `simplejson==4.3.0`, `sortedcontainers==2.4.0`, `datasets==4.0.0`, `open_clip_torch==4.3.0`, `opencv-python-headless==5.1.0.95`, `librosa==0.10.1`. The mPLUG worker calls `MPlugForAllTasks` directly with 384x384 CLIP-style preprocessing and an empty Chinese prompt; it does not require the upstream OFA tree or a fairseq shim.

## 3. Pascal side

- Lazarus 2.x with FPC 3.2.2, x86-64 Windows target (the release was compiled and linked with `lazbuild`).
- LCL, FCL-Image (`FPImage`, `FPReadJPEG`, `FPReadPNG`, `FPReadBMP`) for the two window demos.
- Z core library headers/units referenced through the compiler configuration (`Z.UPascalStrings`, `Z.Json`, `Z.UnicodeMixedLib`, `Z.Core`, `Z.Status`, `Z.Net` support units). The repository does not redistribute Z core source.
- Bundled LingoFuse Pascal bindings: `clients/pascal/lf/lingofuse_import.pas` and `lingofuse_helper.pas`; demo-local copies live in `demos/common/` together with the `Caption.*.pas` units.

## 4. Data-root layout

`CAPTION_LAB_ROOT` (or `data_root` in `config/service.json`, or `<repo>/data` by default) is the single root for large files:

- `<root>/models/Florence-2-base-ft/` ... — downloaded model directories (see `docs/MODELS.md`)
- `<root>/envs/florence/Scripts/python.exe` — Python 3.11 worker environment for Florence-2 and BLIP
- `<root>/envs/ofa/Scripts/python.exe` — Python 3.11 worker environment for OFA-CN
- `<root>/envs/mplug/Scripts/python.exe` — Python 3.11 worker environment for mPLUG
- `<root>/repos/OFA/` — upstream OFA source tree (required by the enabled OFA-CN adapters; clone from `https://github.com/OFA-Sys/OFA`)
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
- The service exchanges compact UTF-8 JSON; non-ASCII captions (for example the Chinese sentences generated by OFA-CN and mPLUG, such as `带着狗狗去旅行` and `一个穿着黑色衬衫和牛仔裤的女人带着两只狗在树林里散步`) are preserved.
- `scripts/start_service.ps1` and the demos expect Windows PowerShell; the Python service and downloader are platform-neutral aside from LingoFuse DLL loading.