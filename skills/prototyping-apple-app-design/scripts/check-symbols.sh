#!/bin/bash
# Verify every symbol and asset name referenced in a prototype actually exists.
#
#   check-symbols.sh path/to/prototype
#
# An invented symbol name renders as nothing at all — no crash, no warning, just a
# hole in the layout that is easy to miss in a screenshot. Names are checked against
# the system's own catalog and against the project's asset catalogs, so this needs no
# extra tooling.
#
# Two kinds of reference are checked:
#
#   SF Symbols   `systemImage:` / `systemName:` labels, and any `.symbol("…")` case —
#                a prototype that wraps iconography in its own enum hides every name
#                from a checker that only looks for `systemImage:`.
#   Asset names  `.customSymbol("…")`, `.customEmoji("…")`, and `Image("…")`, checked
#                against the `.symbolset` / `.imageset` folders actually present.

set -euo pipefail

ROOT="${1:-.}"
CATALOG="/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"

[ -f "$CATALOG" ] || { echo "error: SF Symbol catalog not found at $CATALOG" >&2; exit 69; }

/usr/bin/python3 - "$ROOT" "$CATALOG" <<'PYTHON'
import pathlib, plistlib, re, sys

root, catalog = pathlib.Path(sys.argv[1]), sys.argv[2]
known = set(plistlib.load(open(catalog, "rb")).get("symbols", {}))

# Names the project itself provides, from the asset catalogs on disk.
assets = {
    p.stem
    for suffix in ("*.symbolset", "*.imageset", "*.colorset")
    for p in root.rglob(suffix)
}

# Each rule: where a name appears, and which vocabulary it must belong to. Literals
# before the label are left alone, so a Label's title is never mistaken for a symbol.
RULES = [
    (re.compile(r'system(?:Image|Name):'), "sf"),
    (re.compile(r'\.symbol\('), "sf"),
    (re.compile(r'\.customSymbol\('), "asset"),
    (re.compile(r'\.customEmoji\('), "asset"),
    (re.compile(r'\bImage\('), "asset"),
]

LITERAL = re.compile(r'"([^"]*)"')
# Anything with uppercase or spaces is prose rather than a name.
NAME_SHAPED = re.compile(r'^[a-z0-9][a-z0-9.\-]*$')

bad = []
checked = 0

for path in sorted(root.rglob("*.swift")):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for pattern, vocabulary in RULES:
            match = pattern.search(line)
            if not match:
                continue
            for name in LITERAL.findall(line[match.end():]):
                if not NAME_SHAPED.match(name):
                    continue
                # `Image(systemName:)` matches both rules; the label wins.
                if vocabulary == "asset" and re.search(r'system(?:Image|Name):', line):
                    continue
                checked += 1
                if vocabulary == "sf" and name not in known:
                    bad.append((path, number, f'unknown SF Symbol "{name}"'))
                elif vocabulary == "asset" and name not in assets:
                    bad.append((path, number, f'no asset named "{name}" in any .xcassets'))
            break

for path, number, message in bad:
    print(f"{path.relative_to(root)}:{number}: {message}")

print(f"checked {checked} name reference(s), {len(bad)} unknown")
sys.exit(1 if bad else 0)
PYTHON
