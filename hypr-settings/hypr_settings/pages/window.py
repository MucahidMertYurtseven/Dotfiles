"""Pencereler — görünüm ayarları, pencere kuralları, örnekler ve güvenli kayıt."""
from __future__ import annotations

import copy
import re

from gi.repository import Adw, GLib, Gtk, Pango

from ..backend import BackendError
from ..schema import PAGE_SUBTITLES, WINDOW_FIELDS, RULE_FIELDS
from ..window_preview import WindowPreview
from ..widgets import (BasePage, build_field_widget, read_field_widget,
                       add_entry, add_switch, button, get_path, set_path,
                       esc_markup, fit_scrolled_rows, flow_box)

FIELD_BY_KEY = {f["key"]: f for f in WINDOW_FIELDS}
RULE_FIELD_BY_KEY = {f["key"]: f for f in RULE_FIELDS}


class WindowPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "window", "Pencereler", subtitle=PAGE_SUBTITLES["window"])
        self.widgets = {}
        self.rules = []
        self.rule_idx = None
        self.rule_widgets = {}
        self._loading = False
        self._rule_loading = False
        self._baseline = None
        self._undo_state = None
        self._undo_timer = 0
        self._undo_remaining = 0
        self._build_undo_overlay()

    def _build_undo_overlay(self):
        self.undo_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.undo_box.add_css_class("hs-banner")
        self.undo_box.add_css_class("hs-banner-undo")
        icon = Gtk.Image.new_from_icon_name("edit-undo-symbolic")
        icon.set_valign(Gtk.Align.CENTER)
        self.undo_box.append(icon)
        self.undo_label = Gtk.Label(xalign=0.0, wrap=True)
        self.undo_label.set_use_markup(False)
        self.undo_label.set_hexpand(True)
        self.undo_label.add_css_class("hs-undo-label")
        self.undo_label.set_text("Kaydedildi · Geri alma: 15 sn")
        self.undo_label.set_tooltip_text(
            "Bu süre içinde önceki pencere ayarlarına ve kurallarına dönebilirsiniz."
        )
        self.undo_box.append(self.undo_label)
        self.undo_btn = button("Geri Al", "btn-window-undo", "suggested-action", self._undo_window_save)
        self.undo_btn.add_css_class("hs-compact-button")
        self.undo_btn.set_valign(Gtk.Align.CENTER)
        self.undo_box.append(self.undo_btn)
        self.undo_revealer = Gtk.Revealer()
        self.undo_revealer.set_transition_type(Gtk.RevealerTransitionType.CROSSFADE)
        self.undo_revealer.set_transition_duration(180)
        self.undo_revealer.set_reveal_child(False)
        self.undo_revealer.set_halign(Gtk.Align.END)
        self.undo_revealer.set_valign(Gtk.Align.START)
        self.undo_revealer.set_margin_top(10)
        self.undo_revealer.set_margin_end(18)
        self.undo_revealer.set_margin_start(18)
        self.undo_revealer.set_child(self.undo_box)
        try:
            self.overlay.add_overlay(self.undo_revealer)
        except Exception:
            pass

    # -- durum / geri alma -----------------------------------------------------
    def status(self, msg, kind="info", auto_hide=True):
        # Yeni bir durum/hata mesajı belirdiğinde bekleyen cayma seçeneğini iptal et.
        if msg and getattr(self, "undo_revealer", None) is not None:
            self._hide_undo(cancel=True)
        return super().status(msg, kind, auto_hide)

    def _hide_undo(self, cancel=False):
        if cancel:
            if self._undo_timer:
                try:
                    GLib.source_remove(self._undo_timer)
                except Exception:
                    pass
                self._undo_timer = 0
            self._undo_state = None
        if getattr(self, "undo_revealer", None) is not None:
            try:
                self.undo_revealer.set_reveal_child(False)
            except Exception:
                pass

    def _show_undo(self, prev_state):
        if not isinstance(prev_state, dict):
            return
        if self._undo_timer:
            try:
                GLib.source_remove(self._undo_timer)
            except Exception:
                pass
            self._undo_timer = 0
        self._undo_state = {"state": copy.deepcopy(prev_state)}
        self._undo_remaining = 15
        self.undo_label.set_text("Kaydedildi · Geri alma: 15 sn")
        self.undo_btn.set_sensitive(True)
        self.undo_revealer.set_reveal_child(True)
        self._undo_timer = GLib.timeout_add_seconds(1, self._undo_tick)

    def _undo_tick(self):
        if not isinstance(self._undo_state, dict):
            self._undo_timer = 0
            return False
        self._undo_remaining -= 1
        if self._undo_remaining <= 0:
            self._undo_timer = 0
            self._hide_undo(cancel=True)
            return False
        self.undo_label.set_text(f"Kaydedildi · Geri alma: {self._undo_remaining} sn")
        return True

    def _undo_window_save(self):
        state = getattr(self, "_undo_state", None)
        if not isinstance(state, dict):
            return
        prev = state.get("state")
        self._hide_undo(cancel=True)
        if not isinstance(prev, dict):
            return
        try:
            self.backend.settings_patch({
                "window": copy.deepcopy(prev.get("window") or {}),
                "window_rules": copy.deepcopy(prev.get("rules") or []),
            })
        except BackendError as ex:
            self.status(f"Geri alınamadı: {ex}", "error")
            return
        try:
            self.backend.reload_hyprland()
        except BackendError as ex:
            self.reload()
            self.status(f"Geri alındı ancak Hyprland yeniden yüklenemedi: {ex}", "error")
            return
        self.reload()
        self.mark_saved()
        self.status("Önceki pencere ayarlarına dönüldü.", "ok")
        self.toast("Pencere ayarları geri alındı")

    def _preview_accent(self):
        accent = "#B0A6DD"
        try:
            th = getattr(self.app, "theme", None)
            pal = getattr(th, "palette", None) if th is not None else None
            if isinstance(pal, dict) and pal.get("active"):
                accent = str(pal.get("active"))
        except Exception:
            pass
        try:
            st = getattr(self.app, "state", None) or {}
            ab = ((st.get("settings") or {}).get("theme") or {}).get("active_border")
            if isinstance(ab, str) and re.match(r"^#[0-9a-fA-F]{6}$", ab.strip()):
                accent = ab.strip()
        except Exception:
            pass
        return accent

    def _load_preview_background(self):
        path = ""
        try:
            eff = self.backend.effective_wallpapers()
            cfg = None
            for out in sorted(eff):
                if out.startswith("eDP"):
                    cfg = eff[out]
                    break
            if cfg is None and eff:
                cfg = next(iter(eff.values()))
            if isinstance(cfg, dict) and cfg.get("path"):
                thumb = self.backend.wallpaper_preview(
                    cfg["path"], 960, 440, cfg.get("mode", "crop"),
                    cfg.get("offset_x", 0), cfg.get("offset_y", 0),
                    tag="window-preview", zoom=cfg.get("zoom", 1.0),
                )
                path = str(thumb)
        except Exception:
            path = ""
        if not path:
            try:
                path = str(self.backend.active_wallpaper() or "")
            except Exception:
                path = ""
        if getattr(self, "preview", None) is not None:
            self.preview.set_background_file(path)

    def _build_preview_card(self):
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        card.add_css_class("hs-card")
        card.add_css_class("hs-window-preview-card")
        head = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        title = Gtk.Label(label="Canlı önizleme", xalign=0.0)
        title.set_use_markup(False)
        title.add_css_class("hs-card-title")
        head.append(title)
        badge = Gtk.Label(label="Temsili")
        badge.set_use_markup(False)
        badge.add_css_class("hs-pill")
        head.append(badge)
        card.append(head)
        self.preview = WindowPreview()
        card.append(self.preview)
        helper = Gtk.Label(
            label=("Opaklık, bulanıklık, gölge, köşe yuvarlaklığı, kenarlık ve boşluk değerleri "
                   "kaydetmeden önce burada canlı görünür. Görsel ölçek temsilidir."),
            xalign=0.0, wrap=True,
        )
        helper.set_use_markup(False)
        helper.add_css_class("hs-helper")
        card.append(helper)
        self.body.append(card)
        self._load_preview_background()

    def _update_window_preview(self):
        prev = getattr(self, "preview", None)
        if prev is None or not self.widgets:
            return
        try:
            win = self._raw_window()
        except Exception:
            return
        prev.set_state(win, self._preview_accent())

    def reload(self):
        self.clear()
        self.widgets = {}
        self.rule_idx = None
        try:
            data = self.backend.settings_get()
        except BackendError as ex:
            self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
            return
        self.app.state = data
        win = get_path(data, "settings.window", {}) or {}
        self.rules = copy.deepcopy(list(get_path(data, "settings.window_rules", []) or []))

        self._build_preview_card()
        self._loading = True
        try:
            g = self.group("Yerleşim ve kenarlıklar", "Pencere aralıkları, kenarlık ve köşe görünümü. Değişiklikler Kaydet'e basınca uygulanır.")
            for key in ("preserve_split", "gaps_in", "gaps_out", "border_size", "rounding", "rounding_power"):
                self._add_field(g, FIELD_BY_KEY[key], get_path(win, key))

            g = self.group("Opaklık", "Odaktaki ve arka plandaki pencerelerin saydamlığı.")
            for key in ("active_opacity", "inactive_opacity"):
                self._add_field(g, FIELD_BY_KEY[key], get_path(win, key))

            g = self.group("Bulanıklık", "Yarı saydam pencerelerin arkasındaki içeriği bulanıklaştırır.")
            for key in ("blur.enabled", "blur.size", "blur.passes", "blur.ignore_opacity"):
                self._add_field(g, FIELD_BY_KEY[key], get_path(win, key))

            g = self.group("Gölge", "Pencerelerin arkasına yumuşak gölge ekler.")
            for key in ("shadow.enabled", "shadow.range", "shadow.color"):
                self._add_field(g, FIELD_BY_KEY[key], get_path(win, key))
        finally:
            self._loading = False

        self._build_rules_section()
        self._baseline = self._raw_state()
        self.set_dirty(False)
        self._update_window_preview()

    # -- görünüm alanları ------------------------------------------------------
    def _add_field(self, group, f, value):
        if value is None:
            if f["kind"] == "bool":
                value = False
            elif f["kind"] == "int":
                value = 0
            elif f["kind"] == "float":
                value = 0.0
            else:
                value = ""
        if f["kind"] == "int":
            value = int(value)
        if f["kind"] == "str":
            value = str(value)
        w = build_field_widget(group, f, value, "f-window")
        self.widgets[f["key"]] = w
        if f["kind"] in ("int", "float", "bool"):
            if f["kind"] == "bool":
                w.connect("notify::active", self._on_changed)
            else:
                w.connect("value-changed", self._on_changed)
        else:
            w.connect("changed", self._on_changed)

    def _raw_window(self):
        win_patch = {}
        for f in WINDOW_FIELDS:
            value = read_field_widget(self.widgets[f["key"]], f)
            if f["kind"] == "str":
                value = str(value).strip()
            set_path(win_patch, f["key"], value)
        return win_patch

    def _raw_state(self):
        if not self.widgets:
            return None
        return {"window": self._raw_window(), "rules": copy.deepcopy(self.rules)}

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        dirty = self._raw_state() != self._baseline
        if dirty and isinstance(getattr(self, "_undo_state", None), dict):
            self._hide_undo(cancel=True)
        self.set_dirty(dirty)
        if getattr(self, "preview", None) is not None:
            self.schedule("window_preview", 28, self._update_window_preview)

    def _collect_window(self):
        win_patch = self._raw_window()
        color = str(get_path(win_patch, "shadow.color", "")).strip()
        if not re.match(r"^0x[0-9a-fA-F]{8}$", color):
            raise ValueError("Gölge rengi 0xAARRGGBB biçiminde olmalı (örn. 0xee0a0a0a).")
        set_path(win_patch, "shadow.color", color)
        return win_patch

    # -- pencere kuralları -----------------------------------------------------
    def _build_rules_section(self):
        g = self.group(
            "Pencere kuralları",
            "Belirli uygulama veya başlıklara yüzer pencere, tam opaklık ya da özel opaklık uygulayın. "
            "Değişiklikler taslakta tutulur; Kaydet'e basınca Hyprland yeniden yüklenerek uygulanır.",
        )
        # Bilgi kutusu + örnekler
        info_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        info_box.add_css_class("hs-info-box")
        info_title = Gtk.Label(label="Nasıl kullanılır?", xalign=0.0)
        info_title.set_use_markup(False)
        info_title.add_css_class("hs-info-title")
        info_box.append(info_title)
        info_text = Gtk.Label(
            label=(
                "• Uygulama sınıfı = uygulamanın pencere sınıfı (örn. thunar, zen, kitty).\n"
                "• Pencere başlığı = başlıkta geçen ifade (örn. Thunar); düzenli ifade de yazabilirsin (^...$ veya .*...*).\n"
                "• Birden fazla alan doldurursan hepsi aynı anda eşleşmelidir; genellikle yalnızca uygulama sınıfı yeterlidir.\n"
                "• Opaklık (%) = 1–100 arası; 90 yazarsan pencere etkin ve arkada tam %90 opak olur. Boş = değiştirme.\n"
                "• Yüzer = pencere yeni açıldığında serbest açılır; açık pencereyi kapatıp yeniden açın. Tamamen opak = saydamlık ve bulanıklığı kapatır.\n"
                "• En az bir eşleşme alanı gerekli. Kaydet'e basınca Hyprland yeniden yüklenir."
            ),
            xalign=0.0, wrap=True,
        )
        info_text.set_use_markup(False)
        info_text.add_css_class("hs-helper")
        info_box.append(info_text)

        # Açık pencerelerden sınıf örnekleri
        try:
            clients = self.backend.clients()
        except BackendError:
            clients = []
        classes = []
        for c in clients:
            cls = str(c.get("class") or "").strip()
            if cls and cls not in classes:
                classes.append(cls)
        if classes:
            ex_title = Gtk.Label(label="Açık pencerelerden örnek sınıf (tıklayınca alana yazılır):", xalign=0.0, wrap=True)
            ex_title.set_use_markup(False)
            ex_title.add_css_class("hs-helper")
            info_box.append(ex_title)
            chips = Gtk.FlowBox()
            chips.set_selection_mode(Gtk.SelectionMode.NONE)
            chips.set_max_children_per_line(6)
            chips.set_row_spacing(4)
            chips.set_column_spacing(6)
            chips.set_valign(Gtk.Align.START)
            chips.set_halign(Gtk.Align.START)
            for cls in classes[:8]:
                b = Gtk.Button(label=cls)
                b.add_css_class("hs-example-chip")
                b.set_tooltip_text(f"Uygulama sınıfı alanına “{cls}” yaz")
                b.connect("clicked", self._use_example_class, cls)
                chips.append(b)
            info_box.append(chips)
        g.add(info_box)

        self.rule_listbox = Gtk.ListBox()
        self.rule_listbox.set_name("list-rules")
        self.rule_listbox.add_css_class("hs-rule-list")
        self.rule_listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.rule_listbox.connect("row-selected", self._rule_selected)
        self.rule_listbox.connect("row-activated", self._rule_selected)
        sw = Gtk.ScrolledWindow()
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sw.set_child(self.rule_listbox)
        self.rule_sw = sw
        g.add(sw)
        self._populate_rules()

        # Düzenleme formu
        gf = self.group(
            "Kural ekle veya düzenle",
            "Yeni kural için alanları doldurup “Kural Ekle”ye basın. Mevcut bir kuralı düzenlemek için listeden seçin.",
        )
        self.rule_widgets = {}
        self.rule_widgets["name"] = add_entry(
            gf, RULE_FIELD_BY_KEY["name"]["title"], "", RULE_FIELD_BY_KEY["name"]["placeholder"], "f-rule-name")
        self.rule_widgets["class"] = add_entry(
            gf, RULE_FIELD_BY_KEY["class"]["title"], "", RULE_FIELD_BY_KEY["class"]["placeholder"], "f-rule-class")
        self.rule_widgets["title"] = add_entry(
            gf, RULE_FIELD_BY_KEY["title"]["title"], "", RULE_FIELD_BY_KEY["title"]["placeholder"], "f-rule-title")
        self.rule_widgets["opacity"] = add_entry(
            gf, RULE_FIELD_BY_KEY["opacity"]["title"], "", RULE_FIELD_BY_KEY["opacity"]["placeholder"], "f-rule-opacity")
        self.rule_widgets["float"] = add_switch(
            gf, RULE_FIELD_BY_KEY["float"]["title"], "Pencereyi yüzer durumda aç", False, "f-rule-float")
        self.rule_widgets["opaque"] = add_switch(
            gf, RULE_FIELD_BY_KEY["opaque"]["title"], "Saydamlık ve bulanıklık efektlerini kapat", False, "f-rule-opaque")
        self.rule_widgets["opaque"].connect("notify::active", self._on_opaque_toggled)

        # Form değişiklikleri pencere ayarı değildir; yalnızca kural eklenince taslak kirlenir.
        self.rule_status = Gtk.Label(xalign=0.0, wrap=True)
        self.rule_status.set_use_markup(False)
        self.rule_status.add_css_class("hs-helper")
        self.rule_status.set_name("label-rule-status")
        self.rule_status.set_text("Yeni kural için alanları doldurun. Uygulama sınıfı veya pencere başlığından en az biri gerekli.")
        self.btn_rule_save = button("Kural Ekle", "btn-rule-add", "suggested-action", self._save_rule)
        self.btn_rule_delete = button("Seçili Kuralı Sil", "btn-rule-delete", "destructive-action", self._delete_rule)
        self.btn_rule_delete.set_sensitive(False)
        actions = flow_box([
            button("Yeni Kural", "btn-rule-new", None, self._new_rule),
            self.btn_rule_save,
            self.btn_rule_delete,
        ], 3)
        spacer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        spacer.set_margin_top(4)
        spacer.append(self.rule_status)
        spacer.append(actions)
        gf.add(spacer)

    def _on_opaque_toggled(self, *_args):
        if self._rule_loading:
            return
        opaque = bool(self.rule_widgets["opaque"].get_active())
        opacity = self.rule_widgets["opacity"]
        if opaque:
            opacity.set_text("")
            opacity.set_sensitive(False)
        else:
            opacity.set_sensitive(True)

    @staticmethod
    def _opacity_input_from_rule(rule):
        raw = str(rule.get("opacity") or "").strip()
        if not raw:
            return ""
        first = raw.split()[0] if raw.split() else raw
        try:
            val = float(first)
        except ValueError:
            return ""
        if 0 < val <= 1.0:
            return str(int(round(val * 100)))
        if 1.0 < val <= 100.0:
            return str(int(round(val)))
        return ""

    @staticmethod
    def _rule_opacity_percent(rule):
        s = WindowPage._opacity_input_from_rule(rule)
        return f"%{s}" if s else ""

    def _use_example_class(self, _btn, cls):
        self.rule_widgets["class"].set_text(cls)
        self.rule_status.set_text(f"Uygulama sınıfı alanına “{cls}” yazıldı. Kuralı eklemek için “Kural Ekle”ye basın.")
        self.rule_widgets["title"].grab_focus()

    @staticmethod
    def _normalize_title_pattern(text):
        """Hyprland başlıkta RE2 FullMatch uygular; düz metni 'başlıkta geçen' yap."""
        text = str(text or "").strip()
        if not text:
            return ""
        # Kullanıcı zaten düzenli ifade yazdıysa dokunma.
        if re.search(r"[\^\$\*\+\?\(\)\[\]\{\}\|\\]", text):
            return text
        escaped = "".join(("\\" + ch) if ch in r".^$*+?{}[]\|()" else ch for ch in text)
        return ".*" + escaped + ".*"

    @staticmethod
    def _display_title(pattern):
        text = str(pattern or "").strip()
        if text.startswith(".*") and text.endswith(".*") and len(text) >= 4:
            middle = text[2:-2]
            if middle and not re.search(r"[\^\$\*\+\?\(\)\[\]\{\}\|\\]", middle):
                return middle
        return text

    @staticmethod
    def _rule_summary(rule):
        m = rule.get("match", {}) if isinstance(rule, dict) else {}
        name = str(rule.get("name") or "").strip()
        cls = str(m.get("class") or "").strip()
        title = str(m.get("title") or "").strip()
        if name:
            heading = name
        elif cls:
            heading = f"{cls} pencereleri"
        elif title:
            heading = f"“{title}” başlıklı pencereler"
        else:
            heading = "Adsız kural"
        details = []
        if cls:
            details.append(f"Uygulama: {cls}")
        if title:
            details.append(f"Başlık: {WindowPage._display_title(title)}")
        if rule.get("opacity"):
            pct = WindowPage._rule_opacity_percent(rule)
            details.append(f"Opaklık: {pct or rule.get('opacity')}")
        if rule.get("float"):
            details.append("Yüzer")
        if rule.get("opaque"):
            details.append("Tam opak")
        return heading, " · ".join(details) if details else "Ek özellik yok"

    def _populate_rules(self):
        lb = self.rule_listbox
        while True:
            child = lb.get_first_child()
            if child is None:
                break
            lb.remove(child)
        if not self.rules:
            row = Gtk.ListBoxRow()
            row.set_activatable(False)
            row.set_selectable(False)
            lbl = Gtk.Label(label="Henüz pencere kuralı yok.", xalign=0.0)
            lbl.set_use_markup(False)
            lbl.add_css_class("hs-empty")
            row.set_child(lbl)
            lb.append(row)
            fit_scrolled_rows(self.rule_sw, lb, max_height=220, max_rows=4, min_height=52)
            return
        for i, r in enumerate(self.rules):
            heading, sub = self._rule_summary(r)
            row = Gtk.ListBoxRow()
            row.rule_index = i
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            box.set_margin_start(12)
            box.set_margin_end(12)
            box.set_margin_top(8)
            box.set_margin_bottom(8)
            t = Gtk.Label(label=heading, xalign=0.0)
            t.set_use_markup(False)
            t.set_ellipsize(Pango.EllipsizeMode.END)
            t.add_css_class("hs-row-title")
            s = Gtk.Label(label=sub, xalign=0.0)
            s.set_use_markup(False)
            s.set_ellipsize(Pango.EllipsizeMode.END)
            s.add_css_class("hs-row-sub")
            box.append(t)
            box.append(s)
            row.set_child(box)
            lb.append(row)
        fit_scrolled_rows(self.rule_sw, lb, max_height=220, max_rows=4, min_height=52)

    def _clear_rule_form(self):
        for key in ("name", "class", "title", "opacity"):
            self.rule_widgets[key].set_text("")
        self.rule_widgets["float"].set_active(False)
        self.rule_widgets["opaque"].set_active(False)

    def _new_rule(self):
        self.rule_idx = None
        row = self.rule_listbox.get_selected_row()
        if row is not None:
            self.rule_listbox.unselect_row(row)
        self._rule_loading = True
        try:
            self._clear_rule_form()
            self.rule_widgets["opacity"].set_sensitive(True)
        finally:
            self._rule_loading = False
        self.btn_rule_save.set_label("Kural Ekle")
        self.btn_rule_delete.set_sensitive(False)
        self.rule_status.set_text("Yeni kural için alanları doldurun. Uygulama sınıfı veya pencere başlığından en az biri gerekli.")
        self.rule_widgets["class"].grab_focus()

    def _rule_selected(self, _lb, row):
        idx = getattr(row, "rule_index", None) if row is not None else None
        if idx is None or idx >= len(self.rules):
            return
        self.rule_idx = idx
        r = self.rules[idx]
        m = r.get("match", {}) if isinstance(r, dict) else {}
        self._rule_loading = True
        try:
            self.rule_widgets["name"].set_text(str(r.get("name") or ""))
            self.rule_widgets["class"].set_text(str(m.get("class") or ""))
            self.rule_widgets["title"].set_text(self._display_title(str(m.get("title") or "")))
            opaque = bool(r.get("opaque", False))
            self.rule_widgets["float"].set_active(bool(r.get("float", False)))
            self.rule_widgets["opaque"].set_active(opaque)
            self.rule_widgets["opacity"].set_text("" if opaque else self._opacity_input_from_rule(r))
            self.rule_widgets["opacity"].set_sensitive(not opaque)
        finally:
            self._rule_loading = False
        self.btn_rule_save.set_label("Kuralı Güncelle")
        self.btn_rule_delete.set_sensitive(True)
        self.rule_status.set_text(
            f"Kural düzenleniyor: {self._rule_summary(r)[0]}. Değişiklikleri taslağa almak için “Kuralı Güncelle”ye basın."
        )

    def _collect_rule(self):
        rw = self.rule_widgets
        cls = rw["class"].get_text().strip()
        title = rw["title"].get_text().strip()
        if not cls and not title:
            raise ValueError("Uygulama sınıfı veya pencere başlığından en az biri gerekli.")
        match = {}
        if cls:
            match["class"] = cls
        if title:
            match["title"] = self._normalize_title_pattern(title)
        rule = {"match": match}
        name = rw["name"].get_text().strip()
        if name:
            rule["name"] = name
        opaque = bool(rw["opaque"].get_active())
        op = rw["opacity"].get_text().strip().replace("%", "")
        if op and not opaque:
            try:
                num = float(op.replace(",", "."))
            except ValueError:
                raise ValueError("Opaklık 1–100 arasında bir yüzde olmalı (örn. 90).")
            if 0 < num <= 1:
                pct = int(round(num * 100))
            else:
                pct = int(round(num))
            if not (1 <= pct <= 100):
                raise ValueError("Opaklık %1–%100 arasında olmalı (örn. 90).")
            frac = pct / 100.0
            rule["opacity"] = f"{frac:.2f} override {frac:.2f} override 1.0 override"
        if rw["float"].get_active():
            rule["float"] = True
        if opaque:
            rule["opaque"] = True
        return rule

    def _save_rule(self):
        try:
            rule = self._collect_rule()
        except ValueError as ex:
            self.status(str(ex), "error")
            return
        if self.rule_idx is None:
            self.rules.append(rule)
            msg = "Kural taslağa eklendi."
        else:
            if self.rule_idx >= len(self.rules):
                self.status("Güncellenecek kural bulunamadı.", "error")
                return
            self.rules[self.rule_idx] = rule
            msg = "Kural taslakta güncellendi."
        self._new_rule()
        self._populate_rules()
        self._on_changed()
        self.status(msg + " Kaydet'e basınca Hyprland'e uygulanır.", "info")
        self.toast("Kural taslağa kaydedildi")

    def _delete_rule(self):
        if self.rule_idx is None or self.rule_idx >= len(self.rules):
            self.status("Silmek için listeden bir kural seçin.", "error")
            return
        heading = self._rule_summary(self.rules[self.rule_idx])[0]
        del self.rules[self.rule_idx]
        self._new_rule()
        self._populate_rules()
        self._on_changed()
        self.status(
            f"“{heading}” taslaktan çıkarıldı. Kaydet'e basınca uygulanır; Sıfırla ile geri alabilirsiniz.",
            "info",
        )
        self.toast("Kural taslaktan çıkarıldı")

    # -- kaydet ----------------------------------------------------------------
    def save(self):
        if not self.widgets:
            return
        try:
            win_patch = self._collect_window()
        except ValueError as ex:
            self.status(str(ex), "error")
            return
        prev_state = copy.deepcopy(self._baseline) if isinstance(self._baseline, dict) else None
        try:
            self.backend.settings_patch({
                "window": win_patch,
                "window_rules": copy.deepcopy(self.rules),
            })
        except BackendError as ex:
            self.status(f"Pencere ayarları kaydedilemedi: {ex}", "error")
            return
        try:
            st = getattr(self.app, "state", None)
            if isinstance(st, dict):
                st_settings = st.setdefault("settings", {})
                if isinstance(st_settings, dict):
                    st_settings["window"] = copy.deepcopy(win_patch)
                    st_settings["window_rules"] = copy.deepcopy(self.rules)
        except Exception:
            pass
        self._baseline = self._raw_state()
        self.set_dirty(False)
        try:
            self.backend.reload_hyprland()
        except BackendError as ex:
            self.status(f"Kaydedildi ancak Hyprland yeniden yüklenemedi: {ex}", "error")
            return
        errors = self.backend.config_errors()
        if errors:
            self.status("Kaydedildi ancak Hyprland yapılandırma hatası bildirdi: " + " · ".join(errors[:2]), "error")
            return
        if prev_state is not None:
            # 15 sn cayma süresi: status overlay yerine geri alınabilir bar.
            super().status("")
            self._show_undo(prev_state)
        else:
            self.status("Pencere ayarları ve kurallar kaydedildi; Hyprland'e uygulandı.", "ok")
        self.toast("Pencere ayarları uygulandı")
