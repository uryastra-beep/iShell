#!/bin/sh
# One "Key|Value" line per fact, for the About pane.
os=$(. /etc/os-release 2>/dev/null; echo "$PRETTY_NAME")
cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ *//')
mem=$(awk '/MemTotal/{printf "%.1f GB", $2/1048576}' /proc/meminfo)
disk=$(df -h --output=used,size "$HOME" | tail -1 | awk '{print $1 " / " $2}')
gpu=$(lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -1 | sed 's/^[^:]*: //; s/^[^:]*: //')
printf 'Name|%s\n' "$(hostname)"
printf 'Operating System|%s\n' "$os"
printf 'Kernel|%s\n' "$(uname -r)"
printf 'Processor|%s\n' "$cpu"
[ -n "$gpu" ] && printf 'Graphics|%s\n' "$gpu"
printf 'Memory|%s\n' "$mem"
printf 'Storage|%s\n' "$disk"
printf 'Uptime|%s\n' "$(uptime -p | sed 's/^up //')"
