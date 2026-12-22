# -*- coding: utf-8 -*-
"""Command line entry point for the zCaption-LF service (App "Caption", endpoint ipc:caption).

    python caption_lf_service.py                 # bind ipc:caption and serve until caption.shutdown
    python caption_lf_service.py --endpoint ipc:caption_dev
    python caption_lf_service.py --info          # print service info JSON and exit
    python caption_lf_service.py --models        # print model table JSON and exit
    python caption_lf_service.py --selftest --image photo.jpg [--model blip-base]
"""

from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
if SRC not in sys.path:
    sys.path.insert(0, SRC)

DEPLOY = os.path.join(HERE, "deploy")
if os.name == "nt":
    # LingoFuse64.dll / z_ipc_64.dll live in deploy\; add it to the DLL search path.
    try:
        os.add_dll_directory(DEPLOY)
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = DEPLOY + os.pathsep + os.environ.get("PATH", "")


class _Tee:
    def __init__(self, path):
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        self._fh = open(path, "a", encoding="utf-8", buffering=1)
        self._lock = __import__("threading").Lock()

    def log(self, msg):
        import time

        line = "%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
        with self._lock:
            try:
                print(msg, flush=True)
            except Exception:  # noqa: BLE001
                pass
            try:
                self._fh.write(line + "\n")
                self._fh.flush()
            except Exception:  # noqa: BLE001
                pass


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="caption_lf_service", description="zCaption-LF image captioning service over LingoFuse")
    ap.add_argument("--config", default=None, help="service.json path (default: config/service.json)")
    ap.add_argument("--endpoint", default=None, help="LingoFuse endpoint (default from config: ipc:caption)")
    ap.add_argument("--info", action="store_true", help="print caption.info JSON and exit")
    ap.add_argument("--models", action="store_true", help="print caption.list_models JSON and exit")
    ap.add_argument("--selftest", action="store_true", help="caption one image in-process and exit")
    ap.add_argument("--model", default=None, help="model id/alias for --selftest")
    ap.add_argument("--image", default=None, help="image path for --selftest")
    ap.add_argument("--task", default=None, help="task for --selftest: caption | detailed | more_detailed")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)

    from captionlf import config
    from captionlf.engine import ModelRegistry

    cfg = config.load_config(args.config)

    if args.info or args.models or args.selftest:
        reg = ModelRegistry(cfg)
        try:
            if args.info:
                print(json.dumps(reg.info(), ensure_ascii=False, indent=2))
                return 0
            if args.models:
                print(json.dumps(reg.list_models(), ensure_ascii=False, indent=2))
                return 0
            if not args.image:
                print(json.dumps({"ok": False, "error": "--selftest requires --image"}, ensure_ascii=False))
                return 2
            params = {
                "model": args.model or cfg.get("default_model"),
                "image": args.image,
            }
            if args.task:
                params["task"] = args.task
            res = reg.caption(params)
            print(json.dumps({"ok": True, "data": res}, ensure_ascii=False, indent=2))
            return 0
        except Exception as exc:  # noqa: BLE001
            code = getattr(exc, "code", type(exc).__name__)
            print(json.dumps({"ok": False, "error": code, "message": str(exc)}, ensure_ascii=False))
            return 1
        finally:
            if args.selftest:
                reg.shutdown_all()

    from captionlf.lfbridge import CaptionService

    log_path = os.path.join(cfg.get("log_dir") or os.path.join(HERE, "logs"), "caption_service.log")
    tee = _Tee(log_path)
    registry = ModelRegistry(cfg)
    svc = CaptionService(cfg, endpoint=args.endpoint, logger=tee.log, verbose=args.verbose, registry=registry)
    try:
        svc.start()
    except Exception as exc:  # noqa: BLE001
        tee.log("[caption.service] failed to start: %s: %s" % (type(exc).__name__, exc))
        return 2
    try:
        while True:
            import time

            time.sleep(0.5)
    except KeyboardInterrupt:
        svc.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())