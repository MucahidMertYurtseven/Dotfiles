"""Görsel duvar kağıdı kırpma/konumlandırma kanvası.

Doldur (kırp) modunda duvar kağıdının tamamı gösterilir; monitör en-boy oranında
yuvarlatılmış köşeli çerçeve seçilir. Çerçeve içinden sürüklenerek taşınır,
köşelerdeki kare tutamaçlardan sürüklenerek küçültülüp büyütülür (zoom).
"""
from __future__ import annotations

import os

import cairo
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk  # noqa: E402


def _rounded_rect(cr, x, y, w, h, r):
    r = max(0.0, min(float(r), abs(w) / 2.0, abs(h) / 2.0))
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -1.57079632679, 0)
    cr.arc(x + w - r, y + h - r, r, 0, 1.57079632679)
    cr.arc(x + r, y + h - r, r, 1.57079632679, 3.14159265359)
    cr.arc(x + r, y + r, r, 3.14159265359, 4.71238898038)
    cr.close_path()


class WallpaperCropEditor(Gtk.DrawingArea):
    def __init__(self, on_offsets=None, on_zoom=None):
        super().__init__()
        self.on_offsets = on_offsets
        self.on_zoom = on_zoom
        self.set_content_height(330)
        self.set_hexpand(True)
        self.set_draw_func(self._draw)
        self.pixbuf = None
        self.preview_pixbuf = None
        self.mode = "crop"
        self.mon_w = 1920
        self.mon_h = 1200
        self.ox = 0
        self.oy = 0
        self.zoom = 1.0
        self._frame = None
        self._img_rect = None
        self._drag = None
        drag = Gtk.GestureDrag()
        drag.connect("drag-begin", self._drag_begin)
        drag.connect("drag-update", self._drag_update)
        drag.connect("drag-end", self._drag_end)
        self.add_controller(drag)
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", self._on_motion)
        self.add_controller(motion)
        self._cursor_name = None

    # -- veri ------------------------------------------------------------------
    def set_source(self, path):
        self.pixbuf = None
        if path and os.path.isfile(path):
            try:
                self.pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path), 1400, 900, True)
            except GLib.Error:
                self.pixbuf = None
        self.queue_draw()

    def set_preview(self, pixbuf):
        self.preview_pixbuf = pixbuf
        self.queue_draw()

    def set_mode(self, mode):
        self.mode = mode or "crop"
        self.queue_draw()

    def set_monitor(self, w, h):
        self.mon_w = max(1, int(w))
        self.mon_h = max(1, int(h))
        self.queue_draw()

    def set_offsets(self, ox, oy, emit=False):
        self.ox = max(-100, min(100, int(round(float(ox)))))
        self.oy = max(-100, min(100, int(round(float(oy)))))
        self.queue_draw()
        if emit and self.on_offsets:
            self.on_offsets(self.ox, self.oy)

    def set_zoom(self, zoom, emit=False):
        try:
            z = max(1.0, min(4.0, round(float(zoom), 3)))
        except (TypeError, ValueError):
            z = 1.0
        changed = abs(z - self.zoom) > 1e-6
        self.zoom = z
        if changed:
            self.queue_draw()
        if emit and changed and self.on_zoom:
            self.on_zoom(self.zoom)

    # -- çizim -----------------------------------------------------------------
    def _placeholder(self, cr, w, h, msg):
        cr.select_font_face("Inter")
        cr.set_font_size(13)
        ext = cr.text_extents(msg)
        cr.set_source_rgb(0.58, 0.58, 0.62)
        cr.move_to((w - ext.width) / 2 - ext.x_bearing, h / 2)
        cr.show_text(msg)

    def _draw_image_rect(self, cr, width, height, pixbuf):
        pw, ph = pixbuf.get_width(), pixbuf.get_height()
        pad = 10
        scale = min((width - 2 * pad) / pw, (height - 2 * pad) / ph)
        dw, dh = pw * scale, ph * scale
        dx, dy = (width - dw) / 2, (height - dh) / 2
        return dx, dy, dw, dh, scale

    def _base_frame(self, dx, dy, dw, dh):
        aspect = self.mon_w / self.mon_h
        if dw / dh >= aspect:
            base_w, base_h = dh * aspect, dh
        else:
            base_w, base_h = dw, dw / aspect
        return base_w, base_h

    def _current_frame(self):
        if not self._img_rect:
            return None
        dx, dy, dw, dh = self._img_rect
        base_w, base_h = self._base_frame(dx, dy, dw, dh)
        z = max(1.0, float(self.zoom))
        fw, fh = base_w / z, base_h / z
        sx, sy = dw - fw, dh - fh
        fx = dx + (sx * (100 - self.ox) / 200.0 if sx > 1e-6 else 0.0)
        fy = dy + (sy * (100 - self.oy) / 200.0 if sy > 1e-6 else 0.0)
        return fx, fy, fw, fh, base_w, base_h

    def _draw_handles(self, cr, fx, fy, fw, fh):
        # Köşelerde kare tutamaçlar; kenar ortalarında ince tutamaç çubukları.
        # Hepsi köşeli (yuvarlatma yok).
        def square(cx, cy, w, h):
            x, y = cx - w / 2.0, cy - h / 2.0
            cr.rectangle(x, y, w, h)
            cr.set_source_rgba(0.11, 0.11, 0.14, 0.96)
            cr.fill_preserve()
            cr.set_source_rgb(0.95, 0.95, 0.98)
            cr.set_line_width(1.8)
            cr.stroke()

        for cx, cy in ((fx, fy), (fx + fw, fy), (fx, fy + fh), (fx + fw, fy + fh)):
            square(cx, cy, 10.0, 10.0)
        square(fx + fw / 2.0, fy, 24.0, 6.0)
        square(fx + fw / 2.0, fy + fh, 24.0, 6.0)
        square(fx, fy + fh / 2.0, 6.0, 24.0)
        square(fx + fw, fy + fh / 2.0, 6.0, 24.0)

    def _draw(self, _area, cr, width, height):
        cr.set_source_rgb(0.035, 0.035, 0.04)
        cr.paint()
        if self.mode == "crop":
            if self.pixbuf is None:
                self._img_rect = None
                self._frame = None
                self._placeholder(cr, width, height, "Duvar kağıdı seçilmedi veya açılamadı")
                return
            dx, dy, dw, dh, scale = self._draw_image_rect(cr, width, height, self.pixbuf)
            self._img_rect = (dx, dy, dw, dh)
            # Tam görsel (karartılmış zemin)
            cr.save()
            cr.translate(dx, dy)
            cr.scale(scale, scale)
            Gdk.cairo_set_source_pixbuf(cr, self.pixbuf, 0, 0)
            cr.paint()
            cr.restore()
            cr.set_source_rgba(0, 0, 0, 0.60)
            cr.rectangle(dx, dy, dw, dh)
            cr.fill()
            frame = self._current_frame()
            if frame is None:
                return
            fx, fy, fw, fh, _base_w, _base_h = frame
            self._frame = (fx, fy, fw, fh)
            # Seçili alan: köşeli (yuvarlatma yok) net çerçeve
            cr.save()
            cr.rectangle(fx, fy, fw, fh)
            cr.clip()
            cr.translate(dx, dy)
            cr.scale(scale, scale)
            Gdk.cairo_set_source_pixbuf(cr, self.pixbuf, 0, 0)
            cr.paint()
            cr.restore()
            # Köşeli çerçeve
            cr.rectangle(fx + 1.2, fy + 1.2, max(0.1, fw - 2.4), max(0.1, fh - 2.4))
            cr.set_source_rgba(0.75, 0.72, 0.95, 0.98)
            cr.set_line_width(2.4)
            cr.stroke()
            # Köşe + kenar tutamaçları
            self._draw_handles(cr, fx, fy, fw, fh)
        else:
            if self.preview_pixbuf is None:
                self._placeholder(cr, width, height, "Önizleme hazırlanıyor…")
                return
            dx, dy, dw, dh, scale = self._draw_image_rect(cr, width, height, self.preview_pixbuf)
            radius = max(8.0, min(16.0, min(dw, dh) * 0.05))
            cr.save()
            _rounded_rect(cr, dx, dy, dw, dh, radius)
            cr.clip()
            cr.translate(dx, dy)
            cr.scale(scale, scale)
            Gdk.cairo_set_source_pixbuf(cr, self.preview_pixbuf, 0, 0)
            cr.paint()
            cr.restore()
            _rounded_rect(cr, dx + 0.5, dy + 0.5, max(0.1, dw - 1), max(0.1, dh - 1), radius)
            cr.set_source_rgb(0.16, 0.16, 0.19)
            cr.set_line_width(1.0)
            cr.stroke()

    # -- sürükleme -------------------------------------------------------------
    def _apply_frame(self, fx, fy, fw, fh):
        if not self._img_rect:
            return
        dx, dy, dw, dh = self._img_rect
        sx, sy = dw - fw, dh - fh
        ox = 100 - 200 * (fx - dx) / sx if sx > 1e-6 else 0
        oy = 100 - 200 * (fy - dy) / sy if sy > 1e-6 else 0
        ox = int(round(max(-100, min(100, ox))))
        oy = int(round(max(-100, min(100, oy))))
        changed = (ox != self.ox or oy != self.oy)
        self.ox, self.oy = ox, oy
        self.queue_draw()
        if changed and self.on_offsets:
            self.on_offsets(ox, oy)

    def _handle_at(self, sx, sy):
        if not self._frame:
            return None
        fx, fy, fw, fh = self._frame
        for name, cx, cy in (("nw", fx, fy), ("ne", fx + fw, fy),
                             ("sw", fx, fy + fh), ("se", fx + fw, fy + fh)):
            if abs(sx - cx) <= 11.0 and abs(sy - cy) <= 11.0:
                return name
        mx, my = fx + fw / 2.0, fy + fh / 2.0
        if abs(sx - mx) <= 15.0 and abs(sy - fy) <= 8.0:
            return "n"
        if abs(sx - mx) <= 15.0 and abs(sy - (fy + fh)) <= 8.0:
            return "s"
        if abs(sx - fx) <= 8.0 and abs(sy - my) <= 15.0:
            return "w"
        if abs(sx - (fx + fw)) <= 8.0 and abs(sy - my) <= 15.0:
            return "e"
        return None

    def _on_motion(self, _ctl, x, y):
        name = None
        if self.mode == "crop" and self._frame:
            handle = self._handle_at(x, y)
            if handle in ("nw", "se"):
                name = "nwse-resize"
            elif handle in ("ne", "sw"):
                name = "nesw-resize"
            elif handle in ("n", "s"):
                name = "ns-resize"
            elif handle in ("e", "w"):
                name = "ew-resize"
            else:
                fx, fy, fw, fh = self._frame
                if fx <= x <= fx + fw and fy <= y <= fy + fh:
                    name = "grab"
        if name != self._cursor_name:
            self._cursor_name = name
            try:
                if name:
                    self.set_cursor(Gdk.Cursor.new_from_name(name, None))
                else:
                    self.set_cursor(None)
            except Exception:
                pass

    def _drag_begin(self, _gesture, sx, sy):
        self._drag = None
        if self.mode != "crop" or not self._frame or not self._img_rect:
            return
        fx, fy, fw, fh = self._frame
        handle = self._handle_at(sx, sy)
        if handle:
            self._drag = {
                "mode": "resize", "handle": handle, "sx": float(sx), "sy": float(sy),
                "fx": fx, "fy": fy, "fw": fw, "fh": fh,
                "base_w": fw * self.zoom, "base_h": fh * self.zoom,
            }
            return
        if fx <= sx <= fx + fw and fy <= sy <= fy + fh:
            self._drag = {
                "mode": "move", "ox": sx - fx, "oy": sy - fy,
                "fw": fw, "fh": fh, "sfx": fx, "sfy": fy,
            }
        else:
            dx, dy, dw, dh = self._img_rect
            nfx = min(max(sx - fw / 2, dx), dx + max(0, dw - fw))
            nfy = min(max(sy - fh / 2, dy), dy + max(0, dh - fh))
            self._drag = {
                "mode": "move", "ox": fw / 2, "oy": fh / 2,
                "fw": fw, "fh": fh, "sfx": nfx, "sfy": nfy,
            }
            self._apply_frame(nfx, nfy, fw, fh)

    def _commit_frame(self, base_w, base_h, nfx, nfy, nfw, nfh, center_axis=None):
        """Yuvarlanmış zoom + imaj sınırlarıyla çerçeveyi uygula."""
        dx, dy, dw, dh = self._img_rect
        aspect = self.mon_w / self.mon_h
        zoom = max(1.0, min(4.0, round(base_w / max(1e-6, nfw), 3)))
        real_w = base_w / zoom
        real_h = base_h / zoom
        # Konum: çağıranın verdiği sabit kenar/merkez korunur; imaj içine sığdır.
        if center_axis == "x":
            cx = nfx + nfw / 2.0
            nfx = cx - real_w / 2.0
        elif center_axis == "y":
            cy = nfy + nfh / 2.0
            nfy = cy - real_h / 2.0
        else:
            # sağ/alt kenar sabitse sol/üst zaten nfx/nfy; sol/üst sabitse aynı.
            pass
        nfx = max(dx, min(dx + dw - real_w, nfx))
        nfy = max(dy, min(dy + dh - real_h, nfy))
        sx_av = dw - real_w
        sy_av = dh - real_h
        ox = 100 - 200 * (nfx - dx) / sx_av if sx_av > 1e-6 else 0
        oy = 100 - 200 * (nfy - dy) / sy_av if sy_av > 1e-6 else 0
        ox = int(round(max(-100, min(100, ox))))
        oy = int(round(max(-100, min(100, oy))))
        changed_pos = (ox != self.ox or oy != self.oy)
        changed_zoom = abs(zoom - self.zoom) > 1e-6
        self.ox, self.oy, self.zoom = ox, oy, zoom
        self.queue_draw()
        if changed_pos and self.on_offsets:
            self.on_offsets(ox, oy)
        if changed_zoom and self.on_zoom:
            self.on_zoom(zoom)

    def _resize_frame(self, d, off_x, off_y):
        dx, dy, dw, dh = self._img_rect
        handle = d.get("handle") or d.get("corner") or "se"
        fx, fy, fw, fh = d["fx"], d["fy"], d["fw"], d["fh"]
        base_w = float(d.get("base_w") or (fw * self.zoom))
        base_h = float(d.get("base_h") or (fh * self.zoom))
        px = max(dx, min(dx + dw, d["sx"] + float(off_x)))
        py = max(dy, min(dy + dh, d["sy"] + float(off_y)))
        aspect = self.mon_w / self.mon_h
        if handle in ("n", "s", "e", "w"):
            self._resize_edge(d, handle, px, py, base_w, base_h, aspect)
            return
        # Köşe: karşı köşe sabit, en-boy oranı korunur.
        if handle == "nw":
            ax, ay = fx + fw, fy + fh
        elif handle == "ne":
            ax, ay = fx, fy + fh
        elif handle == "sw":
            ax, ay = fx + fw, fy
        else:
            ax, ay = fx, fy
        raw_w = (ax - px) if handle in ("nw", "sw") else (px - ax)
        raw_h = (ay - py) if handle in ("nw", "ne") else (py - ay)
        raw_w, raw_h = max(0.0, raw_w), max(0.0, raw_h)
        t = (raw_w * aspect + raw_h) / (aspect * aspect + 1.0)
        want_w = aspect * t
        min_w = base_w / 4.0
        avail_w = (ax - dx) if handle in ("nw", "sw") else (dx + dw - ax)
        avail_h = (ay - dy) if handle in ("nw", "ne") else (dy + dh - ay)
        max_w = max(min_w, min(base_w, avail_w, avail_h * aspect))
        nw = max(min_w, min(max_w, want_w))
        zoom = max(1.0, min(4.0, round(base_w / max(1e-6, nw), 3)))
        rw = base_w / zoom
        rh = base_h / zoom
        nfx = (ax - rw) if handle in ("nw", "sw") else ax
        nfy = (ay - rh) if handle in ("nw", "ne") else ay
        self._commit_frame(base_w, base_h, nfx, nfy, rw, rh)

    def _resize_edge(self, d, handle, px, py, base_w, base_h, aspect):
        dx, dy, dw, dh = self._img_rect
        fx, fy, fw, fh = d["fx"], d["fy"], d["fw"], d["fh"]
        cx, cy = fx + fw / 2.0, fy + fh / 2.0
        min_w, max_w_base = base_w / 4.0, base_w
        min_h, max_h_base = base_h / 4.0, base_h
        if handle in ("e", "w"):
            if handle == "e":
                anchor_x = fx
                want_w = px - anchor_x
                avail_w = dx + dw - anchor_x
            else:
                anchor_x = fx + fw
                want_w = anchor_x - px
                avail_w = anchor_x - dx
            avail_h = 2.0 * min(cy - dy, dy + dh - cy)
            max_w = max(min_w, min(max_w_base, avail_w, max(0.0, avail_h) * aspect))
            nw = max(min_w, min(max_w, max(0.0, want_w)))
            zoom = max(1.0, min(4.0, round(base_w / max(1e-6, nw), 3)))
            rw = base_w / zoom
            rh = base_h / zoom
            nfx = anchor_x if handle == "e" else anchor_x - rw
            nfy = cy - rh / 2.0
            self._commit_frame(base_w, base_h, nfx, nfy, rw, rh, center_axis=None)
        else:
            if handle == "s":
                anchor_y = fy
                want_h = py - anchor_y
                avail_h = dy + dh - anchor_y
            else:
                anchor_y = fy + fh
                want_h = anchor_y - py
                avail_h = anchor_y - dy
            avail_w = 2.0 * min(cx - dx, dx + dw - cx)
            max_h = max(min_h, min(max_h_base, avail_h, max(0.0, avail_w) / aspect))
            nh = max(min_h, min(max_h, max(0.0, want_h)))
            zoom = max(1.0, min(4.0, round(base_h / max(1e-6, nh), 3)))
            rw = base_w / zoom
            rh = base_h / zoom
            nfy = anchor_y if handle == "s" else anchor_y - rh
            nfx = cx - rw / 2.0
            self._commit_frame(base_w, base_h, nfx, nfy, rw, rh, center_axis=None)

    def _drag_update(self, _gesture, off_x, off_y):
        if not self._drag or not self._img_rect or not self._frame:
            return
        d = self._drag
        if d.get("mode") == "resize":
            self._resize_frame(d, off_x, off_y)
            return
        dx, dy, dw, dh = self._img_rect
        nfx = min(max(d["sfx"] + off_x, dx), dx + max(0, dw - d["fw"]))
        nfy = min(max(d["sfy"] + off_y, dy), dy + max(0, dh - d["fh"]))
        self._apply_frame(nfx, nfy, d["fw"], d["fh"])

    def _drag_end(self, _gesture, _off_x, _off_y):
        self._drag = None
