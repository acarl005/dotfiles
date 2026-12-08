#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="$DIR/config.json"
GEO_CACHE="${XDG_RUNTIME_DIR:-/tmp}/hud-geo.json"

LAT=""
LON=""
if [ -f "$CFG" ]; then
  LAT=$(python3 -c "import json; d=json.load(open('$CFG')); print('' if d.get('weatherLat') is None else d['weatherLat'])" 2>/dev/null || true)
  LON=$(python3 -c "import json; d=json.load(open('$CFG')); print('' if d.get('weatherLon') is None else d['weatherLon'])" 2>/dev/null || true)
fi

parse_geo() {
  python3 -c '
import json, math, sys
d = json.load(sys.stdin)
if not isinstance(d, dict):
    sys.exit(1)
lat, lon = d.get("lat"), d.get("lon")
if (
    isinstance(lat, bool) or isinstance(lon, bool)
    or not isinstance(lat, (int, float)) or not isinstance(lon, (int, float))
    or not math.isfinite(lat) or not math.isfinite(lon)
):
    sys.exit(1)
print(f"{lat} {lon}")
' 2>/dev/null
}

if [ -z "$LAT" ] || [ -z "$LON" ]; then
  if [ -s "$GEO_CACHE" ] && PARSED=$(parse_geo < "$GEO_CACHE"); then
    read -r LAT LON <<< "$PARSED"
  else
    GEO_RAW=$(curl -fsS --max-time 6 "http://ip-api.com/json/?fields=lat,lon" 2>/dev/null || true)
    if [ -n "$GEO_RAW" ] && PARSED=$(parse_geo <<< "$GEO_RAW"); then
      read -r LAT LON <<< "$PARSED"
      GEO_TMP=$(mktemp "${GEO_CACHE}.XXXXXX")
      printf '%s\n' "$GEO_RAW" > "$GEO_TMP"
      mv -f "$GEO_TMP" "$GEO_CACHE"
    fi
  fi
fi

if [ -z "$LAT" ] || [ -z "$LON" ]; then
  exit 1
fi

URL="https://api.open-meteo.com/v1/forecast?latitude=${LAT}&longitude=${LON}&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&wind_speed_unit=kn&forecast_days=2&timezone=auto"
RAW=$(curl -fsS --max-time 8 "$URL")

python3 - "$RAW" <<'PY'
import json, sys, datetime
data = json.loads(sys.argv[1])
cur = data["current"]
hourly = data["hourly"]
times = hourly["time"]
cur_t = cur["time"][:13]
idx = 0
for i, t in enumerate(times):
    if t[:13] == cur_t:
        idx = i
        break

dirs = ["N","NE","E","SE","S","SW","W","NW"]
deg = cur.get("wind_direction_10m", 0) or 0
wdir = dirs[int((deg + 22.5) // 45) % 8]

def pick(offset):
    j = min(len(times) - 1, idx + offset)
    return (
        round(hourly["temperature_2m"][j]),
        int(hourly["weather_code"][j]),
        int(hourly["is_day"][j]),
    )

h3_t, h3_c, h3_d = pick(3)
h6_t, h6_c, h6_d = pick(6)
h9_t, h9_c, h9_d = pick(9)

out = {
    "temp": round(cur["temperature_2m"]),
    "feels": round(cur["apparent_temperature"]),
    "hum": round(cur["relative_humidity_2m"]),
    "wind_kt": round(cur["wind_speed_10m"]),
    "wind_dir": wdir,
    "code": int(cur["weather_code"]),
    "is_day": int(cur["is_day"]),
    "h3": h3_t, "h3_code": h3_c, "h3_day": h3_d,
    "h6": h6_t, "h6_code": h6_c, "h6_day": h6_d,
    "h9": h9_t, "h9_code": h9_c, "h9_day": h9_d,
}
print(json.dumps(out))
PY
