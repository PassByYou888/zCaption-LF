# -*- coding: utf-8 -*-
"""All-models smoke test against a running zCaption-LF service (LingoFuse).

Exercises every enabled model in config/service.json on the bundled real
photos and verifies that responses are non-empty and in the expected language:

    python tests/all_models_smoke.py [endpoint] [--json-out FILE]

The default endpoint is ipc:caption.  The service is left running.
"""

from __future__ import annotations

import json
import os
import re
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

CJK_RE = re.compile(r"[\u4e00-\u9fff]")
LATIN_RE = re.compile(r"[A-Za-z]")


def _jobs():
    park = os.path.join(HERE, "demos", "assets", "park_dog.jpg")
    small = os.path.join(HERE, "demos", "assets", "small_dog.jpg")
    jobs = []
    for model in ("florence-2-base", "florence-2-large"):
        for task in ("caption", "detailed", "more_detailed"):
            jobs.append({"model": model, "task": task, "image": park, "lang": "en"})
        jobs.append({"model": model, "task": "caption", "image": small, "lang": "en"})
    for model in ("blip-base", "blip-large"):
        jobs.append({"model": model, "task": "caption", "image": park, "lang": "en"})
        jobs.append({"model": model, "task": "caption", "image": small, "lang": "en"})
    for model in ("ofa-cn-base", "ofa-cn-large", "mplug-cn-base"):
        jobs.append({"model": model, "task": "caption", "image": park, "lang": "zh"})
        jobs.append({"model": model, "task": "caption", "image": small, "lang": "zh"})
    return jobs


def main(argv=None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    endpoint = "ipc:caption"
    json_out = None
    if "--json-out" in argv:
        idx = argv.index("--json-out")
        json_out = argv[idx + 1]
        del argv[idx: idx + 2]
    if argv and not argv[0].startswith("-"):
        endpoint = argv[0]

    client = C4("Caption", endpoint, timeout=600000)
    info = client.json_call("caption.info", {})
    listing = client.json_call("caption.list_models", {})
    models = (listing.get("data") or {}).get("models") or []
    by_id = {m.get("id"): m for m in models}
    print("service info: ok=%s default=%s ready=%s" % (
        info.get("ok"), (info.get("data") or {}).get("default_model"),
        (info.get("data") or {}).get("models_ready")))
    print("models:", ", ".join("%s=%s" % (m.get("id"), m.get("status")) for m in models))

    results = []
    all_ok = bool(info.get("ok"))
    required_ids = ["florence-2-base", "florence-2-large", "blip-base", "blip-large", "ofa-cn-base", "ofa-cn-large", "mplug-cn-base"]
    for mid in required_ids:
        if mid not in by_id or not by_id[mid].get("enabled"):
            print("MISSING/disabled model:", mid)
            all_ok = False

    for job in _jobs():
        t0 = time.perf_counter()
        try:
            resp = client.json_call(
                "caption.caption",
                {"model": job["model"], "image": job["image"], "task": job["task"]},
            )
        except Exception as exc:  # noqa: BLE001
            resp = {"ok": False, "error": "%s: %s" % (type(exc).__name__, exc)}
        wall_ms = round((time.perf_counter() - t0) * 1000.0, 1)
        data = resp.get("data") or {}
        caption = str(data.get("caption") or "").strip()
        ok = bool(resp.get("ok")) and bool(caption)
        lang = job["lang"]
        if ok and lang == "zh":
            ok = bool(CJK_RE.search(caption))
        elif ok:
            ok = bool(LATIN_RE.search(caption))
        rec = {
            "model": job["model"],
            "task": job["task"],
            "image": os.path.relpath(job["image"], HERE).replace("\\", "/"),
            "expected_language": lang,
            "ok": ok,
            "wall_ms": wall_ms,
            "caption": caption,
            "elapsed_ms": data.get("elapsed_ms"),
            "error": resp.get("error"),
        }
        results.append(rec)
        print("[%s] %s task=%s image=%s (%.1fs): %s" % (
            "PASS" if ok else "FAIL", job["model"], job["task"],
            os.path.basename(job["image"]), wall_ms / 1000.0,
            caption if caption else rec["error"]))
        all_ok = all_ok and ok

    print("ALL_MODELS_SMOKE", "PASS" if all_ok else "FAIL", "(%d/%d)" % (
        sum(1 for r in results if r["ok"]), len(results)))
    if json_out:
        payload = {
            "generated_at": time.strftime("%Y-%m-%d %H:%M:%S"),
            "endpoint": endpoint,
            "models": [{"id": m.get("id"), "status": m.get("status"), "languages": m.get("languages"),
                        "tasks": m.get("tasks")} for m in models],
            "results": results,
            "all_ok": all_ok,
        }
        os.makedirs(os.path.dirname(os.path.abspath(json_out)), exist_ok=True)
        with open(json_out, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(payload, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
    try:
        client.json_call("caption.bye", {"reason": "all-models-smoke"})
    except Exception:  # noqa: BLE001
        pass
    try:
        C4.full_cleanup()
    except Exception:  # noqa: BLE001
        pass
    return 0 if all_ok else 1


if __name__ == "__main__":
    try:
        code = main()
    except Exception as exc:  # noqa: BLE001
        print("ALL_MODELS_SMOKE FAIL:", type(exc).__name__, exc)
        code = 1
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(code)