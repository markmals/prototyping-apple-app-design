#!/bin/bash
# Create a SwiftUI design prototype from the skill's template.
#
#   new-prototype.sh "Reading Tracker" ~/Prototypes/reading-tracker
#
# Produces an Xcode project that builds for iPhone, iPad, Mac, and Vision Pro out of
# the box. Source folders are file-system synchronized, so new .swift files are picked
# up with no project-file editing.

set -euo pipefail

WITH_WATCH=false
POSITIONAL=()
while [ $# -gt 0 ]; do
    case "$1" in
        --watch) WITH_WATCH=true; shift ;;
        -*) echo "unknown option: $1" >&2; exit 64 ;;
        *) POSITIONAL+=("$1"); shift ;;
    esac
done

if [ ${#POSITIONAL[@]} -lt 1 ]; then
    echo "usage: new-prototype.sh [--watch] \"Display Name\" [destination-dir]" >&2
    exit 64
fi

DISPLAY_NAME="${POSITIONAL[0]}"
SLUG=$(printf '%s' "$DISPLAY_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/-$//')
DESTINATION="${POSITIONAL[1]:-$PWD/$SLUG}"
SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ -e "$DESTINATION" ]; then
    echo "error: $DESTINATION already exists" >&2
    exit 73
fi

cp -R "$SKILL_DIR/template" "$DESTINATION"

# A watchOS app has to be its own target, so the project file differs. Both variants
# are checked in and verified rather than being patched together at run time.
if $WITH_WATCH; then
    mv "$DESTINATION/.watch/project.pbxproj" "$DESTINATION/Prototype.xcodeproj/project.pbxproj"
else
    rm -rf "$DESTINATION/Watch"
fi
rm -rf "$DESTINATION/.watch"

PBXPROJ="$DESTINATION/Prototype.xcodeproj/project.pbxproj"
sed -i '' "s/com\.prototype\.template/com.prototype.$SLUG/g" "$PBXPROJ"
sed -i '' "s/Prototype Template/$DISPLAY_NAME/g" "$PBXPROJ"

cat > "$DESTINATION/.gitignore" <<'IGNORE'
.DS_Store
.build/
.shots/
build/
DerivedData/
*.xcuserdatad
IGNORE

echo "Created $DESTINATION"
echo
echo "  Open in Xcode:  open '$DESTINATION/Prototype.xcodeproj'"
echo "  Capture a screen:"
echo "    '$SKILL_DIR/scripts/shoot.sh' --project '$DESTINATION' --all"
echo
echo "Next: replace the Note* domain in Shared/Backend and Shared/Features"
echo "with the real subject, and register each screen in ScreenCatalog.swift."
