#!/usr/bin/env python3
import sys,time,subprocess
from pathlib import Path
kind=sys.argv[1];watch=sys.argv[2]=='watch';previous=None
while True:
    try:
        if kind=='brightness':
            line=subprocess.check_output(['brightnessctl','-m'],text=True,stderr=subprocess.DEVNULL).strip().split(',')
            values=[line[3].rstrip('%')]
        else:
            values=[]
            for label in ['capslock','numlock']:
                leds=list(Path('/sys/class/leds').glob('*::'+label))
                if leds:values.append(label+' '+(leds[0]/'brightness').read_text().strip())
        if values!=previous:
            for line in values:print(line,flush=True)
            previous=values
    except (OSError,subprocess.SubprocessError,IndexError):pass
    if not watch:break
    time.sleep(.5)
