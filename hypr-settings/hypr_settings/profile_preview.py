"""Görünüm profili görselleri: masaüstü maketi ve duvar kağıdı minyatürü.

Harici görsel bağımlılığı yoktur; Cairo ile çizilir. Maket, profilin bar/ada
modüllerini ve pencere çerçevesini birebir yansıtır: kapalı modüller çizilmez.
"""
from __future__ import annotations

import math
import time

import cairo
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, Gtk  # noqa: E402


def _rounded_rect(cr, x, y, w, h, r):
    r = max(0.0, min(float(r), w / 2.0, h / 2.0))
    if r <= 0.01:
        cr.rectangle(x, y, w, h)
        return
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cr.close_path()


def _set_rgb(cr, hex_color="#D4D4D4", alpha=1.0):
    h = str(hex_color or "#D4D4D4").strip().lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    if len(h) == 8:
        h = h[2:]
    if len(h) != 6:
        h = "D4D4D4"
    try:
        r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    except ValueError:
        r, g, b = 0.83, 0.83, 0.83
    cr.set_source_rgba(r, g, b, alpha)


def _draw_pixbuf_cover(cr, pixbuf, x, y, w, h, radius=0.0):
    if pixbuf is None:
        return
    pw, ph = pixbuf.get_width(), pixbuf.get_height()
    if pw < 1 or ph < 1:
        return
    s = max(w / pw, h / ph)
    dw, dh = pw * s, ph * s
    ox = x + (w - dw) / 2.0
    oy = y + (h - dh) / 2.0
    cr.save()
    if radius > 0:
        _rounded_rect(cr, x, y, w, h, radius)
    else:
        cr.rectangle(x, y, w, h)
    cr.clip()
    cr.translate(ox, oy)
    cr.scale(s, s)
    Gdk.cairo_set_source_pixbuf(cr, pixbuf, 0, 0)
    cr.paint()
    cr.restore()


def _text_center(cr, text, cx, cy, size, color="#F2F2F2", bold=False):
    cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL,
                        cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    cr.set_font_size(size)
    ext = cr.text_extents(text)
    _set_rgb(cr, color, 1.0)
    cr.move_to(cx - ext.width / 2.0 - ext.x_bearing, cy - ext.height / 2.0 - ext.y_bearing)
    cr.show_text(text)


class WallpaperThumb(Gtk.DrawingArea):
    """Küçük yuvarlatılmış duvar kağıdı görseli."""

    def __init__(self, width=76, height=48):
        super().__init__()
        self._w = width
        self._h = height
        self.pixbuf = None
        self.set_content_width(width)
        self.set_content_height(height)
        self.set_hexpand(False)
        self.set_valign(Gtk.Align.CENTER)
        self.set_draw_func(self._draw)

    def set_pixbuf(self, pixbuf):
        self.pixbuf = pixbuf
        self.queue_draw()

    def _draw(self, _area, cr, width, height):
        _rounded_rect(cr, 0, 0, width, height, 8)
        _set_rgb(cr, "#121216")
        cr.fill()
        if self.pixbuf is not None:
            _draw_pixbuf_cover(cr, self.pixbuf, 0, 0, width, height, radius=8)
        else:
            _set_rgb(cr, "#3A3A44")
            cr.set_line_width(1.4)
            cr.move_to(width * 0.18, height * 0.72)
            cr.line_to(width * 0.40, height * 0.42)
            cr.line_to(width * 0.55, height * 0.60)
            cr.line_to(width * 0.68, height * 0.46)
            cr.line_to(width * 0.84, height * 0.72)
            cr.stroke()
            cr.arc(width * 0.72, height * 0.30, width * 0.07, 0, 2 * math.pi)
            cr.fill()
        _rounded_rect(cr, 0.5, 0.5, max(0.1, width - 1), max(0.1, height - 1), 8)
        _set_rgb(cr, "#2A2A30")
        cr.set_line_width(1.0)
        cr.stroke()


class DesktopMockup(Gtk.DrawingArea):
    """Profilin görünümünü anlatan dış görsel: duvar kağıdı + bar/ada + pencere."""

    W = 1280.0
    H = 800.0

    def __init__(self):
        super().__init__()
        self.set_content_height(250)
        self.set_hexpand(True)
        self.set_draw_func(self._draw)
        self.pixbuf = None
        self.modules = {}
        self.window = {}
        self.accent = "#B0A6DD"
        self.empty_text = "Duvar kağıdı kayıtlı değil"
        self.base_w = 1280.0
        self.base_h = 800.0
        self.show_window = True
        self.draw_border = True
        self.margin = 2.0
        self.corner_radius = 14.0

    def set_monitor_size(self, w, h):
        try:
            w = float(w or 0)
            h = float(h or 0)
            if w > 0 and h > 0:
                ratio = max(0.3333, min(3.0, float(h) / float(w)))
                self.base_w = 1280.0
                self.base_h = 1280.0 * ratio
        except (TypeError, ValueError):
            self.base_h = 800.0
        self.queue_draw()

    def set_state(self, pixbuf=None, modules=None, window=None, accent="#B0A6DD",
                  empty_text="Duvar kağıdı kayıtlı değil", show_window=True):
        self.pixbuf = pixbuf
        self.modules = dict(modules or {})
        self.window = dict(window or {})
        self.accent = accent or "#B0A6DD"
        self.empty_text = empty_text
        self.show_window = bool(show_window)
        self.queue_draw()

    # -- çizim ----------------------------------------------------------------
    def _draw(self, _area, cr, width, height):
        if width <= 2 or height <= 2:
            return
        margin = float(getattr(self, "margin", 2.0))
        radius = float(getattr(self, "corner_radius", 14.0))
        s = min((width - 2 * margin) / self.base_w, (height - 2 * margin) / self.base_h)
        dw, dh = self.base_w * s, self.base_h * s
        ox, oy = (width - dw) / 2.0, (height - dh) / 2.0

        cr.save()
        _rounded_rect(cr, ox, oy, dw, dh, radius)
        cr.clip()
        cr.translate(ox, oy)
        cr.scale(s, s)

        if self.pixbuf is not None:
            _draw_pixbuf_cover(cr, self.pixbuf, 0, 0, self.base_w, self.base_h)
            # Üst barların okunması için hafif karartma
            grad = cairo.LinearGradient(0, 0, 0, 140)
            grad.add_color_stop_rgba(0, 0, 0, 0, 0.34)
            grad.add_color_stop_rgba(1, 0, 0, 0, 0.0)
            cr.set_source(grad)
            cr.rectangle(0, 0, self.base_w, 140)
            cr.fill()
        else:
            grad = cairo.LinearGradient(0, 0, self.base_w, self.base_h)
            grad.add_color_stop_rgb(0, 0.08, 0.08, 0.11)
            grad.add_color_stop_rgb(1, 0.035, 0.035, 0.045)
            cr.set_source(grad)
            cr.paint()
            _set_rgb(cr, "#1E1E28")
            cr.move_to(0, self.base_h)
            cr.line_to(240, 470)
            cr.line_to(420, 620)
            cr.line_to(640, 390)
            cr.line_to(900, 650)
            cr.line_to(1110, 470)
            cr.line_to(self.base_w, 620)
            cr.line_to(self.base_w, self.base_h)
            cr.close_path()
            cr.fill()
            _text_center(cr, self.empty_text, self.base_w / 2, self.base_h / 2, 26, "#7A7A84", True)

        if self.show_window:
            self._draw_mock_window(cr)
        self._draw_top_bar(cr)
        cr.restore()

        if getattr(self, "draw_border", True):
            _rounded_rect(cr, ox + 0.5, oy + 0.5, max(0.1, dw - 1), max(0.1, dh - 1), radius)
            _set_rgb(cr, "#34343C")
            cr.set_line_width(1.0)
            cr.stroke()

    def _module(self, key, default=True):
        return bool(self.modules.get(key, default))

    def _draw_top_bar(self, cr):
        bar_y, pill_h = 22.0, 36.0
        left_x = 38.0

        # Sol bar: workspace + sistem kaynağı
        if self._module("workspaces"):
            _rounded_rect(cr, left_x, bar_y, 156, pill_h, pill_h / 2)
            _set_rgb(cr, "#0A0A0C", 0.90)
            cr.fill_preserve()
            _set_rgb(cr, "#2C2C33")
            cr.set_line_width(1.6)
            cr.stroke()
            for i in range(4):
                cx = left_x + 28 + i * 30
                cy = bar_y + pill_h / 2
                if i == 1:
                    _rounded_rect(cr, cx - 10, cy - 10, 20, 20, 6)
                    _set_rgb(cr, self.accent, 1.0)
                    cr.fill()
                    _set_rgb(cr, "#0A0A0C")
                    cr.arc(cx, cy, 3.2, 0, 2 * math.pi)
                    cr.fill()
                else:
                    _set_rgb(cr, "#8A8A94")
                    cr.arc(cx, cy, 3.6, 0, 2 * math.pi)
                    cr.fill()
            left_x += 156 + 10

        if self._module("sysmon"):
            sw = 136.0
            _rounded_rect(cr, left_x, bar_y, sw, pill_h, pill_h / 2)
            _set_rgb(cr, "#0A0A0C", 0.90)
            cr.fill_preserve()
            _set_rgb(cr, "#2C2C33")
            cr.set_line_width(1.6)
            cr.stroke()
            for row, frac in enumerate((0.36, 0.62)):
                by = bar_y + 11 + row * 13
                _rounded_rect(cr, left_x + 16, by, 34, 5, 2.5)
                _set_rgb(cr, "#3A3A44")
                cr.fill()
                _rounded_rect(cr, left_x + 56, by, 64, 5, 2.5)
                _set_rgb(cr, "#2A2A32")
                cr.fill()
                _rounded_rect(cr, left_x + 56, by, 64 * frac, 5, 2.5)
                _set_rgb(cr, self.accent, 0.95)
                cr.fill()

        # Dinamik ada: üç yüzden hiçbiri açık değilse çizilmez.
        island_on = (self._module("clock") or self._module("media")
                     or self._module("weather"))
        if island_on:
            iw = 172.0
            ix = (self.base_w - iw) / 2.0
            _rounded_rect(cr, ix, bar_y, iw, pill_h, pill_h / 2)
            _set_rgb(cr, "#000000", 0.96)
            cr.fill_preserve()
            _set_rgb(cr, "#2E2E36")
            cr.set_line_width(1.8)
            cr.stroke()
            if self._module("clock"):
                _text_center(cr, time.strftime("%H:%M"), self.base_w / 2, bar_y + pill_h / 2 + 0.5,
                             19, "#F2F2F2", True)
            elif self._module("media"):
                self._draw_eq(cr, self.base_w / 2, bar_y + pill_h / 2)
            else:
                cx, cy = self.base_w / 2 - 24, bar_y + pill_h / 2
                _set_rgb(cr, self.accent)
                cr.arc(cx, cy, 7, 0, 2 * math.pi)
                cr.fill()
                for a in range(0, 360, 45):
                    rad = math.radians(a)
                    cr.move_to(cx + math.cos(rad) * 10, cy + math.sin(rad) * 10)
                    cr.line_to(cx + math.cos(rad) * 13, cy + math.sin(rad) * 13)
                cr.set_line_width(2.0)
                _set_rgb(cr, self.accent, 0.8)
                cr.stroke()
                _text_center(cr, "22°", self.base_w / 2 + 16, bar_y + pill_h / 2 + 0.5,
                             18, "#F2F2F2", True)

        # Sağ üst kapsül (tamamen kapatılabilir)
        if self._module("right_capsule"):
            icons = []
            if self._module("notifications"):
                icons.append("bell")
            icons += ["wifi", "bt", "battery", "brightness", "volume", "grid", "power"]
            item_ws = [52.0 if k == "battery" else 30.0 for k in icons]
            inner_w = sum(item_ws)
            cw = inner_w + 24.0
            cx0 = self.base_w - 38.0 - cw
            _rounded_rect(cr, cx0, bar_y, cw, pill_h, pill_h / 2)
            _set_rgb(cr, "#0A0A0C", 0.90)
            cr.fill_preserve()
            _set_rgb(cr, "#2C2C33")
            cr.set_line_width(1.6)
            cr.stroke()
            x = cx0 + 12.0
            cy = bar_y + pill_h / 2
            for kind, iw in zip(icons, item_ws):
                self._draw_icon(cr, kind, x + iw / 2.0, cy)
                x += iw

    def _draw_eq(self, cr, cx, cy):
        heights = (8, 15, 20, 13, 7)
        start = cx - 24
        for i, h in enumerate(heights):
            _rounded_rect(cr, start + i * 10, cy - h / 2.0, 5, h, 2.5)
            _set_rgb(cr, self.accent if i in (1, 2, 3) else "#8A8A94")
            cr.fill()
        _text_center(cr, "Medya", cx + 38, cy + 0.5, 14, "#D4D4D4", True)

    def _draw_icon(self, cr, kind, cx, cy):
        color = "#D4D4D4"
        _set_rgb(cr, color)
        cr.set_line_width(2.0)
        cr.set_line_cap(cairo.LINE_CAP_ROUND)
        cr.set_line_join(cairo.LINE_JOIN_ROUND)
        if kind == "bell":
            cr.arc(cx, cy + 1, 7, math.pi, 2 * math.pi)
            cr.line_to(cx + 7, cy + 6)
            cr.line_to(cx - 7, cy + 6)
            cr.close_path()
            cr.stroke()
            cr.arc(cx, cy + 9.5, 1.8, 0, 2 * math.pi)
            cr.fill()
        elif kind == "wifi":
            for r in (4.5, 9.0):
                cr.arc(cx, cy + 7, r, math.radians(225), math.radians(315))
                cr.stroke()
            cr.arc(cx, cy + 7, 1.8, 0, 2 * math.pi)
            cr.fill()
        elif kind == "bt":
            cr.move_to(cx - 4, cy - 5)
            cr.line_to(cx + 4, cy + 5)
            cr.line_to(cx, cy + 8)
            cr.line_to(cx, cy - 8)
            cr.line_to(cx + 4, cy - 5)
            cr.line_to(cx - 4, cy + 5)
            cr.stroke()
        elif kind == "battery":
            _rounded_rect(cr, cx - 14, cy - 6, 21, 12, 3)
            cr.stroke()
            _rounded_rect(cr, cx + 8, cy - 3, 2.6, 6, 1)
            cr.fill()
            _rounded_rect(cr, cx - 11.5, cy - 3.5, 14, 7, 1.5)
            cr.fill()
            _text_center(cr, "80%", cx + 20, cy + 0.5, 11, color, True)
        elif kind == "brightness":
            cr.arc(cx, cy, 3.4, 0, 2 * math.pi)
            cr.fill()
            for a in range(0, 360, 45):
                rad = math.radians(a)
                cr.move_to(cx + math.cos(rad) * 6.5, cy + math.sin(rad) * 6.5)
                cr.line_to(cx + math.cos(rad) * 9.0, cy + math.sin(rad) * 9.0)
                cr.stroke()
        elif kind == "volume":
            cr.move_to(cx - 8, cy - 3)
            cr.line_to(cx - 4, cy - 3)
            cr.line_to(cx + 2, cy - 8)
            cr.line_to(cx + 2, cy + 8)
            cr.line_to(cx - 4, cy + 3)
            cr.line_to(cx - 8, cy + 3)
            cr.close_path()
            cr.fill()
            cr.arc(cx + 3, cy, 6, math.radians(-55), math.radians(55))
            cr.stroke()
        elif kind == "grid":
            for dx in (-5.5, 1.5):
                for dy in (-5.5, 1.5):
                    _rounded_rect(cr, cx + dx, cy + dy, 4.5, 4.5, 1.0)
                    cr.fill()
        elif kind == "power":
            cr.arc(cx, cy + 1, 7.5, math.radians(-55), math.radians(235))
            cr.stroke()
            cr.move_to(cx, cy - 9)
            cr.line_to(cx, cy - 1)
            cr.stroke()

    def _draw_mock_window(self, cr):
        w = self.window or {}
        win_w, win_h = 700.0, 430.0
        wx = (self.base_w - win_w) / 2.0
        wy = 190.0

        def enabled(v):
            if isinstance(v, dict):
                return bool(v.get("enabled"))
            return bool(v)

        try:
            rounding = float(w.get("rounding", 8))
        except (TypeError, ValueError):
            rounding = 8.0
        try:
            border_size = float(w.get("border_size", 2))
        except (TypeError, ValueError):
            border_size = 2.0
        try:
            opacity = float(w.get("active_opacity", 1.0))
        except (TypeError, ValueError):
            opacity = 1.0
        opacity = max(0.2, min(1.0, opacity))
        radius = max(0.0, min(44.0, rounding * 2.0))
        border_w = max(0.0, min(9.0, border_size * 1.25))

        if enabled(w.get("shadow")):
            for grow, alpha in ((26, 0.035), (16, 0.05), (8, 0.06)):
                _rounded_rect(cr, wx - grow, wy - grow + 10, win_w + 2 * grow,
                              win_h + 2 * grow, radius + grow)
                _set_rgb(cr, "#000000", alpha)
                cr.fill()

        blur = enabled(w.get("blur"))
        alpha = (0.60 if blur else 0.93) * opacity
        _rounded_rect(cr, wx, wy, win_w, win_h, radius)
        _set_rgb(cr, "#111118", max(0.35, alpha))
        cr.fill_preserve()

        if border_w > 0:
            _set_rgb(cr, self.accent if self.accent else "#B0A6DD", 1.0)
            cr.set_line_width(border_w)
            cr.stroke_preserve()
        # İç yüzey ve sahte içerik (pencere görünümünü anlatır)
        _rounded_rect(cr, wx + border_w, wy + border_w,
                      max(1, win_w - 2 * border_w), max(1, win_h - 2 * border_w),
                      max(0, radius - border_w))
        _set_rgb(cr, "#16161E", 0.55)
        cr.fill()

        # Sol kenar çubuğu
        side_w = 176.0
        _rounded_rect(cr, wx + border_w, wy + border_w + 40,
                      side_w, max(1, win_h - 40 - 2 * border_w), max(0, radius - border_w))
        _set_rgb(cr, "#0C0C11", 0.72)
        cr.fill()
        # Başlık çubuğu
        for i, col in enumerate((self.accent, "#B8B8C2", "#666670")):
            _set_rgb(cr, col, 0.95)
            cr.arc(wx + 26 + i * 18, wy + 24, 5.0, 0, 2 * math.pi)
            cr.fill()
        _rounded_rect(cr, wx + win_w / 2 - 70, wy + 17, 140, 14, 7)
        _set_rgb(cr, "#22222A", 0.9)
        cr.fill()
        # Kenar çubuğu satırları
        for i in range(6):
            y = wy + 66 + i * 30
            _rounded_rect(cr, wx + 20, y, 10, 10, 3)
            _set_rgb(cr, self.accent if i == 1 else "#44444E", 0.9 if i == 1 else 0.75)
            cr.fill()
            _rounded_rect(cr, wx + 40, y + 1, 86 - (i % 3) * 14, 8, 4)
            _set_rgb(cr, "#33333C", 0.85)
            cr.fill()
        # Ana içerik kartları/satırları
        mx = wx + side_w + 34
        cw = win_w - side_w - 68
        _rounded_rect(cr, mx, wy + 62, cw, 74, 12)
        _set_rgb(cr, "#1D1D27", 0.82)
        cr.fill()
        _rounded_rect(cr, mx + 18, wy + 84, min(210, cw * 0.45), 14, 7)
        _set_rgb(cr, "#3A3A46", 0.9)
        cr.fill()
        _rounded_rect(cr, mx + 18, wy + 106, min(320, cw * 0.7), 9, 4.5)
        _set_rgb(cr, "#2E2E38", 0.9)
        cr.fill()
        for i, frac in enumerate((0.85, 0.65, 0.92, 0.55, 0.76)):
            y = wy + 164 + i * 30
            _rounded_rect(cr, mx, y, cw * frac, 10, 5)
            _set_rgb(cr, "#2C2C36", 0.82)
            cr.fill()
        _rounded_rect(cr, mx, wy + 326, cw * 0.42, 34, 10)
        _set_rgb(cr, self.accent, 0.85)
        cr.fill()
