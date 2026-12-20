"""Drive a real Flutter Debug session. Requires the offline .dev emulator build."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
from threading import Timer

def run(device, reloads, restarts):
    if not device.startswith("emulator-"):
        raise ValueError("Only an isolated Android emulator is supported")
    if min(reloads, restarts) < 0 or reloads + restarts < 1:
        raise ValueError("Specify at least one reload or restart")
    child = subprocess.Popen(
        [shutil.which("flutter"), "run", "-d", device, "--machine", "--no-pub",
         "--dart-define=DATA_MODE=replay"],
        cwd=Path(__file__).resolve().parents[1] / "mobile",
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8", errors="replace")
    # A blocked stdout read must not leave the test hanging indefinitely.
    timeout = Timer(3600, child.kill)
    timeout.start()
    counts = dict(reload=0, restart=0, audits=0)
    app = None
    pending = None
    ready = False
    def send():
        nonlocal pending
        full = counts["reload"] == reloads
        pending = 1 + counts["reload"] + counts["restart"]
        msg = dict(id=pending, method="app.restart",
                   params=dict(appId=app, fullRestart=full, pause=False, reason="P1 offline"))
        print(json.dumps([msg]), file=child.stdin, flush=True)
    try:
        for line in child.stdout:
            if line.startswith("[{"):
                event = json.loads(line)[0]
            elif "TransitAudit replay " in line:
                event = dict(event="app.log", params=dict(log=line))
            else:
                continue
            kind = event.get("event")
            params = event.get("params", {})
            if kind == "app.start":
                app = params["appId"]
            if kind == "app.started":
                ready = True
                print("Flutter app ready",flush=True)
            if kind in ("app.log","daemon.logMessage","log"):
                msg = params.get("log", params.get("message",""))
                if "TransitAudit replay " in msg:
                    audit = json.loads(msg.split("TransitAudit replay ",1)[1])
                    if any(audit[k] for k in ["data","tokens","unexpected"]):
                        raise RuntimeError(audit)
                    if audit["sources"] == {"journey": 1} and counts["audits"] <= counts["restart"] + int(pending is not None and counts["reload"] == reloads):
                        counts["audits"] += 1
                    print("Replay audit",audit,flush=True)
            if pending is not None and event.get("id") == pending:
                if event.get("error") or event.get("result",{}).get("code") != 0:
                    raise RuntimeError(event)
                counts["reload" if counts["reload"] < reloads else "restart"] += 1
                pending = None
                print(counts, flush=True)
            if ready and pending is None and counts["audits"] > counts["restart"]:
                if counts["reload"] == reloads and counts["restart"] == restarts:
                    print("PASS", counts, "data=0 tokens=0 unexpected=0",flush=True)
                    return
                send()
        raise RuntimeError("Session ended before all reloads were confirmed")
    finally:
        timeout.cancel()
        if child.poll() is None:
            if app:
                print(json.dumps([dict(id=9999, method="app.stop", params=dict(appId=app))]),
                      file=child.stdin, flush=True)
            child.stdin.close()
            try:
                child.wait(timeout=10)
            except subprocess.TimeoutExpired:
                child.terminate()

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("device")
    parser.add_argument("--reloads", type=int, default=100)
    parser.add_argument("--restarts", type=int, default=100)
    args = parser.parse_args()
    run(args.device, args.reloads, args.restarts)
