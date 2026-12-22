# Platform Compatibility

Verified in release 0.2.0:

- **Operating system**: Windows x64 (Windows 10/11 family, PowerShell 7 and Windows PowerShell 5.1 for the helper scripts).
- **Control process**: Python 3.10+ standard-library runtime (host Python 3.13 used in verification).
- **Worker**: Python 3.11.x with PyTorch 2.16.0 CPU wheels, torchvision 0.29.2, Transformers 4.46.3, timm 1.0.32, einops 0.8.2, Pillow 13.0.0. Florence-2 and BLIP use `envs/florence` (`requirements/worker-caption-py311.txt`); OFA-CN uses `envs/ofa` (`requirements/worker-ofa-py311.txt`) with upstream OFA source at `repos/OFA` and the built-in inference-only fairseq compatibility layer; mPLUG uses `envs/mplug` (`requirements/worker-mplug-py311.txt`) with ModelScope 1.40.3.
- **Models**: all seven enabled models verified end to end with real photos on CPU through the LingoFuse service (`tests/all_models_smoke.py`, 18/18 PASS): `florence-2-base` (`caption`, `detailed`, `more_detailed`), `florence-2-large` (`caption`, `detailed`, `more_detailed`), `blip-base` (`caption`), `blip-large` (`caption`), `ofa-cn-base` (Chinese `caption`), `ofa-cn-large` (Chinese `caption`), `mplug-cn-base` (Chinese `caption`). English examples: `A woman walking her dogs through the woods.` / `a woman walking two dogs in a field`; Chinese examples: `带着狗狗去旅行` (OFA-CN-base) / `美丽的女人和她的狗` (OFA-CN-large) / `一个穿着黑色衬衫和牛仔裤的女人带着两只狗在树林里散步` (mPLUG).
- **Pascal**: FPC 3.2.2 x86-64 through Lazarus `lazbuild`; three demos built and linked (CLI, Studio, Compare). Studio shows the three model chips (Florence-2-base, BLIP-base, OFA-CN-base); Chinese runs through CLI and Studio are screenshot-verified.
- **Runtime DLLs**: LingoFuse 64-bit Windows runtime as a matched four-DLL set.
- **Protocol**: LingoFuse protocol v1 JSON envelope; `caption.*` methods listed in `docs/API.md`.

Not verified in 0.2.0 (honest gaps):

- GPU (CUDA) inference. `service.json` entries accept `device: "cuda"` and `dtype: "float16"`, but no CUDA machine was used for the release evidence. CPU is the only claimed configuration.
- Linux or macOS. The Python library code is largely portable, but LingoFuse DLL loading, `scripts/*.ps1`, `Binary/*.dll` placement and the Pascal demos target Windows only.
- Delphi compilation of the client units (FPC only was checked).
- Multi-image batch calls; the API captions one image per request.

Test matrix:

- `caption.info`, `caption.list_models`, `caption.caption`, `caption.bye`, `caption.ping`, `caption.health` — exercised through the Pascal client or the Python smoke test.
- `caption.shutdown` — exercised through the Python smoke test with `--shutdown-server`; the Pascal `Shutdown` method is implemented and ignores the post-exit transport error.
- Error paths — `IMAGE_NOT_FOUND` and `UNSUPPORTED_TASK` (covered by handler logic and documented in `docs/API.md`); `MODEL_DISABLED` applies only to custom configurations with `enabled: false` (no model is disabled in the shipped 0.2.0 config).
- OFA-CN and mPLUG `detailed` / `more_detailed` tasks and training/fine-tuning (the adapters support `caption` inference only).