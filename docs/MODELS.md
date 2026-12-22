# Models, Upstream Sources and Verification

All model weights live outside the Git repository and are downloaded from six public ModelScope repositories owned by `PassByYou888`. `config/models.json` is the machine-readable manifest; `scripts/download_models.py` is the standard-library downloader and verifier.

## ModelScope repositories

- `PassByYou888/Florence-2-base-ft` → local directory `models/Florence-2-base-ft`
  - Upstream: `microsoft/Florence-2-base-ft` (Hugging Face), commit `f6c1a25888ffc1d945ee8a1a77ac833c7303d46e`; license MIT; `LICENSE` ships in the repository.
  - Role: Florence-2 fine-tuned base, about 0.23B parameters, English captions at three granularities (`caption`, `detailed`, `more_detailed`).
  - Files: 10 files, 465,870,336 bytes (444.3 MiB): config, remote code (`modeling_florence2.py`, `processing_florence2.py`, configuration), preprocessor, tokenizer, vocab, license and weights.
  - Main weight: `model.safetensors`, 463,221,266 bytes, SHA-256 `58757d657ff44051314c8030b68e04cb1bb618ca9a4885418f111f6fb708185a`.
  - Defaults in `config/service.json`: task `caption`, `max_new_tokens` 96, `device` cpu, `dtype` float32.

- `PassByYou888/Florence-2-large-ft` → local directory `models/Florence-2-large-ft`
  - Upstream: `microsoft/Florence-2-large-ft`, commit `4a12a2b54b7016a48a22037fbd62da90cd566f2a`; license MIT; `LICENSE` ships in the repository.
  - Role: Florence-2 fine-tuned large, about 0.77B parameters, English captions at three granularities.
  - Files: 11 files, 1,543,629,642 bytes (1,472.1 MiB).
  - Main weight: `model.safetensors`, 1,540,980,506 bytes, SHA-256 `8b4e610c952eef90a836c56cda0f398a672a3a6ca7b4d96b0e09a86dee42e2c3`.

- `PassByYou888/blip-image-captioning-base` → local directory `models/blip-image-captioning-base`
  - Upstream: `Salesforce/blip-image-captioning-base`, commit `82a37760796d32b1411fe092ab5d4e227313294b`; license BSD-3-Clause; `LICENSE.txt` comes from GitHub `salesforce/BLIP` at the same commit.
  - Role: BLIP base, about 223M parameters, English one-sentence caption (`caption` task only).
  - Files: 8 files, 990,770,716 bytes (944.9 MiB). The upstream base checkpoint only provides `pytorch_model.bin`; the TensorFlow `tf_model.h5` is intentionally not mirrored.
  - Main weight: `pytorch_model.bin`, 989,820,849 bytes, SHA-256 `d6638651a5526cc2ede56f2b5104d6851b0755816d220e5e046870430180c767`.
  - Defaults: `max_new_tokens` 40, `device` cpu, `dtype` float32.

- `PassByYou888/blip-image-captioning-large` → local directory `models/blip-image-captioning-large`
  - Upstream: `Salesforce/blip-image-captioning-large`, commit `353689b859fcf0523410b1806dace5fb46ecdf41`; license BSD-3-Clause.
  - Role: BLIP large, about 470M parameters, English one-sentence caption.
  - Files: 8 files, 1,879,964,760 bytes (1,792.9 MiB). Only `model.safetensors` is mirrored; the duplicate `pytorch_model.bin` and `tf_model.h5` are omitted.
  - Main weight: `model.safetensors`, 1,879,014,680 bytes, SHA-256 `ebc867586b8318647dd7b75ef8e52f93f89b98ac7dcbd04d10219d33b9a68c6f`.

- `PassByYou888/ofa-cn-caption-base` → local directory `models/ofa-cn-caption-base`
  - Upstream: GitHub `OFA-Sys/OFA`, commit `a36b91ce86ff105ac8d9e513aa88f42b85e33479`, Apache-2.0; weights are the MUGE Caption Stage 1 fine-tuned `caption_cn_base.pt` from `https://ofa-beijing.oss-cn-beijing.aliyuncs.com/checkpoints/caption_cn_base.pt`.
  - Role: Chinese image captioning base, about 160M parameters (ResNet101), Chinese single-sentence output. **Enabled in 0.2.0**: the worker loads the upstream OFA modeling code from `repos/OFA` through the built-in inference-only fairseq compatibility layer (`src/captionlf/workers/_ofa_compat.py`) in the `envs/ofa` Python 3.11 environment. Defaults in `config/service.json`: `max_new_tokens` 40, `num_beams` 8, `no_repeat_ngram_size` 3, `device` cpu.
  - Files: 4 files, 2,172,316,291 bytes (2,071.7 MiB): `caption_cn_base.pt`, `BERT_CN_dict/dict.txt`, `BERT_CN_dict/vocab.txt`, `LICENSE`.
  - Main weight: `caption_cn_base.pt`, 2,172,043,600 bytes, SHA-256 `af58c5d0214314ece9db1ec64d1d5832a1b05f25ccaefb2a5eba0f71a1f73494`.

- `PassByYou888/ofa-cn-caption-large` → local directory `models/ofa-cn-caption-large`
  - Upstream: same OFA commit, Apache-2.0; weights `caption_cn_large.pt`.
  - Role: Chinese image captioning large, about 443M parameters (ResNet152). **Enabled in 0.2.0** with the same runtime and decoding defaults as the base entry (`max_new_tokens` 40, `num_beams` 8, `no_repeat_ngram_size` 3, `device` cpu).
  - Files: 4 files, 5,634,232,559 bytes (5,373.2 MiB).
  - Main weight: `caption_cn_large.pt`, 5,633,959,868 bytes, SHA-256 `36d5709bfb264e037d0fa8c6e3019ad78fe1b284140a548c84bfb7c26518cdab`.

- `PassByYou888/mplug-image-captioning-coco-base-zh` → local directory `models/mplug-image-captioning-coco-base-zh`
  - Upstream: `damo/mplug_image-captioning_coco_base_zh`, Apache-2.0. Role: Chinese image captioning base, about 453M parameters, one Chinese sentence out without OCR or an LLM. **Enabled**: worker `src/captionlf/workers/mplug.py` loads `MPlugForAllTasks` from `envs/mplug` Python 3.11 and preprocesses images at 384x384 with CLIP normalization plus an empty Chinese question prompt.
  - Files: 6 model files, 1,879,613,641 bytes (1,792.5 MiB): `pytorch_model.bin`, `config.yaml`, `config_bert.json`, `configuration.json`, `vocab.txt`, `LICENSE`.
  - Main weight: `pytorch_model.bin`, 1,879,489,988 bytes, SHA-256 `94d46e549248224d6fc2705f7327242662cc3d2d1ae91163dcc0ba5000e04570`.

Total: 7 repositories, 51 model files, 14,566,397,945 bytes (13.57 GiB). Every file has its byte size and SHA-256 recorded in `config/models.json`.

## Mapping to service model ids

- `florence-2-base` → `PassByYou888/Florence-2-base-ft` (enabled, loaded on demand)
- `florence-2-large` → `PassByYou888/Florence-2-large-ft` (enabled, loaded on demand)
- `blip-base` → `PassByYou888/blip-image-captioning-base` (enabled, loaded on demand)
- `blip-large` → `PassByYou888/blip-image-captioning-large` (enabled, loaded on demand)
- `ofa-cn-base` → `PassByYou888/ofa-cn-caption-base` (enabled, Chinese, preloaded, default)
- `ofa-cn-large` → `PassByYou888/ofa-cn-caption-large` (enabled, Chinese, loaded on demand)
- `mplug-cn-base` → `PassByYou888/mplug-image-captioning-coco-base-zh` (enabled, Chinese, loaded on demand)

## Download and verify

```powershell
$env:CAPTION_LAB_ROOT = (Join-Path (Get-Location) 'data')
python download_models.py
python scripts\download_models.py --check
python scripts\download_models.py --check --hash
```

- The default source is `modelscope`; the downloader builds `https://www.modelscope.cn/models/{repo}/resolve/{revision}/{path}` from `config/models.json`.
- Downloads are resumable (`.part` file plus HTTP Range) and are verified against the recorded byte size; SHA-256 is always checked during download and can be re-checked with `--check --hash`.
- `--model <name>` limits work to selected models; `--dest <data-root>` overrides the data root for that run; `--force` re-downloads existing files.
- The downloader needs only the Python standard library.

## Verified status

The latest full `--check --hash` run reported 7/7 complete models, 51 files, 0 missing files, 0 bad files, 14,566,397,945 bytes in total. The captured log is stored at `source-data/models/models_check_7.log` (the earlier six-model run is `models_check.log`).

All seven models were exercised on real photos through the running service by `tests/all_models_smoke.py`: 18/18 calls passed. The Chinese models returned Chinese sentences (`带着狗狗去旅行` and `可爱的狗狗，让你爱不释手` for OFA-CN base; `美丽的女人和她的狗` and `可爱狗狗项链，让你的爱` for OFA-CN large; `一个穿着黑色衬衫和牛仔裤的女人带着两只狗在树林里散步` and `一只棕色的狗站在人行道上。` for mPLUG). Evidence: `source-data/demo/all_models_7_cpu.log` and `all_models_7_cpu.json` (earlier six-model run in `all_models_cpu.*`).

## Not included in this release

- `microsoft/git-base` and `microsoft/git-large-coco` (GIT) were evaluated as alternates; only upstream source was inspected, no checkpoint was mirrored.
- English OFA checkpoints (`OFA-Sys/ofa-base`, `OFA-Sys/ofa-large`) were not downloaded.
- Non-fine-tuned `microsoft/Florence-2-base` / `Florence-2-large`, OCR fine-tunes and duplicate weight formats (`pytorch_model.bin` where safetensors exists, `tf_model.h5`) are intentionally out of scope for this release.

## Licenses

- Florence-2: MIT — `LICENSES/Florence-2-MIT.txt`
- BLIP: BSD-3-Clause — `LICENSES/BLIP-BSD-3-Clause.txt`
- OFA: Apache-2.0 — `LICENSES/OFA-Apache-2.0.txt`
- mPLUG: Apache-2.0 — `LICENSES/mPLUG-Apache-2.0.txt`
- Mirror repositories claim no new copyright over the weights; redistributions must keep upstream license files and attribution.