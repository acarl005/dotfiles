#!/usr/bin/env bash
set -euo pipefail

python3 - <<'PY'
import datetime
import json
import re
import subprocess

# Count warnings (4) and errors (0..3) for current boot
warn_proc = subprocess.run(
    ["journalctl", "-b", "-p", "4..4", "--output=cat", "--no-pager"],
    capture_output=True,
    text=True,
)
err_proc = subprocess.run(
    ["journalctl", "-b", "-p", "0..3", "--output=cat", "--no-pager"],
    capture_output=True,
    text=True,
)

warn_count = len([l for l in warn_proc.stdout.splitlines() if l.strip()]) if warn_proc.returncode == 0 else 0
err_count = len([l for l in err_proc.stdout.splitlines() if l.strip()]) if err_proc.returncode == 0 else 0

# Stream newest-first (-r) at priority <= 5 (notice..emerg) and stop once we have 6 collapsed entries
proc = subprocess.Popen(
    ["journalctl", "-b", "-p", "5", "-r", "--output=json", "--no-pager"],
    stdout=subprocess.PIPE,
    stderr=subprocess.DEVNULL,
    text=True,
)

entries = []
seen_lines = 0
MAX_ENTRIES = 7
MAX_SCAN = 5000

try:
    assert proc.stdout is not None
    for line in proc.stdout:
        seen_lines += 1
        if seen_lines > MAX_SCAN:
            break
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except Exception:
            continue

        msg = obj.get("MESSAGE", "")
        if isinstance(msg, list):
            try:
                msg = bytes(msg).decode("utf-8", errors="replace")
            except Exception:
                msg = ""
        msg = " ".join(str(msg).split())
        if not msg:
            continue

        prio = int(obj.get("PRIORITY", 4))
        if prio == 0:
            lvl = "emerg"
        elif prio <= 2:
            lvl = "crit"
        elif prio == 3:
            lvl = "err"
        elif prio == 4:
            lvl = "warn"
        else:
            lvl = "info"

        ts_us = obj.get("__REALTIME_TIMESTAMP")
        if ts_us:
            dt = datetime.datetime.fromtimestamp(int(ts_us) / 1_000_000)
            ts = dt.strftime("%H:%M")
        else:
            ts = "--:--"

        ident = str(obj.get("SYSLOG_IDENTIFIER") or obj.get("_COMM") or "")
        transport = str(obj.get("_TRANSPORT") or "")
        body = msg

        if transport == "kernel" or ident == "kernel":
            unit = "kernel"
            m = re.match(r"^([A-Za-z0-9_.\-/]+)(?:\s+[0-9a-fA-F:.+\-/]+)?:\s+(.*)$", msg)
            if m and len(m.group(1)) <= 18:
                unit = m.group(1)
                body = m.group(2)
            else:
                subsys = obj.get("_KERNEL_SUBSYSTEM")
                if subsys:
                    unit = str(subsys)[:14]
        else:
            if not ident:
                u = str(obj.get("_SYSTEMD_UNIT") or "system")
                ident = re.sub(r"\.(service|scope|slice)$", "", u)
            unit = ident

        unit_short = unit[:15]

        # Reading newest-first: collapse consecutive identical (unit, body)
        sev_rank = {"emerg": 0, "crit": 1, "err": 2, "warn": 3, "info": 4}
        if entries and entries[-1]["unit"] == unit_short and entries[-1]["msg"] == body:
            entries[-1]["count"] += 1
            if sev_rank[lvl] < sev_rank[entries[-1]["lvl"]]:
                entries[-1]["lvl"] = lvl
        else:
            if len(entries) >= MAX_ENTRIES:
                break
            entries.append({
                "ts": ts,
                "unit": unit_short,
                "msg": body,
                "lvl": lvl,
                "count": 1,
            })
finally:
    proc.terminate()
    try:
        proc.wait(timeout=1)
    except Exception:
        proc.kill()

try:
    with open("/proc/sys/kernel/random/boot_id", "r", encoding="utf-8") as f:
        boot_id = f.read().strip().replace("-", "").upper()
except Exception:
    boot_id = ""

print(json.dumps({
    "items": entries,
    "warn": warn_count,
    "err": err_count,
    "boot_id": boot_id,
}))
PY
