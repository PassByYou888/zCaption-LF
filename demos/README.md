# zCaption-LF Pascal Demos

Three Lazarus/FPC demos live here. They call the Python service through LingoFuse (`ipc:caption`) using the client units copied into `common/` and the LingoFuse bindings in `common/`. The CLI and Studio demos can select `ofa-cn-base` or `mplug-cn-base` to get Chinese captions (for example `带着狗狗去旅行`).

- `_1503_zCaption_CLI/` — console demo (project `zCaption_CLI.lpi`, output `Binary/_1503_zCaption_CLI.exe`).
- `_1504_zCaption_Studio/` — one-click LCL Studio window (project `zCaption_Studio.lpi`, output `Binary/_1504_zCaption_Studio.exe`).
- `_1505_zCaption_Compare/` — three-row multi-model compare window (project `zCaption_Compare.lpi`, output `Binary/_1505_zCaption_Compare.exe`).
- `common/` — `Caption.Types.pas`, `Caption.Json.pas`, `Caption.Protocol.pas`, `Caption.Client.pas`, `Caption.Service.Manager.pas`, `Caption.Facade.pas`, `CaptionDemo.Kit.pas`, and the LingoFuse Pascal bindings.
- `assets/` — two real Pexels photos used by the demos and the documentation.
- `screenshots/` — real demo screenshots (JPG) embedded at the end of the repository README.

Quick build and run (from the repository root):

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
.\scripts\build_pascal_demo.ps1
cd Binary
.\_1503_zCaption_CLI.exe --image=..\demos\assets\park_dog.jpg --model=florence-2-base --task=caption
.\_1503_zCaption_CLI.exe --image=..\demos\assets\park_dog.jpg --model=ofa-cn-base --task=caption
.\_1504_zCaption_Studio.exe --auto --image=..\demos\assets\park_dog.jpg --shot=studio.png --json=studio.json
.\_1504_zCaption_Studio.exe --auto --image=..\demos\assets\park_dog.jpg --model=ofa-cn-base --shot=studio_zh.png --json=studio_zh.json
.\_1505_zCaption_Compare.exe --auto --image=..\demos\assets\park_dog.jpg --shot=compare.png --json=compare.json
```

Detailed usage, `--auto` switches and observed output: `../docs/DEMOS.md`. Demo numbering ledger: `LEDGER.md`. Screenshot captions and credits: `../README.md` (Demos section) and `../docs/DEMOS.md`.

Demo numbers follow the z-series numbering convention; `_1503`, `_1504` and `_1505` are the next free numbers after the earlier TTS series. Photo credits: `park_dog.jpg` by Blue Bird (Pexels 7210524), `small_dog.jpg` by Anastasiya Badun (Pexels 18423161), both under the Pexels License.