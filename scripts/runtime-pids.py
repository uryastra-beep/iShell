#!/usr/bin/env python3
"""Find only a Quickshell process for an exact public checkout path."""
import os,sys
from pathlib import Path
expected=str(Path(sys.argv[1]).resolve())
for process in Path('/proc').iterdir():
    if not process.name.isdigit():continue
    try:
        if process.stat().st_uid!=os.getuid():continue
        args=(process/'cmdline').read_bytes().decode().strip('\0').split('\0')
        if Path(args[0]).name not in ('qs','quickshell'):continue
        if '-p' in args and args.index('-p')+1<len(args) and str(Path(args[args.index('-p')+1]).resolve())==expected:print(process.name)
    except (OSError,ValueError,IndexError,UnicodeError):pass
