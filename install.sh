#!/usr/bin/env bash
# Install the public iShell preview in your home directory. Never installs packages or changes the session by default.
set -euo pipefail
D=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
DEST_HOME="${ISHELL_INSTALL_HOME:-$HOME}"
START=0; HYPR=0; DRY=0; CHECK=0; AIR=0
for argument in "$@"; do
 case "$argument" in
  --start) START=1 ;; --no-start) START=0 ;; --hypr) HYPR=1 ;; --dry-run) DRY=1 ;; --check) CHECK=1 ;; --airdrop) AIR=1 ;;
  -h|--help) printf '%s\n' 'Usage: bash install.sh [--check] [--dry-run] [--start] [--hypr] [--airdrop]' '  --airdrop  also install the AirDrop daemon (LocalSend v2) as the user service localsend-airdrop; needs openssl and curl' 'Default: install app launchers and configuration without starting or changing your current desktop.'; exit 0 ;;
  *) printf 'Unknown option: %s\n' "$argument" >&2; exit 2 ;;
 esac
done
missing=()
for program in qs hyprctl python3 ffmpeg grim fd wl-copy jq gio notify-send cmake ninja g++ pkg-config; do
 command -v "$program" >/dev/null 2>&1 || missing+=("$program")
done
python3 -c 'import PIL' >/dev/null 2>&1 || missing+=(python-pillow)
pkg-config --exists Qt6Quick Qt6Qml Qt6Gui 2>/dev/null || missing+=(qt6-declarative)
if ((${#missing[@]})); then
 printf 'Missing dependencies: %s\n' "${missing[*]}"
 printf '%s\n' 'On Arch-based Linux, install the required packages before continuing:' 'sudo pacman -S --needed quickshell hyprland python python-pillow ffmpeg grim slurp fd wl-clipboard jq glib2 libnotify cmake ninja gcc pkgconf qt6-declarative qt6-multimedia qt6-svg qt6-shadertools qt6-5compat qt6-tools inter-font'
 [[ "$DRY" = 1 ]] || exit 1
fi
[[ "$CHECK" = 1 ]] && { echo 'Dependency check passed.'; exit 0; }
if [[ "$DRY" = 1 ]]; then
 printf '%s\n' "Would register iShell from $D" 'Would create ~/.config/ishell defaults only if missing.' 'Would write app launchers and ~/.config/ishell/hyprland.lua with a backup if it exists.' "Start shell: $START; enable Hyprland integration: $HYPR"
 exit 0
fi
cfg="$DEST_HOME/.config/ishell"
apps="$DEST_HOME/.local/share/applications"
mkdir -p "$DEST_HOME/.local/bin" "$cfg" "$apps"
ln -sfn "$D/bin/ishell" "$DEST_HOME/.local/bin/ishell"
if [[ ! -f "$cfg/settings.json" ]]; then
 python3 - "$D" "$cfg/settings.json" <<'PY'
import json,sys
from pathlib import Path
json.dump({'appearance':'dark','language':'en','menuBar':{'style':'glass'},'wallpaper':{'source':str(Path(sys.argv[1])/'assets/wallpapers/iShell-Dusk.svg'),'fit':'fill'},'desktop':{'dock':True,'island':True},'cursor':{'theme':'astrax'}},open(sys.argv[2],'w'),indent=2)
PY
fi
[[ -f "$cfg/desktop.json" ]] || printf '{"macDock":{"enabled":true,"apps":["com.ishell.finder","com.ishell.notes","com.ishell.calendar","com.ishell.reminders","com.ishell.textedit"]},"island":{"enabled":true}}\n' > "$cfg/desktop.json"
[[ -e "$cfg/common" ]] || cp -R "$D/desktop/common" "$cfg/common"
[[ ! -f "$cfg/hyprland.lua" ]] || cp -p "$cfg/hyprland.lua" "$cfg/hyprland.lua.bak-$(date +%Y%m%d-%H%M%S)"
python3 - "$D" "$cfg/hyprland.lua" <<'PY'
import sys
from pathlib import Path
root=Path(sys.argv[1]);(Path(sys.argv[2])).write_text((root/'hypr/ishell-binds.lua.in').read_text().replace('@ISHELL@',str(root)))
PY
# Launcher arguments and icon paths are quoted for checkout paths containing spaces.
python3 - "$D" "$apps" <<'PY'
import sys
from pathlib import Path
root=Path(sys.argv[1]);dest=Path(sys.argv[2])
def quoted(path):return '"'+str(path).replace('\\','\\\\').replace('"','\\"').replace('`','\\`').replace('$','\\$')+'"'
for key,name,icon in [('finder','Finder','finder.png'),('textedit','TextEdit','textedit/app-icon.png'),('notes','Notes','notes/app-icon.png'),('calendar','Calendar','calendar/app-icon.png'),('reminders','Reminders','reminders/app-icon.png'),('photos','Photos','photos/app-icon.png'),('preview','Preview','preview/app-icon.png'),('freeform','Freeform','freeform/icon.png'),('voice-memos','Voice Memos','voice-memos/app-icon.png')]:
    (dest/f'com.ishell.{key}.desktop').write_text(f'[Desktop Entry]\nType=Application\nName={name}\nComment=iShell public preview\nExec={quoted(root/"scripts"/f"ishell-{key}")}\nIcon={root/"assets"/icon}\nTerminal=false\nCategories=Utility;\nStartupWMClass=com.ishell.{key}\n')
(dest/'com.ishell.settings.desktop').write_text(f'[Desktop Entry]\nType=Application\nName=iShell Settings\nExec={quoted(root/"bin/ishell")} settings\nIcon=preferences-system\nTerminal=false\nCategories=Settings;\n')
PY
sed "s#@ISHELL@#$D#g" "$D/apps/airdrop/ishell-airdrop.desktop.in" > "$apps/ishell-airdrop.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$apps" || true
if [[ "$AIR" = 1 ]]; then "$D/scripts/ishell-airdrop-service" install; fi
line='dofile(os.getenv("HOME") .. "/.config/ishell/hyprland.lua")'
hl="$DEST_HOME/.config/hypr/hyprland.lua"
if [[ "$HYPR" = 1 ]]; then
 [[ -f "$hl" ]] || { echo 'No Hyprland Lua config found. Installation remains available without autostart.'; exit 1; }
 if ! rg -qF 'ishell/hyprland.lua' "$hl" 2>/dev/null && ! grep -qF 'ishell/hyprland.lua' "$hl"; then
  cp -p "$hl" "$hl.bak-ishell-$(date +%Y%m%d-%H%M%S)"
  printf '\n-- iShell public preview\n%s\n' "$line" >> "$hl"
 fi
fi
printf '\n%s\n' 'iShell preview installed. Your running desktop was not changed.' "Start it when ready: $DEST_HOME/.local/bin/ishell start" 'The preview expects a Hyprland Lua setup. Back up your existing configuration before switching shells.' "Optional session integration: $line"
if [[ "$START" = 1 ]]; then "$D/bin/ishell" start; fi
