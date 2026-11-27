#!/bin/sh
set -eu

action=${1:-}
file=${2:-}

fail() {
    printf 'ERROR:%s\n' "$1"
    exit 1
}

case "$action" in
    capture|record-start|record-stop|color-prepare)
        [ -n "${XDG_RUNTIME_DIR:-}" ] || fail "XDG_RUNTIME_DIR is unavailable"
        ;;
esac
record_pid="${XDG_RUNTIME_DIR:-}/shinonome-recorder.pid"

case "$action" in
    capture)
        command -v grim >/dev/null 2>&1 || fail "Install gui-apps/grim to capture screenshots"
        mode=${2:-}
        value=${3:-}
        file="${XDG_RUNTIME_DIR}/shinonome-screenshot-$$.png"
        case "$mode" in
            screen) grim -o "$value" "$file" || fail "Could not capture the display" ;;
            area) grim -g "$value" "$file" || fail "Could not capture the selected area" ;;
            window)
                command -v hyprctl >/dev/null 2>&1 || fail "Active-window capture is unavailable"
                geometry=$(hyprctl activewindow -j | "${SHINONOME_PYTHON:-python3}" -c 'import json,sys; w=json.load(sys.stdin); a=w.get("at",[]); s=w.get("size",[]); print(f"{a[0]},{a[1]} {s[0]}x{s[1]}") if len(a)==2 and len(s)==2 else sys.exit(1)') \
                    || fail "Could not read the active window"
                grim -g "$geometry" "$file" || fail "Could not capture the active window"
                ;;
            *) fail "Unknown capture mode" ;;
        esac
        printf '%s\n' "$file"
        ;;
    copy)
        [ -f "$file" ] || fail "Screenshot is no longer available"
        command -v wl-copy >/dev/null 2>&1 || fail "wl-copy is unavailable"
        wl-copy --type image/png < "$file"
        printf 'COPIED:%s\n' "$file"
        ;;
    save)
        screenshots_dir="$(xdg-user-dir PICTURES)/Screenshots"
        [ -f "$file" ] || fail "Screenshot is no longer available"
        mkdir -p "$screenshots_dir"
        target="$screenshots_dir/Screenshot_$(date +%Y-%m-%d_%H-%M-%S).png"
        cp -- "$file" "$target"
        printf 'SAVED:%s\n' "$target"
        ;;
    record-start)
        recordings_dir="$(xdg-user-dir VIDEOS)/Recordings"
        command -v wf-recorder >/dev/null 2>&1 || fail "Install gui-apps/wf-recorder to record the screen"
        output=${2:-}
        audio=${3:-none}
        [ -n "$output" ] || fail "No display selected"
        if [ -r "$record_pid" ] && kill -0 "$(cat "$record_pid")" 2>/dev/null; then
            fail "A screen recording is already running"
        fi
        mkdir -p "$recordings_dir"
        target="$recordings_dir/Recording_$(date +%Y-%m-%d_%H-%M-%S).mp4"
        case "$audio" in
            none) wf-recorder -o "$output" -f "$target" & ;;
            system)
                command -v pactl >/dev/null 2>&1 || fail "PulseAudio compatibility is unavailable"
                device="$(pactl get-default-sink).monitor"
                wf-recorder -o "$output" --audio="$device" -f "$target" &
                ;;
            microphone)
                command -v pactl >/dev/null 2>&1 || fail "PulseAudio compatibility is unavailable"
                device=$(pactl get-default-source)
                wf-recorder -o "$output" --audio="$device" -f "$target" &
                ;;
            *) fail "Unknown audio source" ;;
        esac
        recorder=$!
        printf '%s\n' "$recorder" > "$record_pid"
        printf 'RECORDING:%s\n' "$target"
        if wait "$recorder"; then result=0; else result=$?; fi
        rm -f "$record_pid"
        [ "$result" -eq 0 ] || fail "Screen recording failed"
        printf 'FINISHED:%s\n' "$target"
        ;;
    record-stop)
        [ -r "$record_pid" ] || fail "No screen recording is running"
        recorder=$(cat "$record_pid")
        kill -INT "$recorder" 2>/dev/null || fail "Could not stop screen recording"
        ;;
    color-prepare)
        command -v grim >/dev/null 2>&1 || fail "grim is unavailable"
        output=${2:-}
        file="${XDG_RUNTIME_DIR}/shinonome-color-picker.png"
        grim -o "$output" "$file" || fail "Could not capture the display"
        printf 'READY:%s\n' "$file"
        ;;
    color-sample)
        command -v grim >/dev/null 2>&1 || fail "grim is unavailable"
        geometry=${2:-}
        grim -g "$geometry" -t ppm - | "${SHINONOME_PYTHON:-python3}" -c '
import sys
d=sys.stdin.buffer.read(); i=0
def token():
    global i
    while i < len(d):
        if d[i] == 35:
            n=d.find(b"\n", i); i=len(d) if n < 0 else n+1
        elif d[i] in b" \t\r\n": i+=1
        else: break
    j=i
    while i < len(d) and d[i] not in b" \t\r\n": i+=1
    return d[j:i]
if token() != b"P6": raise SystemExit(1)
w=int(token()); h=int(token()); maximum=int(token())
if d[i:i+2] == b"\r\n": i+=2
elif i < len(d): i+=1
p=d[i:]; n=len(p)//3
if not n: raise SystemExit(1)
print("COLOR:#%02X%02X%02X" % (round(sum(p[0::3])/n), round(sum(p[1::3])/n), round(sum(p[2::3])/n)))' \
            || fail "Could not sample the selected color"
        ;;
    *) fail "Unknown screenshot action" ;;
esac
