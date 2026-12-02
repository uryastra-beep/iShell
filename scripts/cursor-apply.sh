#!/bin/sh
# Public edition uses an installed open cursor theme; no private plugin config is changed.
theme="${XCURSOR_THEME:-Adwaita}"
size="${XCURSOR_SIZE:-24}"
command -v hyprctl >/dev/null && hyprctl setcursor "$theme" "$size"
