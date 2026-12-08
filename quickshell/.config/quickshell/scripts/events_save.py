#!/usr/bin/env python3
import sys
import pathlib

if len(sys.argv) < 2:
    sys.exit(1)
p = pathlib.Path.home() / ".local/share/quickshell/events.json"
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(sys.argv[1], encoding="utf-8")
