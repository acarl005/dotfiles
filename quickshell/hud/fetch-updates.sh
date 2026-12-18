#!/usr/bin/env bash
set -euo pipefail

RAW=""
RC=0
RAW=$(checkupdates 2>/dev/null) || RC=$?

# checkupdates exits 2 when there are 0 updates, 0 when updates exist, 1 on error
if [ "$RC" -ne 0 ] && [ "$RC" -ne 2 ]; then
  python3 -c 'import json, datetime; print(json.dumps({"total": 0, "items": [], "checked_at": datetime.datetime.now().strftime("%H:%M"), "error": True}))'
  exit 0
fi

python3 - "$RAW" <<'PY'
import datetime
import json
import re
import sys

raw = sys.argv[1].strip()
lines = [ln.strip() for ln in raw.splitlines() if ln.strip()] if raw else []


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

    o_nums = [int(x) for x in re.findall(r"\d+", clean_base(o_base))]
    n_nums = [int(x) for x in re.findall(r"\d+", clean_base(n_base))]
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
    "error": False,
}
print(json.dumps(out))
PY
