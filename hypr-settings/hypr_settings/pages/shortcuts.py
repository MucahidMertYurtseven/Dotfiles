"""Kısayollar — canlı kısayolları görüntüle, ekle, değiştir veya devre dışı bırak."""
from __future__ import annotations

import copy

from gi.repository import Gtk, Pango

from ..backend import BackendError
from ..schema import (PAGE_SUBTITLES, BIND_TYPES, BIND_TYPE_LABELS)
from ..widgets import BasePage, add_combo, add_entry, button, vbox, fit_scrolled_rows, flow_box

MOD_BITS = [(1, "SHIFT"), (4, "CTRL"), (8, "ALT"), (64, "SUPER"), (128, "MOD5")]


def norm_keys(k: str) -> str:
    return "".join(str(k).split()).lower()


def bind_label(b: dict) -> str:
    if b.get("keys"):
        return str(b["keys"])
    key = b.get("key", "")
    mods = b.get("mods")
    if isinstance(mods, list):
        parts = [str(m) for m in mods]
    elif isinstance(b.get("modmask"), int):
        mask = b["modmask"]
        parts = [name for bit, name in MOD_BITS if mask & bit]
    else:
        parts = []
    parts.append(str(key))
    return " + ".join(p for p in parts if p)


class ShortcutsPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "shortcuts", "Kısayollar", subtitle=PAGE_SUBTITLES["shortcuts"])
        self.state = {}
        self.live_binds = []
        self.binds_cfg = {"add": [], "override": [], "disable": []}
        self._baseline = {"add": [], "override": [], "disable": []}
        self.selected_cfg = None
        self._live_rows = []

    def reload(self):
        try:
            data = self.backend.settings_get()
        except BackendError as ex:
            self.clear()
            self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
            return
        self.state = data
        cfg = (data.get("settings") or {}).get("binds") or {}
        self.binds_cfg = {
            "add": copy.deepcopy(cfg.get("add") or []),
            "override": copy.deepcopy(cfg.get("override") or []),
            "disable": copy.deepcopy(cfg.get("disable") or []),
        }
        self._baseline = copy.deepcopy(self.binds_cfg)
        try:
            self.live_binds = self.backend.binds()
        except BackendError as ex:
            self.live_binds = []
            self.status(f"Hyprland kısayolları okunamadı: {ex}", "error")
        self._build_ui()
        self.set_dirty(False)

    def _build_ui(self):
        self.clear()
        self.selected_cfg = None

        # ---- Yeni / düzenle ---------------------------------------------------
        g = self.group(
            "Kısayol ekle veya değiştir",
            "Tuş bileşimini yakalayın ya da yazın, ne yapacağını seçin. "
            "Değişiklikler taslakta tutulur; Kaydet'e basınca Hyprland'e uygulanır.",
        )
        self.entry_keys = add_entry(
            g, "Tuş bileşimi", "", "örn. SUPER + T", "entry-bind-keys",
        )
        self.btn_capture = button("Tuş Yakala", "btn-bind-capture", None, self._capture)
        self.btn_capture.set_valign(Gtk.Align.CENTER)
        self.entry_keys.add_suffix(self.btn_capture)

        type_labels = [BIND_TYPE_LABELS[t] for t in BIND_TYPES]
        self.combo_type = add_combo(
            g, "Ne yapacak?", "Kısayolun tetikleyeceği eylem",
            type_labels, BIND_TYPE_LABELS["exec"], "combo-bind-type",
        )
        self.combo_type.connect("notify::selected", self._on_type_changed)
        self.entry_cmd = add_entry(
            g, "Komut", "", "örn. kitty -e btop", "entry-bind-cmd",
        )
        self._on_type_changed()

        actions = flow_box([
            button("Kısayol Ekle", "btn-bind-add", "suggested-action", lambda: self._apply("add")),
            button("Mevcut Kısayolu Değiştir", "btn-bind-override", None, lambda: self._apply("override")),
            button("Devre Dışı Bırak", "btn-bind-disable", "destructive-action", self._disable),
        ], 3)
        hint = Gtk.Label(label="İpucu: Canlı listeden bir kısayola tıklamak tuş bileşimini otomatik doldurur.", xalign=0.0, wrap=True)
        hint.set_use_markup(False)
        hint.add_css_class("hs-helper")
        g.add(vbox([actions, hint], spacing=8, margin_top=4))

        # ---- Kayıtlı değişiklikler -------------------------------------------
        cfg_rows = self._configured_entries()
        g2 = self.group(
            "Kayıtlı değişiklikler",
            "Bu uygulamada eklenen, değiştirilen veya devre dışı bırakılan kısayollar.",
        )
        if not cfg_rows:
            empty = Gtk.Label(label="Henüz kayıtlı değişiklik yok; tüm kısayollar sistem varsayılanını kullanıyor.", xalign=0.0, wrap=True)
            empty.set_use_markup(False)
            empty.add_css_class("hs-muted")
            empty.set_margin_start(4)
            g2.add(empty)
        else:
            self.cfg_list = Gtk.ListBox()
            self.cfg_list.set_name("list-bind-changes")
            self.cfg_list.add_css_class("hs-rule-list")
            self.cfg_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
            self.cfg_list.connect("row-selected", self._cfg_selected)
            for kind, keys, entry in cfg_rows:
                row = Gtk.ListBoxRow()
                row.cfg_kind = kind
                row.cfg_keys = keys
                row.cfg_entry = entry
                box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
                box.set_margin_start(12); box.set_margin_end(12)
                box.set_margin_top(8); box.set_margin_bottom(8)
                tag = {"override": "Değiştirildi", "add": "Eklendi", "disable": "Devre dışı"}[kind]
                key_lbl = Gtk.Label(label=keys, xalign=0.0)
                key_lbl.set_use_markup(False)
                key_lbl.add_css_class("hs-bind-key")
                key_lbl.set_size_request(170, -1)
                key_lbl.set_ellipsize(Pango.EllipsizeMode.END)
                desc = Gtk.Label(label=self._cfg_description(kind, entry), xalign=0.0)
                desc.set_use_markup(False)
                desc.set_hexpand(True)
                desc.set_ellipsize(Pango.EllipsizeMode.END)
                desc.add_css_class("hs-row-sub")
                tag_lbl = Gtk.Label(label=tag)
                tag_lbl.set_use_markup(False)
                tag_lbl.add_css_class("hs-chip")
                tag_lbl.add_css_class("hs-chip-off" if kind == "disable" else "hs-chip-on")
                box.append(key_lbl)
                box.append(desc)
                box.append(tag_lbl)
                row.set_child(box)
                self.cfg_list.append(row)
            sw = Gtk.ScrolledWindow()
            sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
            sw.set_child(self.cfg_list)
            self.cfg_sw = sw
            fit_scrolled_rows(sw, self.cfg_list, max_height=220, max_rows=4, min_height=44)
            self.btn_cfg_remove = button("Kayıtlı Değişikliği Kaldır", "btn-bind-remove", "destructive-action", self._remove_cfg)
            self.btn_cfg_remove.set_sensitive(False)
            cfg_actions = flow_box([
                button("Forma Aktar", "btn-bind-edit", None, self._cfg_to_form),
                self.btn_cfg_remove,
            ], 2)
            g2.add(vbox([sw, cfg_actions], spacing=8, margin_top=4))

        # ---- Canlı kısayollar -------------------------------------------------
        g3 = self.group(
            "Sistem kısayolları",
            f"Hyprland'de tanımlı {len(self.live_binds)} kısayol. Bir satıra tıklayarak tuş bileşimini forma aktarabilirsiniz.",
        )
        self.entry_search = add_entry(g, "Kısayol ara", "", "Kısayol veya komut ara", "entry-bind-search")
        self.entry_search.connect("changed", self._filter)
        self.listbox = Gtk.ListBox()
        self.listbox.set_name("list-binds")
        self.listbox.add_css_class("hs-bind-list")
        self.listbox.connect("row-activated", self._live_selected)
        self._live_rows = []
        for item in self.live_binds:
            key_text = bind_label(item)
            disp = str(item.get("dispatcher") or "")
            arg = str(item.get("arg") or "")
            row = Gtk.ListBoxRow()
            row.bind_keys = key_text
            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            box.set_margin_start(12); box.set_margin_end(12)
            box.set_margin_top(6); box.set_margin_bottom(6)
            key_lbl = Gtk.Label(label=key_text, xalign=0.0)
            key_lbl.set_use_markup(False)
            key_lbl.add_css_class("hs-bind-key")
            key_lbl.set_size_request(190, -1)
            key_lbl.set_ellipsize(Pango.EllipsizeMode.END)
            action = f"{disp} {arg}".strip()
            act_lbl = Gtk.Label(label=action, xalign=0.0)
            act_lbl.set_use_markup(False)
            act_lbl.set_hexpand(True)
            act_lbl.set_ellipsize(Pango.EllipsizeMode.END)
            act_lbl.add_css_class("hs-row-sub")
            box.append(key_lbl)
            box.append(act_lbl)
            row.set_child(box)
            row.bind_text = f"{key_text} {action}".lower()
            self.listbox.append(row)
            self._live_rows.append(row)
        sw = Gtk.ScrolledWindow()
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sw.set_child(self.listbox)
        self.bind_sw = sw
        g3.add(sw)
        fit_scrolled_rows(sw, self.listbox, max_height=420, max_rows=8, min_height=84)

    # -- yardımcılar -----------------------------------------------------------
    def _configured_entries(self):
        rows = []
        for kind in ("override", "add"):
            for entry in self.binds_cfg.get(kind, []) or []:
                if isinstance(entry, dict):
                    rows.append((kind, str(entry.get("keys") or ""), entry))
        for key in self.binds_cfg.get("disable", []) or []:
            rows.append(("disable", str(key), None))
        return rows

    @staticmethod
    def _cfg_description(kind, entry):
        if kind == "disable" or not isinstance(entry, dict):
            return "Bu tuş bileşimi devre dışı bırakıldı"
        btype = str(entry.get("type") or "")
        label = BIND_TYPE_LABELS.get(btype, btype)
        if btype == "exec":
            return f"{label}: {entry.get('cmd') or ''}"
        return label

    def _on_type_changed(self, *_args):
        idx = self.combo_type.get_selected()
        btype = BIND_TYPES[idx] if 0 <= idx < len(BIND_TYPES) else "exec"
        self.entry_cmd.set_visible(btype == "exec")

    def _filter(self, entry):
        q = entry.get_text().strip().lower()
        for row in self._live_rows:
            row.set_visible((not q) or (q in getattr(row, "bind_text", "")))
        if hasattr(self, "bind_sw"):
            fit_scrolled_rows(self.bind_sw, self.listbox, max_height=420, max_rows=8, min_height=84)

    def _capture(self):
        def got(keys):
            self.entry_keys.set_text(keys)
            self.status(f"Yakalanan tuş bileşimi: {keys}", "ok")
        self.app.begin_capture(got)
        self.status("Tuş yakalama açık: bir tuş bileşimine basın…", "info")

    def _live_selected(self, _lb, row):
        keys = getattr(row, "bind_keys", None)
        if keys:
            self.entry_keys.set_text(keys)
            self.status(f"Tuş bileşimi forma aktarıldı: {keys}", "ok")

    def _cfg_selected(self, _lb, row):
        if row is None or not hasattr(row, "cfg_kind"):
            self.selected_cfg = None
            if hasattr(self, "btn_cfg_remove"):
                self.btn_cfg_remove.set_sensitive(False)
            return
        self.selected_cfg = row
        if hasattr(self, "btn_cfg_remove"):
            self.btn_cfg_remove.set_sensitive(True)

    def _cfg_to_form(self):
        row = self.selected_cfg
        if row is None:
            self.status("Forma aktarmak için listeden bir değişiklik seçin.", "error")
            return
        self.entry_keys.set_text(row.cfg_keys)
        kind = row.cfg_kind
        if kind != "disable" and isinstance(row.cfg_entry, dict):
            btype = str(row.cfg_entry.get("type") or "exec")
            if btype in BIND_TYPES:
                idx = BIND_TYPES.index(btype)
                self.combo_type.set_selected(idx)
                self._on_type_changed()
            self.entry_cmd.set_text(str(row.cfg_entry.get("cmd") or ""))
        self.status(f"“{row.cfg_keys}” forma aktarıldı. Değiştirmek için uygun düğmeyi kullanın.", "info")

    def _update_dirty(self):
        self.set_dirty(self.binds_cfg != self._baseline)

    def _remove_cfg(self):
        row = self.selected_cfg
        if row is None:
            self.status("Kaldırmak için listeden bir değişiklik seçin.", "error")
            return
        kind, keys = row.cfg_kind, row.cfg_keys
        target = norm_keys(keys)
        if kind == "disable":
            self.binds_cfg["disable"] = [k for k in self.binds_cfg.get("disable", []) if norm_keys(k) != target]
        else:
            self.binds_cfg[kind] = [
                x for x in self.binds_cfg.get(kind, [])
                if norm_keys(x.get("keys", "")) != target
            ]
        self._build_ui()
        self._update_dirty()
        self.status(f"“{keys}” değişikliği taslaktan kaldırıldı. Kaydet'e basınca uygulanır.", "info")

    # -- ekle / değiştir / devre dışı (taslak) --------------------------------
    def _selected_type(self):
        idx = self.combo_type.get_selected()
        if idx is None or idx < 0 or idx >= len(BIND_TYPES):
            return "exec"
        return BIND_TYPES[idx]

    def _effective_norms(self):
        out = set()
        for b in self.live_binds:
            lab = bind_label(b)
            if lab:
                out.add(norm_keys(lab))
        return out

    def _apply(self, kind):
        keys = self.entry_keys.get_text().strip()
        if not keys:
            self.status("Tuş bileşimi boş. Önce bir tuş bileşimi yakalayın veya yazın.", "error")
            self.entry_keys.grab_focus()
            return
        btype = self._selected_type()
        label = BIND_TYPE_LABELS.get(btype, btype)
        entry = {"keys": keys, "type": btype}
        if btype == "exec":
            cmd = self.entry_cmd.get_text().strip()
            if not cmd:
                self.status("Bu eylem için bir komut yazın.", "error")
                self.entry_cmd.grab_focus()
                return
            entry["cmd"] = cmd
        if kind == "add" and norm_keys(keys) in self._effective_norms():
            self.status(
                f"“{keys}” zaten bir kısayolda kullanılıyor. Değiştirmek için “Mevcut Kısayolu Değiştir”i kullanın.",
                "error",
            )
            return
        self.binds_cfg.setdefault("add", [])
        self.binds_cfg.setdefault("override", [])
        self.binds_cfg.setdefault("disable", [])
        self.binds_cfg[kind] = [
            x for x in self.binds_cfg[kind] if norm_keys(x.get("keys", "")) != norm_keys(keys)
        ]
        self.binds_cfg[kind].append(entry)
        if kind == "override":
            self.binds_cfg["disable"] = [k for k in self.binds_cfg.get("disable", []) if norm_keys(k) != norm_keys(keys)]
            self.binds_cfg["add"] = [x for x in self.binds_cfg.get("add", []) if norm_keys(x.get("keys", "")) != norm_keys(keys)]
        elif kind == "add":
            self.binds_cfg["override"] = [x for x in self.binds_cfg.get("override", []) if norm_keys(x.get("keys", "")) != norm_keys(keys)]
            self.binds_cfg["disable"] = [k for k in self.binds_cfg.get("disable", []) if norm_keys(k) != norm_keys(keys)]
        self._build_ui()
        self._update_dirty()
        self.status(f"“{keys}” taslağa eklendi ({label}). Kaydet'e basınca Hyprland'e uygulanır.", "info")

    def _disable(self):
        keys = self.entry_keys.get_text().strip()
        if not keys:
            self.status("Tuş bileşimi boş. Devre dışı bırakmak için bir tuş bileşimi girin.", "error")
            self.entry_keys.grab_focus()
            return
        dis = list(self.binds_cfg.get("disable", []))
        if not any(norm_keys(k) == norm_keys(keys) for k in dis):
            dis.append(keys)
        self.binds_cfg["disable"] = dis
        self.binds_cfg["add"] = [x for x in self.binds_cfg.get("add", []) if norm_keys(x.get("keys", "")) != norm_keys(keys)]
        self.binds_cfg["override"] = [x for x in self.binds_cfg.get("override", []) if norm_keys(x.get("keys", "")) != norm_keys(keys)]
        self._build_ui()
        self._update_dirty()
        self.status(f"“{keys}” taslakta devre dışı bırakıldı. Kaydet'e basınca uygulanır.", "info")

    def save(self):
        try:
            self.backend.settings_patch({"binds": self.binds_cfg})
        except BackendError as ex:
            self.status(f"Kısayollar kaydedilemedi: {ex}", "error")
            return
        self._baseline = copy.deepcopy(self.binds_cfg)
        self.set_dirty(False)
        try:
            self.backend.reload_hyprland()
        except BackendError as ex:
            self.status(f"Kısayollar kaydedildi ancak Hyprland yeniden yüklenemedi: {ex}", "error")
            return
        errors = self.backend.config_errors()
        if errors:
            self.status("Kısayollar kaydedildi ancak Hyprland yapılandırma hatası: " + " · ".join(errors[:2]), "error")
            return
        self.status("Kısayollar kaydedildi ve Hyprland'e uygulandı.", "ok")
        self.toast("Kısayollar kaydedildi")
