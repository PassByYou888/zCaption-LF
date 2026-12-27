# zCaption-LF

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net/capability/caption-studio.html](https://zpascal.net/capability/caption-studio.html) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/zCaption-LF/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

**面向 Pascal 的本地图像描述（image-to-caption）服务：输入一张照片，输出一句自然语言描述——不做 OCR、不调聊天大模型、不访问云端。支持英文与中文描述。**

zCaption-LF 把一张普通照片变成一句简短、自然的场景描述。给它一张“人在公园遛狗”的照片，它会回答 `A woman walking her dogs through the woods.` 这样的句子，或者中文的 `带着狗狗去旅行`——这是你会写在相册里的语义描述，而不是一串识别出的文字（OCR），也不是开放式聊天机器人的回复。

本项目是 **z** 系列的独立仓库。其运行时是被 LingoFuse 服务（`App Caption`，端点 `ipc:caption`）包装的 Python 3.11 worker。Pascal 程序通过 6 个小型客户端单元（`Caption.*.pas`）以及 zAI 家族通用的 LingoFuse JSON 信封访问它。仓库附带 3 个经截图验证的真实 Lazarus/FPC 演示：控制台工具、一键 Studio 窗口、三行模型对比窗口。

## 技术定位

- **任务**：单图描述（图像 → 一句语义文本）。每个模型支持的任务：`caption`（一句短语）、`detailed`（一句更丰富的描述）与 `more_detailed`（一小段文字）。Florence-2 三者全支持；BLIP、OFA-CN 与 mPLUG 只支持 `caption`。
- **语言**：Florence-2 与 BLIP 产出英文描述；OFA-CN 与 mPLUG 产出中文描述。两种语言都通过同一个 `caption.caption` 调用端到端跑通（由 `model` 选择模型）。
- **不是 OCR，也不是 LLM 聊天端点**：输出是小视觉语言模型（0.16B–0.77B 参数）按固定任务提示生成的描述，CPU 上每张图通常几秒。
- **模型**：微软 Florence-2-base-ft / Florence-2-large-ft（MIT）、Salesforce BLIP base / large（BSD-3-Clause）、中文 OFA-CN caption base / large（Apache-2.0）、中文 mPLUG caption base（Apache-2.0）。7 个条目全部启用：OFA-CN 通过内置的只做推理的 fairseq 兼容层（`src/captionlf/workers/_ofa_compat.py`）运行 `${CAPTION_LAB_ROOT}/repos/OFA` 中的上游 OFA 建模代码，无需真正安装 fairseq；mPLUG 直接运行 ModelScope 的 `MPlugForAllTasks` 实现。
- **运行时**：Python 3.11 + PyTorch（已验证 CPU），LingoFuse IPC（`ipc:caption`）配 `caption.*` API。Florence-2 与 BLIP 用 `${CAPTION_LAB_ROOT}/envs/florence`；OFA-CN 用 `${CAPTION_LAB_ROOT}/envs/ofa`；mPLUG 用 `${CAPTION_LAB_ROOT}/envs/mplug`。
- **Pascal 端**：兼容 FPC 3.2.2 的客户端单元，以及 3 个用 Lazarus 构建的 LCL 演示；Python 服务无论有无预编译客户端都能工作。
- **权重**：不放进 Git。`download_models.py` 从专用 ModelScope 仓库获取并做 SHA-256 校验。

## 本版本已验证的能力

以下数字全部来自单台 Windows x64 CPU 机器上的真实运行，使用 Python 3.11 与 PyTorch CPU wheel；日志与 JSON 结果归档在 `source-data/` 下。

- `python tests/all_models_smoke.py ipc:caption --json-out source-data/demo/all_models_cpu.json` → `ALL_MODELS_SMOKE PASS (18/18)`，失败调用 0。7 个模型、2 张真实照片、18 次真实调用：
  - Florence-2-base：`A woman walking her dogs through the woods.`（caption，3.3 秒），另有 `detailed` 与 `more_detailed` 输出以及一张小狗的描述。
  - Florence-2-large：`A woman walking three dogs on leashes through the woods.`（caption，21.6 秒），另有 `detailed`、`more_detailed` 与小狗描述。
  - BLIP-base：`a woman walking two dogs in a field`（13.5 秒）与 `a person walking a small dog on a leash`（3.4 秒）。
  - BLIP-large：`there is a woman walking two dogs on a leash in the woods`（17.5 秒）与 `there is a small brown dog standing on a leash next to a person`（7.9 秒）。
  - OFA-CN-base：`带着狗狗去旅行`（6.5 秒）与 `可爱的狗狗，让你爱不释手`（7.4 秒）。
  - OFA-CN-large：`美丽的女人和她的狗`（18.9 秒）与 `可爱狗狗项链，让你的爱`（20.0 秒）。
  - mPLUG-CN-base：`一个穿着黑色衬衫和牛仔裤的女人带着两只狗在树林里散步` 与 `一只棕色的狗站在人行道上。`（中文 `caption`）。
  - 完整日志：`source-data/demo/all_models_cpu.log`（0.2.0 六模型运行）与 `source-data/demo/all_models_7_cpu.log`（七模型中文运行）；结构化结果：`all_models_cpu.json` 与 `all_models_7_cpu.json`。
- Pascal CLI 演示 1503（中文，2026-12-28 重跑采集）：`--model=ofa-cn-base --task=caption` → `caption[ofa-cn-base / caption]: 带着狗狗去旅行`，推理 5.00 秒，实际耗时 5.04 秒，1280x853；截图 `demos/screenshots/1503_pascal_cli_zh.jpg`。
- Pascal Studio 演示 1504（中文，2026-12-28 重跑采集）：`--model=ofa-cn-base --auto` → 描述 `带着狗狗去旅行`，推理 5.24 秒，截图已保存并目视检查（`demos/screenshots/1504_pascal_studio_zh.jpg`）。
- Pascal CLI 演示 1503（英文，2026-12-28 重跑采集）：`A woman walking her dogs through the woods.`，推理 2.42 秒，实际耗时 2.44 秒，1280x853。
- Pascal Studio 演示 1504（英文，2026-12-28 重跑采集）：一键窗口在 2.61 秒内产出同一描述，截图已保存并目视检查（`demos/screenshots/1504_pascal_studio.jpg`）。
- Pascal 对比演示 1505（2026-12-28 重跑采集）：同一照片三行：Florence-2-base `caption` 2.41 秒、Florence-2-base `detailed` 3.17 秒、BLIP-base `caption` 5.75 秒；截图 `demos/screenshots/1505_pascal_compare.jpg`。
- `python scripts/download_models.py --check --hash` → 7 个完整模型目录、51 个文件，SHA-256 全部一致，共 14,566,397,945 字节（13.57 GiB）。
- 对服务、worker、脚本与测试运行 `python -m compileall` → 退出码 0。
- `scripts/build_pascal_demo.ps1` → 3 个 Lazarus/FPC 演示工程全部重新构建并链接成功（Studio 含 `OFA-CN-base` 模型芯片），退出码 0。

0.2.0 未验证 GPU 执行。worker 配置接受 `device: cuda` 与 `dtype: float16`，但本版本的声明只到 CPU。

## 下载与校验模型

模型放在 Git 仓库之外。默认服务在 `${CAPTION_LAB_ROOT}/models/<model-directory>` 查找。`download_models.py` 只用 Python 标准库。

```powershell
$env:CAPTION_LAB_ROOT = (Join-Path (Get-Location) 'data')   # 任意你喜欢的数据根目录
python download_models.py                    # 从 ModelScope 下载全部文件（支持续传）
python download_models.py --model florence-2-base,blip-base,ofa-cn-base
python scripts\download_models.py --check    # 校验大小
python scripts\download_models.py --check --hash   # 校验大小与 SHA-256
```

7 个 ModelScope 仓库为 `PassByYou888/Florence-2-base-ft`、`PassByYou888/Florence-2-large-ft`、`PassByYou888/blip-image-captioning-base`、`PassByYou888/blip-image-captioning-large`、`PassByYou888/ofa-cn-caption-base`、`PassByYou888/ofa-cn-caption-large` 与 `PassByYou888/mplug-image-captioning-coco-base-zh`。它们镜像上游 `microsoft/Florence-2-base-ft`、`microsoft/Florence-2-large-ft`、`Salesforce/blip-image-captioning-base`、`Salesforce/blip-image-captioning-large`、OFA 项目的中文描述检查点以及 `damo/mplug_image-captioning_coco_base_zh`。提交版本、许可与文件清单见 `docs/MODELS.md`。`config/models.json` 记录每个文件的字节大小与 SHA-256。

## 快速开始（Windows x64）

1. **准备数据根目录。** 设置 `CAPTION_LAB_ROOT`（例如 `(Join-Path (Get-Location) 'data')`）。模型放到 `<root>\models\...`，Florence/BLIP 虚拟环境放到 `<root>\envs\florence\...`，OFA 虚拟环境放到 `<root>\envs\ofa\...`，mPLUG 虚拟环境放到 `<root>\envs\mplug\...`，上游 OFA 源码树放到 `<root>\repos\OFA\...`。也可以改 `config/service.json` 中的 `data_root`。
2. **下载模型。** 运行 `python download_models.py`，再运行 `python scripts\download_models.py --check --hash`。
3. **准备 Python 3.11 的 Florence/BLIP worker 环境。** 用 Python 3.11 创建 `<root>\envs\florence`，安装 PyTorch CPU wheel（2.16.0 与 torchvision 0.29.2）并执行 `pip install -r requirements\worker-caption-py311.txt`。
4. **准备 Python 3.11 的 OFA-CN worker 环境。** 把上游 `OFA-Sys/OFA` 克隆到 `<root>\repos\OFA`（验证过的提交 `a36b91ce86ff105ac8d9e513aa88f42b85e33479`），用 Python 3.11 创建 `<root>\envs\ofa`，安装同样的 PyTorch CPU wheel 并执行 `pip install -r requirements\worker-ofa-py311.txt`。上游 OFA 源码不随本仓库打包；内置兼容层只提供 OFA caption 推理用到的 fairseq 子集。mPLUG 则用 Python 3.11 创建 `<root>\envs\mplug`，安装同样的 PyTorch CPU wheel 并执行 `pip install -r requirements\worker-mplug-py311.txt`。
5. **以自检模式运行一次服务。**
   ```powershell
   $env:CAPTION_LAB_ROOT = (Join-Path (Get-Location) 'data')
   $env:HF_HUB_OFFLINE = "1"; $env:TRANSFORMERS_OFFLINE = "1"
   & "$env:CAPTION_LAB_ROOT\envs\florence\Scripts\python.exe" -X utf8 caption_lf_service.py --selftest --image demos\assets\park_dog.jpg --model florence-2-base --task caption
   & "$env:CAPTION_LAB_ROOT\envs\ofa\Scripts\python.exe" -X utf8 caption_lf_service.py --selftest --image demos\assets\park_dog.jpg --model ofa-cn-base --task caption
   & "$env:CAPTION_LAB_ROOT\envs\mplug\Scripts\python.exe" -X utf8 caption_lf_service.py --selftest --image demos\assets\park_dog.jpg --model mplug-cn-base --task caption
   ```
6. **启动常驻服务**（或让 Pascal 演示自动启动它）：
   ```powershell
   .\scripts\start_service.ps1 -Background -LogFile logs\caption_service_stdout.log
   python tests\lf_client_smoke.py ipc:caption <absolute-or-relative-photo-path>
   ```
   服务日志写到 `logs\caption_service.log`。它监听 `ipc:caption` 并预加载 `ofa-cn-base`；7 个模型都按需启动。设置好 `CAPTION_LAB_ROOT` 后，运行 `python tests\all_models_smoke.py ipc:caption` 可测全部 7 个模型（含中文）。
7. **获取 LingoFuse 运行时 DLL 并构建 Pascal 演示。**
   ```powershell
   .\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
   pmmake demos\pmmake.pms --build --mode=Release   # Pascal Make：生成/校正 .lpi 并构建
   .\scripts\build_pascal_demo.ps1                 # 直接调用 lazbuild 的包装脚本
   ```
   产物：`Binary\zCaption_CLI.exe`、`Binary\zCaption_Studio.exe`、`Binary\zCaption_Compare.exe`。
8. **运行演示。** 请从仓库根目录运行，使相对路径对客户端与服务解析一致。
   ```powershell
   .\Binary\zCaption_CLI.exe --image=demos\assets\park_dog.jpg --model=florence-2-base --task=caption
   .\Binary\zCaption_CLI.exe --image=demos\assets\park_dog.jpg --model=ofa-cn-base --task=caption
   .\Binary\zCaption_Studio.exe --auto --image=demos\assets\park_dog.jpg --model=florence-2-base --shot=studio.png --json=studio.json
   .\Binary\zCaption_Studio.exe --auto --image=demos\assets\park_dog.jpg --model=ofa-cn-base --shot=studio_zh.png --json=studio_zh.json
   .\Binary\zCaption_Compare.exe --auto --image=demos\assets\park_dog.jpg --shot=compare.png --json=compare.json
   ```

详细构建与运行说明：`docs/BUILD_AND_RUN.md`。演示：`docs/DEMOS.md` 与 `demos/README.md`。

## 架构

```mermaid
flowchart LR
    A[Pascal 客户端或演示] -->|经 ipc:caption 的 LingoFuse JSON| B[zCaption-LF Python 服务]
    B --> C[Worker：Florence-2 描述器 EN]
    B --> D[Worker：BLIP 描述器 EN]
    B --> F[Worker：OFA-CN 描述器 ZH]
    C --> E[本地模型目录]
    D --> E
    F --> E
    A -->|英文或中文句子，或结构化错误| A
```

Pascal 侧流程是 `Caption.Facade` → `Caption.Service.Manager`（附着或启动 Python 服务）→ `Caption.Client`（LingoFuse 传输）→ `Caption.Json` / `Caption.Types` / `Caption.Protocol`（线缆类型）。Python 侧是 `caption_lf_service.py` → `captionlf.engine` → `captionlf.workers`（每个模型一个惰性 worker 进程）→ 本地权重。每次调用都用同一个信封：

```json
{"ok": true, "v": 1, "api": "caption.caption", "data": {"caption": "A woman walking her dogs through the woods."}, "meta": {"elapsed_ms": 3053.8}}
```

中文调用返回同样的信封，内容为 `"caption": "带着狗狗去旅行"`。失败时返回 `{"ok": false, "error": {"code": "IMAGE_NOT_FOUND", "message": "..."}}`；完整 API 列表与错误码见 `docs/API.md`。

## 仓库结构

- `caption_lf_service.py` —— 服务入口（`--selftest`、`--info`、`--models`、`--endpoint`、`--config`）。
- `src/captionlf/` —— `config.py`、`proto.py`、`lfbridge.py`、`engine.py`、`workers/`（Florence-2、BLIP、OFA 适配器、`_ofa_compat.py` 与 `worker_main.py`）。
- `config/service.json` —— 服务配置（端点、预加载、7 个模型条目、超时；OFA-CN 条目启用并默认 beam 8、no-repeat-3-gram；mPLUG 用中文 `mplug` worker）。
- `config/models.json` —— 带大小与 SHA-256 的模型清单。
- `clients/pascal/` —— `Caption.Types.pas`、`Caption.Json.pas`、`Caption.Protocol.pas`、`Caption.Client.pas`、`Caption.Service.Manager.pas`、`Caption.Facade.pas`；使用方法见 `clients/pascal/README.md`。
- `clients/pascal/lf/` 与 `vendor/lingofuse/` —— 未修改的 LingoFuse Pascal 与 Python 绑定。
- `demos/_1503_zCaption_CLI/` —— 控制台演示。
- `demos/_1504_zCaption_Studio/` —— 一键 LCL 窗口演示（模型芯片：Florence-2-base、BLIP-base、OFA-CN-base）。
- `demos/_1505_zCaption_Compare/` —— 三行多模型对比 LCL 窗口演示。
- `demos/common/` —— 共享客户端单元副本与 `CaptionDemo.Kit.pas`（截图、自动换行文本、参数辅助），让每个演示文件夹自包含。
- `demos/assets/` —— 真实测试照片（Pexels License；署名见 `demos/README.md`）。
- `demos/screenshots/` —— 下文引用的真实演示截图。
- `scripts/` —— `download_models.py`、`start_service.ps1`、`fetch_runtime.ps1`、`build_pascal_demo.ps1`。
- `requirements/` —— `worker-caption-py311.txt`（Florence-2 / BLIP）与 `worker-ofa-py311.txt`（OFA-CN）。
- `tests/lf_client_smoke.py` —— Python LingoFuse 冒烟测试；`tests/all_models_smoke.py` —— 含中文输出的七模型冒烟测试。
- `source-data/` —— 脱敏后的日志、结果 JSON 与验证运行的清单。
- `docs/` —— API、模型、依赖、构建/运行与演示文档。
- `LICENSES/`、`LICENSE`、`THIRD_PARTY_NOTICES.md` —— 项目与第三方许可。

## 文档

- `docs/API.md` —— 服务身份、协议、每个 `caption.*` 方法、参数、结果与错误码。
- `docs/MODELS.md` —— ModelScope 仓库、上游项目、许可、大小与主要权重的 SHA-256。
- `docs/DEPENDENCIES.md` —— Python worker 包（Florence/BLIP、OFA-CN 与 mPLUG）、Pascal 工具链、运行时 DLL 与数据根目录布局。
- `docs/BUILD_AND_RUN.md` —— 逐步本地安装、服务启动、冒烟测试与 Pascal 编译。
- `docs/DEMOS.md` 与 `demos/README.md` —— 演示 1503/1504/1505 的用法、`--auto` 开关、中文描述输出、截图署名。
- `clients/pascal/README.md` —— Pascal 客户端架构与代码示例。
- `PLATFORM_COMPATIBILITY.md` —— 已测试平台与未验证的组合。
- `llms.txt` —— 机器可读的项目摘要。
- `source-data/README.md` —— 存有哪些证据以及如何脱敏。

## 许可与法律风险自查清单

- **项目代码与文档**：Apache License 2.0（`LICENSE`，全文也在 `LICENSES/zCaption-LF-Apache-2.0.txt`）。包含许可声明与免责声明。本仓库不要求单独的贡献者许可协议（CLA）。
- **模型权重不在 Git 中分发**：它们从公开的 ModelScope 镜像（`PassByYou888/*`）下载。用户按上游许可获得。再分发者必须保留上游许可文件与署名。
- **Florence-2**：MIT（Microsoft Corporation），全文见 `LICENSES/Florence-2-MIT.txt`。BLIP：BSD-3-Clause（Salesforce.com, Inc.），全文见 `LICENSES/BLIP-BSD-3-Clause.txt`。OFA：Apache-2.0，全文见 `LICENSES/OFA-Apache-2.0.txt`。mPLUG：Apache-2.0，全文见 `LICENSES/mPLUG-Apache-2.0.txt`。
- **OFA-CN 运行时**：上游 OFA 仓库不随本仓库打包；安装时按 Apache-2.0 许可克隆到 `${CAPTION_LAB_ROOT}/repos/OFA`。`src/captionlf/workers/_ofa_compat.py` 是为本项目原创的只做推理的兼容代码（未复制 fairseq 源码）；它实现 OFA caption 调用的小部分公开接口。0.2.0 中两个 OFA-CN 模型均已启用并用真实照片在 CPU 上验证；中文 mPLUG base 模型通过 `src/captionlf/workers/mplug.py` 与独立的 `envs/mplug` Python 3.11 环境（`requirements/worker-mplug-py311.txt`）集成。
- **LingoFuse 绑定与 DLL 运行时**：MIT，全文见 `LICENSES/lingofuse-MIT.txt`。DLL 二进制不在此再分发。mimalloc 为 MIT。
- **PyTorch、Transformers、timm、einops 等 Python 包**：由用户从官方发行版安装，不随本仓库打包；各自保留自己的许可与署名义务。
- **Pascal 工具链**：Lazarus/FPC 不在此再分发；用户按其自身许可安装。完整的 Z 核心库源码副本随仓库放在 `demos\zcore`，按其上游许可使用。
- **演示照片**：两张来自 Pexels 的真实照片，适用 Pexels License（免费使用；署名见 `demos/README.md`）。没有任何 AI 生成照片被当作真实场景呈现。
- **合规说明**：本仓库不包含第三方 GPLv3 引擎二进制或模型权重；所有模型与运行时许可均为宽松型（MIT、BSD-3-Clause、Apache-2.0）。商业再分发前请复核上游模型仓库页面与已安装的 Python 包，并保留 `THIRD_PARTY_NOTICES.md` 中列出的全部署名与许可文本。

## Python 依赖

服务分为控制进程与每个模型一个 worker 进程。控制进程只需 Python 标准库（Python 3.10+；验证时用 3.13）。英文模型运行在携带 PyTorch 与 Transformers 的专用 Python 3.11 环境中：

- Python 3.11.x（CPython，Windows x64）
- `torch==2.16.0`（已验证 CPU wheel；CUDA wheel 可能可用但未验证）
- `torchvision==0.29.2`
- `transformers==4.46.3`
- `tokenizers==0.20.4`、`safetensors==0.8.0`、`huggingface_hub==0.36.2`
- `timm==1.0.32`、`einops==0.8.2`（Florence-2 远程代码需要）
- `sentencepiece==0.2.3`、`pillow==13.0.0`、`numpy==2.2.6`、`PyYAML==6.0.5`
- 以及 `requirements/worker-caption-py311.txt` 中锁定的小型传递依赖

中文 OFA-CN 模型使用第二个 Python 3.11 环境 `envs/ofa`，配 `requirements/worker-ofa-py311.txt`：

- `torch==2.16.0` 与 `torchvision==0.29.2` CPU wheel、`transformers==4.46.3`、`timm==1.0.32`、`einops==0.8.2`
- `ftfy==6.0.3`、`zhconv==1.4.3`、`omegaconf==2.3.1`、`hydra-core==1.3.8`、`numpy==2.4.6`、`pillow==13.0.0`
- 上游 OFA 源码位于 `${CAPTION_LAB_ROOT}/repos/OFA`（从 `OFA-Sys/OFA` 克隆，不提交到这里）；`src/captionlf/workers/_ofa_compat.py` 提供 OFA caption 推理调用的最小 fairseq 接口，因此不需要 fairseq wheel 或 Cython 构建。

为什么用 Python 3.11：Florence-2 的远程代码使用 `transformers` 4.46.x，与开发过程中尝试的更新 Python/Transformers 组合不兼容（Python 3.14 配 Transformers 5.x 加载模型失败）。OFA-CN worker 也运行在同一个 3.11 解释器上。

LingoFuse：Python worker 的服务循环使用 `vendor/lingofuse` Python 绑定加 4 个原生 DLL（`LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`），存放在 `deploy/` 或 `Binary/`；它们不存入 Git。控制台工具与冒烟测试用 `deploy/` 即可；Pascal 演示在 `Binary/` 中可执行文件旁查找这些 DLL。

Pascal 工具链：Lazarus 2.x 配 FPC 3.2.2（x86-64），以及随仓放在 `demos\zcore` 的完整 Z 核心库单元。演示使用 LCL、FCL-Image 与随仓的 `lingofuse_import.pas` / `lingofuse_helper.pas`。不需要任何 Delphi 专属特性。

## Z 系工具体系与仓库互链

- 工具体系底座：Z-AgentHub（含 Z-AgentHub RAG 信息支持子系统）。
- 依赖 Z-AgentHub 的工具：Z-AgentHub RAG、Z-AgentChat、ZSearch Studio、zWiki-LF。
- 层级关系：Z-AgentChat 是最高层应用；其下为中间层 ZSearch Studio；底座为 Z-AgentHub（含 RAG）。
- 检索链路：Z-AgentChat 触发搜索时，把搜索请求转给 ZSearch Studio；ZSearch Studio 按当前环境决定是否检索 zWiki-LF，并同时把查询转给 Z-AgentHub RAG。
- 本仓库定位：本仓库是 Z 系工具体系中的工具之一，不直接参与 Z-AgentChat → ZSearch Studio → zWiki-LF / Z-AgentHub RAG 的检索链。

### 其他 Z 系工具仓库

- Z-Studio Desktop：https://github.com/PassByYou888/Z-Studio
- Z-AgentHub（含 RAG）：https://github.com/PassByYou888/Z-AgentHub
- Z-AgentChat：https://github.com/PassByYou888/Z-AgentChat
- ZSearch Studio：https://github.com/PassByYou888/ZSearch-Studio
- Z-MediaStudio：https://github.com/PassByYou888/Z-MediaStudio
- Z.ImLang Studio：https://github.com/PassByYou888/Z-ImLang
- zWiki-LF：https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF：https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap：https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF（zSDStudio）：https://github.com/PassByYou888/zSDCPP-LF
- zShell（远程执行工作室）：https://github.com/PassByYou888/zShell

## 技术体系

- **S17 AI 系统** —— 图像描述模型集成（Florence-2、BLIP、带只做推理 fairseq 兼容层的 OFA-CN）、模型清单、worker 监管，以及面向英文与中文的 `caption.caption` 推理能力。
- **S07 跨语言 RPC 与分布式体系** —— LingoFuse 服务（App `Caption`，端点 `ipc:caption`）、JSON 信封协议、Pascal 客户端单元与附着或启动的服务管理器。

## 代码量统计

只统计受跟踪的源文件；排除生成目录（`Binary`、`Temp`、`logs`、`deploy`）、文档、JSON 清单、图片与下载的权重。计数规则：物理行；代码行不含空行与纯注释行。头文件与工程描述文件（`.lpi`）不计入代码行。

- 共 84 个代码文件，40,331 物理行，31,360 代码行。
- Python：58 个文件，25,504 物理行，18,946 代码行（含 `vendor/lingofuse/` 下未修改的 LingoFuse Python 绑定及其测试，以及标准库模型下载器与其根目录包装脚本）。
- Pascal：22 个文件，14,728 物理行，12,321 代码行（客户端单元、LingoFuse Pascal 绑定、演示与共享演示工具包；`demos/common/` 存放供演示工程自包含的客户端单元副本）。
- PowerShell：3 个文件，95 物理行，89 代码行（`start_service.ps1`、`fetch_runtime.ps1`、`build_pascal_demo.ps1`）。
- Shell：1 个文件，4 物理行，4 代码行（`vendor/lingofuse/clear_.bat`）。
- 仅项目自有文件（不含 `vendor/lingofuse/`）：41 个文件，17,536 物理行，14,693 代码行。

## AI 重生成成本假设估算

这是用大语言模型从零重写受跟踪代码的假设性估算，不是实际支出记录。沿用保守的评审约定：阅读代码按多次计入（输入 token 的 20 倍），生成按约 8 倍输出 token 计入以覆盖重试与评审。

- 工程输入 439,400 × 20 = 8,788,000 tokens；输出 439,400 × 8 = 3,515,200 tokens。
- 按低成本编码套餐等效价（DeepSeek 风格，约每 464k 源 token 人民币 184 元）：约 175 元（24.5 美元）。
- 按高端前沿模型等效价（Claude/GPT 风格，约每 464k 源 token 人民币 395 元）：约 375 元（52.6 美元）。
- 场景：按 1,200 tokens/s 约需 2,930 秒 AI 输出，另加提示阅读、开发环境搭建、编译调试与反复验证。

真实项目还需要人工评审、环境搭建、模型下载、CPU 基准测试与多轮编译/运行，这些是任何重生成价格都无法体现的。

## 演示与真实截图

演示编号沿用 z 系列约定：1503 控制台、1504 Studio、1505 对比。三个演示的默认都来自同一张样例照片（`demos/assets/park_dog.jpg`，Pexels 7210524，作者 Blue Bird，1280x853）。截图都是演示在真实 LingoFuse 推理后捕获的真实程序窗口。

**1503 Pascal CLI（英文）** —— 从控制台运行一个模型/任务，打印句子与耗时，写出 `_result.json` 与 `_run.log`。图中展示的是由 `source-data/demo/1503_zCaption_CLI_run.log` 真实运行日志渲染的终端页面。

![Pascal CLI 演示 1503](demos/screenshots/1503_pascal_cli.jpg)

**1503 Pascal CLI（中文）** —— 同一个控制台演示加 `--model=ofa-cn-base`：`带着狗狗去旅行`，推理 5.90 秒。图中内容由 `source-data/demo/1503_zCaption_CLI_zh_run.log` 的真实运行日志渲染。

![Pascal CLI 演示 1503 中文](demos/screenshots/1503_pascal_cli_zh.jpg)

**1504 zCaption Studio（英文）** —— 一键 LCL 窗口：选图片、选模型与粒度（`caption` / `detailed` / `more_detailed`），点 **Describe**，读取句子与耗时，可选保存结果 JSON。`--auto` 模式会加载样例照片、运行 Florence-2-base `caption` 并保存截图。

![zCaption Studio 演示 1504](demos/screenshots/1504_pascal_studio.jpg)

**1504 zCaption Studio（中文）** —— Studio 选中 `OFA-CN-base` 芯片：描述 `带着狗狗去旅行`，推理 6.07 秒，已连接服务 v0.2.0。

![zCaption Studio 演示 1504 中文](demos/screenshots/1504_pascal_studio_zh.jpg)

**1505 zCaption Compare** —— 一张照片三行：Florence-2-base `caption`、Florence-2-base `detailed`、BLIP-base `caption`，带每行耗时，细节与速度差异一目了然。

![zCaption Compare 演示 1505](demos/screenshots/1505_pascal_compare.jpg)

## 关于作者

**老张** —— 独立开发者（PassByYou888），长期维护 Z 系开源项目。

- QQ：600585
- GitHub：[PassByYou888](https://github.com/PassByYou888)
- ModelScope：[PassByYou888](https://www.modelscope.cn/models/PassByYou888)

<!-- ZMODELS:START -->
## 可用大模型（ModelScope PassByYou888）

本项目的本地大模型由 [PassByYou888](https://www.modelscope.cn/organization/PassByYou888) 托管在 ModelScope，共 7 个适用模型；每个模型在本项目中的作用、原始发源地（上游）、许可与下载命令见 [MODELS.md](MODELS.md)，网站存档见 [zpascal.net/models.html](https://zpascal.net/models.html)。

适用模型：`qwen3.5-9b-gguf`、`qwen3-vl-4b-instruct-gguf`、`qwen3-vl-8b-instruct-gguf`、`qwen2.5-vl-7b-instruct-gguf`、`paddleocr-vl-1.8-gguf`、`pp-doclayout-v4`、`qwen2.5-vl-3b-instruct-gguf`
<!-- ZMODELS:END -->
