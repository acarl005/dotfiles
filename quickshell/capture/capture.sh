#!/usr/bin/env bash
set -uo pipefail

SCREENSHOT_DIR="$HOME/Pictures/screenshots"
RECORDING_DIR="$HOME/Videos/recordings"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
STATE_FILE="$RUNTIME_DIR/quickshell-capture-recording.json"

notify_saved() {
    local title="$1"
    local body="$2"
    local file="$3"
    local icon="$4"

    if ! command -v notify-send >/dev/null 2>&1; then
        return 0
    fi

    # Detach action listener so notification actions work without blocking callers
    (
        action="$(
            notify-send \
                -a "Screen Capture" \
                -i "$icon" \
                --action="open=Open" \
                --action="folder=Show in Folder" \
                "$title" \
                "$body" 2>/dev/null || true
        )"
        case "$action" in
            open)
                xdg-open "$file" >/dev/null 2>&1 &
                ;;
            folder)
                if command -v thunar >/dev/null 2>&1; then
                    thunar "$(dirname "$file")" >/dev/null 2>&1 &
                else
                    xdg-open "$(dirname "$file")" >/dev/null 2>&1 &
                fi
                ;;
        esac
    ) >/dev/null 2>&1 &
}

notify_error() {
    local title="$1"
    local body="$2"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Screen Capture" -u critical -i dialog-error "$title" "$body" >/dev/null 2>&1 || true
    fi
}

cmd_status() {
    pidof wf-recorder >/dev/null 2>&1
}

cmd_stop() {
    if pidof wf-recorder >/dev/null 2>&1; then
        pkill -SIGINT -x wf-recorder 2>/dev/null || killall -s SIGINT wf-recorder 2>/dev/null || true
    fi
}

cmd_screenshot() {
    local output=""
    local geometry=""
    local include_cursor=0
    local copy_clipboard=1

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --output)
                output="${2:-}"
                shift 2
                ;;
            --geometry)
                geometry="${2:-}"
                shift 2
                ;;
            --cursor)
                include_cursor=1
                shift
                ;;
            --no-copy)
                copy_clipboard=0
                shift
                ;;
            *)
                shift
                ;;
        esac
    done

    mkdir -p "$SCREENSHOT_DIR"
    local file="$SCREENSHOT_DIR/$(date --iso-8601=seconds).png"

    local grim_args=()
    if [ "$include_cursor" -eq 1 ]; then
        grim_args+=(-c)
    fi
    if [ -n "$geometry" ]; then
        grim_args+=(-g "$geometry")
    elif [ -n "$output" ]; then
        grim_args+=(-o "$output")
    fi

    local errlog
    errlog="$(mktemp "${RUNTIME_DIR}/quickshell-capture-err.XXXXXX")"
    local rc=0
    grim "${grim_args[@]}" "$file" 2>"$errlog" || rc=$?

    if [ "$rc" -ne 0 ] || [ ! -s "$file" ]; then
        local msg
        msg="$(cat "$errlog" 2>/dev/null || true)"
        rm -f "$errlog" "$file"
        notify_error "Screenshot Failed" "${msg:-grim exited with code $rc}"
        exit 1
    fi
    rm -f "$errlog"

    local subtitle
    subtitle="$(basename "$file")"
    if [ "$copy_clipboard" -eq 1 ] && command -v wl-copy >/dev/null 2>&1; then
        wl-copy -t image/png < "$file" >/dev/null 2>&1 || true
        subtitle="$subtitle (copied to clipboard)"
    fi

    notify_saved "Screenshot Saved" "$subtitle" "$file" "$file"
}

cmd_record() {
    local output=""
    local geometry=""
    local audio_mode="none"

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --output)
                output="${2:-}"
                shift 2
                ;;
            --geometry)
                geometry="${2:-}"
                shift 2
                ;;
            --audio)
                audio_mode="${2:-none}"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done

    if pidof wf-recorder >/dev/null 2>&1; then
        cmd_stop
        exit 0
    fi

    mkdir -p "$RECORDING_DIR"
    local file="$RECORDING_DIR/$(date --iso-8601=seconds).mp4"

    local wf_args=(
        -r 60
        -F "scale=trunc(iw/2)*2:trunc(ih/2)*2:out_color_matrix=bt709:out_range=tv,format=yuv420p"
        -p "x264-params=fullrange=off:colormatrix=bt709:colorprim=bt709:transfer=bt709"
    )

    if [ -n "$geometry" ]; then
        wf_args+=(-g "$geometry")
    elif [ -n "$output" ]; then
        wf_args+=(-o "$output")
    fi

    case "$audio_mode" in
        system)
            local sink=""
            sink="$(pactl get-default-sink 2>/dev/null || true)"
            if [ -n "$sink" ]; then
                wf_args+=("--audio=${sink}.monitor")
            else
                wf_args+=(--audio)
            fi
            ;;
        mic)
            local src=""
            src="$(pactl get-default-source 2>/dev/null || true)"
            if [ -n "$src" ]; then
                wf_args+=("--audio=${src}")
            else
                wf_args+=(--audio)
            fi
            ;;
        none|"")
            ;;
    esac

    wf_args+=(-f "$file")

    local errlog
    errlog="$(mktemp "${RUNTIME_DIR}/quickshell-capture-err.XXXXXX")"
    trap 'rm -f "$STATE_FILE" "$errlog"' EXIT

    printf '{"file":"%s","startedAt":%s}\n' "$file" "$(date +%s)" > "$STATE_FILE"

    local rc=0
    wf-recorder "${wf_args[@]}" 2>"$errlog" || rc=$?

    rm -f "$STATE_FILE"

    if [ -s "$file" ]; then
        notify_saved "Recording Saved" "$(basename "$file")" "$file" "video-x-generic"
    else
        local msg
        msg="$(tail -n 6 "$errlog" 2>/dev/null || true)"
        rm -f "$file"
        notify_error "Recording Failed" "${msg:-wf-recorder exited with code $rc}"
        exit 1
    fi
}

subcmd="${1:-}"
shift || true

case "$subcmd" in
    screenshot)
        cmd_screenshot "$@"
        ;;
    record)
        cmd_record "$@"
        ;;
    stop)
        cmd_stop
        ;;
    status)
        cmd_status
        ;;
    *)
        echo "Usage: $0 {screenshot|record|stop|status} [options]" >&2
        exit 2
        ;;
esac
