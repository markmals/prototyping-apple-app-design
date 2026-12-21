#!/bin/bash
# Screenshot Apple's own apps in the Simulator, to design against what the platform
# actually does rather than a memory of it.
#
#   apple-ref.sh --list
#   apple-ref.sh --app reminders --app settings --out /tmp/refs
#
# Uses a dedicated "Apple-Reference" simulator so it never disturbs a prototype's
# device or whatever the user has booted.

set -euo pipefail

OUT="${TMPDIR:-/tmp}/apple-reference"
SIM_NAME="Apple-Reference"
DEVICE_TYPE="iPhone 17 Pro"
APPS=()

# Verified present in the iOS simulator runtime. Apps not listed here (Music, Mail,
# Weather, Notes, Home, Books) ship only on device — for those, read the HIG page for
# the pattern instead of guessing at the app.
bundle_id() {
    case "$1" in
        reminders) echo "com.apple.reminders" ;;
        settings) echo "com.apple.Preferences" ;;
        maps) echo "com.apple.Maps" ;;
        health) echo "com.apple.Health" ;;
        fitness) echo "com.apple.Fitness" ;;
        news) echo "com.apple.news" ;;
        passwords) echo "com.apple.Passwords" ;;
        shortcuts) echo "com.apple.shortcuts" ;;
        calendar) echo "com.apple.mobilecal" ;;
        contacts) echo "com.apple.MobileAddressBook" ;;
        messages) echo "com.apple.MobileSMS" ;;
        photos) echo "com.apple.mobileslideshow" ;;
        safari) echo "com.apple.mobilesafari" ;;
        files) echo "com.apple.DocumentsApp" ;;
        wallet) echo "com.apple.Passbook" ;;
        *) echo "" ;;
    esac
}

ALL_APPS="reminders settings maps health fitness news passwords shortcuts calendar contacts messages photos safari files wallet"

while [ $# -gt 0 ]; do
    case "$1" in
        --list) printf '%s\n' $ALL_APPS; exit 0 ;;
        --app) APPS+=("$2"); shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        --device) DEVICE_TYPE="$2"; shift 2 ;;
        *) echo "unknown option: $1" >&2; exit 64 ;;
    esac
done

[ ${#APPS[@]} -gt 0 ] || { echo "error: pass --app NAME (see --list)" >&2; exit 64; }
mkdir -p "$OUT"

# True when one colour covers almost the whole capture — a launch frame, not the app.
# Measuring the colour *range* does not work: a black screen with a white status bar
# spans the full range while showing nothing. Dominant-colour coverage does, and it
# still passes a sparse but real screen such as an empty state.
# sips does the decoding; a 32px BMP is trivial to inspect without an image library.
frame_is_blank() {
    local probe="${TMPDIR:-/tmp}/apple-ref-probe.bmp"
    sips -s format bmp --resampleWidth 32 "$1" --out "$probe" >/dev/null 2>&1 || return 1
    /usr/bin/python3 -c '
import collections, struct, sys
data = open(sys.argv[1], "rb").read()
offset = struct.unpack_from("<I", data, 10)[0]
width, height = struct.unpack_from("<ii", data, 18)
depth = struct.unpack_from("<H", data, 28)[0]
step, height = depth // 8, abs(height)
stride = (width * step + 3) // 4 * 4
counts = collections.Counter()
for y in range(height):
    row = data[offset + y * stride: offset + y * stride + width * step]
    for x in range(width):
        counts[tuple(v // 24 for v in row[x * step: x * step + 3])] += 1
total = sum(counts.values())
sys.exit(0 if total and counts.most_common(1)[0][1] / total >= 0.92 else 1)
' "$probe"
}

udid=$(xcrun simctl list devices -j | /usr/bin/python3 -c "
import json,sys
for runtime, devices in json.load(sys.stdin)['devices'].items():
    if 'iOS' not in runtime: continue
    for d in devices:
        if d['name'] == sys.argv[1]:
            print(d['udid']); break
" "$SIM_NAME")

if [ -z "$udid" ]; then
    runtime=$(xcrun simctl list runtimes -j | /usr/bin/python3 -c "
import json,sys
rs=[r for r in json.load(sys.stdin)['runtimes'] if r['isAvailable'] and 'iOS' in r['name']]
print(sorted(rs, key=lambda r: r['version'])[-1]['identifier'])
")
    udid=$(xcrun simctl create "$SIM_NAME" "$DEVICE_TYPE" "$runtime")
fi
xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 || true

for app in "${APPS[@]}"; do
    bundle=$(bundle_id "$app")
    if [ -z "$bundle" ]; then
        echo "error: unknown app '$app' (see --list)" >&2
        exit 64
    fi

    xcrun simctl launch --terminate-running-process "$udid" "$bundle" >/dev/null 2>&1 || {
        echo "error: could not launch $app ($bundle) on this runtime" >&2
        continue
    }

    # Apple's apps give no readiness signal, so wait for the frame to stop changing.
    # Stability alone is not enough: a launch frame that is still solid black is
    # perfectly stable, and silently produces a "reference" with nothing in it.
    out="$OUT/$app.png"
    previous=""
    settled=false
    sleep 2
    for _ in $(seq 1 24); do
        xcrun simctl io "$udid" screenshot "$out" >/dev/null 2>&1
        current=$(md5 -q "$out")
        if [ "$current" = "$previous" ] && ! frame_is_blank "$out"; then
            settled=true
            break
        fi
        previous="$current"
        sleep 0.5
    done

    echo "$out"
    $settled || echo "warning: $app never rendered content — treat $out as unusable and use the HIG page instead" >&2
done

# The device is intentionally left booted. Shutting it down makes the next run pay the
# full boot cost again, which is what pushes a two-app capture past a command timeout.
cat >&2 <<'CAVEAT'
note: Apple's apps show first-launch onboarding, and some render an empty frame until
they have data. Look at each capture before trusting it — if it shows a welcome screen
rather than the app's real structure, fall back to the HIG page for that pattern.
CAVEAT
