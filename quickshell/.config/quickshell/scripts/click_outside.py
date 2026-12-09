#!/usr/bin/env python3
"""Popup dışına yapılan gerçek fare tıklamalarını dinler.
Tıklamayı yakalamaz; yalnızca okur, bu yüzden alttaki uygulama tıklamayı normal alır.
/tmp/qs_popup_rect veya /tmp/qs_island_rect varsa ve imleç dikdörtgenlerin
dışındaysa popup'ı kapatır. Giriş aygıtları periyodik olarak yeniden taranır;
böylece kablosuz fare kopup geri bağlandığında da çalışmaya devam eder.
"""
import glob
import os
import select
import struct
import subprocess
import time

RECT = "/tmp/qs_popup_rect"
ISLAND_RECT = "/tmp/qs_island_rect"
RECT_FILES = [RECT, ISLAND_RECT]
BTN = {0x110, 0x111, 0x112}  # left, right, middle
EV_KEY = 1


def setup_env():
    if "HYPRLAND_INSTANCE_SIGNATURE" not in os.environ:
        dirs = glob.glob("/run/user/%d/hypr/*" % os.getuid())
        if dirs:
            os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = os.path.basename(
                max(dirs, key=os.path.getmtime)
            )


def open_devices():
    devices = []
    for path in glob.glob("/dev/input/event*"):
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            devices.append(fd)
        except (PermissionError, FileNotFoundError):
            pass
    return devices


def cursor_pos():
    try:
        out = subprocess.check_output(["hyprctl", "cursorpos"], text=True, timeout=1).strip()
        x, y = out.split(",")
        return int(x), int(y)
    except Exception:
        return None


def outside_popup(x, y):
    rects = []
    for path in RECT_FILES:
        try:
            with open(path, "r", encoding="utf-8") as f:
                rx, ry, rw, rh = [int(v) for v in f.read().split()[:4]]
            rects.append((rx, ry, rw, rh))
        except Exception:
            pass
    if not rects:
        return False
    for rx, ry, rw, rh in rects:
        if rx <= x <= rx + rw and ry <= y <= ry + rh:
            return False
    return True


def close_popup():
    try:
        subprocess.Popen(
            ["qs", "ipc", "call", "shell", "close"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def main():
    setup_env()
    devices = open_devices()
    last = 0.0
    last_scan = 0.0
    while True:
        # Yeni/geri bağlanan fare ve klavyeleri periyodik olarak yakala.
        if time.time() - last_scan > 5.0:
            for fd in devices:
                try:
                    os.close(fd)
                except OSError:
                    pass
            devices = open_devices()
            last_scan = time.time()
            if not devices:
                time.sleep(1)
                continue
        try:
            readable, _, _ = select.select(devices, [], [], 1.0)
        except (OSError, ValueError):
            for fd in devices:
                try:
                    os.close(fd)
                except OSError:
                    pass
            devices = open_devices()
            last_scan = time.time()
            if not devices:
                time.sleep(1)
            continue
        for fd in readable:
            try:
                data = os.read(fd, 24 * 64)
            except OSError:
                try:
                    devices.remove(fd)
                    os.close(fd)
                except (ValueError, OSError):
                    pass
                continue
            for off in range(0, len(data) - 23, 24):
                _sec, _usec, typ, code, value = struct.unpack_from("llHHi", data, off)
                if typ != EV_KEY or code not in BTN or value != 1:
                    continue
                now = time.time()
                if now - last < 0.12:
                    continue
                last = now
                if not any(os.path.exists(p) for p in RECT_FILES):
                    continue
                pos = cursor_pos()
                if pos and outside_popup(pos[0], pos[1]):
                    close_popup()


if __name__ == "__main__":
    main()
