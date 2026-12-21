#!/bin/bash
# Compose captures into one grid image, so a variant/state matrix can be compared in a
# single look instead of opened one file at a time.
#
#   contact-sheet.sh --project DIR --out /tmp/sheet.png
#   contact-sheet.sh --out /tmp/today.png DIR/.shots/today-*.png
#
# Prints the cell order so each tile can be named when discussing the sheet.
# Reviewing the sheet replaces neither reading a full-size capture when something looks
# wrong, nor the checks in REFERENCE.md "Reading a capture".

set -euo pipefail

OUT=""
COLUMNS=0
CELL_WIDTH=320
PROJECT=""
FILES=()

while [ $# -gt 0 ]; do
    case "$1" in
        --out) OUT="$2"; shift 2 ;;
        --columns) COLUMNS="$2"; shift 2 ;;
        --cell-width) CELL_WIDTH="$2"; shift 2 ;;
        --project) PROJECT="$2"; shift 2 ;;
        -*) echo "unknown option: $1" >&2; exit 64 ;;
        *) FILES+=("$1"); shift ;;
    esac
done

[ -n "$OUT" ] || { echo "error: --out is required" >&2; exit 64; }

if [ -n "$PROJECT" ] && [ ${#FILES[@]} -eq 0 ]; then
    while IFS= read -r f; do FILES+=("$f"); done < <(find "$PROJECT/.shots" -name '*.png' | sort)
fi
[ ${#FILES[@]} -gt 0 ] || { echo "error: no input images" >&2; exit 64; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# sips does the decoding and scaling; BMP is trivial to parse, which keeps this script
# free of any image library.
index=0
for f in "${FILES[@]}"; do
    printf -v padded "%03d" "$index"
    sips -s format bmp --resampleWidth "$CELL_WIDTH" "$f" --out "$WORK/$padded.bmp" >/dev/null 2>&1
    echo "$index  $(basename "$f")"
    index=$((index + 1))
done

/usr/bin/python3 - "$WORK" "$OUT" "$COLUMNS" <<'PYTHON'
import math, pathlib, struct, sys, zlib

work, out, columns = pathlib.Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])
GAP, BG = 12, 28


def read_bmp(path):
    data = path.read_bytes()
    offset, width, height = struct.unpack_from("<I", data, 10)[0], *struct.unpack_from("<ii", data, 18)
    depth = struct.unpack_from("<H", data, 28)[0]
    if depth not in (24, 32):
        raise SystemExit(f"unexpected BMP depth {depth} in {path}")
    step = depth // 8
    flip = height > 0
    height = abs(height)
    stride = (width * step + 3) // 4 * 4
    rows = []
    for y in range(height):
        start = offset + y * stride
        row = data[start:start + width * step]
        # BMP stores BGR(A); swap to RGB and drop any alpha.
        rows.append(bytes(
            b for x in range(width)
            for b in (row[x * step + 2], row[x * step + 1], row[x * step])
        ))
    return width, height, (rows[::-1] if flip else rows)


tiles = [read_bmp(p) for p in sorted(work.glob("*.bmp"))]
if not tiles:
    raise SystemExit("no tiles to compose")

cols = columns if columns > 0 else min(len(tiles), max(1, round(math.sqrt(len(tiles) * 1.6))))
rows_count = math.ceil(len(tiles) / cols)
cell_w = max(t[0] for t in tiles)
cell_h = max(t[1] for t in tiles)

sheet_w = cols * cell_w + GAP * (cols + 1)
sheet_h = rows_count * cell_h + GAP * (rows_count + 1)
canvas = [bytearray([BG] * (sheet_w * 3)) for _ in range(sheet_h)]

for i, (w, h, pixels) in enumerate(tiles):
    cx = GAP + (i % cols) * (cell_w + GAP)
    cy = GAP + (i // cols) * (cell_h + GAP)
    for y, row in enumerate(pixels):
        canvas[cy + y][cx * 3:cx * 3 + len(row)] = row

raw = b"".join(b"\x00" + bytes(row) for row in canvas)


def chunk(tag, payload):
    body = tag + payload
    return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body))


png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", sheet_w, sheet_h, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(raw, 6))
       + chunk(b"IEND", b""))
pathlib.Path(out).write_bytes(png)
print(f"wrote {out} ({sheet_w}x{sheet_h}, {len(tiles)} tiles, {cols} columns)")
PYTHON
