#!/usr/bin/env bash
set -euo pipefail
out="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$out"
file="$out/iShell-$(date +%Y%m%d-%H%M%S).png"
if [[ "${1:-}" = --full ]]; then grim "$file"
elif command -v slurp >/dev/null; then grim -g "$(slurp)" "$file"
else grim "$file"; fi
if [[ "${1:-}" = --edit ]] && command -v satty >/dev/null; then satty --filename "$file"; fi
notify-send -a iShell "Screenshot saved" "$file"
