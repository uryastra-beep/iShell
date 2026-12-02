#!/bin/sh
# windows-apply.sh ACTIVE INACTIVE : opacidad (0-100) de las ventanas de iShell (com.ishell.*).
# Vivo: regla con nombre en Hyprland (hyprctl eval, se reemplaza sola) + setprop en las ventanas abiertas.
# Persistente: ~/.config/ishell/windows.lua, que decorations.lua carga al arrancar.
A=${1:-95}; I=${2:-85}
a=$(awk "BEGIN{printf \"%.2f\", $A/100}"); i=$(awk "BEGIN{printf \"%.2f\", $I/100}")
R="hl.window_rule({ name = \"ishell-windows\", match = { class = \"^com\\\\.ishell\\\\..*\$\" }, opacity = \"$a override $i override\" })"
mkdir -p "$HOME/.config/ishell"
printf '%s\n' "$R" > "$HOME/.config/ishell/windows.lua"
hyprctl eval "$R" >/dev/null 2>&1
hyprctl clients -j | python3 -c "import json,sys;[print(c['address']) for c in json.load(sys.stdin) if c['class'].startswith('com.ishell.')]" | while read -r ad; do
  hyprctl setprop "address:$ad" opacity "$a" >/dev/null 2>&1
  hyprctl setprop "address:$ad" opacity_inactive "$i" >/dev/null 2>&1
done
