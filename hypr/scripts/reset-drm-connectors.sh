#!/bin/bash
# Recover from Aquamarine stale EDID / dock port swap state by forcing a
# software disconnect/reconnect (off -> detect) on stale external DRM connectors.

set -euo pipefail

LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/reset-drm-connectors.lock"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
	exit 0
fi

notify() {
	if command -v notify-send >/dev/null 2>&1; then
		notify-send -a "Display Recovery" "$@"
	fi
}

# Detect stale external connectors by comparing Hyprland's reported serial/model
# against the kernel's live EDID in /sys/class/drm/. Falls back to all connected
# external connectors if no specific mismatch is detected.
readarray -t DETECTED < <(
	python3 - <<'PY'
import glob
import json
import os
import subprocess
import sys

# Map connector name (e.g. "DP-2") -> sysfs directory for connected external ports
connected = {}
for status_path in sorted(glob.glob("/sys/class/drm/card*-*/status")):
    conn_dir = os.path.dirname(status_path)
    base = os.path.basename(conn_dir)
    # Strip "cardN-" prefix
    parts = base.split("-", 1)
    if len(parts) != 2:
        continue
    name = parts[1]
    if name.startswith("eDP") or name.startswith("Writeback"):
        continue
    try:
        with open(status_path, "r", encoding="utf-8") as f:
            if f.read().strip() != "connected":
                continue
    except OSError:
        continue
    connected[name] = conn_dir

if not connected:
    sys.exit(0)

stale = []
try:
    out = subprocess.check_output(["hyprctl", "monitors", "all", "-j"], text=True, stderr=subprocess.DEVNULL)
    monitors = json.loads(out)
except Exception:
    monitors = []

desc_counts = {}
for m in monitors:
    name = m.get("name", "")
    if name in connected:
        desc = m.get("description", "")
        if desc:
            desc_counts[desc] = desc_counts.get(desc, 0) + 1

for m in monitors:
    name = m.get("name", "")
    if name not in connected:
        continue
    conn_dir = connected[name]
    edid_path = os.path.join(conn_dir, "edid")
    try:
        with open(edid_path, "rb") as f:
            edid = f.read()
    except OSError:
        continue

    if not edid:
        continue

    serial = (m.get("serial") or "").strip()
    model = (m.get("model") or "").strip()
    mismatch = False
    if serial and serial.encode("ascii", "ignore") not in edid:
        mismatch = True
    elif model and model.encode("ascii", "ignore") not in edid:
        mismatch = True

    if mismatch:
        stale.append(conn_dir)

# If duplicate descriptions exist but couldn't be distinguished by serial/model, reset them all
if not stale:
    for m in monitors:
        name = m.get("name", "")
        desc = m.get("description", "")
        if name in connected and desc and desc_counts.get(desc, 0) > 1:
            stale.append(connected[name])

if stale:
    print("stale")
    for d in stale:
        print(d)
else:
    print("all")
    for d in connected.values():
        print(d)
PY
)

if (( ${#DETECTED[@]} < 2 )); then
	notify "No connected external displays found."
	exit 0
fi

MODE="${DETECTED[0]}"
TARGETS=("${DETECTED[@]:1}")

NAMES=()
for dir in "${TARGETS[@]}"; do
	NAMES+=("$(basename "$dir")")
done

if [[ "${1:-}" == "--dry-run" ]]; then
	printf 'Mode: %s\nTargets: %s\n' "$MODE" "${NAMES[*]}"
	exit 0
fi

if [[ "$MODE" == "stale" ]]; then
	notify "Resetting stale connector(s): ${NAMES[*]}"
else
	notify "No EDID mismatch detected; resetting external connector(s): ${NAMES[*]}"
fi

# Writing to .../status updates the kernel connector state without emitting a
# DRM hotplug uevent, so synthesize a udev change event on the parent card
# after both "off" and "detect" so Aquamarine actually sees the disconnect and
# reconnect and re-reads the EDID.
if pkexec sh -c '
	for dir in "$@"; do
		status="$dir/status"
		uevent="$dir/device/uevent"
		printf "off\n" > "$status"
		if [ -w "$uevent" ]; then
			printf "change\n" > "$uevent" || true
		fi
		sleep 1
		printf "detect\n" > "$status"
		if [ -w "$uevent" ]; then
			printf "change\n" > "$uevent" || true
		fi
		if [ $# -gt 1 ]; then
			sleep 1
		fi
	done
' _ "${TARGETS[@]}"; then
	notify "Display recovery complete: ${NAMES[*]}"
else
	notify -u critical "Display recovery cancelled or failed."
	exit 1
fi
