# -*- coding: utf-8 -*-
"""OFA-CN caption adapter placeholder.

The ModelScope mirrors ``PassByYou888/ofa-cn-caption-base`` and
``PassByYou888/ofa-cn-caption-large`` are published, but the upstream OFA
runtime (fairseq / timm / opencv toolchain) is not part of the first release
of this project.  Keep the adapter explicit so enabling the entry in
service.json gives a clear error instead of silently doing nothing.
"""

from __future__ import annotations

from typing import Any, Dict


def init(_spec: Dict[str, Any], _cfg: Dict[str, Any]) -> Dict[str, Any]:
    raise RuntimeError(
        "OFA-CN adapter is not available in zCaption-LF 0.1.0: the upstream OFA "
        "runtime dependencies (fairseq/timm/opencv) are not installed in this environment"
    )


def caption(_msg: Dict[str, Any]) -> Dict[str, Any]:
    raise RuntimeError("OFA-CN adapter is not available in zCaption-LF 0.1.0")