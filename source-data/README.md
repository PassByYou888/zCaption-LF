# source-data — Verification Evidence

This folder archives sanitized evidence from the real runs used to verify zCaption-LF 0.1.0 on a single Windows x64 CPU machine. No binary weights, executables or DLLs are stored here.

## demo/

- `selftest_florence2_base_cpu.log` — stdout of `python caption_lf_service.py --selftest --image <data-root>/assets/park_dog.jpg --model florence-2-base --task caption`: `ok: true`, caption `A woman walking her dogs through the woods.`, inference 2,795.7 ms, device cpu.
- `lf_smoke_cpu.log` — stdout of `python tests/lf_client_smoke.py ipc:caption <data-root>/assets/park_dog.jpg` against a freshly started service: `caption.info` ok, 6 models listed (4 stopped/ready + 2 disabled), Florence-2-base `caption`, Florence-2-base `more_detailed`, BLIP-base `caption`, final line `SMOKE PASS`.
- `1503_zCaption_CLI_result.json` and `1503_zCaption_CLI_run.log` — real Pascal CLI demo run (Florence-2-base / caption, 2.96 s inference, wall 2.98 s, 1280x853). The terminal screenshot `demos/screenshots/1503_pascal_cli.jpg` is rendered directly from this log.
- `1504_zCaption_Studio_result.json` and `1504_zCaption_Studio_run.log` — real Studio auto run: caption `A woman walking her dogs through the woods.`, inference 2.73 s, screenshot captured 1280x860 (the PNG was archived only transiently; the committed JPG is in `demos/screenshots/`).
- `1505_zCaption_Compare_result.json` and `1505_zCaption_Compare_run.log` — real Compare auto run: three rows, all `ok: true`:
  - Florence-2-base `caption`: `A woman walking her dogs through the woods.` (2.89 s)
  - Florence-2-base `detailed`: `In this image we can see a woman standing on the ground and holding the belts of the dogs. We can also see some grass, a group of trees and the sky which looks cloudy.` (3.72 s)
  - BLIP-base `caption`: `a woman walking two dogs in a field` (2.73 s)

## models/

- `models_check.log` — output of `python scripts/download_models.py --check --hash` after downloading all six ModelScope model directories: 6/6 complete, 45 files, 0 missing, 0 bad, 11.8 GB total. `config/models.json` contains the per-file SHA-256 values that were checked.

## manifests

- `screenshots_manifest.json` — file names, byte sizes, SHA-256, dimensions (1280x640 CLI, 1280x860 Studio, 1280x860 Compare) and the source run for each shipped screenshot JPG.
- `manifest.json` — byte size and SHA-256 of every evidence file in this folder.

## Sanitization rules applied

- Machine-specific absolute paths are replaced by `<repo>`, `<repo>/Binary` and `<data-root>`.
- No internal host names, account names, CPU/GPU model names, tokens or credentials appear in the logs or JSON files here.
- Captions and timings are copied verbatim from the real runs; nothing was edited or regenerated.

## Reproduce

See `docs/BUILD_AND_RUN.md`. In short: set `CAPTION_LAB_ROOT`, download and verify models, create the Python 3.11 worker environment, run the selftest, start the service, run `tests/lf_client_smoke.py`, build the demos with `scripts/build_pascal_demo.ps1`, then run each demo with the commands in `docs/DEMOS.md`.