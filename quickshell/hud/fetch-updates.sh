#!/usr/bin/env bash
set -euo pipefail

RAW=""
RC=0
RAW=$(checkupdates 2>/dev/null) || RC=$?

ERR=0
if [ "$RC" -ne 0 ] && [ "$RC" -ne 2 ]; then
  ERR=1
fi

python3 - "$RAW" "$ERR" <<'PY'
import datetime
import json
import re
import subprocess
import sys

raw = sys.argv[1].strip()
has_err = sys.argv[2] == "1"
lines = [ln.strip() for ln in raw.splitlines() if ln.strip()] if (raw and not has_err) else []


def split_epoch(v: str):
    if ":" in v:
        ep, rest = v.split(":", 1)
        return ep, rest
    return "", v


def split_rel(v: str):
    if "-" in v:
        base, rel = v.rsplit("-", 1)
        return base, rel
    return v, ""


def clean_base(b: str) -> str:
    b = re.sub(r"\.arch\d+$", "", b)
    b = re.sub(r"\+[rg][0-9a-f]+.*$", "", b)
    return b


def version_nums(base: str):
    cleaned = clean_base(base)
    m = re.match(
        r"^((?:19|20)\d{2})(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])(?=\D|$)(.*)$",
        cleaned,
    )
    if m:
        year, month, day, rest = m.groups()
        return [int(year), int(month), int(day)] + [
            int(x) for x in re.findall(r"\d+", rest)
        ]
    return [int(x) for x in re.findall(r"\d+", cleaned)]


def classify_bump(old_v: str, new_v: str) -> str:
    if not old_v:
        return "patch"
    o_ep, o_rest = split_epoch(old_v)
    n_ep, n_rest = split_epoch(new_v)
    if o_ep != n_ep:
        return "major"
    o_base, o_rel = split_rel(o_rest)
    n_base, n_rel = split_rel(n_rest)
    if o_base == n_base:
        return "rel"

    o_nums = version_nums(o_base)
    n_nums = version_nums(n_base)
    max_len = max(len(o_nums), len(n_nums))
    for i in range(max_len):
        ov = o_nums[i] if i < len(o_nums) else 0
        nv = n_nums[i] if i < len(n_nums) else 0
        if ov != nv:
            if i == 0:
                return "major"
            if i == 1:
                return "minor"
            return "patch"
    return "patch"


def compact_diff(old_v: str, new_v: str) -> str:
    _, o_rest = split_epoch(old_v)
    _, n_rest = split_epoch(new_v)
    o_base, o_rel = split_rel(o_rest)
    n_base, n_rel = split_rel(n_rest)
    oc = clean_base(o_base)
    nc = clean_base(n_base)
    if oc == nc and o_rel != n_rel:
        return f"{oc}-{o_rel} → -{n_rel}"
    return f"{oc} → {nc}"


def count_cmd(args):
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=5)
        if r.returncode == 0:
            return len([l for l in r.stdout.splitlines() if l.strip()])
    except Exception:
        pass
    return 0


def get_last_upgrade():
    try:
        with open("/var/log/pacman.log", "r", encoding="utf-8", errors="replace") as f:
            log_lines = f.readlines()
        for ln in reversed(log_lines):
            if "[ALPM] upgraded " in ln or "starting full system upgrade" in ln:
                m = re.match(r"^\[(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})", ln)
                if m:
                    dt = datetime.datetime.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S")
                    today = datetime.date.today()
                    d = dt.date()
                    if d == today:
                        return dt.strftime("TODAY %H:%M")
                    if d == today - datetime.timedelta(days=1):
                        return dt.strftime("YESTERDAY %H:%M")
                    return dt.strftime("%b %d %H:%M").upper()
    except Exception:
        pass
    return "UNKNOWN"


parsed = []
for ln in lines:
    parts = ln.split()
    if len(parts) >= 4 and parts[2] == "->":
        pkg, old_v, new_v = parts[0], parts[1], parts[3]
    elif len(parts) >= 2:
        pkg, old_v, new_v = parts[0], "", parts[-1]
    else:
        continue
    ver = compact_diff(old_v, new_v) if old_v else new_v
    bump = classify_bump(old_v, new_v)
    parsed.append({"name": pkg, "ver": ver, "bump": bump})

parsed.sort(key=lambda item: item["name"].lower())

out = {
    "total": len(parsed),
    "items": parsed,
    "checked_at": datetime.datetime.now().strftime("%H:%M"),
    "error": has_err,
    "installed": count_cmd(["pacman", "-Qq"]),
    "explicit": count_cmd(["pacman", "-Qqe"]),
    "aur": count_cmd(["pacman", "-Qqm"]),
    "last_upgrade": get_last_upgrade(),
}
print(json.dumps(out))
PY
