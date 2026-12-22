# -*- coding: utf-8 -*-
"""Minimal fairseq compatibility layer for OFA inference on Python 3.11 / torch 2.x.

The upstream OFA repository (Apache-2.0) expects a 2020-era fairseq 0.10
install.  That release cannot be imported on Python 3.11 (mutable dataclass
defaults in ``fairseq.dataclass.configs``, removed hydra APIs, compiled Cython
extensions that are not available on Windows).  For CPU/GPU *inference* OFA
only needs a small subset of fairseq's interfaces: a handful of tensor helpers,
thin module base classes, and the incremental-state mixin.  This module
installs that subset into ``sys.modules['fairseq*']`` before OFA is imported,
so the original OFA modeling code runs unchanged.

Nothing here is copied from fairseq; it is an independent, inference-only
implementation of the public interfaces OFA calls.
"""

from __future__ import annotations

import importlib.util
import math
import os
import sys
import types
import uuid


def _build_modules():  # noqa: C901 - one compact compatibility surface
    import torch
    import torch.nn as nn
    import torch.nn.functional as F

    pkg = types.ModuleType("fairseq")
    pkg.__path__ = []
    pkg.__version__ = "0.10.2+ofa.shim"

    # ------------------------------------------------------------------ utils
    utils = types.ModuleType("fairseq.utils")

    def get_activation_fn(activation):
        if activation == "relu":
            return F.relu
        if activation == "gelu":
            return lambda x: F.gelu(x.float()).type_as(x)
        if activation in ("gelu_fast", "gelu_accurate"):
            return lambda x: (
                0.5
                * x
                * (1 + torch.tanh(math.sqrt(2 / math.pi) * (x + 0.044715 * torch.pow(x, 3))))
            )
        if activation == "tanh":
            return torch.tanh
        if activation == "linear":
            return lambda x: x
        raise RuntimeError("--activation-fn %s not supported" % (activation,))

    def get_available_activation_fns():
        return ["relu", "gelu", "gelu_fast", "gelu_accurate", "tanh", "linear"]

    def new_arange(x, *size):
        if len(size) == 0:
            size = x.size()
        return torch.arange(size[-1], device=x.device).expand(*size).contiguous()

    def fill_with_neg_inf(t):
        return t.float().fill_(float("-inf")).type_as(t)

    def softmax(x, dim, onnx_trace=False):
        return F.softmax(x.float(), dim=dim)

    def log_softmax(x, dim, onnx_trace=False):
        return F.log_softmax(x.float(), dim=dim)

    def item(tensor):
        if hasattr(tensor, "item"):
            return tensor.item()
        if hasattr(tensor, "__getitem__"):
            return tensor[0]
        return tensor

    def eval_str_list(x, type=float):
        if x is None:
            return None
        if isinstance(x, str):
            x = eval(x)  # noqa: S307 - mirrors upstream config parsing
        try:
            return list(map(type, x))
        except TypeError:
            return [type(x)]

    def parse_embedding(embed_path):
        raise NotImplementedError("pretrained embedding loading is not used for caption inference")

    def load_embedding(embed_dict, vocab, embedding):
        raise NotImplementedError("pretrained embedding loading is not used for caption inference")

    for _name, _obj in list(locals().items()):
        if _name in {
            "get_activation_fn",
            "get_available_activation_fns",
            "new_arange",
            "fill_with_neg_inf",
            "softmax",
            "log_softmax",
            "item",
            "eval_str_list",
            "parse_embedding",
            "load_embedding",
        }:
            setattr(utils, _name, _obj)

    # ------------------------------------------------------- incremental state
    inc = types.ModuleType("fairseq.incremental_decoding_utils")

    class FairseqIncrementalState:
        def init_incremental_state(self):
            self._incremental_state_id = str(uuid.uuid4())

        def _get_full_incremental_state_key(self, key):
            if not hasattr(self, "_incremental_state_id"):
                self._incremental_state_id = str(uuid.uuid4())
            return "%s.%s" % (self._incremental_state_id, key)

        def get_incremental_state(self, incremental_state, key):
            full_key = self._get_full_incremental_state_key(key)
            if incremental_state is None or full_key not in incremental_state:
                return None
            return incremental_state[full_key]

        def set_incremental_state(self, incremental_state, key, value):
            if incremental_state is not None:
                incremental_state[self._get_full_incremental_state_key(key)] = value
            return incremental_state

    def with_incremental_state(cls):
        cls.init_incremental_state = FairseqIncrementalState.init_incremental_state
        cls._get_full_incremental_state_key = FairseqIncrementalState._get_full_incremental_state_key
        cls.get_incremental_state = FairseqIncrementalState.get_incremental_state
        cls.set_incremental_state = FairseqIncrementalState.set_incremental_state
        return cls

    inc.FairseqIncrementalState = FairseqIncrementalState
    inc.with_incremental_state = with_incremental_state

    # ------------------------------------------------------------ nn modules
    mods = types.ModuleType("fairseq.modules")
    mods.__path__ = []

    class FairseqDropout(nn.Module):
        def __init__(self, p, module_name=None):
            super().__init__()
            self.p = p
            self.module_name = module_name
            self.apply_during_inference = False

        def forward(self, x, inplace=False):
            if self.p > 0 and (self.training or self.apply_during_inference):
                return F.dropout(x, p=self.p, training=True, inplace=inplace)
            return x

    class LayerNorm(nn.LayerNorm):
        def __init__(self, normalized_shape, eps=1e-5, elementwise_affine=True, export=False):
            super().__init__(normalized_shape, eps=eps, elementwise_affine=elementwise_affine)
            self.export = export

    class LayerDropModuleList(nn.ModuleList):
        def __init__(self, p, modules=None):
            super().__init__(modules or [])
            self.p = p

    class SinusoidalPositionalEmbedding(nn.Embedding):
        def __init__(self, num_embeddings, embedding_dim, padding_idx=None, *args, **kwargs):
            super().__init__(num_embeddings, embedding_dim, padding_idx=padding_idx)

    class AdaptiveSoftmax(nn.Module):
        def __init__(self, *args, **kwargs):
            super().__init__()

    class BaseLayer(nn.Module):
        def __init__(self, args=None):
            super().__init__()
            self.args = args

        def forward(self, x, *args, **kwargs):
            return x

    def GradMultiply(x, scale):
        return x * scale

    def quant_noise(module, p, block_size):
        return module

    def checkpoint_wrapper(module, *args, **kwargs):
        return module

    for _name, _obj in {
        "LayerNorm": LayerNorm,
        "FairseqDropout": FairseqDropout,
        "LayerDropModuleList": LayerDropModuleList,
        "SinusoidalPositionalEmbedding": SinusoidalPositionalEmbedding,
        "AdaptiveSoftmax": AdaptiveSoftmax,
        "BaseLayer": BaseLayer,
        "GradMultiply": GradMultiply,
    }.items():
        setattr(mods, _name, _obj)

    def _submodule(name, **attrs):
        m = types.ModuleType(name)
        for k, v in attrs.items():
            setattr(m, k, v)
        sys.modules[name] = m
        return m

    drop_mod = _submodule("fairseq.modules.fairseq_dropout", FairseqDropout=FairseqDropout)
    quant_mod = _submodule("fairseq.modules.quant_noise", quant_noise=quant_noise)
    ckpt_mod = _submodule("fairseq.modules.checkpoint_activations", checkpoint_wrapper=checkpoint_wrapper)
    tse_mod = _submodule("fairseq.modules.transformer_sentence_encoder", init_bert_params=lambda module: None)
    mods.fairseq_dropout = drop_mod
    mods.quant_noise = quant_mod
    mods.checkpoint_activations = ckpt_mod
    mods.transformer_sentence_encoder = tse_mod

    # ---------------------------------------------------------------- models
    models = types.ModuleType("fairseq.models")
    models.__path__ = []

    class FairseqEncoder(nn.Module):
        def __init__(self, dictionary=None):
            super().__init__()
            self.dictionary = dictionary

    class FairseqDecoder(nn.Module):
        def __init__(self, dictionary=None):
            super().__init__()
            self.dictionary = dictionary

        def get_incremental_states(self):
            return {}

    class FairseqIncrementalDecoder(FairseqDecoder):
        def reorder_incremental_state(self, incremental_state, new_order):
            return incremental_state

    class FairseqModel(nn.Module):
        def __init__(self):
            super().__init__()
            self.encoder = None
            self.decoder = None

    class FairseqEncoderDecoderModel(FairseqModel):
        def __init__(self, encoder, decoder):
            super().__init__()
            self.encoder = encoder
            self.decoder = decoder

        def get_normalized_probs_scriptable(self, net_output, log_probs, sample=None):
            if hasattr(self.decoder, "output_layer"):
                logits = self.decoder.output_layer(net_output[0])
            else:
                logits = net_output[0]
            if log_probs:
                return log_softmax(logits, dim=-1)
            return softmax(logits, dim=-1)

        def upgrade_state_dict_named(self, state_dict, name):
            return state_dict

    def register_model(name):
        def _dec(cls):
            return cls

        return _dec

    def register_model_architecture(model_name, arch_name):
        def _dec(cls):
            return cls

        return _dec

    models.FairseqEncoder = FairseqEncoder
    models.FairseqDecoder = FairseqDecoder
    models.FairseqIncrementalDecoder = FairseqIncrementalDecoder
    models.FairseqModel = FairseqModel
    models.FairseqEncoderDecoderModel = FairseqEncoderDecoderModel
    models.register_model = register_model
    models.register_model_architecture = register_model_architecture

    # ------------------------------------------------------------ distributed
    dist = types.ModuleType("fairseq.distributed")
    dist.fsdp_wrap = lambda module, *args, **kwargs: module
    dist.fsdp_enable_wrap = lambda *args, **kwargs: False
    dist.FullyShardedDataParallel = None

    pkg.utils = utils
    pkg.models = models
    pkg.modules = mods
    pkg.distributed = dist
    pkg.incremental_decoding_utils = inc

    return {
        "fairseq": pkg,
        "fairseq.utils": utils,
        "fairseq.models": models,
        "fairseq.modules": mods,
        "fairseq.distributed": dist,
        "fairseq.incremental_decoding_utils": inc,
        "fairseq.modules.fairseq_dropout": drop_mod,
        "fairseq.modules.quant_noise": quant_mod,
        "fairseq.modules.checkpoint_activations": ckpt_mod,
        "fairseq.modules.transformer_sentence_encoder": tse_mod,
    }


def install_fairseq_shim() -> None:
    """Register the inference-only fairseq subset if fairseq is absent/broken."""
    if getattr(sys.modules.get("fairseq"), "__version__", "") == "0.10.2+ofa.shim":
        return
    if "fairseq" in sys.modules and getattr(sys.modules["fairseq"], "__version__", "") != "0.10.2+ofa.shim":
        raise RuntimeError(
            "a real fairseq package is already imported; the OFA shim must be installed first"
        )
    for name, mod in _build_modules().items():
        sys.modules[name] = mod


def load_ofa_module(repo_dir: str):
    """Import ``models.ofa.ofa`` from the upstream OFA checkout without its heavy __init__."""
    repo_dir = os.path.abspath(repo_dir)
    install_fairseq_shim()
    for pkg_name, rel in (("models", "models"), ("models.ofa", os.path.join("models", "ofa"))):
        if pkg_name not in sys.modules:
            m = types.ModuleType(pkg_name)
            m.__path__ = [os.path.join(repo_dir, rel)]
            sys.modules[pkg_name] = m
    mod_name = "models.ofa.ofa"
    if mod_name in sys.modules:
        return sys.modules[mod_name]
    ofa_py = os.path.join(repo_dir, "models", "ofa", "ofa.py")
    spec = importlib.util.spec_from_file_location(mod_name, ofa_py)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load OFA model module from %s" % ofa_py)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod