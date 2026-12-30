"""Ekranlar — bağlı ekranlar, modlar, ölçekleme, yerleşim ve çalışma alanları."""
from __future__ import annotations

import re

from gi.repository import Adw, Gtk

from ..backend import Backend, BackendError
from ..monitor_layout import MonitorLayoutCanvas
from ..schema import PAGE_SUBTITLES, DISPLAY_FIELDS
from ..widgets import (BasePage, add_combo, add_entry, add_spin, add_switch,
                       combo_value, esc_markup, get_path)

SCALE_VALUES = ["1.0", "1.1", "1.15", "1.2", "1.25", "1.3", "1.4", "1.5", "1.6", "1.75", "2.0"]
VRR_VALUES = [0, 1, 2, 3]
VRR_LABELS = [
    "Kapalı",
    "Açık",
    "Yalnızca tam ekranda",
    "Gelişmiş (değer 3)",
]
ORIENT_VALUES = ["horizontal", "vertical"]
ORIENT_LABELS = ["Yatay", "Dikey"]
ORIENT_LABEL_BY_VALUE = {"horizontal": "Yatay", "vertical": "Dikey"}


def _fmt_mode(mode):
    parsed = Backend.parse_mode(mode)
    if not parsed:
        return str(mode or "")
    w, h, hz = parsed
    hz_text = f"{int(round(hz))}" if abs(hz - round(hz)) < 0.01 else f"{hz:g}"
    return f"{w} × {h} · {hz_text} Hz"


class DisplaysPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "displays", "Ekranlar", subtitle=PAGE_SUBTITLES["displays"])
        self.w = {}
        self.mode_options = []
        self._internal_modes = []
        self._external_modes = []
        self._warnings = []
        self._baseline = None
        self._loading = False
        self._monitors = []
        self._layout_syncing = False
        self._layout_selected = None
        self._canvas_roles = {}

    def reload(self):
        self.clear()
        self.w = {}
        self.mode_options = []
        self._warnings = []
        try:
            data = self.backend.settings_get()
        except BackendError as ex:
            self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
            return
        self.app.state = data
        local = get_path(data, "local.monitors", {}) or {}
        internal = local.get("internal", {}) or {}
        external = local.get("external", {}) or {}
        dual = get_path(local, "layout.dual", {}) or {}
        single = get_path(local, "layout.single", {}) or {}
        display = get_path(data, "settings.display", {}) or {}
        in_orient = str(internal.get("orientation") or "horizontal").strip().lower()
        if in_orient not in ORIENT_VALUES:
            in_orient = "horizontal"
        ex_orient = str(external.get("orientation") or "horizontal").strip().lower()
        if ex_orient not in ORIENT_VALUES:
            ex_orient = "horizontal"

        # ---- Bağlı ekranlar (salt okunur bilgi) ------------------------------
        try:
            monitors = self.backend.monitors()
        except BackendError:
            monitors = []
        self._monitors = [m for m in monitors if not m.get("disabled")]
        g_info = self.group(
            "Bağlı ekranlar",
            "Şu anda algılanan monitörler. Değişiklikler Kaydet'e basınca kaydedilir ve Hyprland'e uygulanır.",
        )
        active_mons = [m for m in monitors if not m.get("disabled")]
        if not active_mons:
            info = Gtk.Label(label="Bağlı ekran bilgisi alınamadı.", xalign=0.0)
            info.set_use_markup(False)
            info.add_css_class("hs-muted")
            info.set_margin_start(4)
            g_info.add(info)
        else:
            for m in active_mons:
                name = str(m.get("name") or "?")
                w = int(m.get("width") or 0)
                h = int(m.get("height") or 0)
                scale = float(m.get("scale") or 1.0)
                hz = float(m.get("refreshRate") or 0.0)
                hz_text = (f"{round(hz):g}" if abs(hz - round(hz)) < 0.05 else f"{hz:.1f}") + " Hz"
                scale_text = f"%{round(scale * 100):g}"
                tr = int(m.get("transform") or 0)
                orient_text = "Dikey" if tr in (1, 3, 5, 7) else "Yatay"
                row = Adw.ActionRow(
                    title=esc_markup(f"{name} · {w} × {h}"),
                    subtitle=esc_markup(f"Ölçek {scale_text} · {hz_text} · {orient_text}"),
                )
                g_info.add(row)

        # ---- Dahili ekran -----------------------------------------------------
        g = self.group("Dahili ekran", "Dizüstü ekranının modu ve ölçeklemesi.")
        self.w["in_output"] = add_entry(
            g, "Çıkış adı", internal.get("output", "eDP-1"),
            "Genellikle eDP-1", "f-internal-output",
        )
        self.w["in_mode"], self._internal_modes = self._mode_widget(
            g, "Çözünürlük ve yenileme hızı", "Ekranın kullanacağı mod",
            str(internal.get("output") or "eDP-1"), str(internal.get("mode") or ""), "f-internal-mode",
        )
        self.w["in_scale"] = self._scale_widget(
            g, "Ölçekleme", "Arayüzün ekranda ne kadar büyük görüneceği",
            str(internal.get("scale", "1.25")), "f-internal-scale",
        )
        self.w["in_orient"] = add_combo(
            g, "Yön", "Ekranı yatay (normal) veya dikey (90°) kullan",
            ORIENT_LABELS, ORIENT_LABEL_BY_VALUE[in_orient],
            "f-internal-orientation",
        )

        # ---- Harici ekran -----------------------------------------------------
        g = self.group(
            "Harici ekran",
            "HDMI ekranının ölçeklemesi ve güç durumuna göre yenileme hızı. "
            "Güç kuralı kapalıyken priz ve batarya modları yok sayılır.",
        )
        self.w["ex_output"] = add_entry(
            g, "Çıkış adı", external.get("output", "HDMI-A-1"),
            "Genellikle HDMI-A-1", "f-external-output",
        )
        self.w["ex_scale"] = self._scale_widget(
            g, "Ölçekleme", "Harici ekranın arayüz ölçeği",
            str(external.get("scale", "1.0")), "f-external-scale",
        )
        self.w["ex_orient"] = add_combo(
            g, "Yön", "Ekranı yatay (normal) veya dikey (90°) kullan",
            ORIENT_LABELS, ORIENT_LABEL_BY_VALUE[ex_orient],
            "f-external-orientation",
        )
        self.w["ex_phz"] = add_switch(
            g, "Güç durumuna göre yenileme hızını değiştir",
            "Prizde ve bataryada farklı yenileme hızı kullan",
            bool(external.get("power_hz", False)), "f-external-power-hz",
        )
        ac_mode = str(external.get("ac_mode") or "")
        bat_mode = str(external.get("battery_mode") or "")
        self.w["ex_ac"], self._external_modes = self._mode_widget(
            g, "Prizde mod", "Güç kablosu takılıyken kullanılacak mod",
            str(external.get("output") or "HDMI-A-1"), ac_mode, "f-external-ac",
        )
        self.w["ex_bat"], _ = self._mode_widget(
            g, "Bataryada mod", "Pil ile çalışırken kullanılacak mod",
            str(external.get("output") or "HDMI-A-1"), bat_mode, "f-external-bat",
            modes_override=self._external_modes,
        )
        self._update_power_sensitivity()

        # ---- Yerleşim (KDE tarzı sürüklenebilir tuval) ------------------------
        g = self.group(
            "Ekran yerleşimi",
            "Monitörleri sürükleyerek sağında, solunda, üstünde veya altında konumlandırın; "
            "kenarlar yaklaşınca otomatik hizalanır. Değişiklikler Kaydet'e basınca uygulanır.",
        )
        try:
            self.layout_canvas = MonitorLayoutCanvas(
                interactive=True, mockup=False, auto_height=True,
                min_height=240, max_height=420,
            )
            self.layout_canvas.on_changed = self._on_layout_canvas_changed
            self.layout_canvas.on_selected = self._on_layout_canvas_selected
            wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            wrap.set_margin_bottom(2)
            wrap.append(self.layout_canvas)
            hint = Gtk.Label(
                label="İpucu: Bir monitörü sürükleyip diğerinin kenarına yaklaştırınca yapışır. "
                "Yönü (yatay/dikey) yukarıdaki ekran gruplarından değiştirebilir, "
                "sayısal konumları aşağıdan da düzenleyebilirsiniz.",
                xalign=0.0, wrap=True,
            )
            hint.set_use_markup(False)
            hint.add_css_class("hs-helper")
            wrap.append(hint)
            g.add(wrap)
        except Exception:
            self.layout_canvas = None
        self.w["dual_ex_pos"] = add_entry(
            g, "Çift ekran · harici ekranın konumu",
            dual.get("external_pos", "0x0"), "örn. 0x0", "f-dual-external-pos",
        )
        self.w["dual_in_pos"] = add_entry(
            g, "Çift ekran · dahili ekranın konumu",
            dual.get("internal_pos", "1920x0"), "örn. 1920x0", "f-dual-internal-pos",
        )
        self.w["single_pos"] = add_entry(
            g, "Tek ekran · dahili ekranın konumu",
            single.get("internal_pos", "0x0"), "örn. 0x0", "f-single-internal-pos",
        )

        # ---- Çalışma alanları -------------------------------------------------
        g = self.group("Çalışma alanları", "Her ekrana hangi çalışma alanı aralığının düşeceğini belirler.")
        ext_ws = dual.get("external_ws", {}) or {}
        int_ws = dual.get("internal_ws", {}) or {}
        sin_ws = single.get("internal_ws", {}) or {}
        self.w["d_ex_ws"] = add_ws_spins(g, "Harici ekran", ext_ws, "f-dual-external-ws")
        self.w["d_in_ws"] = add_ws_spins(g, "Dahili ekran (çift ekran)", int_ws, "f-dual-internal-ws")
        self.w["s_in_ws"] = add_ws_spins(g, "Dahili ekran (tek ekran)", sin_ws, "f-single-internal-ws")

        # ---- Diğer ------------------------------------------------------------
        g = self.group("Diğer", "Gelişmiş ekran seçenekleri.")
        vrr_val = int(display.get("vrr", 0) or 0)
        if vrr_val not in VRR_VALUES:
            vrr_val = 0
        self.w["vrr"] = add_combo(
            g, DISPLAY_FIELDS[0]["title"], DISPLAY_FIELDS[0]["sub"],
            VRR_LABELS, VRR_LABELS[vrr_val], "f-display-vrr",
        )

        self._connect_dirty_signals()
        self._baseline = self._raw_state()
        self.set_dirty(False)
        self._refresh_layout_canvas()
        if self._warnings:
            self.status(" ".join(self._warnings), "error")

    # -- widget kurucular ------------------------------------------------------
    def _mode_widget(self, group, title, subtitle, output, current, name, modes_override=None):
        if modes_override is not None:
            modes = list(modes_override)
        else:
            try:
                modes = self.backend.valid_modes_for(output)
            except BackendError:
                modes = []
        if not modes:
            placeholder = "örn. 1920x1080@100" if "external" in name or name == "f-external-ac" else "örn. 1920x1200@60"
            row = add_entry(group, title, current, placeholder, name)
            return row, []
        options = list(modes)
        if current and current not in options:
            options.insert(0, current)
            if name != "f-external-bat":
                self._warnings.append(
                    f"{title}: kayıtlı mod ({_fmt_mode(current)}) bu ekranın listesinde görünmüyor; "
                    "listeden geçerli bir mod seçin."
                )
        labels = []
        for m in options:
            label = _fmt_mode(m)
            if current and m == current and current not in modes:
                label += " (listede yok)"
            labels.append(label)
        selected_label = labels[0]
        for m, label in zip(options, labels):
            if m == current:
                selected_label = label
                break
        row = add_combo(group, title, subtitle, labels, selected_label, name)
        row._mode_options = options
        return row, options

    def _scale_widget(self, group, title, subtitle, current, name):
        options = list(SCALE_VALUES)
        try:
            cur_num = float(current)
        except (TypeError, ValueError):
            current = "1.0"
            cur_num = 1.0
        if current not in options and all(abs(float(o) - cur_num) > 1e-6 for o in options):
            options.append(current)
        labels = [f"{float(v):g}×" for v in options]
        selected = labels[0]
        for v, label in zip(options, labels):
            if abs(float(v) - cur_num) < 1e-6:
                selected = label
                break
        row = add_combo(group, title, subtitle, labels, selected, name)
        row._scale_values = options
        return row

    def _update_power_sensitivity(self):
        enabled = bool(self.w["ex_phz"].get_active())
        self.w["ex_ac"].set_sensitive(enabled)
        self.w["ex_bat"].set_sensitive(enabled)

    def _connect_dirty_signals(self):
        self._loading = True
        try:
            for key, row in self.w.items():
                if key in ("d_ex_ws", "d_in_ws", "s_in_ws"):
                    for spin in row.values():
                        spin.connect("value-changed", self._on_changed)
                elif key == "ex_phz":
                    row.connect("notify::active", self._on_power_toggled)
                elif (hasattr(row, "_mode_options") or hasattr(row, "_scale_values")
                      or key in ("vrr", "in_orient", "ex_orient")):
                    row.connect("notify::selected", self._on_changed)
                elif hasattr(row, "get_text"):
                    row.connect("changed", self._on_changed)
        finally:
            self._loading = False

    def _on_power_toggled(self, *_args):
        if self._loading:
            return
        self._update_power_sensitivity()
        self._on_changed()

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        canvas = getattr(self, "layout_canvas", None)
        dragging = bool(canvas is not None and getattr(canvas, "_drag", None))
        if not getattr(self, "_layout_syncing", False) and not dragging:
            self._refresh_layout_canvas()
        self.set_dirty(self._raw_state() != self._baseline)

    @staticmethod
    def _parse_pos(text):
        m = re.match(r"^\s*(-?\d+)\s*x\s*(-?\d+)\s*$", str(text or ""))
        if not m:
            return None
        return int(m.group(1)), int(m.group(2))

    @staticmethod
    def _logical_size(mode, scale_text, orientation):
        parsed = Backend.parse_mode(mode)
        if not parsed:
            return None
        try:
            scale = float(scale_text)
        except (TypeError, ValueError):
            return None
        if scale <= 0:
            return None
        w, h = float(parsed[0]), float(parsed[1])
        if orientation == "vertical":
            w, h = h, w
        return w / scale, h / scale

    def _on_layout_canvas_selected(self, name):
        self._layout_selected = name

    def _on_layout_canvas_changed(self, positions):
        if not self.w:
            return
        roles = getattr(self, "_canvas_roles", {}) or {}
        in_name = self.w["in_output"].get_text().strip()
        ex_name = self.w["ex_output"].get_text().strip()
        has_in = roles.get(in_name) == "internal"
        has_ex = roles.get(ex_name) == "external"
        self._layout_syncing = True
        try:
            if has_in and has_ex:
                if in_name in positions:
                    x, y = positions[in_name]
                    self.w["dual_in_pos"].set_text(f"{x}x{y}")
                if ex_name in positions:
                    x, y = positions[ex_name]
                    self.w["dual_ex_pos"].set_text(f"{x}x{y}")
            elif has_in and in_name in positions:
                x, y = positions[in_name]
                self.w["single_pos"].set_text(f"{x}x{y}")
            elif has_ex and ex_name in positions:
                x, y = positions[ex_name]
                self.w["dual_ex_pos"].set_text(f"{x}x{y}")
        finally:
            self._layout_syncing = False
        self._on_changed()

    def _refresh_layout_canvas(self):
        canvas = getattr(self, "layout_canvas", None)
        if canvas is None or not hasattr(self, "w") or not self.w:
            return
        mons = [m for m in getattr(self, "_monitors", []) if not m.get("disabled")]
        if not mons:
            self._canvas_roles = {}
            canvas.set_state([], selected=None)
            return
        in_name = self.w["in_output"].get_text().strip()
        ex_name = self.w["ex_output"].get_text().strip()
        try:
            in_scale = float(self._scale_value(self.w["in_scale"]))
        except (TypeError, ValueError):
            in_scale = 1.0
        try:
            ex_scale = float(self._scale_value(self.w["ex_scale"]))
        except (TypeError, ValueError):
            ex_scale = 1.0
        in_mode = self._choice_value(self.w["in_mode"])
        in_orient = self._orient_value(self.w["in_orient"])
        ex_orient = self._orient_value(self.w["ex_orient"])
        ex_phz = bool(self.w["ex_phz"].get_active())
        ex_mode = self._choice_value(self.w["ex_ac"] if ex_phz else self.w["ex_bat"])
        dual_in = self._parse_pos(self.w["dual_in_pos"].get_text())
        dual_ex = self._parse_pos(self.w["dual_ex_pos"].get_text())
        single_in = self._parse_pos(self.w["single_pos"].get_text())
        live_names = {str(m.get("name") or "") for m in mons}
        has_in = bool(in_name) and in_name in live_names
        has_ex = bool(ex_name) and ex_name in live_names and ex_name != in_name
        both = has_in and has_ex
        out = []
        roles = {}
        for m in mons:
            name = str(m.get("name") or "?")
            pw = int(m.get("width") or 0)
            ph = int(m.get("height") or 0)
            scale = float(m.get("scale") or 1.0)
            if scale <= 0:
                scale = 1.0
            x = int(m.get("x") or 0)
            y = int(m.get("y") or 0)
            role = ""
            orientation = ("vertical"
                           if int(m.get("transform") or 0) in (1, 3, 5, 7)
                           else "horizontal")
            if name == in_name:
                role = "internal"
                scale = in_scale
                orientation = in_orient
                parsed = self.backend.parse_mode(in_mode)
                if parsed:
                    pw, ph = int(parsed[0]), int(parsed[1])
                pos = dual_in if both else single_in
                if pos:
                    x, y = pos
            elif name == ex_name:
                role = "external"
                scale = ex_scale
                orientation = ex_orient
                parsed = self.backend.parse_mode(ex_mode)
                if parsed:
                    pw, ph = int(parsed[0]), int(parsed[1])
                if both and dual_ex:
                    x, y = dual_ex
            roles[name] = role
            out.append({
                "name": name, "x": x, "y": y,
                "width": max(1, pw), "height": max(1, ph),
                "scale": scale, "orientation": orientation, "role": role,
            })
        self._canvas_roles = roles
        sel = self._layout_selected if self._layout_selected in roles else None
        # Mantıksal boyut (ölçek + dikey/yatay) tuvalde hesaplanır.
        canvas.set_state(out, selected=sel)

    # -- okuma / doğrulama -----------------------------------------------------
    @staticmethod
    def _choice_value(row):
        if hasattr(row, "_mode_options"):
            idx = row.get_selected()
            opts = row._mode_options
            return opts[idx] if 0 <= idx < len(opts) else ""
        return row.get_text().strip()

    @staticmethod
    def _scale_value(row):
        if hasattr(row, "_scale_values"):
            idx = row.get_selected()
            vals = row._scale_values
            return vals[idx] if 0 <= idx < len(vals) else "1"
        return row.get_text().strip()

    @staticmethod
    def _orient_value(row):
        idx = row.get_selected()
        return ORIENT_VALUES[idx] if 0 <= idx < len(ORIENT_VALUES) else "horizontal"

    def _ws_raw(self, prefix):
        d = self.w[prefix]
        return {
            "first": int(d["first"].get_value()),
            "last": int(d["last"].get_value()),
            "default": int(d["default"].get_value()),
        }

    def _raw_state(self):
        if not self.w:
            return None
        w = self.w
        vrr_i = w["vrr"].get_selected()
        vrr = VRR_VALUES[vrr_i] if 0 <= vrr_i < len(VRR_VALUES) else 0
        return {
            "vrr": vrr,
            "in_output": w["in_output"].get_text().strip(),
            "in_mode": self._choice_value(w["in_mode"]),
            "in_scale": self._scale_value(w["in_scale"]),
            "in_orient": self._orient_value(w["in_orient"]),
            "ex_output": w["ex_output"].get_text().strip(),
            "ex_scale": self._scale_value(w["ex_scale"]),
            "ex_orient": self._orient_value(w["ex_orient"]),
            "ex_phz": bool(w["ex_phz"].get_active()),
            "ex_ac": self._choice_value(w["ex_ac"]),
            "ex_bat": self._choice_value(w["ex_bat"]),
            "dual_ex_pos": w["dual_ex_pos"].get_text().strip(),
            "dual_in_pos": w["dual_in_pos"].get_text().strip(),
            "single_pos": w["single_pos"].get_text().strip(),
            "d_ex_ws": self._ws_raw("d_ex_ws"),
            "d_in_ws": self._ws_raw("d_in_ws"),
            "s_in_ws": self._ws_raw("s_in_ws"),
        }

    def _validated_state(self, raw):
        if not raw:
            raise ValueError("Ekran alanları bulunamadı.")
        if not raw["in_mode"]:
            raise ValueError("Dahili ekran için bir mod seçin veya yazın.")
        if not raw["in_output"] or not raw["ex_output"]:
            raise ValueError("Ekran çıkış adları boş olamaz.")
        for label, value, modes in (
            ("Prizde mod", raw["ex_ac"], self._external_modes),
            ("Bataryada mod", raw["ex_bat"], self._external_modes),
        ):
            if not value:
                raise ValueError(f"{label} boş olamaz.")
            if modes and raw["ex_phz"] and value not in modes:
                raise ValueError(f"{label} için listede bulunan geçerli bir mod seçin.")
        if raw["ex_phz"] and self.backend.parse_mode(raw["ex_ac"]) is None:
            raise ValueError("Prizde mod 'genişlikxyükseklik@hız' biçiminde olmalı (örn. 1920x1080@100).")
        if raw["ex_phz"] and self.backend.parse_mode(raw["ex_bat"]) is None:
            raise ValueError("Bataryada mod 'genişlikxyükseklik@hız' biçiminde olmalı (örn. 1920x1080@60).")
        for label, val in (("Dahili ekran ölçeği", raw["in_scale"]), ("Harici ekran ölçeği", raw["ex_scale"])):
            try:
                if float(val) <= 0:
                    raise ValueError
            except ValueError:
                raise ValueError(f"{label} sıfırdan büyük bir sayı olmalı.")
        positions = (
            ("Çift ekran harici konum", raw["dual_ex_pos"]),
            ("Çift ekran dahili konum", raw["dual_in_pos"]),
            ("Tek ekran dahili konum", raw["single_pos"]),
        )
        for label, pos in positions:
            if not re.match(r"^-?\d+x-?\d+$", pos or ""):
                raise ValueError(f"{label} 'XxY' biçiminde olmalı (örn. 1920x0).")
        if raw["in_output"] != raw["ex_output"]:
            pi = self._parse_pos(raw["dual_in_pos"])
            pe = self._parse_pos(raw["dual_ex_pos"])
            si = self._logical_size(raw["in_mode"], raw["in_scale"], raw["in_orient"])
            se = self._logical_size(raw["ex_ac"], raw["ex_scale"], raw["ex_orient"])
            if pi and pe and si and se:
                ix, iy = pi
                ex, ey = pe
                ox = min(ix + si[0], ex + se[0]) - max(ix, ex)
                oy = min(iy + si[1], ey + se[1]) - max(iy, ey)
                if ox > 0.01 and oy > 0.01:
                    raise ValueError(
                        "Monitörler üst üste biniyor; konumları veya yönü değiştirin."
                    )
        for label, ws in (
            ("Harici ekran çalışma alanları", raw["d_ex_ws"]),
            ("Dahili ekran (çift) çalışma alanları", raw["d_in_ws"]),
            ("Dahili ekran (tek) çalışma alanları", raw["s_in_ws"]),
        ):
            if ws["first"] < 1 or ws["last"] < ws["first"] or not (ws["first"] <= ws["default"] <= ws["last"]):
                raise ValueError(
                    f"{label}: ilk {ws['first']}, son {ws['last']}, varsayılan {ws['default']} geçersiz. "
                    "Varsayılan, ilk ve son değer arasında olmalı."
                )
        return {
            "vrr": raw["vrr"],
            "internal": {
                "output": raw["in_output"], "mode": raw["in_mode"],
                "scale": raw["in_scale"], "orientation": raw["in_orient"],
            },
            "external": {
                "output": raw["ex_output"], "scale": raw["ex_scale"],
                "orientation": raw["ex_orient"],
                "ac_mode": raw["ex_ac"], "battery_mode": raw["ex_bat"],
                "power_hz": raw["ex_phz"],
            },
            "layout": {
                "dual": {
                    "external_pos": raw["dual_ex_pos"],
                    "internal_pos": raw["dual_in_pos"],
                    "external_ws": raw["d_ex_ws"],
                    "internal_ws": raw["d_in_ws"],
                },
                "single": {
                    "internal_pos": raw["single_pos"],
                    "internal_ws": raw["s_in_ws"],
                },
            },
            "ex_ac": raw["ex_ac"],
            "ex_bat": raw["ex_bat"],
        }

    def save(self):
        if not self.w:
            return
        raw = self._raw_state()
        try:
            data = self._validated_state(raw)
        except ValueError as ex:
            self.status(str(ex), "error")
            return
        old_power = get_path(self.app.state, "settings.power", {}) or {}
        ac_hz = old_power.get("ac_refresh_hz", 100)
        bat_hz = old_power.get("battery_refresh_hz", 60)
        parsed_ac = self.backend.parse_mode(data["ex_ac"])
        parsed_bat = self.backend.parse_mode(data["ex_bat"])
        if parsed_ac:
            ac_hz = int(round(parsed_ac[2])) if abs(parsed_ac[2] - round(parsed_ac[2])) < 0.01 else parsed_ac[2]
        if parsed_bat:
            bat_hz = int(round(parsed_bat[2])) if abs(parsed_bat[2] - round(parsed_bat[2])) < 0.01 else parsed_bat[2]
        power_patch = {
            "monitor_power_mode": bool(data["external"]["power_hz"]),
            "ac_refresh_hz": ac_hz,
            "battery_refresh_hz": bat_hz,
        }
        try:
            self.backend.settings_patch({"display": {"vrr": data["vrr"]}, "power": power_patch})
            self.backend.local_patch({"monitors": {
                "internal": data["internal"],
                "external": data["external"],
                "layout": data["layout"],
            }})
        except BackendError as ex:
            self.status(f"Ekran ayarları kaydedilemedi: {ex}", "error")
            return
        self._baseline = raw
        self.set_dirty(False)
        try:
            self.backend.reload_hyprland()
        except BackendError as ex:
            self.status(f"Ekran ayarları kaydedildi ancak Hyprland yeniden yüklenemedi: {ex}", "error")
            return
        errors = self.backend.config_errors()
        if errors:
            self.status("Kaydedildi ancak Hyprland yapılandırma hatası: " + " · ".join(errors[:2]), "error")
            return
        self.status("Ekran ayarları kaydedildi ve Hyprland'e uygulandı.", "ok")
        self.toast("Ekran ayarları uygulandı")


def add_ws_spins(group, title, ws, prefix):
    return {
        "first": add_spin(group, f"{title} · ilk çalışma alanı", None, ws.get("first", 1), 1, 30, 1, 0, f"{prefix}-first"),
        "last": add_spin(group, f"{title} · son çalışma alanı", None, ws.get("last", 5), 1, 30, 1, 0, f"{prefix}-last"),
        "default": add_spin(group, f"{title} · varsayılan çalışma alanı", None, ws.get("default", 1), 1, 30, 1, 0, f"{prefix}-default"),
    }
