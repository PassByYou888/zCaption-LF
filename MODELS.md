# zCaption-LF 可用大模型（ModelScope PassByYou888）

> 仓库：https://github.com/PassByYou888/zCaption-LF ｜ 更新：2026-12-25 ｜ 适用模型：7 个
>
> 本文件由 Z 系通用大模型库存档同一数据源（zmodels.json）生成。网站存档：https://zpascal.net/models.html ｜ ModelScope 总档案：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive

## 怎么用这份清单

- 本项目需要的大模型全部由 PassByYou888 托管在 ModelScope；下面逐个写明「在本项目中的作用」「原始发源地（上游）」「许可」与「下载命令」。
- 每个模型仓根目录的 ARCHIVE.md 是同一份单模型存档；总档案数据集为 PassByYou888/z-model-library-archive。
- 模型是可选后端 / 候选能力，本项目代码不强制绑定某一个模型；默认与候选口径见各条作用说明。

## 模型快速索引

- `qwen3.5-9b-gguf` — 视觉语言大模型（6.15 GiB）
- `qwen3-vl-4b-instruct-gguf` — 视觉语言大模型（7.09 GiB）
- `qwen3-vl-8b-instruct-gguf` — 视觉语言大模型（5.76 GiB）
- `qwen2.5-vl-7b-instruct-gguf` — 视觉语言大模型（8.34 GiB）
- `paddleocr-vl-1.8-gguf` — 图像文字识别（1.69 GiB）
- `pp-doclayout-v4` — 文档版面分析（130.5 MiB）
- `qwen2.5-vl-3b-instruct-gguf` — 视觉语言大模型（3.04 GiB）

## 模型清单与在本项目中的作用

### 1. Qwen3.5-9B GGUF（Z 系视觉语言大模型）

- ModelScope 仓库：[PassByYou888/qwen3.5-9b-gguf](https://www.modelscope.cn/models/PassByYou888/qwen3.5-9b-gguf)
- 在本项目的作用：中文图像描述的高质量 VLM 后端
- 模型作用（通用）：Qwen3.5 代 9B 统一视觉语言模型，单模型同时承担中文对话、图像理解与文档问答；与 F16 mmproj 配套做多模态推理。
- 任务类型 / 批次：视觉语言大模型（Vision-Language Model） · 第 1 批 · 2 个文件 · 6.15 GiB
- 原始发源地（上游）：Qwen3.5-9B — https://www.modelscope.cn/models/unsloth/Qwen3.5-9B-GGUF
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/qwen3.5-9b-gguf --local_dir ./models/qwen3.5-9b-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/qwen3.5-9b-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/qwen3.5-9b-gguf.md

### 2. Qwen3-VL-4B-Instruct GGUF（Z 系视觉语言大模型）

- ModelScope 仓库：[PassByYou888/qwen3-vl-4b-instruct-gguf](https://www.modelscope.cn/models/PassByYou888/qwen3-vl-4b-instruct-gguf)
- 在本项目的作用：图像描述 VLM 后端
- 模型作用（通用）：官方 Qwen3-VL 4B 指令版的 GGUF 量化仓库（Qwen 官方发布），轻量视觉语言模型，中文与 OCR 场景友好，适合 8-16 GiB 内存环境。
- 任务类型 / 批次：视觉语言大模型（Vision-Language Model） · 第 1 批 · 3 个文件 · 7.09 GiB
- 原始发源地（上游）：Qwen3-VL-4B-Instruct — https://www.modelscope.cn/models/Qwen/Qwen3-VL-4B-Instruct-GGUF
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/qwen3-vl-4b-instruct-gguf --local_dir ./models/qwen3-vl-4b-instruct-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/qwen3-vl-4b-instruct-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/qwen3-vl-4b-instruct-gguf.md

### 3. Qwen3-VL-8B-Instruct GGUF（Z 系视觉语言大模型）

- ModelScope 仓库：[PassByYou888/qwen3-vl-8b-instruct-gguf](https://www.modelscope.cn/models/PassByYou888/qwen3-vl-8b-instruct-gguf)
- 在本项目的作用：高质量图像描述
- 模型作用（通用）：Qwen3-VL 8B 指令版 Q4_K_M 量化与 F16 视觉投影，8B 级视觉语言质量档，适合 12-16 GiB 内存或 GPU 环境。
- 任务类型 / 批次：视觉语言大模型（Vision-Language Model） · 第 1 批 · 2 个文件 · 5.76 GiB
- 原始发源地（上游）：Qwen3-VL-8B-Instruct — https://www.modelscope.cn/models/unsloth/Qwen3-VL-8B-Instruct-GGUF
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/qwen3-vl-8b-instruct-gguf --local_dir ./models/qwen3-vl-8b-instruct-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/qwen3-vl-8b-instruct-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/qwen3-vl-8b-instruct-gguf.md

### 4. Qwen2.5-VL-7B-Instruct GGUF（Z 系视觉语言大模型）

- ModelScope 仓库：[PassByYou888/qwen2.5-vl-7b-instruct-gguf](https://www.modelscope.cn/models/PassByYou888/qwen2.5-vl-7b-instruct-gguf)
- 在本项目的作用：图像描述备选
- 模型作用（通用）：Qwen2.5-VL 7B 指令版 Q8_0 质量档，中文 OCR、表格还原与文档问答表现稳定，作为 Qwen3-VL 之外的 7B 级视觉语言备选。
- 任务类型 / 批次：视觉语言大模型（Vision-Language Model） · 第 1 批 · 2 个文件 · 8.34 GiB
- 原始发源地（上游）：Qwen2.5-VL-7B-Instruct — https://huggingface.co/mradermacher/Qwen2.5-VL-7B-Instruct-GGUF
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/qwen2.5-vl-7b-instruct-gguf --local_dir ./models/qwen2.5-vl-7b-instruct-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/qwen2.5-vl-7b-instruct-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/qwen2.5-vl-7b-instruct-gguf.md

### 5. PaddleOCR-VL-1.8 GGUF（Z 系中文 OCR 大模型）

- ModelScope 仓库：[PassByYou888/paddleocr-vl-1.8-gguf](https://www.modelscope.cn/models/PassByYou888/paddleocr-vl-1.8-gguf)
- 在本项目的作用：文档图 OCR 辅助描述
- 模型作用（通用）：飞桨官方 PaddleOCR-VL 1.8 的 GGUF 版本（0.9B 级），面向中文文档、票据、表格与公式识别；配套 chat_template.jinja 与 mmproj，可直接用 llama.cpp 多模态推理。
- 任务类型 / 批次：图像文字识别（Image OCR） · 第 1 批 · 3 个文件 · 1.69 GiB
- 原始发源地（上游）：PaddleOCR-VL-1.8 — https://www.modelscope.cn/models/PaddlePaddle/PaddleOCR-VL-1.8-GGUF
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/paddleocr-vl-1.8-gguf --local_dir ./models/paddleocr-vl-1.8-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/paddleocr-vl-1.8-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/paddleocr-vl-1.8-gguf.md

### 6. PP-DocLayoutV4（中文文档版面分析）

- ModelScope 仓库：[PassByYou888/pp-doclayout-v4](https://www.modelscope.cn/models/PassByYou888/pp-doclayout-v4)
- 在本项目的作用：多图/长图文档的版面切分后逐区生成描述（可选预处理）
- 模型作用（通用）：飞桨文档版面检测模型（Paddle Inference 格式：inference.pdiparams + inference.json + inference.yml）：输入整页文档图像，输出各版面区域（标题/正文/表格/图片/公式/页眉页脚等）的类别框与阅读顺序，给后续 OCR 分区域识别用。
- 任务类型 / 批次：文档版面分析（Document Layout Analysis） · 第 2 批 · 4 个文件 · 130.5 MiB
- 原始发源地（上游）：PaddlePaddle/PP-DocLayoutV4 — https://www.modelscope.cn/models/PaddlePaddle/PP-DocLayoutV4
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/pp-doclayout-v4 --local_dir ./models/pp-doclayout-v4`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/pp-doclayout-v4 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/pp-doclayout-v4.md

### 7. Qwen2.5-VL-3B-Instruct GGUF（轻量中文视觉语言模型）

- ModelScope 仓库：[PassByYou888/qwen2.5-vl-3b-instruct-gguf](https://www.modelscope.cn/models/PassByYou888/qwen2.5-vl-3b-instruct-gguf)
- 在本项目的作用：中文图像描述的可选 VLM 后端（轻量档）
- 模型作用（通用）：3B 级轻量视觉语言模型（Q4_K_M 权重 1840 MiB + mmproj F16 1276 MiB）：中文图文问答、界面截图理解、图表读取；比 Qwen3-VL-4B 更省资源（约 3 GiB vs 7 GiB），是低配 CPU 机的视觉语言选项。
- 任务类型 / 批次：视觉语言大模型（Vision-Language Model） · 第 2 批 · 2 个文件 · 3.04 GiB
- 原始发源地（上游）：Qwen/Qwen2.5-VL-3B-Instruct（GGUF 量化：unsloth/Qwen2.5-VL-3B-Instruct-GGUF） — https://www.modelscope.cn/models/unsloth/Qwen2.5-VL-3B-Instruct-GGUF
- 许可：Qwen Research License（仅研究/非商用；商用请改用 Apache-2.0 的 Qwen2.5-VL-7B / Qwen3-VL 系列）（仅限非商业/研究用途）
- 下载：`modelscope download --model PassByYou888/qwen2.5-vl-3b-instruct-gguf --local_dir ./models/qwen2.5-vl-3b-instruct-gguf`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/qwen2.5-vl-3b-instruct-gguf ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/qwen2.5-vl-3b-instruct-gguf.md

## 相关链接

- 网站存档（可搜索、按任务与项目筛选）：https://zpascal.net/models.html
- ModelScope 总档案（数据集）：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive
- ModelScope 组织主页：https://www.modelscope.cn/organization/PassByYou888
