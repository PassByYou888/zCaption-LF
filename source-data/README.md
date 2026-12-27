# source-data — Verification Evidence

This folder archives sanitized evidence from the real runs used to verify zCaption-LF 0.2.0 on a single Windows x64 CPU machine. It includes the 0.1.0 baseline evidence (English demos), the 0.2.0 additions (six-model smoke test and Chinese CLI/Studio runs), and the later seven-model Chinese smoke run with mPLUG. No binary weights, executables or DLLs are stored here.

## demo/

- `selftest_florence2_base_cpu.log` — 0.1.0 baseline: stdout of `python caption_lf_service.py --selftest --image <data-root>/assets/park_dog.jpg --model florence-2-base --task caption`: `ok: true`, caption `A woman walking her dogs through the woods.`, inference 2,795.7 ms, device cpu.
- `lf_smoke_cpu.log` — 0.1.0 baseline: stdout of `python tests/lf_client_smoke.py ipc:caption <data-root>/assets/park_dog.jpg` against a freshly started service: `caption.info` ok, 6 models listed (4 stopped/ready + 2 disabled in 0.1.0), Florence-2-base `caption`, Florence-2-base `more_detailed`, BLIP-base `caption`, final line `SMOKE PASS`.
- `all_models_cpu.log` and `all_models_cpu.json` — 0.2.0: real output of `python tests/all_models_smoke.py ipc:caption --json-out source-data/demo/all_models_cpu.json` against the running service. Service reports 6 enabled models; 16/16 calls passed with 0 failures on two real photos:
  - Florence-2-base: `caption` `A woman walking her dogs through the woods.` (3.3 s), `detailed` and `more_detailed` outputs, plus small-dog `caption` `A brown dog on a leash being walked by a person.` (3.2 s).
  - Florence-2-large: `caption` `A woman walking three dogs on leashes through the woods.` (21.6 s), `detailed`, `more_detailed`, plus small-dog `caption` (9.6 s).
  - BLIP-base: `a woman walking two dogs in a field` (13.5 s) and `a person walking a small dog on a leash` (3.4 s).
  - BLIP-large: `there is a woman walking two dogs on a leash in the woods` (17.5 s) and `there is a small brown dog standing on a leash next to a person` (7.9 s).
  - OFA-CN-base (Chinese): `带着狗狗去旅行` (6.5 s on park dogs) and `可爱的狗狗，让你爱不释手` (7.4 s on small dog).
  - OFA-CN-large (Chinese): `美丽的女人和她的狗` (18.9 s) and `可爱狗狗项链，让你的爱` (20.0 s).
  - Final line `ALL_MODELS_SMOKE PASS (16/16)`. The structured JSON also records `generated_at`, endpoint, model list and per-result `ok` flags, timings and captions.
- `all_models_7_cpu.log` and `all_models_7_cpu.json` — seven-model Chinese update: real output of `python tests/all_models_smoke.py ipc:caption --json-out source-data/demo/all_models_7_cpu.json` against the running service with default `ofa-cn-base`; 7 models, 18/18 calls passed, 0 failures. Adds mPLUG Chinese captions `一个穿着黑色衬衫和牛仔裤的女人带着两只狗在树林里散步` and `一只棕色的狗站在人行道上。`. Final line `ALL_MODELS_SMOKE PASS (18/18)`.
- `1503_zCaption_CLI_result.json` and `1503_zCaption_CLI_run.log` — re-captured 2026-12-28 on the 0.2.0 seven-model service: real Pascal CLI demo run (Florence-2-base / caption, `A woman walking her dogs through the woods.`, 2.42 s inference, wall 2.44 s, 1280x853). The terminal screenshot `demos/screenshots/1503_pascal_cli.jpg` is rendered directly from this log.
- `1503_zCaption_CLI_zh_result.json` and `1503_zCaption_CLI_zh_run.log` — re-captured 2026-12-28 on the 0.2.0 seven-model service: `--model=ofa-cn-base --task=caption`, caption `带着狗狗去旅行`, inference 5.00 s, wall 5.04 s, 1280x853. The terminal screenshot `demos/screenshots/1503_pascal_cli_zh.jpg` is rendered from this log.
- `1504_zCaption_Studio_result.json` and `1504_zCaption_Studio_run.log` — re-captured 2026-12-28: real Studio auto run with the relative asset path `demos\assets\park_dog.jpg`: caption `A woman walking her dogs through the woods.`, inference 2.61 s, screenshot captured 1296x938 (`demos/screenshots/1504_pascal_studio.jpg`).
- `1504_zCaption_Studio_zh_result.json` and `1504_zCaption_Studio_zh_run.log` — re-captured 2026-12-28: Chinese Studio run `--auto --model=ofa-cn-base`, caption `带着狗狗去旅行`, inference 5.24 s, service v0.2.0 connected, screenshot 1296x938 (`demos/screenshots/1504_pascal_studio_zh.jpg`).
- `1505_zCaption_Compare_result.json` and `1505_zCaption_Compare_run.log` — re-captured 2026-12-28: real Compare auto run, three rows, all `ok: true`, screenshot 1296x938 (`demos/screenshots/1505_pascal_compare.jpg`):
  - Florence-2-base `caption`: `A woman walking her dogs through the woods.` (2.41 s)
  - Florence-2-base `detailed`: `In this image we can see a woman standing on the ground and holding the belts of the dogs. We can also see some grass, a group of trees and the sky which looks cloudy.` (3.17 s)
  - BLIP-base `caption`: `a woman walking two dogs in a field` (5.75 s)

## models/

- `models_check.log` — output of `python scripts/download_models.py --check --hash` after downloading all six 0.2.0 ModelScope model directories: 6/6 complete, 45 files, 0 missing, 0 bad, 11.8 GB total.
- `models_check_7.log` — seven-model update: 7/7 complete, 51 files, 0 missing, 0 bad, 13.6 GB total, including mPLUG base. `config/models.json` contains the per-file SHA-256 values that were checked.

## manifests

- `screenshots_manifest.json` — file names, byte sizes, SHA-256, dimensions (1280x640 CLI, 1296x938 Studio, 1296x938 Compare) and the source run for each shipped screenshot JPG (three English screenshots plus two Chinese screenshots, all re-captured 2026-12-28).
- `manifest.json` — byte size and SHA-256 of every evidence file in this folder.

## Sanitization rules applied

- Machine-specific absolute paths are replaced by `<repo>`, `<repo>/Binary` and `<data-root>`.
- No internal host names, account names, CPU/GPU model names, tokens or credentials appear in the logs or JSON files here.
- Captions and timings are copied verbatim from the real runs; nothing was edited or regenerated. In 0.2.0 evidence files only machine paths were normalized; Chinese captions and timings are untouched.

## Reproduce

See `docs/BUILD_AND_RUN.md`. In short: set `CAPTION_LAB_ROOT`, download and verify models, create the Python 3.11 `envs/florence`, `envs/ofa` and `envs/mplug` worker environments and clone upstream OFA into `repos/OFA`, run the selftest, start the service, run `tests/lf_client_smoke.py` and `tests/all_models_smoke.py`, build the demos with `scripts/build_pascal_demo.ps1`, then run each demo with the commands in `docs/DEMOS.md` (including `--model=ofa-cn-base` for Chinese output).