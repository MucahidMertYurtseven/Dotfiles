#!/usr/bin/env python3

import json, subprocess, select, os, sys

data = json.loads(subprocess.check_output(['hyprctl', 'devices', '-j']))
touchpad_name = ''
for m in data.get('mice', []):
    if 'touchpad' in m['name'].lower():
        touchpad_name = m['name']
        break

if not touchpad_name:
    sys.exit(0)

mouse_events = []
for ev in (f'/dev/input/event{i}' for i in range(32)):
    if not os.path.exists(ev):
        continue
    prop = subprocess.run(
        ['udevadm', 'info', '-q', 'property', '-n', ev],
        capture_output=True, text=True
    ).stdout
    if 'ID_INPUT_MOUSE=1' in prop and 'ID_INPUT_TOUCHPAD' not in prop:
        mouse_events.append(ev)

mouse_active = False
if mouse_events:
    fds = []
    for ev in mouse_events:
        try:
            fd = os.open(ev, os.O_RDONLY | os.O_NONBLOCK)
            os.read(fd, 65536)  # flush stale events
            fds.append(fd)
        except (PermissionError, BlockingIOError):
            continue

    if fds:
        r, _, _ = select.select(fds, [], [], 0.5)
        mouse_active = bool(r)
        for fd in fds:
            os.close(fd)

name_escaped = touchpad_name.replace("'", "\\'")
state = 'false' if mouse_active else 'true'
subprocess.run(['hyprctl', 'eval', f"hl.device({{ name = '{name_escaped}', enabled = {state} }})"])
