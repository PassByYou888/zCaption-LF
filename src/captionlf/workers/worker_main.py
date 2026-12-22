# -*- coding: utf-8 -*-
"""Generic caption model worker: newline-delimited JSON over stdin/stdout.

The service spawns ``python -u -m captionlf.workers.worker_main --model <id>``
in the model's own environment.  Protocol lines go to the original stdout fd;
any other output the model libraries print is redirected to stderr (the
service writes that to logs/worker_<id>.log), so a stray ``print`` can never
corrupt the protocol stream.
"""

from __future__ import annotations

import argparse
import importlib
import json
import os
import sys
import time
import traceback


def _send(stream, obj) -> None:
    stream.write(json.dumps(obj, ensure_ascii=False) + "\n")
    stream.flush()


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="captionlf-worker")
    ap.add_argument("--model", required=True)
    ap.add_argument("--config", default=None)
    args = ap.parse_args(argv)

    # Keep a private handle on the real stdout for protocol lines, then point
    # fd 1 at stderr so prints / tqdm bars from model code land in the log.
    proto_fd = os.dup(1)
    proto_out = os.fdopen(proto_fd, "w", encoding="utf-8", buffering=1)
    try:
        os.dup2(2, 1)
    except Exception:  # noqa: BLE001
        pass
    sys.stdout = sys.stderr

    src = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))), "src")
    if src not in sys.path:
        sys.path.insert(0, src)

    from captionlf import config

    try:
        cfg = config.load_config(args.config)
        spec = (cfg.get("models") or {}).get(args.model)
        if not isinstance(spec, dict):
            raise KeyError("model %s is not in service.json" % args.model)
        adapter_name = spec.get("adapter") or args.model
        _send(proto_out, {"event": "starting", "model": args.model, "adapter": adapter_name})
        mod = importlib.import_module("captionlf.workers." + adapter_name)
        t0 = time.time()
        info = mod.init(spec, cfg) or {}
        info.setdefault("load_s", round(time.time() - t0, 2))
        info.setdefault("adapter", adapter_name)
        _send(proto_out, {"event": "ready", "model": args.model, "info": info})
    except Exception as exc:  # noqa: BLE001
        _send(
            proto_out,
            {
                "event": "failed",
                "model": args.model,
                "error": "%s: %s" % (type(exc).__name__, exc),
                "trace": traceback.format_exc()[-2000:],
            },
        )
        return 1

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        mid = None
        try:
            msg = json.loads(line)
            mid = msg.get("id")
            cmd = msg.get("cmd")
            if cmd == "caption":
                res = mod.caption(msg)
            elif cmd == "info":
                res = mod.info() if hasattr(mod, "info") else info
            elif cmd == "shutdown":
                _send(proto_out, {"id": mid, "ok": True, "data": {"bye": True}})
                break
            else:
                raise ValueError("unknown cmd: %r" % (cmd,))
            _send(proto_out, {"id": mid, "ok": True, "data": res})
        except Exception as exc:  # noqa: BLE001
            _send(
                proto_out,
                {
                    "id": mid,
                    "ok": False,
                    "error": "%s: %s" % (type(exc).__name__, exc),
                    "trace": traceback.format_exc()[-2000:],
                },
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())