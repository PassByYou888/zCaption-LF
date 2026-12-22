# -*- coding: utf-8 -*-
"""Florence-2 adapter (microsoft/Florence-2-base-ft / large-ft).

Runs in the PyTorch engine virtual environment (torch + transformers 4.46.x
where the official model-repo remote code is supported).  The model stays
resident between calls; one caption request is served at a time because the
worker protocol is single-flight and the service serialises per worker.
"""

from __future__ import annotations

import json
import os
import time
from typing import Any, Dict

_MODEL = None
_PROC = None
_DEVICE = "cpu"
_DTYPE = None

TASK_TOKENS = {
    "caption": "<CAPTION>",
    "detailed": "<DETAILED_CAPTION>",
    "more_detailed": "<MORE_DETAILED_CAPTION>",
}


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
    global _MODEL, _PROC, _DEVICE, _DTYPE
    import torch
    from transformers import AutoProcessor, AutoModelForCausalLM

    model_dir = spec["model_dir"]
    _DEVICE = _select_device(spec)
    dtype_name = str(spec.get("dtype") or "float32").strip().lower()
    _DTYPE = torch.float16 if dtype_name in ("float16", "fp16", "half") else torch.float32
    if _DEVICE == "cpu":
        _DTYPE = torch.float32

    _PROC = AutoProcessor.from_pretrained(model_dir, trust_remote_code=True, local_files_only=True)
    _MODEL = AutoModelForCausalLM.from_pretrained(
        model_dir,
        trust_remote_code=True,
        local_files_only=True,
        torch_dtype=_DTYPE,
    )
    _MODEL.to(_DEVICE)
    _MODEL.eval()
    n_params = sum(p.numel() for p in _MODEL.parameters())
    return {
        "device": _DEVICE,
        "dtype": str(dtype_name),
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
        raise RuntimeError("Florence-2 worker is not initialised")
    task = str(msg.get("task") or "caption").strip().lower()
    task_token = TASK_TOKENS.get(task)
    if task_token is None:
        raise ValueError("Florence-2 task must be one of %s" % ", ".join(sorted(TASK_TOKENS)))
    max_new = int(msg.get("max_new_tokens") or 64)
    image_path = str(msg["image"])

    img = _load_image(image_path)
    t0 = time.perf_counter()
    inputs = _PROC(text=task_token, images=img, return_tensors="pt")
    input_ids = inputs["input_ids"].to(_DEVICE)
    pixel_values = inputs["pixel_values"].to(_DEVICE, dtype=_DTYPE)
    with torch.inference_mode():
        generated = _MODEL.generate(
            input_ids=input_ids,
            pixel_values=pixel_values,
            max_new_tokens=max_new,
            num_beams=int(msg.get("num_beams") or 3),
            do_sample=False,
        )
    text = _PROC.batch_decode(generated, skip_special_tokens=False)[0]
    parsed = _PROC.post_process_generation(text, task=task_token, image_size=(img.width, img.height))
    caption_text = parsed.get(task_token) if isinstance(parsed, dict) else parsed
    if not isinstance(caption_text, str):
        caption_text = str(caption_text)
    caption_text = " ".join(caption_text.replace("<s>", "").replace("</s>", "").replace("<pad>", " ").split())
    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 1)
    return {
        "caption": caption_text,
        "elapsed_ms": elapsed_ms,
        "image_width": img.width,
        "image_height": img.height,
        "max_new_tokens": max_new,
        "device": _DEVICE,
    }