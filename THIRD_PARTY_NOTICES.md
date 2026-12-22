# Third-Party Notices

Original code and documentation in zCaption-LF (`caption_lf_service.py`, `src/captionlf/`, the `Caption.*.pas` client units, the Pascal demos under `demos/`, `scripts/`, `docs/` and the model manifest/downloader) are released under Apache-2.0; see `LICENSE`. The service/client skeleton follows the conventions of the author's earlier zTTS / TTS-LF projects; the Pascal client and demo kit were adapted from those projects for image captioning.

## 1. Third-party source included in the repository

- **LingoFuse Python binding `vendor/lingofuse/`**: from the LingoFuse project, MIT license, Copyright (c) 2026 Lao Zhang. Only Python source is included so the service process can call the LingoFuse native runtime. Unmodified; full license text in `LICENSES/lingofuse-MIT.txt`.
- **LingoFuse Pascal bindings `clients/pascal/lf/lingofuse_import.pas` and `clients/pascal/lf/lingofuse_helper.pas`** (also copied to `demos/common/`): same MIT license and origin as above. Unmodified; full license text in `LICENSES/lingofuse-MIT.txt`.
- **Demo photos `demos/assets/park_dog.jpg` and `demos/assets/small_dog.jpg`**: real photographs from Pexels under the Pexels License (free to use). Credits: Blue Bird (photo 7210524) and Anastasiya Badun (photo 18423161). They are not AI-generated images.

## 2. Model weights (not distributed in this repository)

Model weights are downloaded from seven public ModelScope mirror repositories owned by PassByYou888; the repositories add no new copyright over the upstream weights.

- **Florence-2-base-ft and Florence-2-large-ft**: upstream `microsoft/Florence-2-base-ft` and `microsoft/Florence-2-large-ft` (Hugging Face), MIT, Copyright (c) Microsoft Corporation. Full license text: `LICENSES/Florence-2-MIT.txt`. The repositories include upstream remote code (`modeling_florence2.py`, `processing_florence2.py`, configuration files) under the same MIT license.
- **BLIP image captioning base and large**: upstream `Salesforce/blip-image-captioning-base` and `Salesforce/blip-image-captioning-large`, BSD-3-Clause, Copyright (c) 2022 Salesforce.com, Inc. Full license text: `LICENSES/BLIP-BSD-3-Clause.txt` (the `LICENSE.txt` file mirrored in the base repository).
- **OFA-CN caption base and large**: upstream `OFA-Sys/OFA` (Apache-2.0) and its Chinese caption checkpoints `caption_cn_base.pt` / `caption_cn_large.pt`. Full license text: `LICENSES/OFA-Apache-2.0.txt`. Runtime support is enabled in 0.2.0: the upstream OFA source tree is cloned by the user into `${CAPTION_LAB_ROOT}/repos/OFA` (not distributed in this repository), and `src/captionlf/workers/_ofa_compat.py` is original, inference-only compatibility code written for this project that provides the small subset of fairseq interfaces OFA captioning calls (no fairseq source is copied).
- **mPLUG Chinese base**: upstream `damo/mplug_image-captioning_coco_base_zh`, Apache-2.0. Full license text: `LICENSES/mPLUG-Apache-2.0.txt`. Runtime uses the ModelScope `MPlugForAllTasks` implementation installed from official packages, not bundled here.
- **Default download source**: ModelScope repositories `PassByYou888/Florence-2-base-ft`, `PassByYou888/Florence-2-large-ft`, `PassByYou888/blip-image-captioning-base`, `PassByYou888/blip-image-captioning-large`, `PassByYou888/ofa-cn-caption-base`, `PassByYou888/ofa-cn-caption-large`, `PassByYou888/mplug-image-captioning-coco-base-zh`. `config/models.json` records the byte size and SHA-256 of every file. Redistributions of the weights must retain upstream license files and attribution.

## 3. Binaries and runtime not distributed in the repository

- **LingoFuse native runtime**: `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`. `scripts/fetch_runtime.ps1 -Source <dir>` copies them from a local LingoFuse distribution; they are not committed to Git. LingoFuse is MIT; mimalloc is MIT (https://github.com/microsoft/mimalloc).
- **Python worker dependencies**: PyTorch 2.16.0 and torchvision 0.29.2 (BSD-3-Clause, https://github.com/pytorch/pytorch), Transformers 4.46.3 (Apache-2.0, https://github.com/huggingface/transformers), timm 1.0.32 (Apache-2.0), einops 0.8.2 (MIT), Pillow (HPND), numpy (BSD-3-Clause) and their transitive packages listed in `requirements/worker-caption-py311.txt` (Florence-2 / BLIP), `requirements/worker-ofa-py311.txt` (OFA-CN) and `requirements/worker-mplug-py311.txt` (mPLUG; ModelScope 1.40.3, open_clip_torch 4.3.0, OpenCV headless 5.1.0, librosa 0.10.1). Users install them from official distributions; this repository does not bundle them.
- **Pascal toolchain**: Lazarus and Free Pascal Compiler (GPL/LGPL with linking exception) are not distributed here. The Z core library units referenced through the compiler configuration are not redistributed here either.
- **Downloader**: `download_models.py`, `scripts/download_models.py` and the model manifest use only the Python standard library.

## 4. Notes

- If you use the models or their mirrors in a commercial product, review the upstream MIT (Florence-2), BSD-3-Clause (BLIP), Apache-2.0 (OFA, mPLUG) and Pexels License (demo photos) obligations. Attribution requirements are satisfied by retaining `LICENSES/` and this notice.
- The Pexels photos are included to keep demos self-contained; they may be replaced with your own images.