"""Görünüm Profilleri — sade profil yöneticisi ve iki monitörlü görsel önizleme."""
from __future__ import annotations

import copy
import os
import re

from gi.repository import Adw, GdkPixbuf, Gio, GLib, Gtk, Pango

from ..backend import BackendError, DEFAULT_BAR_MODULES
from ..profile_preview import DesktopMockup
from ..monitor_layout import MonitorLayoutCanvas
from ..schema import BAR_MODULES, ISLAND_MODULES, PAGE_SUBTITLES
from ..widgets import BasePage, button, disable_wheel_scroll

MODE_NAMES = {
    "crop": "Doldur (kırp)",
    "fit": "Sığdır",
    "stretch": "Esnet",
    "center": "Ortala",
    "tile": "Döşe",
}


def _label(text, css=None, name=None, wrap=False, ellipsize=None, xalign=0.0):
    lbl = Gtk.Label(label="" if text is None else str(text))
    lbl.set_use_markup(False)
    lbl.set_xalign(xalign)
    if wrap:
        lbl.set_wrap(True)
        lbl.set_wrap_mode(Pango.WrapMode.WORD_CHAR)
    if ellipsize is not None:
        lbl.set_ellipsize(ellipsize)
    if css:
        for c in css.split():
            lbl.add_css_class(c)
    if name:
        lbl.set_name(name)
    return lbl


def _icon_button(icon_name, name, tooltip, on_click, css=None, compact=False):
    b = Gtk.Button.new_from_icon_name(icon_name)
    if css:
        for c in css.split():
            b.add_css_class(c)
    if name:
        b.set_name(name)
    b.set_tooltip_text(tooltip)
    if compact:
        b.add_css_class("hs-icon-button")
    b.connect("clicked", lambda *_a: on_click())
    return b


class ProfilesPage(BasePage):
    def __init__(self, app):
        super().__init__(
            app, "profiles", "Görünüm Profilleri",
            subtitle=PAGE_SUBTITLES["profiles"], max_width=1400,
        )
        self.supports_header_actions = False
        self.selected = None
        self._current = {}
        self._cache = {}
        self._output_dims = {}
        self._output_scales = {}
        self._output_geom = {}
        self._pix_cache = {}
        self._profile_names = []
        self._active_map = {}
        self._draft = {}
        self._draft_dirty = False
        self._card_previews = {}
        self._card_badges = {}
        self._font_families_cache = None
        self._busy = False
        self._renaming = False
        self._rename_old = ""
        self.profile_cards = {}
        self._meta_labels = {}
        self._module_switches = {}
        self._canvas_selected = None
        self._edit_status_label = None
        self._gtk_themes_cache = None
        self._icon_themes_cache = None
        self._cursor_themes_cache = None
        self._live_monitors = {}
        self._live_timer = 0
        self.selected = None

    # -- veri yardımcıları ----------------------------------------------------
    @staticmethod
    def _modules(data):
        raw = ((data.get("bar") or {}).get("modules")
               if isinstance(data, dict) and isinstance(data.get("bar"), dict) else None) or {}
        out = {}
        for key, default in DEFAULT_BAR_MODULES.items():
            out[key] = bool(raw.get(key, default))
        for key, val in raw.items():
            if key not in out and isinstance(val, bool):
                out[key] = val
        return out

    @staticmethod
    def _wallpaper_entries(data):
        if not isinstance(data, dict):
            return []
        wps = data.get("wallpapers") if isinstance(data.get("wallpapers"), dict) else {}
        entries = []
        for out in sorted(wps):
            cfg = wps.get(out)
            if not isinstance(cfg, dict):
                continue
            path = str(cfg.get("path") or "").strip()
            if not path:
                continue
            try:
                zoom = max(1.0, min(4.0, round(float(cfg.get("zoom") or 1.0), 3)))
            except (TypeError, ValueError):
                zoom = 1.0
            entries.append((out, {
                "path": path,
                "mode": cfg.get("mode") if cfg.get("mode") in MODE_NAMES else "crop",
                "offset_x": cfg.get("offset_x", 0) or 0,
                "offset_y": cfg.get("offset_y", 0) or 0,
                "zoom": zoom,
            }))
        if not entries:
            wp = str(data.get("wallpaper") or "").strip()
            if wp:
                entries.append(("", {
                    "path": wp, "mode": "crop", "offset_x": 0, "offset_y": 0, "zoom": 1.0,
                }))
        # Dahili ekranı önce göster
        entries.sort(key=lambda item: (0 if item[0].startswith("eDP") else 1, item[0]))
        return entries

    @staticmethod
    def _wp_norm(data):
        out = {}
        if not isinstance(data, dict):
            return out
        for k, cfg in (data.get("wallpapers") or {}).items():
            if not isinstance(cfg, dict):
                continue
            try:
                ox = round(float(cfg.get("offset_x", 0) or 0), 2)
                oy = round(float(cfg.get("offset_y", 0) or 0), 2)
            except (TypeError, ValueError):
                ox = oy = 0
            try:
                z = round(float(cfg.get("zoom", 1.0) or 1.0), 3)
            except (TypeError, ValueError):
                z = 1.0
            out[k] = (str(cfg.get("path") or ""), cfg.get("mode", "crop"), ox, oy, z)
        if not out:
            wp = str(data.get("wallpaper") or "").strip()
            if wp:
                out[""] = (wp, "crop", 0.0, 0.0, 1.0)
        return out

    @staticmethod
    def _look_core(data):
        if not isinstance(data, dict):
            return None
        ta = data.get("theme") or {}
        keys = ("active_border", "font_family", "gtk_theme", "icon_theme", "cursor_theme", "cursor_size")
        return (
            ProfilesPage._modules(data),
            data.get("window") or {},
            tuple((k, ta.get(k)) for k in keys),
        )

    @classmethod
    def _same_look(cls, a, b):
        """İki görünüm anlık görüntüsü aynı mı? (Yüklü profil işareti için.)"""
        if not isinstance(a, dict) or not isinstance(b, dict):
            return False
        if cls._look_core(a) != cls._look_core(b):
            return False
        cur_wp = cls._wp_norm(a)
        prof_wp = cls._wp_norm(b)
        # Profil bazı çıkışları kaydetmemiş olabilir; kaydettiği her çıkış
        # mevcut etkin duvar kağıdıyla aynıysa yüklü sayılır.
        return all(cur_wp.get(k) == v for k, v in prof_wp.items())

    def _profile_wallpaper_out_of_sync(self, name):
        """Masaüstü seçili profille aynı görünümde ama duvar kağıtları farklı mı?"""
        cur = self._current
        saved = self._cache.get(name) if name else None
        if not isinstance(cur, dict) or not isinstance(saved, dict):
            return False
        if self._look_core(cur) != self._look_core(saved):
            return False
        cur_wp = self._wp_norm(cur)
        prof_wp = self._wp_norm(saved)
        if not prof_wp:
            return False
        return any(cur_wp.get(k) != v for k, v in prof_wp.items())

    def _update_edit_status_hint(self):
        lbl = getattr(self, "_edit_status_label", None)
        if lbl is None:
            return
        name = self.selected
        if not name or not self._profile_editable():
            lbl.set_text("")
        elif self._draft_dirty:
            lbl.set_text(
                "Kaydedilmemiş değişiklikler var — “Profili Güncelle” kaydeder ve uygular, "
                "“Sıfırla” değişiklikleri geri alır."
            )
        elif self._profile_wallpaper_out_of_sync(name):
            lbl.set_text(
                "Masaüstünde yeni duvar kağıdı var — “Profili Güncelle” ile bu profili güncelle."
            )
        else:
            lbl.set_text(f"Seçili profil: {name}")

    def _short_meta(self, data):
        mods = self._modules(data)
        on = sum(1 for key in BAR_MODULES if mods.get(key, True))
        wp_count = len(self._wallpaper_entries(data))
        parts = [f"{wp_count} ekran" if wp_count else "duvar kağıdı yok", f"{on}/{len(BAR_MODULES)} modül"]
        if not any(mods.get(k, True) for k in ISLAND_MODULES):
            parts.append("ada gizli")
        return " · ".join(parts)

    def _card_meta(self, data):
        if not isinstance(data, dict):
            return "Profil okunamadı"
        try:
            mods = self._modules(data)
            on = sum(1 for key in BAR_MODULES if mods.get(key, True))
            wp_count = len(self._wallpaper_entries(data))
            left = f"{wp_count} ekran" if wp_count else "duvar kağıdı yok"
            return f"{left} · {on}/{len(BAR_MODULES)} modül"
        except Exception:
            return "Profil okunamadı"

    def _summary_text(self, data):
        mods = self._modules(data)
        open_count = sum(1 for key in BAR_MODULES if mods.get(key, True))
        entries = self._wallpaper_entries(data)
        parts = []
        if entries:
            parts.append(f"{len(entries)} monitör")
        else:
            parts.append("duvar kağıdı kayıtlı değil")
        parts.append(f"{open_count}/{len(BAR_MODULES)} modül açık")
        parts.append("Dynamic Island açık" if any(mods.get(k, True) for k in ISLAND_MODULES) else "Dynamic Island gizli")
        return " · ".join(parts)

    # -- görsel yükleme -------------------------------------------------------
    @staticmethod
    def _load_pixbuf(path):
        try:
            return GdkPixbuf.Pixbuf.new_from_file(str(path))
        except GLib.Error:
            return None

    def _output_dims_for(self, out):
        if out in self._output_dims:
            return self._output_dims[out]
        if "HDMI" in str(out).upper():
            return (1920, 1080)
        if str(out).startswith("eDP"):
            return (1920, 1200)
        if self._output_dims:
            return next(iter(self._output_dims.values()))
        return (1920, 1200)

    def _raw_thumb_pixbuf(self, path, w=78, h=48):
        key = ("raw", path, w, h)
        if key in self._pix_cache:
            return self._pix_cache[key]
        pix = None
        if os.path.isfile(path):
            try:
                thumb = self.backend.wallpaper_thumb(path, w, h)
                pix = self._load_pixbuf(thumb)
            except BackendError:
                pix = None
            if pix is None:
                try:
                    pix = GdkPixbuf.Pixbuf.new_from_file_at_scale(path, w, h, False)
                except GLib.Error:
                    pix = None
        self._pix_cache[key] = pix
        return pix

    def _list_thumb_pixbuf(self, data):
        if not isinstance(data, dict):
            return None
        entries = self._wallpaper_entries(data)
        if not entries:
            return None
        _out, cfg = entries[0]
        return self._raw_thumb_pixbuf(cfg["path"], 62, 40)

    def _preview_pixbuf(self, name, out, cfg):
        """Profilde kayıtlı duvar kağıdının gerçek görünüm önizlemesi."""
        path = str(cfg.get("path") or "")
        mode = cfg.get("mode", "crop")
        ox = cfg.get("offset_x", 0) or 0
        oy = cfg.get("offset_y", 0) or 0
        try:
            zoom = max(1.0, min(4.0, float(cfg.get("zoom") or 1.0)))
        except (TypeError, ValueError):
            zoom = 1.0
        key = ("prev", name or "", out or "", path, mode, ox, oy, zoom)
        if key in self._pix_cache:
            return self._pix_cache[key]
        pix = None
        if os.path.isfile(path):
            w, h = self._output_dims_for(out)
            try:
                thumb = self.backend.wallpaper_preview(
                    path, int(w), int(h), mode, ox, oy,
                    tag=f"prof-{name or 'current'}-{out or 'global'}", zoom=zoom,
                )
                pix = self._load_pixbuf(thumb)
            except BackendError:
                pix = None
        if pix is None and os.path.isfile(path):
            pix = self._raw_thumb_pixbuf(path, 320, 200)
        self._pix_cache[key] = pix
        return pix

    # -- profil kartı görseli --------------------------------------------------
    def _accent_for_data(self, data):
        active = getattr(self.app, "theme", None)
        accent = active.palette.get("active", "#B0A6DD") if active else "#B0A6DD"
        theme = (data.get("theme")
                 if isinstance(data, dict) and isinstance(data.get("theme"), dict) else {})
        ab = str(theme.get("active_border") or "auto")
        if re.match(r"^#[0-9a-fA-F]{6}$", ab):
            accent = ab
        return accent

    def _apply_preview_data(self, preview, data):
        if not isinstance(data, dict):
            preview.set_state(None, {}, {}, "#B0A6DD", "Profil okunamadı", show_window=False)
            return
        modules = self._modules(data)
        window = data.get("window") if isinstance(data.get("window"), dict) else {}
        accent = self._accent_for_data(data)
        entries = self._wallpaper_entries(data)
        pix = None
        empty = "Duvar kağıdı kayıtlı değil"
        if entries:
            path = entries[0][1]["path"]
            if os.path.isfile(path):
                pix = self._raw_thumb_pixbuf(path, 320, 180)
            else:
                empty = "Duvar kağıdı dosyası bulunamadı"
        preview.set_state(pix, modules, window, accent, empty, show_window=False)

    def _make_profile_card(self, name, data):
        card = Gtk.Button()
        card.add_css_class("hs-profile-card")
        card.set_size_request(236, -1)
        card.set_tooltip_text(f"{name} profilini seç")
        vb = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        vb.set_halign(Gtk.Align.FILL)
        preview = DesktopMockup()
        preview.draw_border = False
        preview.margin = 0.0
        preview.corner_radius = 10.0
        preview.set_monitor_size(1920, 1080)
        preview.set_content_height(126)
        preview.set_size_request(212, 126)
        preview.set_hexpand(True)
        preview.set_can_target(False)
        self._apply_preview_data(preview, data)
        overlay = Gtk.Overlay()
        overlay.set_hexpand(True)
        overlay.set_child(preview)
        badge = _label("Yüklü", "hs-pill hs-badge-loaded")
        badge.set_halign(Gtk.Align.END)
        badge.set_valign(Gtk.Align.START)
        badge.set_margin_top(6)
        badge.set_margin_end(6)
        badge.set_visible(bool(self._active_map.get(name)))
        overlay.add_overlay(badge)
        vb.append(overlay)
        name_lbl = _label(name, "hs-profile-card-name", ellipsize=Pango.EllipsizeMode.END)
        name_lbl.set_xalign(0.5)
        name_lbl.set_max_width_chars(24)
        name_lbl.set_tooltip_text(name)
        vb.append(name_lbl)
        meta_text = self._card_meta(data)
        meta_lbl = _label(meta_text, "hs-profile-card-meta", ellipsize=Pango.EllipsizeMode.END)
        meta_lbl.set_xalign(0.5)
        meta_lbl.set_max_width_chars(28)
        meta_lbl.set_tooltip_text(meta_text)
        vb.append(meta_lbl)
        card.set_child(vb)
        card.connect("clicked", lambda _b, n=name: self._select_profile(n))
        self._meta_labels[name] = meta_lbl
        self._card_previews[name] = preview
        self._card_badges[name] = badge
        return card

    def _refresh_card_meta(self, name, data):
        lbl = self._meta_labels.get(name)
        if lbl is not None:
            meta = self._card_meta(data)
            lbl.set_text(meta)
            lbl.set_tooltip_text(meta)
        badge = self._card_badges.get(name)
        if badge is not None:
            badge.set_visible(bool(self._active_map.get(name)))

    def _refresh_card_visual(self, name, data):
        self._refresh_card_meta(name, data)
        preview = self._card_previews.get(name)
        if preview is not None:
            self._apply_preview_data(preview, data)

    # -- sayfa ----------------------------------------------------------------
    def reload(self):
        self.clear()
        self._pix_cache = {}
        self._output_dims = {}
        self._output_scales = {}
        self._output_geom = {}
        self._meta_labels = {}
        self._module_switches = {}
        self._canvas_selected = None
        self._gtk_themes_cache = None
        self._icon_themes_cache = None
        self._cursor_themes_cache = None
        self._draft = {}
        self._draft_dirty = False
        self._card_previews = {}
        self._card_badges = {}
        self._gtk_themes_cache = None
        self._icon_themes_cache = None
        self._cursor_themes_cache = None
        self._font_families_cache = None
        self._busy = False
        self._renaming = False
        try:
            current = self.backend.visual_snapshot()
            names = self.backend.visual_profiles()
        except BackendError as ex:
            self.status(f"Görünüm bilgisi okunamadı: {ex}", "error")
            return
        self._current = current
        self._cache = {}
        self._profile_names = list(names)
        self._active_map = {}
        for name in names:
            try:
                self._cache[name] = self.backend.visual_profile_read(name)
            except BackendError:
                self._cache[name] = None
            self._active_map[name] = self._same_look(current, self._cache[name])
        try:
            for o in self.backend.wallpaper_outputs():
                self._output_dims[o["output"]] = (int(o["width"]), int(o["height"]))
                try:
                    self._output_scales[o["output"]] = float(o.get("scale") or 1.0)
                except (TypeError, ValueError):
                    self._output_scales[o["output"]] = 1.0
        except BackendError:
            pass
        try:
            for m in self.backend.monitors():
                nm = str(m.get("name") or "")
                if not nm or m.get("disabled"):
                    continue
                try:
                    tr = int(m.get("transform") or 0)
                except (TypeError, ValueError):
                    tr = 0
                self._output_geom[nm] = {
                    "x": int(m.get("x") or 0),
                    "y": int(m.get("y") or 0),
                    "width": int(m.get("width") or 0),
                    "height": int(m.get("height") or 0),
                    "scale": float(m.get("scale") or 1.0),
                    "transform": tr,
                    "orientation": "vertical" if tr in (1, 3, 5, 7) else "horizontal",
                }
        except BackendError:
            pass
        if self.selected not in names:
            self.selected = names[0] if names else None
        self._draft = self._copy_saved(self.selected)
        self._draft_dirty = False

        # ---- Üst: profil seçimi + kaydetme (tam genişlik, altta önizleme) -----
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        outer.set_hexpand(True)
        outer.set_valign(Gtk.Align.START)

        top = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        top.add_css_class("hs-card")
        top.set_hexpand(True)
        self.top_card = top

        lhead = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        lhead.append(_label("Profiller", "hs-card-title"))
        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        lhead.append(spacer)
        lhead.append(_label(str(len(names)), "hs-pill", name="label-profile-count"))
        top.append(lhead)
        top.append(_label(
            "Bir profile tıklayın; seçtiğiniz profilin görünümü aşağıda anında önizlenir.",
            "hs-card-sub", wrap=True,
        ))

        self.profile_cards = {}
        self.profile_flow = Gtk.FlowBox()
        self.profile_flow.set_name("list-profiles")
        self.profile_flow.add_css_class("hs-profile-flow")
        self.profile_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.profile_flow.set_homogeneous(False)
        self.profile_flow.set_max_children_per_line(4)
        self.profile_flow.set_min_children_per_line(1)
        self.profile_flow.set_row_spacing(10)
        self.profile_flow.set_column_spacing(10)
        self.profile_flow.set_valign(Gtk.Align.START)
        self.profile_flow.set_halign(Gtk.Align.START)

        for name in names:
            card = self._make_profile_card(name, self._cache.get(name))
            self.profile_flow.append(card)
            self.profile_cards[name] = card
        if names:
            top.append(self.profile_flow)
        else:
            top.append(_label(
                "Henüz kayıtlı profil yok. Aşağıdan ilk profilinizi kaydedin.",
                "hs-empty", wrap=True,
            ))

        top.append(Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL))
        top.append(_label("Geçerli görünümü kaydet", "hs-field-label"))
        save_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        save_row.set_hexpand(True)
        self.entry_name = Gtk.Entry()
        self.entry_name.set_name("entry-profile-name")
        self.entry_name.set_placeholder_text("Profil adı (örn. gece)")
        self.entry_name.set_hexpand(True)
        self.entry_name.connect("changed", self._on_save_name_changed)
        self.entry_name.connect("activate", lambda *_a: self._save())
        self.btn_save = button("Profili Kaydet", "btn-profile-save", "suggested-action", self._save)
        self.btn_save.set_sensitive(False)
        save_row.append(self.entry_name)
        save_row.append(self.btn_save)
        top.append(save_row)
        top.append(_label(
            "Var olan bir ad yazarsanız güncellenir, yeni ad yazarsanız profil oluşturulur. "
            "Duvar kağıtları, bar düzeni, pencere görünümü ve tema kaydedilir.",
            "hs-helper", wrap=True,
        ))
        outer.append(top)

        # ---- Alt: seçili profil önizlemesi (tam genişlik) ----------------------
        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        right.add_css_class("hs-card")
        right.set_hexpand(True)
        self.right_card = right

        rhead = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.name_label = _label("Mevcut Görünüm", "hs-detail-title", name="label-profile-title")
        self.name_label.set_ellipsize(Pango.EllipsizeMode.END)
        self.rename_entry = Gtk.Entry()
        self.rename_entry.set_name("entry-profile-rename")
        self.rename_entry.set_width_chars(12)
        self.rename_entry.set_visible(False)
        self.rename_entry.connect("activate", lambda *_a: self._apply_rename())
        keyctl = Gtk.EventControllerKey()
        keyctl.connect("key-pressed", self._on_rename_key)
        self.rename_entry.add_controller(keyctl)
        self.btn_rename = _icon_button(
            "document-edit-symbolic", "btn-profile-rename", "Profili yeniden adlandır",
            self._start_rename, compact=True,
        )
        self.btn_rename_apply = button(
            "Kaydet", "btn-profile-rename-apply", "suggested-action", self._apply_rename
        )
        self.btn_rename_apply.add_css_class("hs-compact-button")
        self.btn_rename_apply.set_valign(Gtk.Align.CENTER)
        self.btn_rename_apply.set_tooltip_text("Yeni profili adını kaydet")
        self.btn_rename_apply.set_visible(False)
        self.btn_rename_cancel = button(
            "Vazgeç", "btn-profile-rename-cancel", None, self._cancel_rename
        )
        self.btn_rename_cancel.add_css_class("hs-compact-button")
        self.btn_rename_cancel.set_valign(Gtk.Align.CENTER)
        self.btn_rename_cancel.set_tooltip_text("Yeniden adlandırmayı iptal et")
        self.btn_rename_cancel.set_visible(False)
        rhead.append(self.name_label)
        rhead.append(self.rename_entry)
        rhead.append(self.btn_rename)
        rhead.append(self.btn_rename_apply)
        rhead.append(self.btn_rename_cancel)
        self.badge_loaded = _label("Yüklü", "hs-pill hs-badge-loaded", "label-profile-loaded")
        self.badge_loaded.set_visible(False)
        rhead.append(self.badge_loaded)
        self.badge_wallpaper = _label(
            "Duvar kağıdı değişti", "hs-pill hs-badge-update", "label-profile-wallpaper-update"
        )
        self.badge_wallpaper.set_visible(False)
        rhead.append(self.badge_wallpaper)
        rsp = Gtk.Box()
        rsp.set_hexpand(True)
        rhead.append(rsp)
        self.btn_delete = _icon_button(
            "user-trash-symbolic", "btn-profile-delete", "Profili sil",
            self._delete, css="destructive-action", compact=True,
        )
        rhead.append(self.btn_delete)
        right.append(rhead)

        self.preview_summary = _label("", "hs-card-sub", name="preview-profile", wrap=True)
        right.append(self.preview_summary)

        # Eylemler: Profili Yükle + taslağı kaydet/uygula + sıfırla
        self.action_flow = Gtk.FlowBox()
        self.action_flow.set_name("profile-actions")
        self.action_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.action_flow.set_homogeneous(False)
        self.action_flow.set_max_children_per_line(3)
        self.action_flow.set_min_children_per_line(1)
        self.action_flow.set_row_spacing(6)
        self.action_flow.set_column_spacing(8)
        self.action_flow.set_halign(Gtk.Align.END)
        self.action_flow.set_valign(Gtk.Align.START)
        self.btn_reset_draft = button(
            "Sıfırla", "btn-profile-reset", None, self._reset_profile_draft
        )
        self.btn_reset_draft.set_tooltip_text("Kaydedilmemiş profil değişikliklerini geri al")
        self.btn_update = button(
            "Profili Güncelle", "btn-profile-update", None, self._update_profile
        )
        self.btn_update.set_tooltip_text(
            "Seçili profili bu taslakla güncelle ve masaüstüne uygula"
        )
        self.btn_load = button(
            "Profili Yükle", "btn-profile-load", "suggested-action", self._load
        )
        self.action_flow.append(self.btn_reset_draft)
        self.action_flow.append(self.btn_update)
        self.action_flow.append(self.btn_load)
        right.append(self.action_flow)

        right.append(_label("Monitör düzeni", "hs-field-label"))
        self.monitor_canvas = MonitorLayoutCanvas(
            interactive=True, mockup=True, auto_height=True,
            min_height=240, max_height=420,
        )
        self.monitor_canvas.on_changed = self._on_profile_layout_changed
        self.monitor_canvas.on_selected = self._on_profile_canvas_selected
        self.monitor_canvas.set_name("list-profile-monitors")
        right.append(self.monitor_canvas)
        hint = _label(
            "Monitörleri sürükleyerek sistem yerleşimini değiştirin; bıraktığınızda "
            "hemen uygulanır. Kenarlar yaklaşınca otomatik yapışır.",
            "hs-helper", name="label-profile-monitor-hint", wrap=True,
        )
        right.append(self._centered(hint, 720))

        self.modules_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.modules_box.set_name("list-profile-modules")
        right.append(self.modules_box)

        self.details_section = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.details_toggle = Gtk.ToggleButton()
        self.details_toggle.set_name("expander-profile-details")
        self.details_toggle.add_css_class("hs-expander-toggle")
        self.details_toggle.add_css_class("flat")
        self.details_toggle.set_halign(Gtk.Align.FILL)
        self.details_toggle.set_active(True)
        toggle_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.details_arrow = Gtk.Image.new_from_icon_name("pan-down-symbolic")
        self.details_arrow.set_valign(Gtk.Align.CENTER)
        toggle_lbl = _label("Pencere ve tema ayarları", "hs-expander-title")
        toggle_row.append(self.details_arrow)
        toggle_row.append(toggle_lbl)
        self.details_toggle.set_child(toggle_row)
        self.details_toggle.connect("toggled", self._on_details_toggled)
        self.details_revealer = Gtk.Revealer()
        self.details_revealer.set_transition_type(Gtk.RevealerTransitionType.SLIDE_DOWN)
        self.details_revealer.set_transition_duration(220)
        self.details_revealer.set_reveal_child(True)
        self.details_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.details_revealer.set_child(self.details_box)
        self.details_section.append(self.details_toggle)
        self.details_section.append(self.details_revealer)
        # Üstteki Bar/Dynamic Island kartlarıyla aynı 500 px sütun ve aynı hiza.
        right.append(self._centered(self.details_section, 500))
        outer.append(right)
        self.body.append(outer)

        self._sync_controls(bool(self.selected))
        self._update_card_selection()
        if self.selected and self.selected in self.profile_cards:
            self._update_preview(self.selected, self._draft or self._cache.get(self.selected))
        else:
            self._update_preview(None, current)
        self._start_live_watch()

    # -- profil düzenleme yardımcıları ----------------------------------------
    @staticmethod
    def _ensure_window(data):
        if not isinstance(data.get("window"), dict):
            data["window"] = {}
        w = data["window"]
        if not isinstance(w.get("blur"), dict):
            w["blur"] = {}
        if not isinstance(w.get("shadow"), dict):
            w["shadow"] = {}
        return w

    @staticmethod
    def _ensure_theme(data):
        if not isinstance(data.get("theme"), dict):
            data["theme"] = {}
        t = data["theme"]
        defaults = {
            "gtk_theme": "Materia-dark", "icon_theme": "Papirus-Dark",
            "cursor_theme": "Bibata-Modern-Ice", "cursor_size": 24,
            "font_family": "Inter", "active_border": "auto",
        }
        for k, v in defaults.items():
            t.setdefault(k, v)
        return t

    def _copy_saved(self, name):
        data = self._cache.get(name) if name else None
        return copy.deepcopy(data) if isinstance(data, dict) else {}

    def _profile_editable(self):
        return bool(
            self.selected
            and isinstance(self._cache.get(self.selected), dict)
            and isinstance(self._draft, dict)
        )

    def _apply_profile_edit(self, mutate):
        name = self.selected
        if not self._profile_editable():
            return
        try:
            mutate(self._draft)
        except Exception as ex:
            self.status(f"Profil güncellenemedi: {ex}", "error")
            return
        self._draft_dirty = True
        data = self._draft
        try:
            self.preview_summary.set_text(self._summary_text(data))
            self.badge_loaded.set_visible(bool(self._active_map.get(name)))
        except Exception:
            pass
        self._refresh_card_meta(name, data)
        self._update_edit_status_hint()
        self._sync_controls(True)
        # Düzenleme sırasında odak/klavye bozulmasın diye düzenleyiciyi yeniden
        # kurmadan yalnızca tuvali ve seçili kart görselini kısa gecikmeyle tazele.
        self.schedule("profile_canvas", 120, lambda n=name: self._refresh_canvas_only(n))

    def _set_profile_win(self, path, value):
        def mut(d):
            w = self._ensure_window(d)
            if "." in path:
                a, b = path.split(".", 1)
                if not isinstance(w.get(a), dict):
                    w[a] = {}
                w[a][b] = value
            else:
                w[path] = value
        self._apply_profile_edit(mut)

    def _set_profile_theme(self, key, value):
        def mut(d):
            self._ensure_theme(d)[key] = value
        self._apply_profile_edit(mut)

    def _set_profile_module(self, key, active):
        if not self._profile_editable():
            return
        def mut(d):
            mods = self._modules(d)
            mods[key] = bool(active)
            if not isinstance(d.get("bar"), dict):
                d["bar"] = {}
            d["bar"]["modules"] = mods
        self._apply_profile_edit(mut)

    @staticmethod
    def _make_spin(value, lo, hi, step, digits, on_change):
        sp = Gtk.SpinButton.new_with_range(lo, hi, step)
        sp.set_digits(int(digits))
        sp.set_numeric(True)
        sp.set_width_chars(4)
        sp.set_valign(Gtk.Align.CENTER)
        sp.add_css_class("hs-compact-spin")
        disable_wheel_scroll(sp)
        try:
            v = float(value)
        except (TypeError, ValueError):
            v = float(lo)
        sp.set_value(max(float(lo), min(float(hi), v)))
        sp.connect("value-changed", lambda w: on_change(w.get_value()))
        return sp

    @staticmethod
    def _make_switch(active, on_change):
        sw = Gtk.Switch()
        sw.set_active(bool(active))
        sw.set_valign(Gtk.Align.CENTER)
        sw.connect("notify::active", lambda w, _p: on_change(bool(w.get_active())))
        return sw

    @staticmethod
    def _make_entry(value, width, on_change, placeholder=""):
        en = Gtk.Entry()
        en.set_text(str(value if value is not None else ""))
        en.set_width_chars(int(width))
        en.set_max_width_chars(int(width) + 2)
        en.set_valign(Gtk.Align.CENTER)
        en.add_css_class("hs-compact-entry")
        if placeholder:
            en.set_placeholder_text(placeholder)
        en.connect("changed", lambda w: on_change(w.get_text().strip()))
        return en

    @staticmethod
    def _make_dropdown(options, current, on_change):
        opts = []
        seen = set()
        for o in list(options or []) + [current]:
            s = str(o or "").strip()
            if s and s not in seen:
                seen.add(s)
                opts.append(s)
        if not opts:
            opts = ["-"]
        dd = Gtk.DropDown.new_from_strings(opts)
        try:
            if current in opts:
                dd.set_selected(opts.index(current))
        except Exception:
            pass
        dd.set_valign(Gtk.Align.CENTER)
        dd.set_hexpand(False)
        dd.add_css_class("hs-compact-dropdown")

        def changed(w, _p):
            i = w.get_selected()
            if 0 <= i < len(opts):
                on_change(opts[i])
        dd.connect("notify::selected", changed)
        return dd

    @staticmethod
    def _setting_row(title, control, subtitle=None):
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        row.add_css_class("hs-setting-row")
        left = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        left.set_hexpand(True)
        left.set_valign(Gtk.Align.CENTER)
        title_lbl = _label(title, "hs-setting-label", ellipsize=Pango.EllipsizeMode.END)
        title_lbl.set_tooltip_text(title)
        left.append(title_lbl)
        if subtitle:
            sub = _label(subtitle, "hs-setting-sub", wrap=True)
            sub.set_max_width_chars(42)
            left.append(sub)
        control.set_valign(Gtk.Align.CENTER)
        try:
            control.set_halign(Gtk.Align.END)
        except Exception:
            pass
        row.append(left)
        row.append(control)
        return row

    @staticmethod
    def _centered(widget, width=500):
        clamp = Adw.Clamp()
        clamp.set_maximum_size(int(width))
        clamp.set_tightening_threshold(max(360, int(width) - 120))
        clamp.set_hexpand(True)
        clamp.set_halign(Gtk.Align.FILL)
        clamp.set_child(widget)
        return clamp

    def _on_details_toggled(self, btn):
        try:
            opened = bool(btn.get_active())
            self.details_revealer.set_reveal_child(opened)
            self.details_arrow.set_from_icon_name(
                "pan-down-symbolic" if opened else "pan-end-symbolic"
            )
        except Exception:
            pass

    @classmethod
    def _settings_group(cls, title, rows, editable=True, subtitle=None, wrap=True):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        box.add_css_class("hs-settings-group")
        head = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        head.add_css_class("hs-settings-group-head")
        head.append(_label(title, "hs-settings-group-title"))
        if subtitle:
            head.append(_label(subtitle, "hs-settings-group-sub", wrap=True))
        box.append(head)
        for idx, row in enumerate(rows):
            if idx > 0:
                sep = Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL)
                sep.add_css_class("hs-setting-sep")
                box.append(sep)
            box.append(row)
        box.set_sensitive(bool(editable))
        return cls._centered(box, 500) if wrap else box

    def _build_module_groups(self, data, editable):
        box = getattr(self, "modules_box", None)
        if box is None:
            return
        while (ch := box.get_first_child()) is not None:
            box.remove(ch)
        box.append(self._centered(_label("Bar ve Dynamic Island", "hs-field-label"), 500))
        modules = self._modules(data)
        self._module_switches = {}
        bar_keys = [k for k in BAR_MODULES if k not in ISLAND_MODULES]
        island_keys = [k for k in BAR_MODULES if k in ISLAND_MODULES]

        def make_group(title, keys, subtitle):
            rows = []
            for key in keys:
                meta = BAR_MODULES.get(key) or {"title": key, "sub": ""}
                sw = self._make_switch(bool(modules.get(key, True)),
                                       lambda v, k=key: self._set_profile_module(k, v))
                sw.add_css_class("hs-setting-switch")
                self._module_switches[key] = sw
                rows.append(self._setting_row(meta["title"], sw, meta.get("sub") or None))
            return self._settings_group(title, rows, editable=editable, subtitle=subtitle)

        box.append(make_group("Bar", bar_keys, "Üst barda gösterilen bileşenler"))
        box.append(make_group(
            "Dynamic Island", island_keys,
            "Adadaki saat, medya ve hava durumu yüzleri; tümü kapalıysa ada gizlenir",
        ))

    def _build_profile_editor(self, data, editable, window, theme):
        while (ch := self.details_box.get_first_child()) is not None:
            self.details_box.remove(ch)
        intro = _label(
            "Değişiklikler önce taslakta tutulur; “Profili Güncelle” seçili profile kaydeder "
            "ve masaüstüne uygular. “Sıfırla” kaydedilmemiş değişiklikleri geri alır." if editable
            else "Düzenlemek için kayıtlı bir profil seçin.",
            "hs-helper", wrap=True,
        )
        self.details_box.append(intro)
        self._edit_status_label = _label(
            f"Seçili profil: {self.selected}" if editable else "", "hs-edit-status", wrap=True
        )
        if editable:
            self.details_box.append(self._edit_status_label)
            self._update_edit_status_hint()

        win = window if isinstance(window, dict) else {}
        blur = win.get("blur") if isinstance(win.get("blur"), dict) else {}
        shadow = win.get("shadow") if isinstance(win.get("shadow"), dict) else {}

        def pct_val(v, default):
            try:
                return max(1, min(100, int(round(float(v) * 100))))
            except (TypeError, ValueError):
                return default

        window_rows = [
            self._setting_row(
                "Köşe yuvarlaklığı",
                self._make_spin(win.get("rounding", 8), 0, 64, 1, 0,
                                lambda v: self._set_profile_win("rounding", int(round(v)))),
                "Pencere köşelerinin yarıçapı (px)",
            ),
            self._setting_row(
                "Kenarlık kalınlığı",
                self._make_spin(win.get("border_size", 2), 0, 16, 1, 0,
                                lambda v: self._set_profile_win("border_size", int(round(v)))),
                "Etkin pencere kenarlığı (px)",
            ),
            self._setting_row(
                "İç boşluk",
                self._make_spin(win.get("gaps_in", 2), 0, 64, 1, 0,
                                lambda v: self._set_profile_win("gaps_in", int(round(v)))),
                "Kompakt döşemeler arası boşluk (px)",
            ),
            self._setting_row(
                "Dış boşluk",
                self._make_spin(win.get("gaps_out", 4), 0, 64, 1, 0,
                                lambda v: self._set_profile_win("gaps_out", int(round(v)))),
                "Ekran kenarına olan boşluk (px)",
            ),
            self._setting_row(
                "Etkin opaklık (%)",
                self._make_spin(pct_val(win.get("active_opacity", 1.0), 100), 1, 100, 5, 0,
                                lambda v: self._set_profile_win("active_opacity", round(float(v) / 100.0, 2))),
                "Odaktaki pencerenin opaklığı",
            ),
            self._setting_row(
                "Pasif opaklık (%)",
                self._make_spin(pct_val(win.get("inactive_opacity", 0.9), 90), 1, 100, 5, 0,
                                lambda v: self._set_profile_win("inactive_opacity", round(float(v) / 100.0, 2))),
                "Odakta olmayan pencerelerin opaklığı",
            ),
        ]

        blur_rows = [
            self._setting_row(
                "Bulanıklık",
                self._make_switch(blur.get("enabled", True),
                                  lambda v: self._set_profile_win("blur.enabled", bool(v))),
                "Pencere arkası bulanıklığını aç/kapat",
            ),
            self._setting_row(
                "Blur boyutu",
                self._make_spin(blur.get("size", 5), 0, 64, 1, 0,
                                lambda v: self._set_profile_win("blur.size", int(round(v)))),
                "Bulanıklık yarıçapı",
            ),
            self._setting_row(
                "Blur geçişi",
                self._make_spin(blur.get("passes", 2), 0, 10, 1, 0,
                                lambda v: self._set_profile_win("blur.passes", int(round(v)))),
                "Bulanıklık kalite adımı",
            ),
            self._setting_row(
                "Opaklığı yok say",
                self._make_switch(blur.get("ignore_opacity", True),
                                  lambda v: self._set_profile_win("blur.ignore_opacity", bool(v))),
                "Yarı saydam pencereleri de bulanıklaştır",
            ),
        ]

        def shadow_color_cb(v):
            if re.match(r"^0x[0-9a-fA-F]{8}$", v or ""):
                self._set_profile_win("shadow.color", v)

        shadow_rows = [
            self._setting_row(
                "Gölge",
                self._make_switch(shadow.get("enabled", True),
                                  lambda v: self._set_profile_win("shadow.enabled", bool(v))),
                "Pencere gölgelerini aç/kapat",
            ),
            self._setting_row(
                "Gölge boyutu",
                self._make_spin(shadow.get("range", 7), 0, 64, 1, 0,
                                lambda v: self._set_profile_win("shadow.range", int(round(v)))),
                "Gölge yayılım mesafesi",
            ),
            self._setting_row(
                "Gölge rengi",
                self._make_entry(shadow.get("color", "0xee0a0a0a"), 11,
                                 shadow_color_cb, "0xee0a0a0a"),
                "0xAARRGGBB biçiminde renk",
            ),
        ]

        if self._gtk_themes_cache is None:
            try:
                self._gtk_themes_cache = self.backend.gtk_themes()
            except Exception:
                self._gtk_themes_cache = []
        if self._icon_themes_cache is None:
            try:
                self._icon_themes_cache = self.backend.icon_themes()
            except Exception:
                self._icon_themes_cache = []
        if self._cursor_themes_cache is None:
            try:
                self._cursor_themes_cache = self.backend.cursor_themes()
            except Exception:
                self._cursor_themes_cache = []
        if self._font_families_cache is None:
            try:
                self._font_families_cache = self.backend.font_families()
            except Exception:
                self._font_families_cache = []

        theme_rows = [
            self._setting_row(
                "GTK teması",
                self._make_dropdown(self._gtk_themes_cache,
                                    str(theme.get("gtk_theme") or "Materia-dark"),
                                    lambda v: self._set_profile_theme("gtk_theme", v)),
                "Uygulama ve GTK pencerelerinin teması",
            ),
            self._setting_row(
                "İkon paketi",
                self._make_dropdown(self._icon_themes_cache,
                                    str(theme.get("icon_theme") or "Papirus-Dark"),
                                    lambda v: self._set_profile_theme("icon_theme", v)),
                "Masaüstü simge seti",
            ),
            self._setting_row(
                "İmleç paketi",
                self._make_dropdown(self._cursor_themes_cache,
                                    str(theme.get("cursor_theme") or "Bibata-Modern-Ice"),
                                    lambda v: self._set_profile_theme("cursor_theme", v)),
                "Fare imleci seti",
            ),
            self._setting_row(
                "İmleç boyutu",
                self._make_spin(theme.get("cursor_size", 24), 8, 128, 2, 0,
                                lambda v: self._set_profile_theme("cursor_size", int(round(v)))),
                "İmleç boyutu (px)",
            ),
            self._setting_row(
                "Yazı tipi",
                self._make_dropdown(self._font_families_cache,
                                    str(theme.get("font_family") or "Inter"),
                                    lambda v: self._set_profile_theme("font_family", v)),
                "Arayüz yazı tipi ailesi",
            ),
            self._setting_row(
                "Kenarlık rengi",
                self._make_entry(theme.get("active_border", "auto"), 10,
                                 lambda v: self._set_profile_theme("active_border", v or "auto"),
                                 "auto / #rrggbb"),
                "auto veya #rrggbb biçiminde renk",
            ),
        ]

        self.details_box.append(self._settings_group("Pencere", window_rows, editable=editable, wrap=False))
        self.details_box.append(self._settings_group("Bulanıklık", blur_rows, editable=editable, wrap=False))
        self.details_box.append(self._settings_group("Gölge", shadow_rows, editable=editable, wrap=False))
        self.details_box.append(self._settings_group("Tema", theme_rows, editable=editable, wrap=False))

    def _start_live_watch(self):
        """Duvar kağıdı/ayar dosyaları değişince sayfayı yeniden kurmadan durumu tazele."""
        targets = (
            (self.backend.qs_dir, {"local.json", "settings.json"}),
            (self.backend.crop_state_path.parent, {"wallpaper_crops.json"}),
            (self.backend.theme_json_path.parent, {self.backend.theme_json_path.name}),
            (self.backend.current_wallpaper_path.parent, {self.backend.current_wallpaper_path.name}),
        )
        watch = {}
        for directory, names in targets:
            key = str(directory)
            watch.setdefault(key, set()).update(str(n) for n in names if n)
        # Artık hedef olmayan izleyicileri kapat
        for key in list(self._live_monitors.keys()):
            if key not in watch:
                try:
                    self._live_monitors[key]["monitor"].cancel()
                except Exception:
                    pass
                self._live_monitors.pop(key, None)
        for key, names in watch.items():
            names_fs = frozenset(names)
            existing = self._live_monitors.get(key)
            if existing is not None and existing.get("names") == names_fs:
                continue
            if existing is not None:
                try:
                    existing["monitor"].cancel()
                except Exception:
                    pass
            try:
                if not os.path.isdir(key):
                    continue
                monitor = Gio.File.new_for_path(key).monitor_directory(
                    Gio.FileMonitorFlags.WATCH_MOVES, None
                )
                monitor.connect("changed", self._on_live_file_changed, names_fs)
                self._live_monitors[key] = {"monitor": monitor, "names": names_fs}
            except Exception:
                continue

    def _on_live_file_changed(self, _monitor, file, other, _event, names):
        bases = []
        for f in (file, other):
            try:
                if f is not None:
                    bases.append(f.get_basename())
            except Exception:
                pass
        if names and not any(b in names for b in bases):
            return
        if self._live_timer:
            try:
                GLib.source_remove(self._live_timer)
            except Exception:
                pass
        self._live_timer = GLib.timeout_add(180, self._run_live_refresh)

    def _run_live_refresh(self):
        self._live_timer = 0
        try:
            if not self.get_mapped() or not self.get_visible():
                return False
        except Exception:
            pass
        self._refresh_live_state()
        return False

    def _refresh_live_state(self):
        """Tam reload yapmadan masaüstü değişikliğini yansıt (duvar kağıdı güncelleme çağrısı)."""
        try:
            current = self.backend.visual_snapshot()
        except BackendError:
            return
        if current == getattr(self, "_current", None):
            return
        self._current = current
        for name in getattr(self, "_profile_names", []):
            active = self._same_look(current, self._cache.get(name))
            self._active_map[name] = active
            badge = self._card_badges.get(name)
            if badge is not None:
                try:
                    badge.set_visible(bool(active))
                except Exception:
                    pass
        if getattr(self, "selected", None) and getattr(self, "badge_loaded", None) is not None:
            try:
                self.badge_loaded.set_visible(bool(self._active_map.get(self.selected)))
            except Exception:
                pass
        self._update_edit_status_hint()
        self._sync_controls(bool(self.selected))

    def _sync_controls(self, has_selection):
        has = bool(has_selection)
        for b in (getattr(self, "btn_load", None), getattr(self, "btn_rename", None),
                  getattr(self, "btn_delete", None)):
            if b is not None:
                b.set_sensitive(has)
        dirty = bool(has and self._draft_dirty)
        wallpaper_sync = bool(has and self._profile_wallpaper_out_of_sync(self.selected))
        if getattr(self, "btn_update", None) is not None:
            self.btn_update.set_sensitive(bool(dirty or wallpaper_sync))
            if dirty or wallpaper_sync:
                self.btn_update.add_css_class("suggested-action")
            else:
                self.btn_update.remove_css_class("suggested-action")
            if getattr(self, "_busy", False):
                pass
            elif wallpaper_sync and not dirty:
                self.btn_update.set_label("Duvar Kağıdını Güncelle")
                self.btn_update.set_tooltip_text(
                    "Masaüstündeki yeni duvar kağıdını bu profile kaydet ve uygula"
                )
            else:
                self.btn_update.set_label("Profili Güncelle")
                self.btn_update.set_tooltip_text(
                    "Seçili profili bu taslakla güncelle ve masaüstüne uygula"
                )
        if getattr(self, "btn_reset_draft", None) is not None:
            self.btn_reset_draft.set_sensitive(dirty)
        badge_wp = getattr(self, "badge_wallpaper", None)
        if badge_wp is not None:
            show_badge = bool(has and wallpaper_sync and self.selected in self._cache)
            try:
                badge_wp.set_visible(show_badge)
                if show_badge:
                    if dirty:
                        badge_wp.set_tooltip_text(
                            "Duvar kağıdı da değişti — “Profili Güncelle” taslaktaki "
                            "değişikliklerle birlikte kaydeder."
                        )
                    else:
                        badge_wp.set_tooltip_text(
                            "Masaüstündeki yeni duvar kağıdını profile kaydetmek için "
                            "“Duvar Kağıdını Güncelle” düğmesine basın."
                        )
            except Exception:
                pass

    def _on_save_name_changed(self, entry):
        name = entry.get_text().strip()
        self.btn_save.set_sensitive(bool(name))
        if not name:
            self.btn_save.set_label("Profili Kaydet")
        elif name in self._profile_names:
            self.btn_save.set_label("Profili Güncelle")
        else:
            self.btn_save.set_label("Yeni Profil Kaydet")

    # -- önizleme -------------------------------------------------------------
    def _refresh_canvas_only(self, name):
        if name != self.selected:
            return
        data = self._draft if isinstance(self._draft, dict) and self._draft else self._cache.get(name)
        if not isinstance(data, dict):
            return
        canvas = getattr(self, "monitor_canvas", None)
        if canvas is not None:
            window = data.get("window") if isinstance(data.get("window"), dict) else {}
            canvas.update_payload(
                modules=self._modules(data), window=window, accent=self._accent_for_data(data)
            )
        self._refresh_card_visual(name, data)

    def _set_profile_canvas(self, name, data):
        canvas = getattr(self, "monitor_canvas", None)
        if canvas is None or not isinstance(data, dict):
            return
        modules = self._modules(data)
        window = data.get("window") if isinstance(data.get("window"), dict) else {}
        accent = self._accent_for_data(data)
        # Monitörler: sistemin canlı gördüğü tüm ekranlar; konum ve mantıksal
        # boyuta (ölçek + dikey/yatay yön) göre tek tuvalde.
        canvas_mons = []
        entries = self._wallpaper_entries(data)
        entry_by_out = {out: cfg for out, cfg in entries}
        fallback_cfg = next((cfg for out, cfg in entries if not out), None)
        if fallback_cfg is None and entries:
            fallback_cfg = entries[0][1]
        live_names = sorted(
            self._output_geom.keys(),
            key=lambda n: (0 if str(n).startswith("eDP") else 1, str(n)),
        )
        names = list(live_names)
        if not names:
            names = [out for out, _cfg in entries]
        fallback_x = 0
        for idx, out_key in enumerate(names):
            cfg = entry_by_out.get(out_key) or fallback_cfg
            geom = self._output_geom.get(out_key) or {}
            dims = self._output_dims.get(out_key) or self._output_dims_for(out_key)
            try:
                scale = float(geom.get("scale") or self._output_scales.get(out_key, 1.0) or 1.0)
            except (TypeError, ValueError):
                scale = 1.0
            if scale <= 0:
                scale = 1.0
            phys_w = int(geom.get("width") or dims[0])
            phys_h = int(geom.get("height") or dims[1])
            orientation = str(geom.get("orientation") or "horizontal")
            if out_key in self._output_geom:
                mx = int(geom.get("x") or 0)
                my = int(geom.get("y") or 0)
            else:
                mx = fallback_x
                my = 0
                lw = (phys_h if orientation == "vertical" else phys_w) / scale
                fallback_x += max(1, int(round(lw)))
            if cfg is not None:
                pix = self._preview_pixbuf(name, out_key or "global", cfg)
                empty_text = ("Duvar kağıdı dosyası bulunamadı"
                              if not os.path.isfile(cfg["path"]) else "Duvar kağıdı kayıtlı değil")
            else:
                pix = None
                empty_text = "Bu ekran için duvar kağıdı kayıtlı değil"
            canvas_mons.append({
                "name": out_key or "Tüm ekranlar",
                "x": mx, "y": my, "width": phys_w, "height": phys_h,
                "scale": scale, "orientation": orientation,
                "pixbuf": pix, "modules": modules,
                "window": window, "accent": accent, "empty_text": empty_text,
                "show_window": False,
            })
        canvas.set_state(canvas_mons, selected=self._canvas_selected)

    def _on_profile_canvas_selected(self, name):
        self._canvas_selected = name

    def _on_profile_layout_changed(self, positions):
        canvas = getattr(self, "monitor_canvas", None)
        if canvas is not None and getattr(canvas, "_drag", None):
            return
        if not isinstance(positions, dict) or not positions:
            return
        try:
            st = self.backend.settings_get()
        except BackendError as ex:
            self.status(f"Monitör yerleşimi okunamadı: {ex}", "error")
            return
        local = ((st.get("local") or {}).get("monitors") or {}) if isinstance(st, dict) else {}
        internal = local.get("internal") if isinstance(local.get("internal"), dict) else {}
        external = local.get("external") if isinstance(local.get("external"), dict) else {}
        in_name = str(internal.get("output") or "").strip()
        ex_name = str(external.get("output") or "").strip()
        in_pos = positions.get(in_name)
        ex_pos = positions.get(ex_name)
        layout_patch = {}
        if in_pos is not None and ex_pos is not None and in_name and ex_name and in_name != ex_name:
            layout_patch["dual"] = {
                "external_pos": f"{int(round(ex_pos[0]))}x{int(round(ex_pos[1]))}",
                "internal_pos": f"{int(round(in_pos[0]))}x{int(round(in_pos[1]))}",
            }
        elif in_pos is not None:
            layout_patch["single"] = {
                "internal_pos": f"{int(round(in_pos[0]))}x{int(round(in_pos[1]))}",
            }
        elif ex_pos is not None:
            layout_patch["dual"] = {
                "external_pos": f"{int(round(ex_pos[0]))}x{int(round(ex_pos[1]))}",
            }
        else:
            return
        try:
            self.backend.local_patch({"monitors": {"layout": layout_patch}})
            self.backend.reload_hyprland()
        except BackendError as ex:
            self.status(f"Monitör yerleşimi kaydedilemedi: {ex}", "error")
            self._set_profile_canvas(self.selected, self._cache.get(self.selected) or self._current)
            return
        for nm, pos in positions.items():
            if nm in self._output_geom:
                self._output_geom[nm]["x"] = int(round(pos[0]))
                self._output_geom[nm]["y"] = int(round(pos[1]))
        try:
            self.monitor_canvas._update_auto_height(self.monitor_canvas.get_width())
        except Exception:
            pass
        self.monitor_canvas.queue_draw()
        self.status("Monitör yerleşimi kaydedildi ve Hyprland'e uygulandı.", "ok")
        self.toast("Monitör yerleşimi uygulandı")

    def _update_preview(self, name, data):
        if not isinstance(data, dict):
            data = self._current if not name else {}
        modules = self._modules(data)
        window = data.get("window") if isinstance(data.get("window"), dict) else {}
        theme = data.get("theme") if isinstance(data.get("theme"), dict) else {}

        self.name_label.set_text(name if name else "Mevcut Görünüm")
        loaded = bool(name and self._active_map.get(name))
        self.badge_loaded.set_visible(loaded)
        self.preview_summary.set_text(self._summary_text(data))
        if self._renaming:
            pass

        self._set_profile_canvas(name, data)

        editable = self._profile_editable()
        # Bar ve Dynamic Island modülleri: kategori kartlarında alt alta switch'ler.
        self._build_module_groups(data, editable)
        # Pencere + tema düzenleme alanı: kategori kartlarında alt alta satırlar.
        self._build_profile_editor(data, editable, window, theme)
        self._sync_controls(bool(self.selected))

    # -- olaylar / eylemler ---------------------------------------------------
    def _update_card_selection(self):
        for name, card in getattr(self, "profile_cards", {}).items():
            if name == self.selected:
                card.add_css_class("hs-profile-card-selected")
            else:
                card.remove_css_class("hs-profile-card-selected")

    def _apply_select_profile(self, name):
        if self._renaming:
            self._cancel_rename()
        self.selected = name
        self._draft = self._copy_saved(name)
        self._draft_dirty = False
        self._update_card_selection()
        self._sync_controls(True)
        self._update_preview(name, self._draft)

    def _select_profile(self, name):
        if not name:
            return
        if name == self.selected:
            data = self._draft if isinstance(self._draft, dict) and self._draft else self._cache.get(name)
            self._update_preview(name, data)
            return
        if self._draft_dirty:
            dlg = Adw.AlertDialog(
                heading="Kaydedilmemiş profil değişiklikleri var",
                body="Bu profildeki taslak değişiklikler kaydedilmedi. Başka profile geçerken atılsın mı?",
            )
            dlg.add_response("cancel", "Vazgeç")
            dlg.add_response("discard", "Değişiklikleri Atla")
            dlg.set_response_appearance("discard", Adw.ResponseAppearance.DESTRUCTIVE)
            dlg.set_default_response("cancel")
            dlg.set_close_response("cancel")
            dlg.connect("response", lambda _d, r, n=name: (
                self._apply_select_profile(n) if r == "discard" else None
            ))
            dlg.present(self)
            return
        self._apply_select_profile(name)

    def _reset_profile_draft(self):
        name = self.selected
        if not name or not isinstance(self._cache.get(name), dict):
            return
        self._draft = self._copy_saved(name)
        self._draft_dirty = False
        self._refresh_card_visual(name, self._draft)
        self._sync_controls(True)
        self._update_preview(name, self._draft)
        self.status("Kaydedilmemiş profil değişiklikleri geri alındı.", "info")
        self.toast("Profil değişiklikleri sıfırlandı")

    def _update_profile(self):
        if self._busy:
            return
        name = self.selected
        if not name or not self._profile_editable():
            self.status("Güncellenecek profil seçili değil.", "error")
            return
        wallpaper_sync = self._profile_wallpaper_out_of_sync(name)
        if not self._draft_dirty and not wallpaper_sync:
            self.status("Güncellenecek bir değişiklik yok.", "info")
            return
        self._busy = True
        self.btn_update.set_sensitive(False)
        self.btn_update.set_label("Güncelleniyor…")
        if self._draft_dirty:
            data = copy.deepcopy(self._draft)
            if wallpaper_sync and isinstance(self._current, dict):
                if isinstance(self._current.get("wallpapers"), dict):
                    data["wallpapers"] = copy.deepcopy(self._current["wallpapers"])
                if "wallpaper" in self._current:
                    data["wallpaper"] = self._current.get("wallpaper")
        else:
            data = copy.deepcopy(self._current)

        def _run():
            try:
                self.backend.visual_profile_write(name, data)
                self.backend.visual_profile_load(name)
            except BackendError as ex:
                self._busy = False
                self.btn_update.set_label("Profili Güncelle")
                self._sync_controls(True)
                self.status(f"Profil güncellenemedi: {ex}", "error")
                return False
            self._busy = False
            self.btn_update.set_label("Profili Güncelle")
            self.selected = name
            self.reload()
            self.status(f"Profil güncellendi ve masaüstüne uygulandı: {name}", "ok")
            self.toast(f"Profil güncellendi: {name}")
            return False

        GLib.timeout_add(40, _run)

    # -- kaydet ---------------------------------------------------------------
    def _save(self):
        name = self.entry_name.get_text().strip()
        if not name:
            self.status("Profil adı boş. Kaydetmek için bir ad yazın.", "error")
            self.entry_name.grab_focus()
            return
        if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$", name) or ".." in name:
            self.status("Profil adı harf/rakamla başlamalı; boşluk ve / kullanılamaz.", "error")
            self.entry_name.grab_focus()
            return
        if name in self._profile_names:
            dlg = Adw.AlertDialog(
                heading="Profil zaten var",
                body=f"“{name}” adlı profil zaten kayıtlı. Üzerine yazılsın mı?",
            )
            dlg.add_response("cancel", "Vazgeç")
            dlg.add_response("overwrite", "Üzerine Yaz")
            dlg.set_response_appearance("overwrite", Adw.ResponseAppearance.DESTRUCTIVE)
            dlg.set_default_response("cancel")
            dlg.set_close_response("cancel")
            dlg.connect("response", self._on_save_overwrite_response, name)
            dlg.present(self)
            return
        self._do_save_profile(name)

    def _on_save_overwrite_response(self, _dlg, response, name):
        if response == "overwrite":
            self._do_save_profile(name)

    def _do_save_profile(self, name):
        existed = name in self._profile_names
        self.btn_save.set_sensitive(False)
        self.btn_save.set_label("Kaydediliyor…")
        try:
            self.backend.visual_profile_save(name)
        except BackendError as ex:
            self.btn_save.set_sensitive(True)
            self._on_save_name_changed(self.entry_name)
            self.status(f"Profil kaydedilemedi: {ex}", "error")
            return
        self.selected = name
        self.reload()
        self.status(
            f"Görünüm profili {'güncellendi' if existed else 'kaydedildi'}: {name}", "ok"
        )
        self.toast(f"Profil {'güncellendi' if existed else 'kaydedildi'}: {name}")

    # -- yükle -----------------------------------------------------------------
    def _load(self):
        if self._busy:
            return
        name = self.selected
        if not name:
            self.status("Yüklenecek profil seçili değil.", "error")
            return
        self._busy = True
        self.btn_load.set_sensitive(False)
        self.btn_load.set_label("Yükleniyor…")
        # Buton metninin çizilmesine fırsat ver, sonra uygula.
        def _run():
            try:
                self.backend.visual_profile_load(name)
            except BackendError as ex:
                self._busy = False
                self.btn_load.set_sensitive(True)
                self.btn_load.set_label("Profili Yükle")
                self.status(f"Profil yüklenemedi: {ex}", "error")
                return False
            self.selected = name
            self.reload()
            self.status(
                f"Görünüm profili yüklendi ve masaüstüne uygulandı: {name}", "ok"
            )
            self.toast(f"Profil yüklendi: {name}")
            return False
        GLib.timeout_add(40, _run)

    # -- yeniden adlandırma (satır içi) ---------------------------------------
    def _start_rename(self):
        if not self.selected:
            self.status("Yeniden adlandırmak için bir profil seçin.", "error")
            return
        self._renaming = True
        self._rename_old = self.selected
        self.rename_entry.set_text(self.selected)
        self.name_label.set_visible(False)
        self.btn_rename.set_visible(False)
        self.rename_entry.set_visible(True)
        self.btn_rename_apply.set_visible(True)
        self.btn_rename_cancel.set_visible(True)
        self.rename_entry.grab_focus()
        self.rename_entry.select_region(0, -1)

    def _cancel_rename(self):
        if not self._renaming:
            return
        self._renaming = False
        self.rename_entry.set_visible(False)
        self.btn_rename_apply.set_visible(False)
        self.btn_rename_cancel.set_visible(False)
        self.name_label.set_visible(True)
        self.btn_rename.set_visible(True)
        self.name_label.set_text(self.selected or "Mevcut Görünüm")

    def _on_rename_key(self, _ctl, keyval, _keycode, _state):
        if keyval == 1:  # Escape
            self._cancel_rename()
            return True
        return False

    def _apply_rename(self):
        if not self._renaming:
            return
        old = self._rename_old
        new = self.rename_entry.get_text().strip()
        if not new:
            self.status("Yeni ad boş olamaz.", "error")
            self.rename_entry.grab_focus()
            return
        if new == old:
            self._cancel_rename()
            return
        try:
            self.backend.visual_profile_rename(old, new)
        except BackendError as ex:
            self.status(f"Yeniden adlandırılamadı: {ex}", "error")
            self.rename_entry.grab_focus()
            return
        self.selected = new
        self._renaming = False
        self.reload()
        self.status(f"Yeniden adlandırıldı: {old} → {new}", "ok")
        self.toast(f"Profil yeniden adlandırıldı: {new}")

    # -- sil -------------------------------------------------------------------
    def _delete(self):
        name = self.selected
        if not name:
            self.status("Silmek için bir profil seçin.", "error")
            return
        dlg = Adw.AlertDialog(
            heading="Profil silinsin mi?",
            body=f"“{name}” profili kalıcı olarak silinecek. Masaüstünüzdeki mevcut görünüm değişmez.",
        )
        dlg.add_response("cancel", "Vazgeç")
        dlg.add_response("delete", "Profili Sil")
        dlg.set_response_appearance("delete", Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("cancel")
        dlg.set_close_response("cancel")
        dlg.connect("response", self._on_delete_response, name)
        dlg.present(self)

    def _on_delete_response(self, _dlg, response, name):
        if response != "delete":
            return
        try:
            self.backend.visual_profile_delete(name)
        except BackendError as ex:
            self.status(f"Profil silinemedi: {ex}", "error")
            return
        self.selected = None
        self.reload()
        self.status(f"Görünüm profili silindi: {name}", "ok")
        self.toast(f"Profil silindi: {name}")
