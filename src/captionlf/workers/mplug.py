# -*- coding: utf-8 -*-
"""mPLUG Chinese image-captioning adapter (damo/mplug_image-captioning_coco_base_zh).

Runs in the dedicated mPLUG virtual environment (torch + torchvision +
transformers + modelscope).  The ModelScope mPLUG implementation
(``MPlugForAllTasks``) loads the local ModelScope-format checkpoint directly;
the model stays resident between calls.  Only task=caption is supported.
"""

from __future__ import annotations

import os
import re
import time
from typing import Any, Dict

_MODEL = None
_TOKENIZER = None
_TRANSFORM = None
_DEVICE = "cpu"
_MAX_LENGTH = 35
_BEAM_SIZE = 5
_CJK_SPACE_RE = re.compile(
    r"(?<=[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef])\s+(?=[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef])"
)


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
    global _MODEL, _TOKENIZER, _TRANSFORM, _DEVICE, _MAX_LENGTH, _BEAM_SIZE
    import yaml
    from PIL import Image
    from torchvision import transforms
    from transformers import BertTokenizer
    from modelscope.models.multi_modal.mplug_for_all_tasks import MPlugForAllTasks

    model_dir = spec["model_dir"]
    if not os.path.isdir(model_dir):
        raise RuntimeError("mPLUG model_dir not found: %s" % model_dir)
    cfg_path = os.path.join(model_dir, "config.yaml")
    if not os.path.isfile(cfg_path):
        raise RuntimeError("mPLUG config.yaml not found: %s" % cfg_path)
    with open(cfg_path, "r", encoding="utf-8") as fh:
        model_cfg = yaml.safe_load(fh) or {}
    image_res = int(model_cfg.get("image_res") or 384)
    _MAX_LENGTH = int(model_cfg.get("max_length") or 35)
    _BEAM_SIZE = int(model_cfg.get("beam_size") or 5)

    _DEVICE = _select_device(spec)
    _TOKENIZER = BertTokenizer(vocab_file=os.path.join(model_dir, "vocab.txt"), do_lower_case=True)
    _TRANSFORM = transforms.Compose(
        [
            transforms.Resize((image_res, image_res), interpolation=transforms.InterpolationMode.BICUBIC),
            transforms.ToTensor(),
            transforms.Normalize(
                mean=(0.48145466, 0.4578275, 0.40821073),
                std=(0.26862954, 0.26130258, 0.27577711),
            ),
        ]
    )
    wrapper = MPlugForAllTasks(model_dir)
    model = wrapper.model
    model.to(_DEVICE)
    model.eval()
    _MODEL = wrapper
    n_params = sum(p.numel() for p in model.parameters())
    return {
        "device": _DEVICE,
        "dtype": "float32",
        "params": int(n_params),
        "model": type(model).__name__,
        "tokenizer": type(_TOKENIZER).__name__,
        "image_res": image_res,
        "max_length": _MAX_LENGTH,
        "beam_size": _BEAM_SIZE,
    }


def _load_image(path: str):
    from PIL import Image, ImageOps

    img = Image.open(path)
    img = ImageOps.exif_transpose(img)
    return img.convert("RGB")


def caption(msg: Dict[str, Any]) -> Dict[str, Any]:
    import torch

    if _MODEL is None or _TOKENIZER is None or _TRANSFORM is None:
        raise RuntimeError("mPLUG worker is not initialised")
    task = str(msg.get("task") or "caption").strip().lower()
    if task != "caption":
        raise ValueError("mPLUG supports only task=caption (got %r)" % task)
    image_path = str(msg["image"])

    img = _load_image(image_path)
    patch = _TRANSFORM(img).unsqueeze(0).to(_DEVICE)
    question = _TOKENIZER(
        "",
        padding="max_length",
        truncation=True,
        max_length=25,
        return_tensors="pt",
    )
    question = {k: v.to(_DEVICE) for k, v in question.items()}
    t0 = time.perf_counter()
    with torch.inference_mode():
        output = _MODEL.model(patch, question, train=False)
        topk_ids, _ = output
        text = _MODEL.tokenizer.decode(topk_ids[0][0], skip_special_tokens=True)
    text = _CJK_SPACE_RE.sub("", text)
    text = " ".join(text.split()).strip()
    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 1)
    return {
        "caption": text,
        "elapsed_ms": elapsed_ms,
        "image_width": img.width,
        "image_height": img.height,
        "max_length": _MAX_LENGTH,
        "beam_size": _BEAM_SIZE,
        "language": "zh",
        "device": _DEVICE,
    }