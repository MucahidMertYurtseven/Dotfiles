#!/usr/bin/env python3
"""Popup dışına yapılan gerçek fare/dokunma tıklamalarını dinler.

Tıklamayı yakalamaz; yalnızca okur, bu yüzden alttaki uygulama tıklamayı
normal alır. /tmp/qs_popup_rect veya /tmp/qs_island_rect varsa ve imleç
(veya dokunma noktası) dikdörtgenlerin dışındaysa popup'ı kapatır.

Yarış önlemi (HCI): tıklama anında ekranda olan popup'ın kimliği, tıklamadan
önce alınan anlık görüntüden okunur ve yalnızca o popup için "closeIf"
çağrılır. Böylece popup açıkken başka bir bar öğesine tıklayıp yeni bir popup
açıldığında yeni popup yanlışlıkla kapanmaz.

Dokunmatik: EV_ABS koordinatları cihazın eksen aralığından ekran
koordinatına çevrilir; Hyprland imleci taşımasa da dış dokunma kapatır.
"""
import fcntl
import glob
import json
import os
import select
import struct
import subprocess
import time

RECT = "/tmp/qs_popup_rect"
ISLAND_RECT = "/tmp/qs_island_rect"
RECT_FILES = [RECT, ISLAND_RECT]
LOG = "/tmp/clickwatch.log"
BTN = {0x110, 0x111, 0x112, 0x14A}  # left, right, middle, BTN_TOUCH
EV_KEY = 1
EV_ABS = 3
ABS_X = 0
ABS_Y = 1
ABS_MT_X = 0x35
ABS_MT_Y = 0x36
EVIOCGABS = 0x80184540
EVIOCGPROP = 0x80084509
INPUT_PROP_DIRECT = 0x02
INPUT_PROP_BUTTONPAD = 0x04

dev_state = {}          # fd -> {"x": raw, "y": raw, "rx": (min,max), "ry": (min,max)}
_screen_size = (0, 0)
_screen_ts = 0.0


def setup_env():
    if "HYPRLAND_INSTANCE_SIGNATURE" not in os.environ:
        dirs = glob.glob("/run/user/%d/hypr/*" % os.getuid())
        if dirs:
            os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = os.path.basename(
                max(dirs, key=os.path.getmtime)
            )


def screen_rect():
    """Dokunmatik için dahili ekranın global dikdörtgeni (x, y, w, h)."""
    global _screen_size, _screen_ts
    if time.time() - _screen_ts < 5.0 and _screen_size[0] > 0:
        return _screen_size
    try:
        out = subprocess.check_output(
            ["hyprctl", "monitors", "-j"], text=True, timeout=1
        )
        mons = json.loads(out)
        if mons:
            internal = next((m for m in mons
                             if str(m.get("name", "")).startswith(("eDP", "DSI", "LVDS"))), None)
            m = internal or next((m for m in mons if m.get("focused")), mons[0])
            sc = float(m.get("scale", 1.0) or 1.0)
            _screen_size = (int(m.get("x", 0)), int(m.get("y", 0)),
                            int(round(int(m.get("width", 0)) / sc)),
                            int(round(int(m.get("height", 0)) / sc)))
            _screen_ts = time.time()
    except Exception:
        pass
    return _screen_size


def is_direct(fd):
    """Touchscreen mi? (INPUT_PROP_DIRECT). Touchpad'lerde false."""
    try:
        buf = bytearray(8)
        fcntl.ioctl(fd, EVIOCGPROP, buf, True)
        bits = struct.unpack("<Q", buf)[0]
        # DIRECT biti 0x02; BUTTONPAD (0x04) varsa bu bir touchpad'dir.
        return bool(bits & INPUT_PROP_DIRECT) and not bool(bits & INPUT_PROP_BUTTONPAD)
    except Exception:
        return False


def abs_range(fd, code):
    try:
        buf = bytearray(24)
        fcntl.ioctl(fd, EVIOCGABS + code, buf, True)
        vals = struct.unpack("<6i", buf)
        mn, mx = vals[1], vals[2]
        if mx > mn:
            return (mn, mx)
    except Exception:
        pass
    return None


def log(msg):
    try:
        if os.path.exists(LOG) and os.path.getsize(LOG) > 1_000_000:
            open(LOG, "w").close()
        with open(LOG, "a", encoding="utf-8") as f:
            f.write("%.3f %s\n" % (time.time(), msg))
    except Exception:
        pass


devices = []
paths = {}


def scan_devices():
    """Var olan fd'leri kapatmadan yalnızca yeni cihazları ekle."""
    for path in glob.glob("/dev/input/event*"):
        if path in paths:
            continue
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        except (PermissionError, FileNotFoundError):
            continue
        rx = abs_range(fd, ABS_X) or abs_range(fd, ABS_MT_X)
        ry = abs_range(fd, ABS_Y) or abs_range(fd, ABS_MT_Y)
        try:
            dev_name = open("/sys/class/input/%s/device/name" % os.path.basename(path)).read().strip()
        except Exception:
            dev_name = os.path.basename(path)
        dev_state[fd] = {"x": None, "y": None, "rx": rx, "ry": ry,
                         "direct": is_direct(fd), "name": dev_name,
                         "touch_start": 0.0, "touch_x": None, "touch_y": None,
                         "touch_moved": False, "touch_handled": False,
                         "touch_cursor": None}
        paths[path] = fd
        devices.append(fd)


def drop_device(fd):
    try:
        devices.remove(fd)
    except ValueError:
        pass
    for path, f in list(paths.items()):
        if f == fd:
            del paths[path]
    dev_state.pop(fd, None)
    try:
        os.close(fd)
    except OSError:
        pass


def cursor_pos():
    try:
        out = subprocess.check_output(["hyprctl", "cursorpos"], text=True, timeout=1).strip()
        x, y = out.split(",")
        return int(x), int(y)
    except Exception:
        return None


def touch_pos(fd):
    st = dev_state.get(fd)
    if not st or st["x"] is None or st["y"] is None:
        return None
    if not st["rx"] or not st["ry"]:
        return None
    sx, sy, sw, sh = screen_rect()
    if sw <= 0 or sh <= 0:
        return None
    rx, ry = st["rx"], st["ry"]
    x = sx + (st["x"] - rx[0]) / max(1, rx[1] - rx[0]) * sw
    y = sy + (st["y"] - ry[0]) / max(1, ry[1] - ry[0]) * sh
    return int(round(x)), int(round(y))


def read_state():
    """Aktif popup dikdörtgenleri + kimliği (type, screen) döndürür."""
    rects = []
    name = ""
    screen = ""
    opened_at = 0.0
    for path in RECT_FILES:
        try:
            with open(path, "r", encoding="utf-8") as f:
                parts = f.read().split()
            rx, ry, rw, rh = [int(float(v)) for v in parts[:4]]
            rects.append((rx, ry, rw, rh))
            if len(parts) >= 5:
                name = parts[4]
            if len(parts) >= 6:
                screen = parts[5]
            if len(parts) >= 7:
                try:
                    opened_at = float(parts[6])
                except Exception:
                    opened_at = 0.0
        except Exception:
            pass
    return rects, name, screen, opened_at


def outside_popup(rects, x, y, margin=0):
    if not rects:
        return False
    # Üst bar bandı: buradaki tıklamalar bar kontrolleridir; popup kapatmaz.
    if y < 60:
        return False
    for rx, ry, rw, rh in rects:
        if (rx - margin) <= x <= (rx + rw + margin) and (ry - margin) <= y <= (ry + rh + margin):
            return False
    return True


def check_touch_hold(rects, name, screen):
    """Touchpad tap: parmak 80 ms hareketsizse kalkışı beklemeden kapat."""
    if not rects:
        return
    now = time.time()
    for fd, st in list(dev_state.items()):
        if st.get("direct"):
            continue
        start = st.get("touch_start") or 0
        if not start or st.get("touch_handled") or st.get("touch_moved"):
            continue
        elapsed = now - start
        if elapsed < 0.16:
            continue
        if elapsed > 0.5:
            continue
        pos = cursor_pos()
        if pos:
            sc = st.get("touch_cursor")
            if sc and ((pos[0] - sc[0]) ** 2 + (pos[1] - sc[1]) ** 2) ** 0.5 > 5:
                st["touch_moved"] = True
                continue
        if pos and outside_popup(rects, pos[0], pos[1], 6):
            log("TOUCH-HOLD close name=%s screen=%s dev=%s pos=%s age=%.0f" %
                (name, screen, st.get("name"), pos, elapsed * 1000))
            close_popup(name, screen)
            st["touch_handled"] = True


def close_popup(name="", screen=""):
    # qs süreci başlatmak yerine dosyaya yaz: quickshell anında okur.
    try:
        with open("/tmp/qs_close_request", "w", encoding="utf-8") as f:
            f.write("%s %s %d\n" % (name or "", screen or "", time.time_ns()))
        return
    except Exception:
        pass
    try:
        if name:
            cmd = ["qs", "ipc", "call", "shell", "closeIf", name, screen]
        else:
            cmd = ["qs", "ipc", "call", "shell", "close"]
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass


def main():
    setup_env()
    scan_devices()
    last = 0.0
    last_scan = 0.0
    while True:
        # Yeni cihazları periyodik ekle; mevcut fd'leri kapatma (event kaybı olmasın).
        if time.time() - last_scan > 1.0:
            scan_devices()
            last_scan = time.time()
            if not devices:
                time.sleep(1)
                continue

        # Tıklamadan ÖNCEKİ durum: popup açıksa kimliğiyle birlikte sakla.
        rects, name, screen, opened_at = read_state()

        try:
            readable, _, _ = select.select(devices, [], [], 0.05)
        except (OSError, ValueError):
            for fd in list(devices):
                drop_device(fd)
            scan_devices()
            last_scan = time.time()
            if not devices:
                time.sleep(1)
            continue

        check_touch_hold(rects, name, screen)

        for fd in readable:
            try:
                data = os.read(fd, 24 * 64)
            except OSError:
                drop_device(fd)
                continue

            for off in range(0, len(data) - 23, 24):
                _sec, _usec, typ, code, value = struct.unpack_from("llHHi", data, off)

                # Dokunma/drag koordinatlarını biriktir
                if typ == EV_ABS:
                    st = dev_state.get(fd)
                    if st is not None:
                        if code in (ABS_X, ABS_MT_X):
                            st["x"] = value
                        elif code in (ABS_Y, ABS_MT_Y):
                            st["y"] = value
                        if st.get("touch_start") and st["x"] is not None and st["y"] is not None:
                            if st["touch_x"] is not None and st["rx"] and st["ry"]:
                                sx, sy, sw, sh = screen_rect()
                                dx = (st["x"] - st["touch_x"]) / max(1, st["rx"][1] - st["rx"][0]) * max(1, sw)
                                dy = (st["y"] - st["touch_y"]) / max(1, st["ry"][1] - st["ry"][0]) * max(1, sh)
                                if (dx * dx + dy * dy) ** 0.5 > 25:
                                    st["touch_moved"] = True
                    continue

                if typ == 2:  # EV_REL: imleç/scroll hareketi tap'i iptal eder
                    st = dev_state.get(fd)
                    if st is not None and st.get("touch_start"):
                        st["touch_moved"] = True
                    continue

                if typ != EV_KEY:
                    continue

                # ESC: popup açıksa kapat (tuşu tüketmeden; uygulamaya da gider)
                if code == 1 and value == 1:
                    if rects:
                        log("ESC close name=%s screen=%s rects=%s" % (name, screen, rects))
                        close_popup(name, screen)
                    continue

                if code not in BTN:
                    continue
                # BTN_TOUCH release (0) de gerekli; diğer butonlarda sadece basış.
                if value != 1 and not (code == 0x14A and value == 0):
                    continue

                st = dev_state.get(fd)

                if not rects:
                    continue

                if code == 0x14A:
                    st = dev_state.get(fd)
                    if not st:
                        continue

                    if st.get("direct"):
                        # Gerçek dokunmatik ekran: basış anında mutlak koordinat
                        if value != 1:
                            continue
                        pos = touch_pos(fd)
                        if pos is None:
                            continue
                        margin = 6
                    else:
                        # Touchpad: tap-to-click ayrımı.
                        # 350 ms'den kısa ve <14 px hareket = tap (click gibi).
                        if value == 1:
                            st["touch_start"] = time.time()
                            st["touch_x"] = st["x"]
                            st["touch_y"] = st["y"]
                            st["touch_cursor"] = cursor_pos()
                            st["touch_moved"] = False
                            st["touch_handled"] = False
                            continue
                        elif value == 0:
                            dur = time.time() - (st.get("touch_start") or 0)
                            moved = st.get("touch_moved", True)
                            handled = st.get("touch_handled", False)
                            st["touch_start"] = 0.0
                            st["touch_handled"] = False
                            if handled or dur <= 0 or dur > 0.5 or moved:
                                continue
                            pos = cursor_pos()
                            margin = 6
                        else:
                            continue
                else:
                    pos = cursor_pos()
                    margin = 0

                # Açılıştan sonra kısa koruma: touchpad teması/imleç oynatma
                # yanlışlıkla popup kapatmasın.
                age = (time.time() * 1000 - opened_at) if opened_at else -1

                if pos and outside_popup(rects, pos[0], pos[1], margin):
                    log("OUTSIDE close name=%s screen=%s code=%s dev=%s pos=%s rects=%s age=%.0f" %
                        (name, screen, hex(code), st.get("name", "?"), pos, rects, age))
                    close_popup(name, screen)


if __name__ == "__main__":
    main()
