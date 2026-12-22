# Platform Compatibility

Verified in release 0.1.0:

- **Operating system**: Windows x64 (Windows 10/11 family, PowerShell 7 and Windows PowerShell 5.1 for the helper scripts).
- **Control process**: Python 3.10+ standard-library runtime (host Python 3.13 used in verification).
- **Worker**: Python 3.11.x with PyTorch 2.16.0 CPU wheels, torchvision 0.29.2, Transformers 4.46.3, timm 1.0.32, einops 0.8.2, Pillow 13.0.0.
- **Models**: `florence-2-base` (`caption`, `detailed`, `more_detailed`), `blip-base` (`caption`) verified end to end with real photos on CPU; `florence-2-large` and `blip-large` are enabled in config with weights downloaded and SHA-256 verified but their cold-load inference was not re-benchmarked in this release; `ofa-cn-base` and `ofa-cn-large` are disabled (weights staged only).
- **Pascal**: FPC 3.2.2 x86-64 through Lazarus `lazbuild`; three demos built and linked (CLI, Studio, Compare).
- **Runtime DLLs**: LingoFuse 64-bit Windows runtime as a matched four-DLL set.
- **Protocol**: LingoFuse protocol v1 JSON envelope; `caption.*` methods listed in `docs/API.md`.

Not verified in 0.1.0 (honest gaps):

- GPU (CUDA) inference. `service.json` entries accept `device: "cuda"` and `dtype: "float16"`, but no CUDA machine was used for the release evidence. CPU is the only claimed configuration.
- Linux or macOS. The Python library code is largely portable, but LingoFuse DLL loading, `scripts/*.ps1`, `Binary/*.dll` placement and the Pascal demos target Windows only.
- Delphi compilation of the client units (FPC only was checked).
- Chinese caption output through OFA-CN (runtime dependency fairseq/timm/opencv not installed).
- `florence-2-large` and `blip-large` cold-start timing; both are present, downloadable and reported as `stopped` until first use.
- Multi-image batch calls; the API captions one image per request.

Test matrix:

- `caption.info`, `caption.list_models`, `caption.caption`, `caption.bye`, `caption.ping`, `caption.health` — exercised through the Pascal client or the Python smoke test.
- `caption.shutdown` — exercised through the Python smoke test with `--shutdown-server`; the Pascal `Shutdown` method is implemented and ignores the post-exit transport error.
- Error paths — `IMAGE_NOT_FOUND` (CLI diagnostic run), `MODEL_DISABLED` and `UNSUPPORTED_TASK` (covered by handler logic and documented in `docs/API.md`; not all were re-run as screenshot evidence).