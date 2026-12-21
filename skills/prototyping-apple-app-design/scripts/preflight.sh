#!/bin/bash
# Every check that is cheaper than a build, in one command.
#
#   preflight.sh path/to/prototype
#
# Run this before the first build of a session and again before capturing. Each check
# exists because the mistake it catches is invisible until much later: a name collision
# surfaces as twenty unrelated errors in someone else's file, a broken symbol renders as
# empty space, and a screen missing from the catalog is simply never reviewed.
#
# Judgment calls are not in here. This is only the mechanical set.

set -euo pipefail

ROOT="${1:-.}"
SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILED=0

section() { printf '\n== %s\n' "$1"; }

section "Symbol and asset names"
"$SCRIPTS/check-symbols.sh" "$ROOT" || FAILED=1

/usr/bin/python3 - "$ROOT" <<'PYTHON' || FAILED=1
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])
swift = sorted(root.rglob("*.swift"))
features = [p for p in swift if "/Features/" in p.as_posix()]
findings = []


def report(title, hits):
    print(f"\n== {title}")
    if not hits:
        print("   clean")
        return
    for path, number, text in hits:
        print(f"   {path.relative_to(root)}:{number}: {text}")
    findings.extend(hits)


# ── Names that collide with SwiftUI or Foundation ────────────────────────────
#
# A domain type called `Form` shadows SwiftUI's, so every `Form { }` in every view
# silently resolves to the wrong type. The compiler blames the views, not the
# declaration, so the cost lands on whoever wrote the screens.
RESERVED = {
    "Form", "List", "Section", "Text", "Image", "Button", "Label", "Link", "Menu",
    "Picker", "Slider", "Stepper", "Toggle", "Divider", "Spacer", "Group", "Grid",
    "GridRow", "Table", "TabView", "Tab", "NavigationStack", "NavigationLink",
    "ScrollView", "Circle", "Rectangle", "Capsule", "Path", "Shape", "View", "Color",
    "Font", "Gauge", "ProgressView", "Chart", "Preview", "State", "Binding",
    "Environment", "Namespace", "Animation", "Transaction", "Task", "Result", "Date",
    "Calendar", "Measurement", "Unit", "Notification", "Progress", "Alert", "Gradient",
    "Material", "Anchor", "Axis", "Edge", "Angle", "Transform",
}
DECL = re.compile(r'^\s*(?:public |internal |private |fileprivate |final )*'
                  r'(struct|enum|class|actor|protocol|typealias)\s+([A-Z][A-Za-z0-9_]*)')
hits = []
for path in swift:
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = DECL.match(line)
        if match and match.group(2) in RESERVED:
            hits.append((path, number,
                         f'`{match.group(1)} {match.group(2)}` shadows a system type — rename it'))
report("Type names colliding with SwiftUI/Foundation", hits)


# ── The seam ────────────────────────────────────────────────────────────────
hits = [(p, n, f"a view names a mock directly: {line.strip()[:60]}")
        for p in features
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
        if re.search(r'\bMock[A-Z]', line)]
report("Mock leaking into Features", hits)


# ── Determinism ─────────────────────────────────────────────────────────────
#
# A live clock makes two captures of the same screen disagree, and "2h ago" stops
# meaning anything. Screens read the model's fixed clock instead.
hits = [(p, n, "live clock in a view — use the model's fixed `now`")
        for p in features
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
        if re.search(r'\bDate\(\)', line)]
report("Live clock in Features", hits)


# ── Colour ──────────────────────────────────────────────────────────────────
hits = [(p, n, f"hardcoded colour: {line.strip()[:60]}")
        for p in swift
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
        if re.search(r'Color\(\s*(?:red|white|hue):|Color\(\.sRGB|#[0-9a-fA-F]{6}\b', line)
        and ".xcassets" not in p.as_posix()]
report("Hardcoded colours", hits)


# ── Deprecated preview API ──────────────────────────────────────────────────
hits = [(p, n, f"deprecated preview API: {line.strip()[:60]}")
        for p in swift
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
        if re.search(r'\.previewDevice|\.previewLayout|previewDisplayName|: *PreviewProvider', line)]
report("Deprecated preview API", hits)


# ── Screens the gallery cannot see ──────────────────────────────────────────
#
# An unregistered screen is invisible to both the gallery and shoot.sh, so it never
# gets reviewed.
catalog_files = [p for p in swift if p.name == "ScreenCatalog.swift"]
if catalog_files:
    catalog = catalog_files[0].read_text(encoding="utf-8")
    declared = {m.group(1)
                for p in swift
                for m in re.finditer(r'^\s*struct\s+([A-Za-z0-9_]*Screen)\s*:\s*View',
                                     p.read_text(encoding="utf-8"), re.M)}
    missing = sorted(n for n in declared if n not in catalog)
    report("Screens not registered in ScreenCatalog",
           [(catalog_files[0], 0, f"{n} is never referenced") for n in missing])

sys.exit(1 if findings else 0)
PYTHON

printf '\n'
if [ "$FAILED" -ne 0 ]; then
    echo "preflight: findings above need attention"
    exit 1
fi
echo "preflight: clean"
