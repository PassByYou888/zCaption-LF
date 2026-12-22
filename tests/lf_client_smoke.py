# -*- coding: utf-8 -*-
"""Smoke test: talk to a running zCaption-LF service over LingoFuse (pure Python).

Usage:  python tests/lf_client_smoke.py [endpoint] [image] [--shutdown-server]
Default leaves the service running (sends caption.bye, then C4.full_cleanup()).
"""

from __future__ import annotations

import json
import os
import sys
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(HERE, "src"))
if os.name == "nt":
    try:
        os.add_dll_directory(os.path.join(HERE, "deploy"))
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = os.path.join(HERE, "deploy") + os.pathsep + os.environ.get("PATH", "")

from captionlf import config  # noqa: E402

config.ensure_lingofuse_importable()
from lingofuse import C4  # noqa: E402


def main() -> int:
    endpoint = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else "ipc:caption"
    image = os.environ.get("CAPTION_TEST_IMAGE", "")
    for a in sys.argv[1:]:
        if not a.startswith("-") and os.path.isfile(a):
            image = a
    shutdown = "--shutdown-server" in sys.argv
    if not image or not os.path.isfile(image):
        print("SMOKE FAIL: pass an existing image path")
        return 2
    client = C4("Caption", endpoint, timeout=600000)
    info = client.json_call("caption.info", {})
    print("info ok=%s default=%s ready=%s %.2fs" % (
        info.get("ok"), info.get("data", {}).get("default_model"),
        info.get("data", {}).get("models_ready"), 0.0))
    models = client.json_call("caption.list_models", {})
    print("models:", [(m["id"], m["status"]) for m in models.get("data", {}).get("models", [])])
    ok = bool(info.get("ok"))
    r = client.json_call("caption.caption", {"model": "florence-2-base", "image": image, "task": "caption"})
    print("florence-2-base caption:", json.dumps(r, ensure_ascii=False)[:600])
    ok = ok and bool(r.get("ok")) and bool(r.get("data", {}).get("caption"))
    r2 = client.json_call("caption.caption", {"model": "florence-2-base", "image": image, "task": "more_detailed"})
    print("florence-2-base more_detailed:", json.dumps(r2, ensure_ascii=False)[:600])
    ok = ok and bool(r2.get("ok")) and bool(r2.get("data", {}).get("caption"))
    r3 = client.json_call("caption.caption", {"model": "blip-base", "image": image})
    print("blip-base caption:", json.dumps(r3, ensure_ascii=False)[:600])
    ok = ok and bool(r3.get("ok")) and bool(r3.get("data", {}).get("caption"))
    print("SMOKE", "PASS" if ok else "FAIL")
    if shutdown:
        try:
            client.json_call("caption.shutdown", {"reason": "smoke"})
            print("shutdown requested")
        except Exception as exc:  # noqa: BLE001
            print("shutdown call error (expected on teardown):", exc)
    else:
        try:
            client.json_call("caption.bye", {"reason": "smoke"})
        except Exception as exc:  # noqa: BLE001
            print("bye call error:", exc)
    try:
        C4.full_cleanup()
    except Exception as exc:  # noqa: BLE001
        print("full_cleanup error:", exc)
    return 0 if ok else 1


if __name__ == "__main__":
    try:
        code = main()
    except Exception as exc:  # noqa: BLE001
        print("SMOKE FAIL:", type(exc).__name__, exc)
        code = 1
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(code)