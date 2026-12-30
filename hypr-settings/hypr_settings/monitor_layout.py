"""KDE KScreen tarzı monitör yerleşim tuvali.

Monitörler gerçek mantıksal (ölçeklenmiş / döndürülmüş) çözünürlükleri ve x/y
konumlarıyla, çevresinde yerleştirme boşluğu bırakılarak tek tuvalde çizilir.
Etkileşimli modda sürüklenerek sağ/sol/üst/alt hizalanabilir; kenarlar
birbirine yaklaşınca otomatik yapışır. Sürükleme sırasında ölçek sabit kalır ve
görünüm gerekirse kaydırılır; bırakınca yeni yerleşime göre otomatik sığdırılır.
"""
from __future__ import annotations

import cairo
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gtk, Gdk  # noqa: E402

from .profile_preview import DesktopMockup, _rounded_rect, _set_rgb  # noqa: E402

PAD = 16.0
RADIUS = 11.0
SNAP_PX = 9.0
# Monitörlerin çevresinde bırakılan sahne boşluğu (en büyük monitör boyutuna oranla)
STAGE_MARGIN_X = 0.25
STAGE_MARGIN_Y = 0.45


def _pill(cr, text, x, y, size=11.0, fg="#F2F2F2", bg=(0.035, 0.035, 0.045, 0.86),
          bold=False, pad_x=7.0, pad_y=3.5, border=None):
    cr.select_font_face(
        "Inter", cairo.FONT_SLANT_NORMAL,
        cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL,
    )
    cr.set_font_size(float(size))
    ext = cr.text_extents(str(text))
    ascent, descent = cr.font_extents()[:2]
    w = ext.width + 2.0 * pad_x
    h = ascent + descent + 2.0 * pad_y
    _rounded_rect(cr, x, y, w, h, min(7.0, h / 2.0))
    cr.set_source_rgba(*bg)
    cr.fill()
    if border is not None:
        _rounded_rect(cr, x + 0.5, y + 0.5, max(0.1, w - 1), max(0.1, h - 1),
                      min(7.0, h / 2.0))
        cr.set_source_rgba(*border)
        cr.set_line_width(1.0)
        cr.stroke()
    _set_rgb(cr, fg)
    cr.move_to(x + pad_x - ext.x_bearing, y + pad_y + ascent)
    cr.show_text(str(text))
    return w, h


def _fit_font_size(cr, text, ideal, max_width, bold=False, min_size=7.0):
    """Metin + 14 px iç boşluk max_width'e sığana kadar font boyutunu küçült."""
    s = float(ideal)
    while s > min_size:
        cr.select_font_face(
            "Inter", cairo.FONT_SLANT_NORMAL,
            cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL,
        )
        cr.set_font_size(s)
        if cr.text_extents(str(text)).width + 14.0 <= max_width:
            break
        s -= 0.5
    return max(float(min_size), s)


def _center_text(cr, text, cx, cy, size=12.0, color="#D4D4DA", bold=False):
    cr.select_font_face(
        "Inter", cairo.FONT_SLANT_NORMAL,
        cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL,
    )
    cr.set_font_size(float(size))
    ext = cr.text_extents(str(text))
    _set_rgb(cr, color)
    cr.move_to(cx - ext.width / 2.0 - ext.x_bearing, cy - ext.height / 2.0 - ext.y_bearing)
    cr.show_text(str(text))


def _accent_rgba(hex_color, alpha=1.0):
    h = str(hex_color or "#B0A6DD").lstrip("#")
    if len(h) == 8:
        h = h[2:]
    if len(h) != 6:
        h = "B0A6DD"
    try:
        r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    except ValueError:
        r, g, b = 0.69, 0.65, 0.86
    return (r, g, b, alpha)


def _orientation_of(m):
    orient = str(m.get("orientation") or "").strip().lower()
    if orient in ("vertical", "portrait", "dikey"):
        return "vertical"
    if orient in ("horizontal", "landscape", "yatay"):
        return "horizontal"
    try:
        tr = int(m.get("transform") or 0)
    except (TypeError, ValueError):
        tr = 0
    return "vertical" if tr in (1, 3, 5, 7) else "horizontal"


class MonitorLayoutCanvas(Gtk.DrawingArea):
    """Monitör düzenini KDE tarzı tek parça tuval olarak çizer."""

    def __init__(self, interactive=False, mockup=False, auto_height=True,
                 min_height=170, max_height=470, on_changed=None, on_selected=None):
        super().__init__()
        self.interactive = bool(interactive)
        self.mockup = bool(mockup)
        self.auto_height = bool(auto_height)
        self.min_height = int(min_height)
        self.max_height = int(max_height)
        self.on_changed = on_changed
        self.on_selected = on_selected
        self.monitors = []
        self.selected = None
        self._drag = None
        self._last_layout = None
        self._last_w = 0
        self._last_h = int(min_height)
        self.set_hexpand(True)
        self.set_halign(Gtk.Align.FILL)
        self.set_content_height(max(120, self.min_height))
        self.add_css_class("hs-monitor-canvas")
        self.set_draw_func(self._draw)
        if self.interactive:
            drag = Gtk.GestureDrag.new()
            drag.set_button(1)
            drag.connect("drag-begin", self._on_drag_begin)
            drag.connect("drag-update", self._on_drag_update)
            drag.connect("drag-end", self._on_drag_end)
            self.add_controller(drag)
            self._set_cursor_name("grab")

    def _set_cursor_name(self, name):
        try:
            cursor = Gdk.Cursor.new_from_name(name, None)
            if cursor is not None:
                self.set_cursor(cursor)
        except Exception:
            pass

    # -- veri ------------------------------------------------------------------
    def set_state(self, monitors, selected=None):
        normalized = []
        for m in monitors or []:
            try:
                name = str(m.get("name") or "?")
                x = float(m.get("x") or 0)
                y = float(m.get("y") or 0)
                phys_w = float(m.get("width") or 0)
                phys_h = float(m.get("height") or 0)
                scale = float(m.get("scale") or 1.0)
                if scale <= 0:
                    scale = 1.0
                orientation = _orientation_of(m)
                lw = m.get("logical_width")
                lh = m.get("logical_height")
                if lw is None or lh is None:
                    if phys_w > 0 and phys_h > 0:
                        if orientation == "vertical":
                            lw, lh = phys_h / scale, phys_w / scale
                        else:
                            lw, lh = phys_w / scale, phys_h / scale
                    else:
                        lw, lh = 1.0, 1.0
                lw = max(1.0, float(lw))
                lh = max(1.0, float(lh))
            except (TypeError, ValueError):
                continue
            nm = dict(m)
            nm["name"] = name
            nm["x"] = x
            nm["y"] = y
            nm["width"] = max(1.0, phys_w or (lw * scale))
            nm["height"] = max(1.0, phys_h or (lh * scale))
            nm["scale"] = scale
            nm["orientation"] = orientation
            nm["_lw"] = lw
            nm["_lh"] = lh
            nm["_role"] = str(m.get("role") or "")
            if self.mockup:
                try:
                    mock = DesktopMockup()
                    # Tuval içinde monitörler çerçevesiz ve bitişik görünür.
                    mock.draw_border = False
                    mock.margin = 0.0
                    mock.corner_radius = 6.0
                    mock.set_monitor_size(int(round(lw)), int(round(lh)))
                    mock.set_state(
                        m.get("pixbuf"), m.get("modules") or {},
                        m.get("window") or {}, m.get("accent") or "#B0A6DD",
                        m.get("empty_text") or "Duvar kağıdı kayıtlı değil",
                        show_window=bool(m.get("show_window", True)),
                    )
                    nm["_mock"] = mock
                except Exception:
                    nm["_mock"] = None
            normalized.append(nm)
        # Aynı isim varsa sonuncuyu koru
        by_name = {}
        for m in normalized:
            by_name[m["name"]] = m
        self.monitors = list(by_name.values())
        names = [m["name"] for m in self.monitors]
        if selected in names:
            self.selected = selected
        elif self.selected not in names:
            self.selected = names[0] if names else None
        self._last_w = 0
        if not self._drag:
            self._update_auto_height(self.get_width())
        self.queue_draw()

    def update_payload(self, modules=None, window=None, accent=None):
        """Yalnız görünüm verisini (modül/pencere/vurgu) yerinde tazele; geometri kurma."""
        for m in self.monitors:
            if modules is not None:
                m["modules"] = dict(modules)
            if window is not None:
                m["window"] = dict(window)
            if accent is not None:
                m["accent"] = accent
            mock = m.get("_mock")
            if mock is not None:
                try:
                    mock.set_state(
                        m.get("pixbuf"), m.get("modules") or {},
                        m.get("window") or {}, m.get("accent") or "#B0A6DD",
                        m.get("empty_text") or "Duvar kağıdı kayıtlı değil",
                        show_window=bool(m.get("show_window", True)),
                    )
                except Exception:
                    pass
        self.queue_draw()

    def set_selected(self, name):
        if name and any(m["name"] == name for m in self.monitors):
            self.selected = name
            self.queue_draw()

    def _bounds(self):
        if not self.monitors:
            return None
        minx = min(m["x"] for m in self.monitors)
        miny = min(m["y"] for m in self.monitors)
        maxx = max(m["x"] + m["_lw"] for m in self.monitors)
        maxy = max(m["y"] + m["_lh"] for m in self.monitors)
        return minx, miny, max(1.0, maxx - minx), max(1.0, maxy - miny)

    def _stage_bounds(self):
        b = self._bounds()
        if not b:
            return None
        minx, miny, bw, bh = b
        max_lw = max(m["_lw"] for m in self.monitors)
        max_lh = max(m["_lh"] for m in self.monitors)
        mx = max_lw * STAGE_MARGIN_X
        my = max_lh * STAGE_MARGIN_Y
        return minx - mx, miny - my, bw + 2.0 * mx, bh + 2.0 * my

    def do_get_request_mode(self):
        # Yükseklik genişliğe bağlı: ilk ölçümde doğru boyut hesaplansın.
        if self.auto_height:
            return Gtk.SizeRequestMode.HEIGHT_FOR_WIDTH
        return Gtk.SizeRequestMode.CONSTANT_SIZE

    def _desired_height(self, width):
        w = int(width or 0)
        if w <= 20:
            return max(120, int(self.min_height))
        sb = self._stage_bounds() if self.monitors else None
        if not sb:
            h = self.min_height
        else:
            _sx, _sy, sw, sh = sb
            inner_w = max(40.0, float(w) - 2.0 * PAD)
            h = int(round(inner_w * sh / max(1.0, sw) + 2.0 * PAD + 4.0))
            h = max(self.min_height, min(self.max_height, h))
        return int(h)

    def do_measure(self, orientation, for_size):
        if not self.auto_height:
            return Gtk.DrawingArea.do_measure(self, orientation, for_size)
        if orientation == Gtk.Orientation.HORIZONTAL:
            return 80, 80, -1, -1
        h = self._desired_height(for_size)
        return h, h, -1, -1

    def _update_auto_height(self, width=None):
        if not self.auto_height:
            return
        w = int(width if width is not None else self.get_width() or 0)
        h = self._desired_height(w)
        if h != self._last_h:
            self._last_h = h
            self.queue_resize()

    # -- çizim -----------------------------------------------------------------
    def _layout(self, w, h):
        b = self._bounds()
        if not b:
            self._last_layout = None
            return None
        view = self._drag.get("view") if self._drag else None
        if view:
            # Sürükleme boyunca görünüm dönüşümü tamamen sabit: sürüklenen
            # monitör imleci 1:1 izler, diğerleri yerinden kıpırdamaz.
            scale, ox, oy = (float(view[0]), float(view[1]), float(view[2]))
            scale = max(0.0005, scale)
        else:
            sb = self._stage_bounds()
            if not sb:
                self._last_layout = None
                return None
            minx, miny, bw, bh = sb
            pad = 8.0 if self.mockup else 10.0
            scale = min(max(0.0005, (w - 2.0 * pad) / max(1.0, bw)),
                        max(0.0005, (h - 2.0 * pad) / max(1.0, bh)))
            ox = (w - bw * scale) / 2.0 - minx * scale
            oy = (h - bh * scale) / 2.0 - miny * scale
        rects = {}
        for m in self.monitors:
            rects[m["name"]] = (
                m["x"] * scale + ox, m["y"] * scale + oy,
                m["_lw"] * scale, m["_lh"] * scale,
            )
        self._last_layout = (scale, ox, oy, rects)
        return self._last_layout

    def _draw(self, _area, cr, width, height):
        self._last_h = height
        lay = self._layout(width, height)
        if lay is None:
            _center_text(cr, "Monitör bilgisi yok", width / 2.0, height / 2.0, 12.0, "#6E6E78")
            return
        _scale, _ox, _oy, rects = lay
        # Seçili monitörü en son çiz
        ordered = sorted(self.monitors, key=lambda m: 1 if m["name"] == self.selected else 0)
        for m in ordered:
            px, py, pw, ph = rects[m["name"]]
            if pw < 2 or ph < 2:
                continue
            selected = (m["name"] == self.selected and self.interactive)
            accent = m.get("accent") or "#B0A6DD"
            if self.mockup:
                mock = m.get("_mock")
                if mock is not None:
                    cr.save()
                    cr.translate(px, py)
                    try:
                        mock._draw(None, cr, pw, ph)
                    finally:
                        cr.restore()
                else:
                    _rounded_rect(cr, px, py, pw, ph, RADIUS)
                    _set_rgb(cr, "#141418")
                    cr.fill()
                self._draw_mock_labels(cr, m, px, py, pw, ph, accent)
            else:
                self._draw_plain_monitor(cr, m, px, py, pw, ph, accent, selected)
            if self.interactive and self._drag and self._drag.get("name") == m["name"]:
                # Sürükleme sırasında konum etiketi (KDE tarzı)
                _pill(cr, f"{int(round(m['x']))}, {int(round(m['y']))}",
                      px + 7, py + ph - 24, size=10.5, fg="#FFFFFF",
                      bg=(0.02, 0.02, 0.03, 0.90), bold=True)
        if self.interactive:
            for m in self.monitors:
                if m["name"] != self.selected:
                    px, py, pw, ph = rects[m["name"]]
                    _rounded_rect(cr, px + 0.5, py + 0.5, max(0.1, pw - 1), max(0.1, ph - 1), RADIUS)
                    cr.set_source_rgba(0.24, 0.24, 0.28, 0.9)
                    cr.set_line_width(1.0)
                    cr.stroke()

    def _draw_mock_labels(self, cr, m, px, py, pw, ph, accent):
        name = m["name"]
        pct = int(round(float(m["scale"]) * 100.0))
        if pw < 64 or ph < 34:
            return
        orient = "Dikey" if m.get("orientation") == "vertical" else ""
        ideal = 10.5 if (pw >= 190 and ph >= 110) else (9.3 if pw >= 130 else 8.2)
        top_text = f"{name} · %{pct}"
        if orient:
            top_text += f" · {orient}"
        if pw < 118:
            top_text = f"{name} %{pct}"
        size = _fit_font_size(cr, top_text, ideal, pw - 10.0, bold=True, min_size=7.0)
        cr.save()
        _rounded_rect(cr, px, py, pw, ph, RADIUS)
        cr.clip()
        _pill(cr, top_text, px + 6, py + 6, size=size, fg="#FFFFFF",
              bg=(0.035, 0.035, 0.045, 0.82), bold=True, pad_x=6, pad_y=2.5)
        drew_res = False
        if pw >= 104 and ph >= 58:
            rw = int(round(float(m.get("width") or 0)))
            rh = int(round(float(m.get("height") or 0)))
            if m.get("orientation") == "vertical":
                rw, rh = rh, rw
            res_text = f"{rw}×{rh}"
            rsize = _fit_font_size(cr, res_text, max(7.0, size - 0.8), pw - 14.0,
                                   bold=False, min_size=6.8)
            try:
                cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
                cr.set_font_size(rsize)
                tw = cr.text_extents(res_text).width
                if tw + 12 <= pw - 8:
                    _pill(cr, res_text, px + 6, py + ph - (rsize + 10.0),
                          size=rsize, fg="#E4E4E8",
                          bg=(0.035, 0.035, 0.045, 0.82), pad_x=5, pad_y=2.2)
                    drew_res = True
            except Exception:
                pass
        if orient and not drew_res and pw >= 64 and ph >= 44:
            try:
                bsize = _fit_font_size(cr, "Dikey", 8.0, pw - 16.0, bold=True, min_size=7.0)
                cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
                cr.set_font_size(bsize)
                ext = cr.text_extents("Dikey")
                asc, desc = cr.font_extents()[:2]
                _pill(cr, "Dikey", px + 6, py + ph - (asc + desc + 8.0),
                      size=bsize, fg="#F2F2F4",
                      bg=(0.11, 0.10, 0.15, 0.88), bold=True, pad_x=5, pad_y=2.2)
            except Exception:
                pass
        cr.restore()

    def _draw_plain_monitor(self, cr, m, px, py, pw, ph, accent, selected):
        _rounded_rect(cr, px, py, pw, ph, RADIUS)
        grad = cairo.LinearGradient(px, py, px + pw, py + ph)
        grad.add_color_stop_rgb(0.0, 0.095, 0.095, 0.115)
        grad.add_color_stop_rgb(1.0, 0.052, 0.052, 0.064)
        cr.set_source(grad)
        cr.fill()
        cr.save()
        _rounded_rect(cr, px, py, pw, ph, RADIUS)
        cr.clip()
        # Alt görev çubuğu ipucu
        strip_h = max(3.5, min(7.0, ph * 0.035))
        _rounded_rect(cr, px, py + ph - strip_h, pw, strip_h, RADIUS)
        if selected:
            cr.set_source_rgba(*_accent_rgba(accent, 0.95))
        else:
            cr.set_source_rgba(0.30, 0.30, 0.35, 0.95)
        cr.fill()
        cr.restore()
        # Kenarlık
        _rounded_rect(cr, px + 0.5, py + 0.5, max(0.1, pw - 1), max(0.1, ph - 1), RADIUS)
        if selected:
            cr.set_source_rgba(*_accent_rgba(accent, 1.0))
            cr.set_line_width(2.0)
        else:
            cr.set_source_rgba(0.35, 0.35, 0.40, 0.95)
            cr.set_line_width(1.0)
        cr.stroke()
        if pw < 52 or ph < 30:
            return
        orient = m.get("orientation") == "vertical"
        if pw >= 58 and ph >= 36:
            badge = "Dikey" if orient else "Yatay"
            bsize = 8.2 if pw >= 100 else 7.2
            fg = "#F2F2F4" if orient else "#A8A8B2"
            bg = (0.11, 0.10, 0.15, 0.88) if not selected else (0.09, 0.09, 0.12, 0.88)
            _pill(cr, badge, px + 6, py + 6, size=bsize, fg=fg, bg=bg,
                  bold=orient, pad_x=5, pad_y=2.0)
        # Etiketler (merkezde ad + mantıksal çözünürlük/ölçek)
        if pw >= 72 and ph >= 40:
            name_size = 12.0 if (pw >= 180 and ph >= 120) else (10.2 if pw >= 125 else 8.2)
            pct = int(round(float(m["scale"]) * 100.0))
            rw = int(round(float(m.get("width") or 0)))
            rh = int(round(float(m.get("height") or 0)))
            if orient:
                rw, rh = rh, rw
            cy = py + (ph - max(3.5, min(7.0, ph * 0.035))) / 2.0
            res_line = f"{rw}×{rh} · %{pct}"
            show_res = False
            try:
                cr.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
                cr.set_font_size(max(8.0, name_size - 2.0))
                show_res = (pw >= 120 and ph >= 68
                            and cr.text_extents(res_line).width + 12 <= pw - 8)
            except Exception:
                show_res = (pw >= 120 and ph >= 68)
            if show_res:
                _center_text(cr, m["name"], px + pw / 2.0, cy - name_size * 0.55,
                             name_size, "#F2F2F4", bold=True)
                _center_text(cr, res_line, px + pw / 2.0,
                             cy + name_size * 0.65, max(8.0, name_size - 2.0),
                             "#B4B4BE")
            else:
                text = f"{m['name']} %{pct}"
                fsize = _fit_font_size(cr, text, max(8.0, name_size - 1.2), pw - 8.0,
                                       bold=True, min_size=7.0)
                _center_text(cr, text, px + pw / 2.0, cy, fsize, "#F2F2F4", bold=True)

    # -- sürükleme --------------------------------------------------------------
    def _hit(self, x, y):
        if not self._last_layout:
            return None
        _scale, _ox, _oy, rects = self._last_layout
        for m in reversed(self.monitors):
            px, py, pw, ph = rects.get(m["name"], (0, 0, 0, 0))
            if px <= x <= px + pw and py <= y <= py + ph:
                return m
        return None

    def _on_drag_begin(self, _gesture, sx, sy):
        if not self.interactive:
            return
        m = self._hit(sx, sy)
        if m is None or self._last_layout is None:
            self._drag = None
            return
        scale0 = max(0.0001, float(self._last_layout[0]))
        ox0 = float(self._last_layout[1])
        oy0 = float(self._last_layout[2])
        self.selected = m["name"]
        self._drag = {
            "name": m["name"], "sx": float(sx), "sy": float(sy),
            "orig_x": float(m["x"]), "orig_y": float(m["y"]),
            "scale": scale0, "view": (scale0, ox0, oy0), "moved": False,
        }
        self._set_cursor_name("grabbing")
        if callable(self.on_selected):
            try:
                self.on_selected(m["name"])
            except Exception:
                pass
        self.queue_draw()

    def _snap_value(self, value, self_start, self_len, other_start, other_len, tol):
        # KDE tarzı kenar/merkez yapıştırma
        candidates = [
            other_start,                    # sol-sol
            other_start + other_len,        # sol-sağ
            other_start - self_len,         # sağ-sol
            other_start + other_len - self_len,  # sağ-sağ
            other_start + (other_len - self_len) / 2.0,  # merkez-merkez
        ]
        best = value
        best_d = tol + 0.001
        for c in candidates:
            d = abs(c - value)
            if d < best_d:
                best_d = d
                best = c
        return best

    @staticmethod
    def _overlaps(ax, ay, aw, ah, bx, by, bw, bh):
        ox = min(ax + aw, bx + bw) - max(ax, bx)
        oy = min(ay + ah, by + bh) - max(ay, by)
        return ox > 0.01 and oy > 0.01

    def _any_overlap(self, m, x, y):
        w, h = m["_lw"], m["_lh"]
        for other in self.monitors:
            if other is m:
                continue
            if self._overlaps(x, y, w, h, other["x"], other["y"], other["_lw"], other["_lh"]):
                return True
        return False

    def _resolve_overlap(self, m, nx, ny, prefer_axis="x"):
        """Monitörün başka monitörün içine girmesini engelle; hareket ekseninde
        en yakın geçerli kenara it (yatay sürüklemede yana, dikeyde üste/alta)."""
        w, h = m["_lw"], m["_lh"]
        if not self._any_overlap(m, nx, ny):
            return nx, ny
        for _ in range(10):
            hit = None
            for other in self.monitors:
                if other is m:
                    continue
                if self._overlaps(nx, ny, w, h,
                                  other["x"], other["y"], other["_lw"], other["_lh"]):
                    hit = other
                    break
            if hit is None:
                return nx, ny
            ox, oy, ow, oh = hit["x"], hit["y"], hit["_lw"], hit["_lh"]
            hc = [(ox - w, ny), (ox + ow, ny)]
            vc = [(nx, oy - h), (nx, oy + oh)]
            axis_groups = (hc, vc) if prefer_axis == "x" else (vc, hc)
            chosen = None
            for group in axis_groups:
                valid = []
                for cx, cy in group:
                    if not self._any_overlap(m, cx, cy):
                        valid.append((abs(cx - nx) + abs(cy - ny), cx, cy))
                if valid:
                    valid.sort(key=lambda t: t[0])
                    chosen = (valid[0][1], valid[0][2])
                    break
            if chosen is not None:
                return chosen
            # Birden fazla monitör arasında sıkıştıysa en yakın adaya kaydır.
            cands = hc + vc
            best = min(cands, key=lambda c: abs(c[0] - nx) + abs(c[1] - ny))
            if (best[0], best[1]) == (nx, ny):
                break
            nx, ny = best
        return float(m["x"]), float(m["y"])

    def _on_drag_update(self, _gesture, ox, oy):
        if not self._drag:
            return
        name = self._drag["name"]
        m = next((x for x in self.monitors if x["name"] == name), None)
        if m is None:
            return
        # Sürükleme başlangıcındaki ölçek sabit: dünya koordinatı kaymaz.
        scale = max(0.0001, float(self._drag.get("scale") or 1.0))
        nx = float(self._drag.get("orig_x", m["x"])) + float(ox) / scale
        ny = float(self._drag.get("orig_y", m["y"])) + float(oy) / scale
        tol = SNAP_PX / scale
        for other in self.monitors:
            if other is m:
                continue
            nx = self._snap_value(nx, nx, m["_lw"], other["x"], other["_lw"], tol)
            ny = self._snap_value(ny, ny, m["_lh"], other["y"], other["_lh"], tol)
        prefer_axis = "x" if abs(float(ox)) >= abs(float(oy)) else "y"
        nx, ny = self._resolve_overlap(m, nx, ny, prefer_axis)
        nx = float(int(round(nx)))
        ny = float(int(round(ny)))
        if self._any_overlap(m, nx, ny):
            return
        if nx == m["x"] and ny == m["y"]:
            return
        m["x"] = nx
        m["y"] = ny
        self._drag["moved"] = True
        if callable(self.on_changed):
            try:
                self.on_changed({mm["name"]: (int(round(mm["x"])), int(round(mm["y"])))
                                 for mm in self.monitors})
            except Exception:
                pass
        self.queue_draw()

    def _on_drag_end(self, _gesture, ox, oy):
        if not self._drag:
            return
        moved = bool(self._drag.get("moved"))
        self._drag = None
        self._set_cursor_name("grab")
        if moved and callable(self.on_changed):
            try:
                self.on_changed({mm["name"]: (int(round(mm["x"])), int(round(mm["y"])))
                                 for mm in self.monitors})
            except Exception:
                pass
        if not self._drag:
            self._update_auto_height(self.get_width())
        self.queue_draw()
