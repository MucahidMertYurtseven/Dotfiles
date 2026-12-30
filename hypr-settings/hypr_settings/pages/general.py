"""Güç & Pil — güç profilleri, otomatik tasarruf, uyku süresi ve pil bilgisi."""
from __future__ import annotations

from gi.repository import Adw, Gtk

from ..backend import BackendError
from ..schema import (PAGE_SUBTITLES,
                      POWER_PROFILE_LABELS)
from ..widgets import BasePage, add_combo, add_spin, add_switch, get_path

BATTERY_STATUS = {
    "Charging": "Şarj oluyor",
    "Discharging": "Pil ile çalışıyor",
    "Full": "Tamamen dolu",
    "Not charging": "Şarj olmuyor",
    "Unknown": "Bilinmiyor",
}


class GeneralPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "general", "Güç & Pil", subtitle=PAGE_SUBTITLES["general"])
        self.widgets = {}
        self._loading = False
        self._baseline = None

    def reload(self):
        self.clear()
        self.widgets = {}
        try:
            data = self.backend.settings_get()
        except BackendError as ex:
            self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
            return
        self.app.state = data
        power = get_path(data, "settings.power", {}) or {}

        g = self.group(
            "Güç profili",
            "Priz ve batarya durumuna göre kullanılacak güç modları. Değişiklikler Kaydet'e basınca uygulanır.",
        )
        labels = [label for _value, label in POWER_PROFILE_LABELS]
        label_by_value = {value: label for value, label in POWER_PROFILE_LABELS}

        self._loading = True
        try:
            self.widgets["ac_profile"] = add_combo(
                g, "Prizde güç profili", "Priz takılıyken kullanılacak güç modu",
                labels, label_by_value.get(str(power.get("ac_profile", "balanced")), labels[1]),
                "f-power-ac_profile",
            )
            self.widgets["battery_profile"] = add_combo(
                g, "Bataryada güç profili", "Pil ile çalışırken kullanılacak güç modu",
                labels, label_by_value.get(str(power.get("battery_profile", "power-saver")), labels[0]),
                "f-power-battery_profile",
            )
            self.widgets["auto_battery_saver"] = add_switch(
                g, "Bataryaya geçince tasarruf", "Prizden çıkınca seçili batarya profiline otomatik geç",
                bool(power.get("auto_battery_saver", True)), "f-power-auto_battery_saver",
            )
            self.widgets["sleep_minutes"] = add_spin(
                g, "Boşta uyku süresi", "Dakika; 0 = otomatik uyku kapalı",
                power.get("sleep_minutes", 10), 0, 240, 1, 0, "f-power-sleep_minutes",
            )
        finally:
            self._loading = False

        for row in (self.widgets["ac_profile"], self.widgets["battery_profile"]):
            row.connect("notify::selected", self._on_changed)
        self.widgets["auto_battery_saver"].connect("notify::active", self._on_changed)
        self.widgets["sleep_minutes"].connect("value-changed", self._on_changed)

        # ---- Pil (salt okunur) ------------------------------------------------
        g2 = self.group("Pil", "Pil bilgileri salt okunurdur; şarj limiti sistem tarafından yönetilir.")
        try:
            bi = self.backend.battery_info()
        except Exception:
            bi = {"capacity": "?", "status": "?", "charge_limit": "", "charge_limit_supported": False}
        cap_raw = str(bi.get("capacity", "?"))
        status_raw = str(bi.get("status", "?"))
        status_text = BATTERY_STATUS.get(status_raw, status_raw or "Bilinmiyor")
        try:
            frac = max(0.0, min(1.0, float(cap_raw) / 100.0))
        except ValueError:
            frac = 0.0

        row = Adw.ActionRow(title="Pil seviyesi", subtitle=status_text)
        bar = Gtk.ProgressBar()
        bar.set_fraction(frac)
        bar.set_valign(Gtk.Align.CENTER)
        bar.set_size_request(150, -1)
        row.add_suffix(bar)
        pct = Gtk.Label(label=f"%{cap_raw}" if cap_raw.isdigit() else str(cap_raw))
        pct.set_use_markup(False)
        pct.set_size_request(46, -1)
        pct.set_xalign(1.0)
        pct.add_css_class("hs-value")
        row.add_suffix(pct)
        g2.add(row)

        limit_supported = bool(bi.get("charge_limit_supported"))
        limit_val = str(bi.get("charge_limit") or "").strip()
        limit_text = f"%{limit_val}" if limit_supported and limit_val else "Bu cihazda kullanılamıyor"
        limit_sub = ("Pil sağlığını korumak için sistemin belirlediği üst sınır"
                     if limit_supported else "Cihaz şarj limiti bilgisi sunmuyor")
        limit_row = Adw.ActionRow(title="Şarj limiti", subtitle=limit_sub)
        lv = Gtk.Label(label=limit_text)
        lv.set_use_markup(False)
        lv.add_css_class("hs-value")
        limit_row.add_suffix(lv)
        g2.add(limit_row)

        self.battery_readonly_text = f"Pil: %{cap_raw} · {status_text} · Şarj limiti: {limit_text}"
        self._baseline = self._collect()
        self.set_dirty(False)

    def _collect(self):
        if not self.widgets:
            return None
        labels = [label for _v, label in POWER_PROFILE_LABELS]
        label_to_value = {label: value for value, label in POWER_PROFILE_LABELS}
        def combo_val(row):
            i = row.get_selected()
            return label_to_value.get(labels[i] if 0 <= i < len(labels) else "", "")
        return {
            "ac_profile": combo_val(self.widgets["ac_profile"]),
            "battery_profile": combo_val(self.widgets["battery_profile"]),
            "auto_battery_saver": bool(self.widgets["auto_battery_saver"].get_active()),
            "sleep_minutes": int(self.widgets["sleep_minutes"].get_value()),
        }

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        self.set_dirty(self._collect() != self._baseline)

    def save(self):
        if not self.widgets:
            return
        values = self._collect()
        try:
            self.backend.settings_patch({"power": values})
        except BackendError as ex:
            self.status(f"Güç ayarları kaydedilemedi: {ex}", "error")
            return
        self._baseline = values
        self.set_dirty(False)
        self.status("Güç ayarları kaydedildi.", "ok")
        self.toast("Güç ayarları kaydedildi")
