"""Pencereler sayfası için canlı, temsili pencere/opaklık/bulanıklık önizlemesi.

Harici pencere yakalama yapmaz; Cairo ile iki örnek pencereyi (aktif + arka plan)
ve seçili pencere ayarlarının görsel etkisini temsili ölçekte çizer.
"""
from __future__ import annotations

import math
from pathlib import Path

import cairo
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk  # noqa: E402

from .profile_preview import _draw_pixbuf_cover, _rounded_rect, _set_rgb  # noqa: E402


def _clamp(v, lo, hi, default=0.0):
    try:
        x = float(v)
    except (TypeError, ValueError):
        x = float(default)
    if not math.isfinite(x):
        x = float(default)
    return max(float(lo), min(float(hi), x))


def _enabled(value, default=False):
    if isinstance(value, dict):
        return bool(value.get("enabled", default))
    if value is None:
        return bool(default)
    return bool(value)


def _parse_argb(raw, default=(0, 0, 0, 0.92)):
    """0xAARRGGBB -> (r,g,b,a) 0..1; geçersizse koyu gölge."""
    s = str(raw or "").strip().lower()
    try:
        if s.startswith("0x"):
            s = s[2:]
        elif s.startswith("#"):
            s = s[1:]
        if len(s) == 8:
            a, r, g, b = (int(s[i:i + 2], 16) for i in (0, 2, 4, 6))
            return r / 255.0, g / 255.0, b / 255.0, a / 255.0
        if len(s) == 6:
            r, g, b = (int(s[i:i + 2], 16) for i in (0, 2, 4))
            return r / 255.0, g / 255.0, b / 255.0, 1.0
    except (ValueError, TypeError):
        pass
    return default


def _squircle_path(cr, x, y, w, h, r, power=2.0):
    """Köşe yarıçapı ve rounding_power'a göre süperelips yaklaşımı."""
    w = max(1.0, float(w))
    h = max(1.0, float(h))
    r = max(0.0, min(float(r), w / 2.0, h / 2.0))
    if r <= 0.6:
        cr.rectangle(x, y, w, h)
        return
    n = 2.0 + _clamp(power, 0.0, 12.0) * 0.35
    steps = 9

    def corner(cx, cy, start, end):
        pts = []
        for i in range(steps + 1):
            a = start + (end - start) * i / steps
            c, s = math.cos(a), math.sin(a)
            ox = r * (abs(c) ** (2.0 / n)) * (1.0 if c >= 0 else -1.0)
            oy = r * (abs(s) ** (2.0 / n)) * (1.0 if s >= 0 else -1.0)
            pts.append((cx + ox, cy + oy))
        return pts

    cr.new_sub_path()
    cr.move_to(x + r, y)
    cr.line_to(x + w - r, y)
    for px, py in corner(x + w - r, y + r, -math.pi / 2.0, 0.0)[1:]:
        cr.line_to(px, py)
    cr.line_to(x + w, y + h - r)
    for px, py in corner(x + w - r, y + h - r, 0.0, math.pi / 2.0)[1:]:
        cr.line_to(px, py)
    cr.line_to(x + r, y + h)
    for px, py in corner(x + r, y + h - r, math.pi / 2.0, math.pi)[1:]:
        cr.line_to(px, py)
    cr.line_to(x, y + r)
    for px, py in corner(x + r, y + r, math.pi, 3.0 * math.pi / 2.0)[1:]:
        cr.line_to(px, py)
    cr.close_path()


def _pill(cr, text, x, y, size=10.5, pad_x=9.0, h=20.0):
    cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    cr.set_font_size(float(size))
    ext = cr.text_extents(text)
    w = max(24.0, ext.width + pad_x * 2.0)
    _rounded_rect(cr, x, y, w, h, h / 2.0)
    _set_rgb(cr, "#070709", 0.72)
    cr.fill_preserve()
    _set_rgb(cr, "#3A3A42", 0.75)
    cr.set_line_width(1.0)
    cr.stroke()
    _set_rgb(cr, "#E6E6EA", 0.95)
    cr.move_to(x + pad_x - ext.x_bearing, y + h / 2.0 - ext.height / 2.0 - ext.y_bearing)
    cr.show_text(text)
    return w


class WindowPreview(Gtk.DrawingArea):
    """İki örnek pencereyle opacity/blur/shadow/rounding/gaps görselleştirmesi."""

    def __init__(self):
        super().__init__()
        self.set_content_height(236)
        self.set_hexpand(True)
        self.set_valign(Gtk.Align.START)
        self.set_draw_func(self._draw)
        self.window = {}
        self.accent = "#B0A6DD"
        self.bg_pixbuf = None
        self._bg_path = ""
        self._bg_serial = 0
        self._blur_pixbuf = None
        self._blur_key = None

    # -- veri ---------------------------------------------------------------
    def set_background_file(self, path):
        path = str(path or "")
        if path == self._bg_path and (self.bg_pixbuf is not None or not path):
            return
        self._bg_path = path
        self.__dict__["_bg_serial"] = int(self._bg_serial) + 1
        self.bg_pixbuf = None
        if path:
            try:
                self.bg_pixbuf = GdkPixbuf.Pixbuf.new_from_file(path)
            except Exception:
                self.bg_pixbuf = None
        self._blur_pixbuf = None
        self._blur_key = None
        self.queue_draw()

    def set_state(self, window, accent="#B0A6DD"):
        self.window = dict(window or {})
        self.accent = str(accent or "#B0A6DD")
        self._prepare_blur()
        self.queue_draw()

    def _blur_settings(self):
        w = self.window or {}
        blur = w.get("blur") if isinstance(w.get("blur"), dict) else {}
        enabled = bool(blur.get("enabled", False))
        size = _clamp(blur.get("size", 5), 0, 64, 5)
        passes = int(round(_clamp(blur.get("passes", 2), 0, 10, 2)))
        ignore = bool(blur.get("ignore_opacity", True))
        return enabled, size, passes, ignore

    def _prepare_blur(self):
        enabled, size, passes, ignore = self._blur_settings()
        key = (self._bg_serial, enabled, round(size, 1), passes, ignore)
        if key == self._blur_key:
            return
        self._blur_key = key
        self._blur_pixbuf = None
        if not enabled or not self._bg_path or not Path(self._bg_path).is_file():
            return
        try:
            from PIL import Image, ImageFilter
        except ImportError:
            return
        try:
            im = Image.open(self._bg_path).convert("RGB")
            # Küçük çalışma yüzeyi: önizleme için yeterli, hızlı önbellek.
            tw, th = 560, 260
            im = im.resize((tw, th), getattr(Image, "Resampling", Image).LANCZOS)
            radius = min(30.0, max(0.0, size * 0.55 + max(0, passes - 1) * 0.9))
            if radius > 0.05:
                im = im.filter(ImageFilter.GaussianBlur(radius=radius))
            raw = im.tobytes()
            pix = GdkPixbuf.Pixbuf.new_from_bytes(
                GLib.Bytes.new(raw), GdkPixbuf.Colorspace.RGB, False, 8,
                tw, th, tw * 3,
            )
            self._blur_pixbuf = pix
        except Exception:
            self._blur_pixbuf = None

    # -- çizim --------------------------------------------------------------
    def _draw_synthetic_bg(self, cr, width, height):
        grad = cairo.LinearGradient(0, 0, width, height)
        grad.add_color_stop_rgb(0.0, 0.09, 0.11, 0.19)
        grad.add_color_stop_rgb(0.55, 0.15, 0.12, 0.22)
        grad.add_color_stop_rgb(1.0, 0.05, 0.07, 0.09)
        cr.set_source(grad)
        cr.paint()
        _set_rgb(cr, "#26304A", 0.55)
        cr.move_to(0, height)
        cr.line_to(width * 0.18, height * 0.54)
        cr.line_to(width * 0.34, height * 0.72)
        cr.line_to(width * 0.52, height * 0.42)
        cr.line_to(width * 0.70, height * 0.70)
        cr.line_to(width * 0.86, height * 0.50)
        cr.line_to(width, height * 0.65)
        cr.line_to(width, height)
        cr.close_path()
        cr.fill()
        _set_rgb(cr, "#1A2033", 0.55)
        cr.move_to(0, height)
        cr.line_to(width * 0.26, height * 0.70)
        cr.line_to(width * 0.46, height * 0.86)
        cr.line_to(width * 0.68, height * 0.62)
        cr.line_to(width * 0.90, height * 0.82)
        cr.line_to(width, height * 0.76)
        cr.line_to(width, height)
        cr.close_path()
        cr.fill()

    def _draw(self, _area, cr, width, height):
        if width < 24 or height < 24:
            return
        stage_r = min(13.0, width * 0.025, height * 0.08)
        cr.save()
        _rounded_rect(cr, 0.5, 0.5, width - 1.0, height - 1.0, stage_r)
        cr.clip()

        # Arka plan: duvar kağıdı veya sentetik zemin
        if self.bg_pixbuf is not None:
            _draw_pixbuf_cover(cr, self.bg_pixbuf, 0.0, 0.0, float(width), float(height))
            grad = cairo.LinearGradient(0, 0, 0, height)
            grad.add_color_stop_rgba(0.0, 0, 0, 0, 0.16)
            grad.add_color_stop_rgba(1.0, 0, 0, 0, 0.30)
            cr.set_source(grad)
            cr.paint()
        else:
            self._draw_synthetic_bg(cr, float(width), float(height))

        w = self.window or {}
        blur = w.get("blur") if isinstance(w.get("blur"), dict) else {}
        shadow = w.get("shadow") if isinstance(w.get("shadow"), dict) else {}

        gaps_in = _clamp(w.get("gaps_in", 4), 0, 64, 4)
        gaps_out = _clamp(w.get("gaps_out", 8), 0, 64, 8)
        border_size = _clamp(w.get("border_size", 2), 0, 16, 2)
        rounding = _clamp(w.get("rounding", 8), 0, 64, 8)
        rounding_power = _clamp(w.get("rounding_power", 2), 0, 12, 2)
        active_op = _clamp(w.get("active_opacity", 1.0), 0.0, 1.0, 1.0)
        inactive_op = _clamp(w.get("inactive_opacity", 0.9), 0.0, 1.0, 0.9)
        blur_on = bool(blur.get("enabled", False))
        blur_size = _clamp(blur.get("size", 5), 0, 64, 5)
        blur_passes = int(round(_clamp(blur.get("passes", 2), 0, 10, 2)))
        blur_ignore = bool(blur.get("ignore_opacity", True))
        shadow_on = bool(shadow.get("enabled", False))
        shadow_range = _clamp(shadow.get("range", 7), 0, 64, 7)
        shadow_r, shadow_g, shadow_b, shadow_a = _parse_argb(shadow.get("color"))

        # Temsili ölçek: küçük değerler önizlemede seçilebilsin.
        scale = max(0.72, min(1.15, float(width) / 860.0))
        margin = min(max(gaps_out * scale * 1.8, 0.0), width * 0.16, height * 0.22)
        gap = min(max(gaps_in * scale * 1.8, 0.0), width * 0.12)
        usable_w = float(width) - 2.0 * margin - gap
        usable_h = float(height) - 2.0 * margin
        if usable_w < 90.0 or usable_h < 60.0:
            margin, gap = 8.0, 4.0
            usable_w = max(80.0, float(width) - 2.0 * margin - gap)
            usable_h = max(50.0, float(height) - 2.0 * margin)

        inactive_w = usable_w * 0.43
        active_w = usable_w - inactive_w
        x_inactive = margin
        x_active = margin + inactive_w + gap
        y_win = margin
        win_h = usable_h
        border_w = min(14.0, border_size * scale * 1.45)
        radius_base = rounding * scale * 2.15
        r_inactive = min(radius_base, inactive_w * 0.48, win_h * 0.48)
        r_active = min(radius_base, active_w * 0.48, win_h * 0.48)
        power = rounding_power

        def draw_shadow(x, y, ww, hh, rr, strength=1.0):
            if not shadow_on or shadow_range <= 0.0 or shadow_a <= 0.0:
                return
            grow_max = min(42.0, shadow_range * scale * 1.25)
            layers = 8
            for i in range(layers, 0, -1):
                grow = grow_max * i / layers
                a = shadow_a * 0.16 * strength * ((layers - i + 1) / layers)
                _squircle_path(cr, x - grow * 0.35, y - grow * 0.25 + grow * 0.35,
                               ww + grow * 0.70, hh + grow * 0.70, rr + grow * 0.35, power)
                cr.set_source_rgba(shadow_r, shadow_g, shadow_b, min(0.55, a))
                cr.fill()

        def draw_window(x, y, ww, hh, rr, opacity, active, title):
            draw_shadow(x, y, ww, hh, rr, 1.0 if active else 0.62)

            cr.save()
            _squircle_path(cr, x, y, ww, hh, rr, power)
            cr.clip()
            # Bulanıklık açıksa pencere arkasındaki sahne cam gibi bulanıklaşır.
            if blur_on:
                bp = self._blur_pixbuf if self._blur_pixbuf is not None else self.bg_pixbuf
                if bp is not None:
                    _draw_pixbuf_cover(cr, bp, 0.0, 0.0, float(width), float(height))
                else:
                    self._draw_synthetic_bg(cr, float(width), float(height))
            surf_alpha = opacity * (0.78 if blur_on else 1.0)
            _set_rgb(cr, "#13131B", max(0.0, min(1.0, surf_alpha)))
            cr.paint()

            # Başlık çubuğu ve içerik iskeleti
            ink = max(0.22, min(1.0, 0.42 + 0.58 * opacity))
            th = min(max(24.0 * scale, hh * 0.16), 38.0 * scale)
            _set_rgb(cr, "#1C1C25", 0.72 * ink)
            cr.rectangle(x, y, ww, th)
            cr.fill()
            _set_rgb(cr, "#2B2B35", 0.65 * ink)
            cr.set_line_width(1.0)
            cr.move_to(x, y + th)
            cr.line_to(x + ww, y + th)
            cr.stroke()
            dot_r = max(2.4, 3.4 * scale)
            for i, col in enumerate((self.accent, "#8B8B95", "#5B5B65")):
                _set_rgb(cr, col, (0.95 if i == 0 else 0.75) * ink)
                cr.arc(x + 13.0 * scale + i * (9.5 * scale), y + th / 2.0, dot_r, 0, 2 * math.pi)
                cr.fill()
            if ww > 150.0:
                cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
                fs = max(8.5, min(11.5, 10.5 * scale))
                cr.set_font_size(fs)
                ext = cr.text_extents(title)
                _set_rgb(cr, "#DADAE2" if active else "#A6A6B0", 0.82 * ink)
                max_w = ww - 70.0 * scale
                if ext.width <= max_w:
                    cr.move_to(x + ww - ext.width - 12.0 * scale, y + th / 2.0 + fs * 0.36)
                    cr.show_text(title)

            # İçerik: kenar çubuğu + kartlar/satırlar
            side_w = ww * (0.24 if active else 0.20)
            _set_rgb(cr, "#0D0D13", 0.44 * ink)
            cr.rectangle(x, y + th, side_w, hh - th)
            cr.fill()
            row_h = max(4.0, 6.0 * scale)
            row_gap = max(9.0, 14.0 * scale)
            n_rows = max(2, int((hh - th - 18.0 * scale) // row_gap))
            for i in range(min(n_rows, 7)):
                yy = y + th + 14.0 * scale + i * row_gap
                _set_rgb(cr, self.accent if i == 1 and active else "#3E3E4A", (0.85 if i == 1 else 0.62) * ink)
                _rounded_rect(cr, x + 10.0 * scale, yy, max(4.0, 6.0 * scale), row_h, row_h / 2.0)
                cr.fill()
                _rounded_rect(cr, x + 22.0 * scale, yy + 0.5, max(8.0, side_w - 34.0 * scale), max(3.0, row_h - 1.0), 2.0)
                _set_rgb(cr, "#3A3A45", 0.50 * ink)
                cr.fill()

            mx = x + side_w + 12.0 * scale
            mw = max(10.0, ww - side_w - 24.0 * scale)
            top_y = y + th + 12.0 * scale
            card_h = min(max(34.0 * scale, hh * 0.24), max(20.0, hh - th - 54.0 * scale))
            _rounded_rect(cr, mx, top_y, mw, card_h, max(4.0, 8.0 * scale))
            _set_rgb(cr, self.accent if active else "#3A3A46", 0.15 * ink)
            cr.fill_preserve()
            _set_rgb(cr, self.accent if active else "#3A3A46", 0.28 * ink)
            cr.set_line_width(1.0)
            cr.stroke()
            _rounded_rect(cr, mx + 9.0 * scale, top_y + 9.0 * scale,
                          min(mw * 0.48, max(12.0, mw * 0.48)), max(4.0, 7.0 * scale), 3.5)
            _set_rgb(cr, "#E0E0E8", 0.50 * ink)
            cr.fill()
            _rounded_rect(cr, mx + 9.0 * scale, top_y + 9.0 * scale + max(9.0, 12.0 * scale),
                          mw * 0.70, max(3.5, 5.0 * scale), 2.5)
            _set_rgb(cr, "#70707C", 0.48 * ink)
            cr.fill()
            line_y = top_y + card_h + 12.0 * scale
            for i, frac in enumerate((0.88, 0.68, 0.80, 0.52)):
                if line_y > y + hh - 10.0 * scale:
                    break
                _rounded_rect(cr, mx, line_y, mw * frac, max(3.5, 5.5 * scale), 2.75)
                _set_rgb(cr, "#3B3B47", 0.55 * ink)
                cr.fill()
                line_y += max(9.0, 13.0 * scale)
            cr.restore()

            # Kenarlık (aktifte vurgu rengi, arka planda daha soluk)
            if border_w > 0.05:
                cr.save()
                _squircle_path(cr, x, y, ww, hh, rr, power)
                _set_rgb(cr, self.accent, 0.98 if active else 0.50)
                cr.set_line_width(border_w)
                cr.stroke()
                cr.restore()

        draw_window(x_inactive, y_win, inactive_w, win_h, r_inactive, inactive_op, False, "Arka plan")
        draw_window(x_active, y_win, active_w, win_h, r_active, active_op, True, "Aktif pencere")

        # Alt bilgi etiketi: değerlerin özeti (temsili ölçekli görselin yanında doğru sayılar)
        blur_txt = f"blur {int(round(blur_size))}/{blur_passes}" if blur_on else "blur kapalı"
        if blur_on and blur_ignore:
            blur_txt += " · opaklıktan bağımsız"
        shadow_txt = f"gölge {int(round(shadow_range))}" if shadow_on else "gölge kapalı"
        summary = (
            f"ön %{int(round(active_op * 100))} · arka %{int(round(inactive_op * 100))} · "
            f"{blur_txt} · {shadow_txt}"
        )
        try:
            _pill(cr, summary, 10.0, float(height) - 28.0, size=9.8, pad_x=8.0, h=19.0)
        except Exception:
            pass
        cr.restore()

        # Dış çerçeve
        _rounded_rect(cr, 0.5, 0.5, max(0.5, width - 1.0), max(0.5, height - 1.0), stage_r)
        _set_rgb(cr, "#2E2E36", 0.9)
        cr.set_line_width(1.0)
        cr.stroke()
