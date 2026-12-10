#!/bin/bash
WP_DIR="$HOME/wallpapers"
QS_DIR="$HOME/.config/quickshell"
INDEX="$QS_DIR/scripts/wallpaper_index.py"
PYTHON="$HOME/.conda/envs/pywalfox/bin/python3"

cat_name=""
[ -f "$QS_DIR/wallpaper-category" ] && cat_name=$(cat "$QS_DIR/wallpaper-category")

# Wallpapers in subfolders count too; a category is a tag, and every folder
# is a tag of the wallpapers in it (see wallpaper_index.py).
files=()
if [ -n "$cat_name" ] && [ "$cat_name" != "all" ]; then
    mapfile -t files < <(python3 "$INDEX" --tag "$cat_name" 2>/dev/null)
fi
# Fall back to all wallpapers if no category is pinned or it is empty
[ "${#files[@]}" -eq 0 ] && mapfile -t files < <(python3 "$INDEX" --list 2>/dev/null)

[ "${#files[@]}" -eq 0 ] && exit 1
wallpaper="$WP_DIR/${files[RANDOM % ${#files[@]}]}"

transitions=(fade left right top bottom wipe wave grow center any outer)
trans="${transitions[RANDOM % ${#transitions[@]}]}"
awww img --transition-type "$trans" --transition-duration 0.5 --transition-fps 60 "$wallpaper" &

colors=$("$PYTHON" "$QS_DIR/scripts/extract-palette.py" "$wallpaper") || exit 1

printf '%s' "$colors" > "$QS_DIR/custom-palette"
quickshell ipc -c default call theme setCustom
