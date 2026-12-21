#!/bin/bash
# Build a prototype and screenshot its screens, so design work can be looked at
# instead of imagined.
#
#   shoot.sh --project DIR --all
#   shoot.sh --project DIR --screen noteList --condition failing --appearance dark
#   shoot.sh --project DIR --platform macos --screen noteList
#
# Screens are addressed by their `Screen` case name in ScreenCatalog.swift.
# Output PNGs land in <project>/.shots and their paths are printed.

set -euo pipefail

PROJECT=""
PLATFORM="ios"
DEVICE_TYPE="iPhone 17 Pro"
SIM_NAME="Prototype-iPhone"
CONDITION=""
APPEARANCE=""
TEXT_SIZE=""
SCREENS=()
VARIANTS=()
WANT_ALL=false
WANT_ALL_VARIANTS=false
VARIANT=""

while [ $# -gt 0 ]; do
    case "$1" in
        --project) PROJECT="$2"; shift 2 ;;
        --platform) PLATFORM="$2"; shift 2 ;;
        --device) DEVICE_TYPE="$2"; SIM_NAME="Prototype-${2// /-}"; shift 2 ;;
        --screen) SCREENS+=("$2"); shift 2 ;;
        --all) WANT_ALL=true; shift ;;
        --condition) CONDITION="$2"; shift 2 ;;
        --appearance) APPEARANCE="$2"; shift 2 ;;
        --text-size) TEXT_SIZE="$2"; shift 2 ;;
        --variant) VARIANTS+=("$2"); shift 2 ;;
        --all-variants) WANT_ALL_VARIANTS=true; shift ;;
        *) echo "unknown option: $1" >&2; exit 64 ;;
    esac
done

[ -n "$PROJECT" ] || { echo "error: --project is required" >&2; exit 64; }
PROJECT="$(cd "$PROJECT" && pwd)"
PBXPROJ="$PROJECT/Prototype.xcodeproj/project.pbxproj"
[ -f "$PBXPROJ" ] || { echo "error: no Prototype.xcodeproj in $PROJECT" >&2; exit 66; }

if [ "$PLATFORM" = "macos" ] && [ -n "$TEXT_SIZE" ]; then
    echo "warning: macOS does not scale with Dynamic Type, so --text-size will not" >&2
    echo "         change these captures. Check Mac text scaling by resizing the" >&2
    echo "         window, or capture the same views on iPad instead." >&2
fi

# Xcode quotes the identifier once it contains a hyphen, so drop optional quotes.
BUNDLE_ID=$(sed -n 's/.*PRODUCT_BUNDLE_IDENTIFIER = "\{0,1\}\([^";]*\)"\{0,1\};.*/\1/p' "$PBXPROJ" | head -1)
CATALOG="$PROJECT/Shared/Harness/ScreenCatalog.swift"
SHOTS="$PROJECT/.shots"
DERIVED="$PROJECT/.build"
mkdir -p "$SHOTS"

if $WANT_ALL; then
    # The gallery is the harness's own index, not a designed screen, so it is skipped
    # when a variant is requested — otherwise every state run produces an identical
    # copy of it and buries the captures that actually differ.
    skip_gallery=false
    if [ -n "$CONDITION$APPEARANCE$TEXT_SIZE" ]; then skip_gallery=true; fi

    while IFS= read -r screen; do
        if $skip_gallery && [ "$screen" = "gallery" ]; then continue; fi
        SCREENS+=("$screen")
    done < <(
        sed -n '/^enum Screen/,/^}/p' "$CATALOG" | sed -n 's/^ *case \([a-zA-Z][a-zA-Z0-9]*\)$/\1/p'
    )
fi
[ ${#SCREENS[@]} -gt 0 ] || { echo "error: pass --screen NAME or --all" >&2; exit 64; }

if $WANT_ALL_VARIANTS; then
    while IFS= read -r found; do VARIANTS+=("$found"); done < <(
        sed -n '/^enum Variant/,/^}/p' "$PROJECT/Shared/Harness/Variant.swift" \
            | sed -n 's/^ *case \([a-zA-Z][a-zA-Z0-9]*\)$/\1/p'
    )
fi
# An empty entry means "don't pass -variant at all", which is the common case.
[ ${#VARIANTS[@]} -gt 0 ] || VARIANTS=("")

# Flags shared by every launch. `-capture 1` hides the on-screen knobs so they never
# appear in a design screenshot.
#
# Every flag MUST carry a value. AppKit parses argv into the NSUserDefaults argument
# domain, and a valueless flag consumes the next argument — on macOS that leaves the
# app running with no window, and this script waiting forever for a rect.
launch_flags() {
    local screen="$1"
    printf '%s' "-capture 1 -screen $screen"
    [ -n "$VARIANT" ] && printf '%s' " -variant $VARIANT"
    [ -n "$CONDITION" ] && printf '%s' " -condition $CONDITION"
    [ -n "$APPEARANCE" ] && printf '%s' " -appearance $APPEARANCE"
    [ -n "$TEXT_SIZE" ] && printf '%s' " -text-size $TEXT_SIZE"
}

suffix() {
    local parts=""
    [ -n "$VARIANT" ] && parts="$parts-$VARIANT"
    [ -n "$CONDITION" ] && parts="$parts-$CONDITION"
    [ -n "$APPEARANCE" ] && parts="$parts-$APPEARANCE"
    [ -n "$TEXT_SIZE" ] && parts="$parts-$TEXT_SIZE"
    printf '%s' "$parts"
}

# Build quietly, but never swallow a failure: a hidden `error:` line turns a one-line
# typo into a debugging session against a generic "BUILD FAILED".
build_for() {
    local destination="$1"
    local log="$DERIVED/last-build.log"
    mkdir -p "$DERIVED"

    if ! xcodebuild -project "$PROJECT/Prototype.xcodeproj" -scheme Prototype \
        -destination "$destination" -derivedDataPath "$DERIVED" build >"$log" 2>&1
    then
        echo "error: build failed for $destination" >&2
        grep -E "error:" "$log" | sort -u | head -20 >&2
        echo "full log: $log" >&2
        exit 65
    fi
}

shoot_ios() {
    # A dedicated device keeps this from fighting with whatever simulator the user
    # (or another agent) already has booted.
    local udid
    udid=$(xcrun simctl list devices -j | /usr/bin/python3 -c "
import json,sys
name=sys.argv[1]
for runtime, devices in json.load(sys.stdin)['devices'].items():
    if 'iOS' not in runtime: continue
    for d in devices:
        if d['name'] == name:
            print(d['udid']); break
" "$SIM_NAME")

    if [ -z "$udid" ]; then
        local runtime
        runtime=$(xcrun simctl list runtimes -j | /usr/bin/python3 -c "
import json,sys
rs=[r for r in json.load(sys.stdin)['runtimes'] if r['isAvailable'] and 'iOS' in r['name']]
print(sorted(rs, key=lambda r: r['version'])[-1]['identifier'])
")
        udid=$(xcrun simctl create "$SIM_NAME" "$DEVICE_TYPE" "$runtime")
    fi
    xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 || true

    build_for "id=$udid"
    xcrun simctl install "$udid" \
        "$DERIVED/Build/Products/Debug-iphonesimulator/Prototype.app"

    local container
    container=$(xcrun simctl get_app_container "$udid" "$BUNDLE_ID" data)

    for VARIANT in "${VARIANTS[@]}"; do
    for screen in "${SCREENS[@]}"; do
        local marker="$container/Documents/prototype-ready.txt"
        rm -f "$marker"
        # shellcheck disable=SC2046
        xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" \
            $(launch_flags "$screen") >/dev/null

        local waited=0
        while [ "$(cat "$marker" 2>/dev/null || true)" != "$screen" ]; do
            sleep 0.2
            waited=$((waited + 1))
            if [ $waited -gt 150 ]; then
                echo "error: '$screen' never reported ready (is the case registered in ScreenCatalog.swift?)" >&2
                exit 75
            fi
        done
        sleep 0.4

        local out="$SHOTS/$screen$(suffix).png"
        xcrun simctl io "$udid" screenshot "$out" >/dev/null 2>&1
        echo "$out"
    done
    done
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

shoot_macos() {
    build_for "platform=macOS,arch=$(uname -m)"
    local app="$DERIVED/Build/Products/Debug/Prototype.app"

    for VARIANT in "${VARIANTS[@]}"; do
    for screen in "${SCREENS[@]}"; do
        local ready; ready=$(mktemp /tmp/prototype-ready.XXXXXX)
        rm -f "$ready"
        # Match this project's own binary, never `-x Prototype`: the user is very
        # likely running the same-named app from Xcode, and killing it mid-iteration
        # is exactly the interruption this workflow exists to avoid.
        pkill -f "$app/Contents/MacOS/Prototype" 2>/dev/null || true
        # `open -n` forces a fresh instance; launching the inner binary directly
        # gives an app that never activates a window.
        # shellcheck disable=SC2046
        open -n "$app" --args $(launch_flags "$screen") -ready "$ready"

        local waited=0
        while [ ! -s "$ready" ]; do
            sleep 0.2
            waited=$((waited + 1))
            if [ $waited -gt 150 ]; then
                echo "error: '$screen' never reported a window rect" >&2
                exit 75
            fi
        done

        local out="$SHOTS/macos-$screen$(suffix).png"
        screencapture -x -o -R "$(cat "$ready")" "$out"
        pkill -f "$app/Contents/MacOS/Prototype" 2>/dev/null || true
        rm -f "$ready"
        echo "$out"
    done
    done
}

case "$PLATFORM" in
    ios) shoot_ios ;;
    macos) shoot_macos ;;
    *) echo "error: --platform must be ios or macos" >&2; exit 64 ;;
esac
