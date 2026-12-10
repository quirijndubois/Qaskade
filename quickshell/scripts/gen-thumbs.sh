#!/usr/bin/env bash
# Generate low-res thumbnails for all wallpapers into ~/wallpapers/.thumbs/,
# including subfolders: wallpapers/nature/forest.jpg -> .thumbs/nature/forest.jpg.
# Thumbnails whose wallpaper is gone are removed.
# Requires: ffmpeg (or ImageMagick convert as fallback)
# Usage: gen-thumbs.sh [--width N]  (default 400px wide)

WP_DIR="$HOME/wallpapers"
THUMB_DIR="$WP_DIR/.thumbs"
WIDTH=400

while [[ $# -gt 0 ]]; do
    case "$1" in
        --width) WIDTH="$2"; shift 2 ;;
        *) shift ;;
    esac
done

[[ -d "$WP_DIR" ]] || exit 0
mkdir -p "$THUMB_DIR"

if command -v ffmpeg &>/dev/null; then
    tool=ffmpeg
elif command -v magick &>/dev/null; then
    tool=magick
elif command -v convert &>/dev/null; then
    tool=convert
else
    echo "error: need ffmpeg or ImageMagick" >&2
    exit 1
fi

total=0
done_count=0
skip=0

# Hidden files and folders (.thumbs, …) are skipped; -L follows symlinks.
while IFS= read -r -d '' f; do
    (( total++ ))
    rel="${f#"$WP_DIR"/}"
    out="$THUMB_DIR/$rel"
    if [[ -f "$out" && "$out" -nt "$f" ]]; then
        (( skip++ ))
        continue
    fi
    mkdir -p "$(dirname "$out")"
    case "$tool" in
        ffmpeg)  ffmpeg -y -loglevel error -i "$f" -vf "scale=${WIDTH}:-2" "$out" 2>/dev/null ;;
        magick)  magick "$f" -resize "${WIDTH}x>" "$out" 2>/dev/null ;;
        convert) convert "$f" -resize "${WIDTH}x>" "$out" 2>/dev/null ;;
    esac
    (( done_count++ ))
    echo "[${done_count}] $rel" >&2
done < <(find -L "$WP_DIR" -mindepth 1 -name '.*' -prune -o -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \) \
    -print0 2>/dev/null)

# Drop thumbnails of wallpapers that were deleted or moved, then empty folders.
removed=0
while IFS= read -r -d '' t; do
    rel="${t#"$THUMB_DIR"/}"
    if [[ ! -f "$WP_DIR/$rel" ]]; then
        rm -f "$t"
        (( removed++ ))
    fi
done < <(find "$THUMB_DIR" -type f -print0)
find "$THUMB_DIR" -mindepth 1 -type d -empty -delete 2>/dev/null

echo "done: ${done_count} generated, ${skip} up-to-date, ${removed} removed, ${total} total" >&2
