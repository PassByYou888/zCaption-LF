# -*- coding: utf-8 -*-
"""BLIP image-captioning adapter (Salesforce/blip-image-captioning-base/large).

Runs in the PyTorch engine virtual environment (torch + transformers).  The
model stays resident between calls; only the ``caption`` task is supported.
"""

from __future__ import annotations

import time
from typing import Any, Dict

_MODEL = None
_PROC = None
_DEVICE = "cpu"


def _select_device(spec: Dict[str, Any]) -> str:
    import torch

    want = str(spec.get("device") or "auto").strip().lower()
    if want.startswith("cuda"):
        if not torch.cuda.is_available():
            raise RuntimeError("device=%s requested but CUDA is not available in this worker" % want)
        return want
    if want == "auto":
        return "cuda:0" if torch.cuda.is_available() else "cpu"
    return "cpu"


def init(spec: Dict[str, Any], _cfg: Dict[str, Any]) -> Dict[str, Any]:
    global _MODEL, _PROC, _DEVICE
    import torch
    from transformers import BlipProcessor, BlipForConditionalGeneration

    model_dir = spec["model_dir"]
    _DEVICE = _select_device(spec)
    _PROC = BlipProcessor.from_pretrained(model_dir, local_files_only=True)
    _MODEL = BlipForConditionalGeneration.from_pretrained(
        model_dir,
        local_files_only=True,
        torch_dtype=torch.float32,
    )
    _MODEL.to(_DEVICE)
    _MODEL.eval()
    n_params = sum(p.numel() for p in _MODEL.parameters())
    return {
        "device": _DEVICE,
        "dtype": "float32",
        "params": int(n_params),
        "processor": type(_PROC).__name__,
        "model": type(_MODEL).__name__,
    }


def _load_image(path: str):
    from PIL import Image, ImageOps

    img = Image.open(path)
    img = ImageOps.exif_transpose(img)
    return img.convert("RGB")


def caption(msg: Dict[str, Any]) -> Dict[str, Any]:
    import torch

    if _MODEL is None or _PROC is None:
        raise RuntimeError("BLIP worker is not initialised")
    task = str(msg.get("task") or "caption").strip().lower()
    if task != "caption":
        raise ValueError("BLIP supports only task=caption (got %r)" % task)
    max_new = int(msg.get("max_new_tokens") or 40)
    prompt = str(msg.get("prompt") or "").strip()
    image_path = str(msg["image"])

    img = _load_image(image_path)
    if prompt:
        inputs = _PROC(img, prompt, return_tensors="pt")
    else:
        inputs = _PROC(img, return_tensors="pt")
    inputs = {k: (v.to(_DEVICE) if hasattr(v, "to") else v) for k, v in inputs.items()}
    t0 = time.perf_counter()
    with torch.inference_mode():
        ids = _MODEL.generate(
            **inputs,
            max_new_tokens=max_new,
            num_beams=int(msg.get("num_beams") or 3),
            do_sample=False,
        )
    text = _PROC.decode(ids[0], skip_special_tokens=True).strip()
    caption_text = " ".join(text.split())
    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 1)
    return {
        "caption": caption_text,
        "elapsed_ms": elapsed_ms,
        "image_width": img.width,
        "image_height": img.height,
        "max_new_tokens": max_new,
        "device": _DEVICE,
    }