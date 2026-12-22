# -*- coding: utf-8 -*-
"""Configuration for the zCaption-LF service.

Everything machine-specific lives in ``config/service.json`` (override with the
``CAPTION_LF_CONFIG`` environment variable or ``--config``).  The repository
root is derived from this file's location, so the tree can be copied to another
machine and only that one JSON file needs editing.
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any, Dict, Optional

# ---------------------------------------------------------------------------
# Fixed identity of the service on the LingoFuse mesh.
# ---------------------------------------------------------------------------
SERVICE_APP_NAME = "Caption"
DEFAULT_ENDPOINT = "ipc:caption"

# API names exposed by the service.  The Pascal client mirrors this list in
# clients/pascal/Caption.Protocol.pas; keep both in step.
API_INFO = "caption.info"
API_HEALTH = "caption.health"
API_LIST_MODELS = "caption.list_models"
API_CAPTION = "caption.caption"
API_PING = "caption.ping"
API_BYE = "caption.bye"
API_SHUTDOWN = "caption.shutdown"

# Task aliases accepted over the wire, mapped to model-specific task names in
# each worker (Florence-2 uses local task tokens; BLIP only supports caption).
TASK_CAPTION = "caption"
TASK_DETAILED = "detailed"
TASK_MORE_DETAILED = "more_detailed"
ALL_TASKS = (TASK_CAPTION, TASK_DETAILED, TASK_MORE_DETAILED)


def repo_root() -> str:
    """Root of the zCaption-LF tree (this file is <root>/src/captionlf/config.py)."""
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def _read_json(path: str) -> Dict[str, Any]:
    try:
        with open(path, "r", encoding="utf-8-sig") as fh:
            data = json.load(fh)
        return data if isinstance(data, dict) else {}
    except Exception:  # noqa: BLE001 - a missing or broken file is reported by caller
        return {}


def config_path(explicit: Optional[str] = None) -> str:
    if explicit:
        return os.path.abspath(explicit)
    env = os.environ.get("CAPTION_LF_CONFIG")
    if env:
        return os.path.abspath(env)
    return os.path.join(repo_root(), "config", "service.json")


def _resolve(path: Optional[str]) -> Optional[str]:
    """Resolve a possibly-relative path against the repository root."""
    if not path:
        return path
    if os.path.isabs(path):
        return os.path.normpath(path)
    return os.path.abspath(os.path.join(repo_root(), path))


def _expand(value: Any, data_root_path: str) -> Any:
    """Expand ``${CAPTION_LAB_ROOT}`` / ``${REPO_ROOT}`` / environment variables."""
    if isinstance(value, str):
        value = value.replace("${CAPTION_LAB_ROOT}", data_root_path)
        value = value.replace("${REPO_ROOT}", repo_root())
        return os.path.expandvars(value)
    if isinstance(value, list):
        return [_expand(v, data_root_path) for v in value]
    if isinstance(value, dict):
        return {k: _expand(v, data_root_path) for k, v in value.items()}
    return value


def load_config(explicit: Optional[str] = None) -> Dict[str, Any]:
    """Load service.json and normalise defaults; relative paths are resolved."""
    path = config_path(explicit)
    cfg = _read_json(path)
    # Data root (models / engine venvs / logs).  Precedence:
    # CAPTION_LAB_ROOT environment variable > "data_root" in service.json >
    # <repo>/data.  service.json spells paths as ${CAPTION_LAB_ROOT}/... so the
    # same file works on any machine or drive letter.
    env_root = os.environ.get("CAPTION_LAB_ROOT")
    if env_root:
        data_root = os.path.abspath(env_root)
    elif cfg.get("data_root"):
        data_root = os.path.abspath(str(cfg["data_root"]))
    else:
        data_root = os.path.join(repo_root(), "data")
    cfg["data_root"] = data_root
    cfg = _expand(cfg, data_root)
    cfg.setdefault("app", SERVICE_APP_NAME)
    cfg.setdefault("endpoint", DEFAULT_ENDPOINT)
    cfg.setdefault("default_model", "florence-2-base")
    cfg.setdefault("worker_start_timeout_s", 300)
    cfg.setdefault("worker_call_timeout_s", 600)
    cfg.setdefault("max_image_bytes", 33554432)
    cfg["config_path"] = path

    if cfg.get("log_dir"):
        cfg["log_dir"] = _resolve(cfg["log_dir"])

    models = cfg.get("models") or {}
    if not isinstance(models, dict):
        models = {}
    for name, spec in models.items():
        if not isinstance(spec, dict):
            continue
        spec.setdefault("id", name)
        for key in ("python", "model_dir", "repo_dir"):
            if spec.get(key):
                spec[key] = _resolve(spec[key])
        aliases = spec.get("aliases") or []
        if isinstance(aliases, str):
            aliases = [aliases]
        spec["aliases"] = [str(a) for a in aliases]
        tasks = spec.get("tasks") or [TASK_CAPTION]
        if isinstance(tasks, str):
            tasks = [tasks]
        spec["tasks"] = [str(t) for t in tasks]
    cfg["models"] = models
    return cfg


def model_aliases(cfg: Dict[str, Any]) -> Dict[str, str]:
    """Map every alias / model id (lower-case) to the canonical model id."""
    out: Dict[str, str] = {}
    for name, spec in (cfg.get("models") or {}).items():
        out[name.lower()] = name
        for alias in spec.get("aliases") or []:
            out[str(alias).lower()] = name
    return out


def lingofuse_source() -> Optional[str]:
    """Directory that holds the ``lingofuse`` package (vendor copy wins)."""
    env = os.environ.get("LF_SRC")
    if env and os.path.isdir(env):
        return os.path.abspath(env)
    vendored = os.path.join(repo_root(), "vendor")
    if os.path.isfile(os.path.join(vendored, "lingofuse", "__init__.py")):
        return vendored
    return None


def ensure_lingofuse_importable() -> str:
    """Put the vendored lingofuse checkout ahead of site-packages."""
    src = lingofuse_source()
    if src:
        while src in sys.path:
            sys.path.remove(src)
        sys.path.insert(0, src)
    import lingofuse  # noqa: WPS433 - imported late: pulls the native DLL

    return os.path.dirname(os.path.abspath(lingofuse.__file__))