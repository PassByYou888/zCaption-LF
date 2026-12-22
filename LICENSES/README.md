# Third-Party License Texts (LICENSES/)

- `zCaption-LF-Apache-2.0.txt`: Apache-2.0 license text for this project's code and documentation (identical to the repository root `LICENSE`).
- `Florence-2-MIT.txt`: MIT license text for Microsoft Florence-2 (https://huggingface.co/microsoft/Florence-2-base-ft ), Copyright (c) Microsoft Corporation.
- `BLIP-BSD-3-Clause.txt`: BSD-3-Clause license text for Salesforce BLIP (https://github.com/salesforce/BLIP ), Copyright (c) 2022 Salesforce.com, Inc.
- `OFA-Apache-2.0.txt`: Apache-2.0 license text for the OFA project (https://github.com/OFA-Sys/OFA ).
- `lingofuse-MIT.txt`: MIT license text for LingoFuse (Python and Pascal bindings).

Model weights and LingoFuse native DLLs are not distributed in the Git repository. Models are downloaded from ModelScope `PassByYou888/*` repositories by `download_models.py`; DLLs are copied by `scripts/fetch_runtime.ps1` from a local LingoFuse distribution. See `THIRD_PARTY_NOTICES.md` for details.