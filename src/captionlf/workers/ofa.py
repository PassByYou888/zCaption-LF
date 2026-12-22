# -*- coding: utf-8 -*-
"""OFA-CN Chinese image-captioning adapter (caption_cn_base.pt / caption_cn_large.pt).

Runs in the dedicated OFA virtual environment (torch + torchvision + timm +
transformers).  The upstream OFA modeling code is loaded straight from
``repo_dir`` (default ``$CAPTION_LAB_ROOT/repos/OFA``) on top of the small
inference-only fairseq compatibility layer in ``_ofa_compat.py``.

Decoding follows the official ``run_scripts/caption/generate_caption_cn.sh``
recipe: BERT-CN prompt "图片描述了什么内容?", 480x480 BICUBIC/0.5-normalized
input, beam search with no-repeat-3-gram and length-normalized hypothesis
selection.  The model stays resident between calls; only task=caption is
supported.
"""

from __future__ import annotations

import os
import re
import time
from typing import Any, Dict, List, Tuple

_MODEL = None
_TOKENIZER = None
_ARGS = None
_DEVICE = "cpu"
_BOS = 0
_EOS = 2
_DICT_OFFSET = 4  # fairseq Dictionary prepends <s>, <pad>, </s>, <unk>
_TEXT_VOCAB = 0
_PROMPT = "图片描述了什么内容?"
_CJK_SPACE_RE = re.compile(
    r"(?<=[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef])\s+(?=[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef])"
)


class _DictStub:
    def __init__(self, vocab_size: int):
        self._vocab_size = vocab_size

    def __len__(self) -> int:
        return self._vocab_size

    def pad(self) -> int:
        return 1

    def bos(self) -> int:
        return _BOS

    def eos(self) -> int:
        return _EOS

    def unk(self) -> int:
        return 3


class _TaskStub:
    def __init__(self, vocab_size: int):
        self.source_dictionary = _DictStub(vocab_size)
        self.target_dictionary = self.source_dictionary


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


def _align_buffers(model, state_dict: Dict[str, Any]) -> None:
    """Align shape-changed non-parametric buffers with the checkpoint.

    caption_cn_base.pt was saved by a slightly earlier OFA revision whose
    decoder.image_position_idx buffer has 1025 entries instead of 1026.  The
    buffer is a deterministic constant for code-mask tasks and is unused for
    caption decoding, but strict loading still checks its shape.
    """
    for name, buf in list(model.named_buffers()):
        ck = state_dict.get(name)
        if ck is not None and hasattr(ck, "shape") and tuple(ck.shape) != tuple(buf.shape):
            parts = name.split(".")
            owner = model
            for part in parts[:-1]:
                owner = getattr(owner, part)
            setattr(owner, parts[-1], ck)


def init(spec: Dict[str, Any], _cfg: Dict[str, Any]) -> Dict[str, Any]:
    global _MODEL, _TOKENIZER, _ARGS, _DEVICE, _TEXT_VOCAB
    import torch
    from PIL import Image  # noqa: F401 - ensure Pillow is present
    from transformers import BertTokenizer

    from ._ofa_compat import load_ofa_module

    model_dir = spec["model_dir"]
    repo_dir = spec.get("repo_dir") or os.path.join(os.environ.get("CAPTION_LAB_ROOT", ""), "repos", "OFA")
    if not os.path.isdir(repo_dir):
        raise RuntimeError("OFA upstream repo_dir not found: %s" % repo_dir)
    vocab_file = os.path.join(model_dir, "BERT_CN_dict", "vocab.txt")
    if not os.path.isfile(vocab_file):
        raise RuntimeError("OFA BERT-CN vocab.txt not found: %s" % vocab_file)
    ckpt_name = "caption_cn_large.pt" if "large" in os.path.basename(os.path.normpath(model_dir)).lower() else "caption_cn_base.pt"
    ckpt_path = os.path.join(model_dir, ckpt_name)
    if not os.path.isfile(ckpt_path):
        raise RuntimeError("OFA checkpoint not found: %s" % ckpt_path)

    _DEVICE = _select_device(spec)
    ofa_mod = load_ofa_module(repo_dir)

    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    ckpt_cfg = ck.get("cfg") or {}
    args = ckpt_cfg.get("model")
    if args is None:
        raise RuntimeError("OFA checkpoint has no cfg.model architecture: %s" % ckpt_path)
    state_dict = ck["model"]
    model = ofa_mod.OFAModel.build_model(args, _TaskStub(int(args.vocab_size)))
    _align_buffers(model, state_dict)
    model.load_state_dict(state_dict, strict=True)
    del ck, state_dict
    model.to(_DEVICE)
    model.eval()

    tokenizer = BertTokenizer(vocab_file=vocab_file, do_lower_case=True)
    _MODEL = model
    _TOKENIZER = tokenizer
    _ARGS = args
    _TEXT_VOCAB = len(tokenizer)
    # Upstream CaptionDataset hardcodes this prompt for BertBPE (Chinese);
    # the stale cfg.task.prompt stored in the checkpoint is not what eval used.
    _PROMPT = "图片描述了什么内容?"
    n_params = sum(p.numel() for p in model.parameters())
    return {
        "device": _DEVICE,
        "dtype": "float32",
        "params": int(n_params),
        "model": type(model).__name__,
        "tokenizer": type(tokenizer).__name__,
        "prompt": _PROMPT,
        "vocab_size": int(args.vocab_size),
        "repo_dir": os.path.abspath(repo_dir),
    }


def _load_image(path: str):
    from PIL import Image, ImageOps

    img = Image.open(path)
    img = ImageOps.exif_transpose(img)
    return img.convert("RGB")


def _preprocess(img):
    import torch
    from torchvision import transforms

    size = int(getattr(_ARGS, "patch_image_size", 480) or 480)
    imagenet = bool(getattr(_ARGS, "imagenet_default_mean_and_std", False))
    if imagenet:
        mean = [0.485, 0.456, 0.406]
        std = [0.229, 0.224, 0.225]
    else:
        mean = [0.5, 0.5, 0.5]
        std = [0.5, 0.5, 0.5]
    tf = transforms.Compose(
        [
            transforms.Resize((size, size), interpolation=transforms.InterpolationMode.BICUBIC),
            transforms.ToTensor(),
            transforms.Normalize(mean=mean, std=std),
        ]
    )
    return tf(img).unsqueeze(0)


def _encode_prompt():
    import torch

    max_len = int(getattr(_ARGS, "max_src_length", 80) or 80)
    ids = _TOKENIZER.encode(_PROMPT, add_special_tokens=False)
    ids = [_DICT_OFFSET + int(i) for i in ids][: max(1, max_len - 2)]
    return torch.tensor([[_BOS] + ids + [_EOS]], dtype=torch.long)


def _banned_ngrams(seq: List[int], n: int) -> List[int]:
    if n <= 0 or len(seq) < n:
        return []
    prefix = tuple(seq[-(n - 1):])
    out = []
    for i in range(len(seq) - n + 1):
        if tuple(seq[i: i + n - 1]) == prefix:
            out.append(seq[i + n - 1])
    return list(dict.fromkeys(out))


def _expand_encoder_out(enc: Dict[str, Any], batch: int) -> Dict[str, Any]:
    if batch == 1:
        return enc
    out = {}
    for key, value in enc.items():
        if isinstance(value, (list, tuple)):
            if key == "encoder_out":
                out[key] = [t.repeat(1, batch, 1) for t in value]
            elif key == "position_embeddings":
                out[key] = [t.repeat(batch, 1, 1) for t in value]
            else:
                out[key] = [t.repeat(batch, 1) if t.dim() == 2 else t for t in value]
        else:
            out[key] = value
    return out


def _beam_search(enc, max_new_tokens: int, num_beams: int, no_repeat_ngram: int, lenpen: float) -> List[int]:
    import torch

    beam = max(1, int(num_beams))
    seqs: List[List[int]] = [[_BOS]]
    scores: List[float] = [0.0]
    finished: List[Tuple[float, List[int]]] = []
    enc_cache: Dict[int, Any] = {1: enc}

    for _step in range(max_new_tokens):
        batch = len(seqs)
        if batch not in enc_cache:
            enc_cache[batch] = _expand_encoder_out(enc, batch)
        prev = torch.tensor(seqs, dtype=torch.long, device=_DEVICE)
        logits, _extra = _MODEL.decoder(prev, encoder_out=enc_cache[batch])
        logp = torch.log_softmax(logits[:, -1, :].float(), dim=-1)
        cands: List[Tuple[float, List[int]]] = []
        for bi, seq in enumerate(seqs):
            row = logp[bi].clone()
            banned = _banned_ngrams(seq, no_repeat_ngram)
            if banned:
                row[banned] = -1e9
            topk = min(2 * beam, row.numel())
            values, indices = torch.topk(row, k=topk)
            for val, tid in zip(values.tolist(), indices.tolist()):
                score = scores[bi] + float(val)
                if tid == _EOS:
                    finished.append((score, seq + [_EOS]))
                else:
                    cands.append((score, seq + [tid]))
        if not cands:
            break
        cands.sort(key=lambda x: -x[0])
        seqs = [c[1] for c in cands[:beam]]
        scores = [c[0] for c in cands[:beam]]
        if len(finished) >= beam and max(f[0] for f in finished) > scores[0] + 2.0:
            break

    pool = finished or list(zip(scores, seqs))
    pool.sort(key=lambda x: -(x[0] / (max(1, len(x[1]) - 1) ** lenpen)))
    return pool[0][1]


def _decode_ids(ids: List[int]) -> str:
    tokens = []
    upper = _DICT_OFFSET + _TEXT_VOCAB
    special = set(getattr(_TOKENIZER, "all_special_tokens", []) or [])
    for tid in ids:
        if tid == _EOS:
            break
        if not (_DICT_OFFSET <= tid < upper):
            continue
        token = _TOKENIZER.convert_ids_to_tokens(tid - _DICT_OFFSET)
        if token in special:
            continue
        tokens.append(token)
    text = _TOKENIZER.convert_tokens_to_string(tokens)
    text = _TOKENIZER.clean_up_tokenization(text)
    text = _CJK_SPACE_RE.sub("", text)
    return " ".join(text.split()).strip()


def caption(msg: Dict[str, Any]) -> Dict[str, Any]:
    import torch

    if _MODEL is None or _TOKENIZER is None:
        raise RuntimeError("OFA worker is not initialised")
    task = str(msg.get("task") or "caption").strip().lower()
    if task != "caption":
        raise ValueError("OFA-CN supports only task=caption (got %r)" % task)
    max_new = int(msg.get("max_new_tokens") or 40)
    max_new = max(1, min(max_new, 160))
    num_beams = int(msg.get("num_beams") or 8)
    num_beams = max(1, min(num_beams, 12))
    no_repeat = int(msg.get("no_repeat_ngram_size") or 3)
    lenpen = float(msg.get("length_penalty") or 1.0)
    image_path = str(msg["image"])

    img = _load_image(image_path)
    patch = _preprocess(img).to(_DEVICE)
    patch_mask = torch.tensor([True], device=_DEVICE)
    src = _encode_prompt().to(_DEVICE)
    src_lengths = torch.tensor([src.size(1)], dtype=torch.long, device=_DEVICE)

    t0 = time.perf_counter()
    with torch.inference_mode():
        enc = _MODEL.encoder(src, src_lengths=src_lengths, patch_images=patch, patch_masks=patch_mask)
        ids = _beam_search(enc, max_new, num_beams, no_repeat, lenpen)
    text = _decode_ids(ids)
    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 1)
    return {
        "caption": text,
        "elapsed_ms": elapsed_ms,
        "image_width": img.width,
        "image_height": img.height,
        "max_new_tokens": max_new,
        "num_beams": num_beams,
        "language": "zh",
        "device": _DEVICE,
    }