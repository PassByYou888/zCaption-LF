# Build and Run Guide (Windows x64)

This guide walks a fresh checkout to a verified caption call and to the three Pascal demos. Commands are PowerShell; pick any data root folder.

## 1. Prerequisites

- Windows x64.
- Python 3.10+ on the host for the service process and standard-library tools (verification used Python 3.13).
- A separate Python 3.11 interpreter and virtual environment for model workers.
- Git, and optionally Lazarus/FPC 3.2.2 (`lazbuild`) for the Pascal demos (the complete Z core units are bundled in `demos\zcore`).
- The four LingoFuse native DLLs from a LingoFuse distribution directory.
- Around 14 GB of free disk space for all seven model directories (about 5 GB if you download only the four English models).

## 2. Set the data root

```powershell
$env:CAPTION_LAB_ROOT = (Join-Path (Get-Location) 'data')
New-Item -ItemType Directory -Force -Path $env:CAPTION_LAB_ROOT | Out-Null
```

`captionlf/config.py` resolves `CAPTION_LAB_ROOT` from the environment first, then `data_root` in `config/service.json`, then `<repo>\data`. The shipped `service.json` has no machine-specific `data_root`, so set the variable or add a `data_root` entry to your local copy pointing at the same folder.

## 3. Download and verify models

```powershell
python download_models.py
python scripts\download_models.py --check --hash
```

Expected summary: 7 complete models, 51 files, 0 missing, 0 bad, 13.6 GB. All seven models are enabled: `florence-2-base`, `florence-2-large`, `blip-base`, `blip-large` (English) and `ofa-cn-base`, `ofa-cn-large`, `mplug-cn-base` (Chinese). The default model is `ofa-cn-base`.

## 4. Create the Python 3.11 worker environment

```powershell
py -3.11 -m venv "$env:CAPTION_LAB_ROOT\envs\florence"
& "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -m pip install --upgrade pip
& "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -m pip install torch==2.16.0 torchvision==0.29.2 --index-url https://download.pytorch.org/whl/cpu
& "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -m pip install -r requirements\worker-caption-py311.txt
& "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -c "import torch, transformers, timm, einops, PIL; print(torch.__version__, transformers.__version__)"
```

Then check `config/service.json`: the `models.<id>.python` values must point to your interpreter (default `${CAPTION_LAB_ROOT}/envs/florence/Scripts/python.exe` for the four English models) and the `model_dir` values to `${CAPTION_LAB_ROOT}/models/<directory>`. Both match the layout produced by `download_models.py`.

## 4b. Create the Python 3.11 OFA-CN worker environment

The Chinese OFA-CN models need the upstream OFA source tree and a second Python 3.11 environment:

```powershell
git clone https://github.com/OFA-Sys/OFA "$env:CAPTION_LAB_ROOT\repos\OFA"
git -C "$env:CAPTION_LAB_ROOT\repos\OFA" checkout a36b91ce86ff105ac8d9e513aa88f42b85e33479
py -3.11 -m venv "$env:CAPTION_LAB_ROOT\envs\ofa"
& "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -m pip install --upgrade pip
& "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -m pip install torch==2.16.0 torchvision==0.29.2 --index-url https://download.pytorch.org/whl/cpu
& "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -m pip install -r requirements\worker-ofa-py311.txt
& "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -c "import torch, transformers, timm, einops, PIL; print(torch.__version__, transformers.__version__)"
```

No real fairseq install is needed: `src/captionlf/workers/_ofa_compat.py` supplies the inference-only compatibility layer that imports the upstream `models/ofa/ofa.py`. The `ofa-cn-base` and `ofa-cn-large` entries in `config/service.json` already point to `${CAPTION_LAB_ROOT}/envs/ofa/Scripts/python.exe` and `${CAPTION_LAB_ROOT}/repos/OFA`.

## 4c. Create the Python 3.11 mPLUG worker environment

The Chinese mPLUG base model uses a third Python 3.11 environment (`envs/mplug`) with ModelScope 1.40.3 and its vision dependencies:

```powershell
py -3.11 -m venv "$env:CAPTION_LAB_ROOT\envs\mplug"
& "$env:CAPTION_LAB_ROOT\envs\mplug\Scripts\python.exe" -m pip install --upgrade pip
& "$env:CAPTION_LAB_ROOT\envs\mplug\Scripts\python.exe" -m pip install torch==2.16.0 torchvision==0.29.2 --index-url https://download.pytorch.org/whl/cpu
& "$env:CAPTION_LAB_ROOT\envs\mplug\Scripts\python.exe" -m pip install -r requirements\worker-mplug-py311.txt
& "$env:CAPTION_LAB_ROOT\envs\mplug\Scripts\python.exe" -c "from modelscope.models.multi_modal.mplug_for_all_tasks import MPlugForAllTasks; print('mplug ok')"
```

The worker calls `MPlugForAllTasks` directly instead of importing the full ModelScope pipeline, so `open_clip`, `opencv` and `librosa` are installed explicitly as listed in `requirements\worker-mplug-py311.txt`. The `mplug-cn-base` entry in `config/service.json` points to `${CAPTION_LAB_ROOT}/envs/mplug/Scripts/python.exe` and `${CAPTION_LAB_ROOT}/models/mplug-image-captioning-coco-base-zh`.

## 5. Put the LingoFuse DLLs in place

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
```

This copies `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll` and `mimalloc-redirect.dll` into `deploy\` (for the Python service and smoke test) and `Binary\` (for the Pascal demos). The DLLs are intentionally not committed.

## 6. Self-test the service in-process

```powershell
$env:HF_HUB_OFFLINE = "1"; $env:TRANSFORMERS_OFFLINE = "1"; $env:PYTHONIOENCODING = "utf-8"
& "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -X utf8 caption_lf_service.py --selftest --image demos\assets\park_dog.jpg --model florence-2-base --task caption
```

Expected: `ok: true`, caption `A woman walking her dogs through the woods.`, `device: cpu`. For a Chinese self-test use the OFA environment and model:

```powershell
& "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -X utf8 caption_lf_service.py --selftest --image demos\assets\park_dog.jpg --model ofa-cn-base --task caption
```

Expected: `ok: true`, Chinese caption such as `带着狗狗去旅行`, `device: cpu`.

## 7. Start the resident service and smoke-test over LingoFuse

```powershell
.\scripts\start_service.ps1 -Background -LogFile logs\caption_service_stdout.log
```

The script uses `CAPTION_LF_PYTHON` if set, otherwise searches common Python install paths (including the system drive's `Python314`..`Python311` folders) and the `python` command on `PATH`. You can also start it explicitly with any Python 3.10+ interpreter:

```powershell
Start-Process -FilePath "<python.exe>" -ArgumentList '-X','utf8','caption_lf_service.py' -WorkingDirectory (Get-Location) -WindowStyle Hidden
```

Wait for `listening on ipc:caption` in the log, then:

```powershell
python tests\lf_client_smoke.py ipc:caption demos\assets\park_dog.jpg
```

Expected final line: `SMOKE PASS`. The script exercises `caption.info`, `caption.list_models`, Florence-2-base `caption` and `more_detailed`, and BLIP-base `caption`. Add `--shutdown-server` to stop the service after the test. Service logs are appended to `logs\caption_service.log`.

To test all seven models including Chinese output against the running service:

```powershell
python tests\all_models_smoke.py ipc:caption --json-out source-data\demo\all_models_cpu.json
```

Expected final line: `ALL_MODELS_SMOKE PASS (18/18)` (Florence-2 base/large, BLIP base/large, OFA-CN base/large, mPLUG base). The first call to each model includes its cold-load time.

## 8. Build the Pascal client and demos

Client units under `clients\pascal\` can be compiled directly with FPC 3.2.2 on `PATH` (no LCL needed):

```powershell
fpc -Mobjfpc -Sh -Fu"clients\pascal" -Fu"clients\pascal\lf" -FU"Temp\dcu\client" clients\pascal\Caption.Facade.pas
```

All three demo projects are generated/corrected by Pascal Make (`demos\pmmake.pms`):

```powershell
pmmake demos\pmmake.pms --build --mode=Release
```

The equivalent direct lazbuild wrapper is `scripts\build_pascal_demo.ps1` (LCL is required for 1504 and 1505):

```powershell
.\scripts\build_pascal_demo.ps1
```

Expected outputs: `Binary\zCaption_CLI.exe`, `Binary\zCaption_Studio.exe`, `Binary\zCaption_Compare.exe`. If `lazbuild` is not on `PATH`, pass `-Lazbuild <path>` or set `LAZBUILD`; the script also checks the standard Lazarus folder on the system drive.

## 9. Run the demos

```powershell
cd Binary
.\zCaption_CLI.exe --image=..\demos\assets\park_dog.jpg --model=florence-2-base --task=caption
```

The CLI attaches to an already running service (or starts one), prints `caption[model / task]: ...`, inference and wall time, and writes `_1503_zCaption_CLI_result.json` and `_1503_zCaption_CLI_run.log` next to the executable. Use `--model ofa-cn-base --task caption` or `--model mplug-cn-base --task caption` for a Chinese caption (for example `带着狗狗去旅行`), or `--model blip-base --task detailed` to see the `UNSUPPORTED_TASK` error path.

Window demos support manual use and `--auto` mode:

```powershell
.\zCaption_Studio.exe --auto --image=..\demos\assets\park_dog.jpg --shot=studio.png --json=studio.json --log=studio.log
.\zCaption_Studio.exe --auto --image=..\demos\assets\park_dog.jpg --model=ofa-cn-base --shot=studio_zh.png --json=studio_zh.json --log=studio_zh.log
.\zCaption_Compare.exe --auto --image=..\demos\assets\park_dog.jpg --shot=compare.png --json=compare.json --log=compare.log
```

Both also auto-start the service if it is not running (`Caption.Service.Manager` runs `caption_lf_service.py` with the Python interpreter configured in `config/service.json`). Run them from `Binary\` so sibling DLLs and `..\demos\assets` resolve.

## 10. Troubleshooting

- **`MODEL_MISSING` or `model_incomplete`**: run `python scripts\download_models.py --check`; the model directory name must match `config/service.json`.
- **`python_missing`**: `models.<id>.python` does not exist; fix the venv path.
- **`IMAGE_NOT_FOUND`**: relative paths are resolved by the service process working directory, not the client's; pass an absolute path or run from the repository root.
- **Service appears dead after a demo exits**: older clients sent `caption.shutdown` on exit; this release keeps the service running and only detaches. The manager probes for 4,000 ms before deciding to start a new process.
- **Florence-2 worker exits at import**: confirm Python 3.11, Transformers 4.46.3, `timm` and `einops`; check `logs\caption_service.log` for the worker trace.
- **OFA-CN worker reports `python_missing` / `MODEL_LOAD_FAILED`**: confirm `${CAPTION_LAB_ROOT}/envs/ofa/Scripts/python.exe` exists with `requirements/worker-ofa-py311.txt` installed, and that upstream OFA source is present at `${CAPTION_LAB_ROOT}/repos/OFA/models/ofa/ofa.py`. Check `logs\worker_ofa-cn-base.log` / `worker_ofa-cn-large.log`.
- **No screenshot in `--auto` mode**: the window must be shown once; the demo captures itself after all rows finish, then saves the JSON and exits.

## 11. Clean up temporary files

Generated folders (`Binary\`, `Temp\`, `logs\`, `__pycache__\`, `*.pyc`) are ignored by Git and can be deleted at any time. Model directories under `CAPTION_LAB_ROOT` are outside the repository.