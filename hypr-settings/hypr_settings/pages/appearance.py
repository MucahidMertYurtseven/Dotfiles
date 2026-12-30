"""Tema & Duvar Kağıdı — duvar kağıdı, görsel kırpma ve tema (taslak + Kaydet/Sıfırla)."""
from __future__ import annotations

import concurrent.futures
import os
import re

from gi.repository import Adw, GdkPixbuf, Gio, GLib, Gtk, Pango

from ..backend import BackendError
from ..crop_editor import WallpaperCropEditor
from ..profile_preview import WallpaperThumb
from ..schema import THEME_FIELDS, PAGE_SUBTITLES
from ..widgets import (BasePage, add_entry, add_spin, add_combo, add_switch,
                       build_field_widget, read_field_widget, combo_value, button,
                       flow_box, get_path, ellipsize_label, esc_markup)

WALLPAPER_MODES = [
    ("Doldur (kırp)", "crop",
     "Görüntü ekranı kaplar; taşan kısım kırpılır. Monitör çerçevesini sürükleyerek görünür alanı seçin."),
    ("Sığdır", "fit",
     "Görüntünün tamamı görünür; boş kalan kenarlar ortalama renkle doldurulur."),
    ("Esnet", "stretch",
     "Görüntü ekrana en-boy oranı bozularak yayılır."),
    ("Ortala", "center",
     "Görüntü orijinal piksel boyutunda ortalanır; büyükse kırpılır, küçükse çevresi doldurulur."),
    ("Döşe", "tile",
     "Görüntü orijinal boyutunda karo gibi tekrarlanır."),
]
MODE_LABELS = {k: label for label, k, _desc in WALLPAPER_MODES}
MODE_KEYS = [k for _l, k, _d in WALLPAPER_MODES]
MODE_SHORT = {"crop": "Doldur (kırp)", "fit": "Sığdır", "stretch": "Esnet", "center": "Ortala", "tile": "Döşe"}
THEME_DEFAULTS = {
    "active_border": "auto", "font_family": "Inter", "gtk_theme": "Materia-dark",
    "icon_theme": "Papirus-Dark", "cursor_theme": "Bibata-Modern-Ice", "cursor_size": 24,
}


def _seg_button(label, name, tooltip=None):
    b = Gtk.ToggleButton(label=label)
    b.set_name(name)
    b.add_css_class("hs-segment")
    if tooltip:
        b.set_tooltip_text(tooltip)
    return b


def _plain_label(text, css=None, name=None, wrap=False):
    lbl = Gtk.Label(label=str(text))
    lbl.set_use_markup(False)
    lbl.set_xalign(0.0)
    if wrap:
        lbl.set_wrap(True)
    if css:
        for c in css.split():
            lbl.add_css_class(c)
    if name:
        lbl.set_name(name)
    return lbl


class AppearancePage(BasePage):
    def __init__(self, app):
        super().__init__(
            app, "appearance", "Tema & Duvar Kağıdı",
            subtitle=PAGE_SUBTITLES["appearance"], max_width=960,
        )
        self.widgets = {}
        self.theme_widgets = {}
        self.outputs = []
        self.wp_state = {}
        self.current_output = None
        self.current_mode = "crop"
        self._updating = False
        self._loading = False
        self._baseline = None
        self._tiles = []
        self._pending_thumbs = []
        self._thumb_pool = None
        self._thumb_token = 0
        self._wp_query = ""
        self._active_tab = "wallpaper"
        self._all_wallpapers = []
        self._theme_choices = {}
        self._theme_monitors = []
        self._theme_monitor_timer = 0

    # -- sayfa ----------------------------------------------------------------
    def reload(self):
        self._stop_theme_monitors()
        self.clear()
        self.widgets = {}
        self.theme_widgets = {}
        self._theme_choices = {}
        self._tiles = []
        self._pending_thumbs = []
        self._thumb_token = getattr(self, "_thumb_token", 0) + 1
        token = self._thumb_token
        self._loading = True
        self._updating = True
        try:
            try:
                data = self.backend.settings_get()
            except BackendError as ex:
                self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
                return
            self.app.state = data
            theme = get_path(data, "settings.theme", {}) or {}
            try:
                outputs = self.backend.wallpaper_outputs()
            except BackendError:
                outputs = []
            try:
                effective = self.backend.effective_wallpapers()
            except BackendError:
                effective = {}
            self.outputs = outputs
            keep = self.current_output
            self.wp_state = {}
            for o in outputs:
                name = o["output"]
                cfg = effective.get(name) or {}
                mode = cfg.get("mode") if cfg.get("mode") in MODE_KEYS else "crop"
                try:
                    ox = float(cfg.get("offset_x", 0) or 0)
                    oy = float(cfg.get("offset_y", 0) or 0)
                except (TypeError, ValueError):
                    ox = oy = 0.0
                try:
                    zoom = max(1.0, min(4.0, round(float(cfg.get("zoom") or 1.0), 3)))
                except (TypeError, ValueError):
                    zoom = 1.0
                self.wp_state[name] = {
                    "path": str(cfg.get("path") or "").strip(),
                    "mode": mode,
                    "offset_x": int(round(ox)),
                    "offset_y": int(round(oy)),
                    "zoom": zoom,
                    "current": str(o.get("current") or ""),
                }
            self.current_output = keep if keep in self.wp_state else (outputs[0]["output"] if outputs else None)

            view_stack = Adw.ViewStack()
            view_stack.set_hhomogeneous(False)
            view_stack.set_vhomogeneous(False)
            try:
                view_stack.set_enable_transitions(True)
                view_stack.set_transition_duration(220)
            except Exception:
                pass
            switcher = Adw.ViewSwitcher()
            switcher.set_stack(view_stack)
            switcher.set_policy(Adw.ViewSwitcherPolicy.WIDE)
            switcher.set_halign(Gtk.Align.START)
            self.view_stack = view_stack
            wall_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
            theme_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)

            if outputs:
                self._build_wallpaper_tab(wall_box, token)
            else:
                gmsg = self.group("Duvar kağıdı", "Bağlı ekran bulunamadı", container=wall_box)
                lbl = _plain_label("Bağlı monitör bulunamadı; duvar kağıdı ayarları gösterilemiyor.", "hs-error")
                gmsg.add(lbl)
            self._build_theme_tab(theme_box, theme)

            view_stack.add_titled_with_icon(
                wall_box, "wallpaper", "Duvar Kağıdı", "preferences-desktop-wallpaper-symbolic"
            )
            view_stack.add_titled_with_icon(
                theme_box, "theme", "Tema", "preferences-color-symbolic"
            )
            if self._active_tab not in ("wallpaper", "theme"):
                self._active_tab = "wallpaper"
            view_stack.set_visible_child_name(self._active_tab)
            view_stack.connect("notify::visible-child-name", self._on_tab_changed)
            self.body.append(switcher)
            self.body.append(view_stack)

            if outputs and hasattr(self, "entry_wp"):
                self._load_form()
            self._baseline = self._raw_state()
            self.set_dirty(False)
        finally:
            self._updating = False
            self._loading = False

    def _on_tab_changed(self, *_args):
        try:
            self._active_tab = self.view_stack.get_visible_child_name()
        except Exception:
            pass

    def _build_wallpaper_tab(self, container, token):
        # ---- Monitör ----------------------------------------------------------
        g1 = self.group("Monitör", "Duvar kağıdını ayrı ayrı ayarlamak istediğiniz ekranı seçin.", container=container)
        self.monitor_buttons = {}
        mbtns = []
        for idx, o in enumerate(self.outputs):
            name = o["output"]
            res = f"{int(o['width'])}×{int(o['height'])}"
            btn = _seg_button(f"{name}  ·  {res}", f"btn-monitor-{idx}",
                              f"{name} ekranı için duvar kağıdı ayarları")
            btn.connect("toggled", self._on_monitor_toggled, name)
            self.monitor_buttons[name] = btn
            mbtns.append(btn)
        self.lbl_active = Gtk.Label(xalign=0.0, wrap=True)
        self.lbl_active.set_use_markup(False)
        self.lbl_active.set_name("label-wallpaper-active")
        self.lbl_active.add_css_class("hs-muted")
        self.lbl_active.set_margin_top(2)
        wrapper = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        wrapper.append(flow_box(mbtns, 3))
        wrapper.append(self.lbl_active)
        if len(self.outputs) > 1:
            self.btn_copy_wp = button("Diğer ekrana kopyala", "btn-wallpaper-copy", None, self._copy_to_other_outputs)
            self.btn_copy_wp.set_tooltip_text("Seçili ekranın duvar kağıdı, mod ve kaydırmasını diğer ekrana taslakta kopyala")
            wrapper.append(flow_box([self.btn_copy_wp], 2))
        g1.add(wrapper)

        # ---- Duvar kağıdı seçici (kompakt özel kart) -------------------------
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        card.add_css_class("hs-card")
        head = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        head.append(_plain_label("Duvar kağıdı", "hs-card-title"))
        head.append(_plain_label(
            "Küçük resme tıklayın; seçim anında sağdaki önizlemeye yansır. Kaydet'e basınca ekrana uygulanır.",
            "hs-card-sub", wrap=True,
        ))
        card.append(head)

        self.entry_search_wp = Gtk.SearchEntry()
        self.entry_search_wp.set_name("entry-wallpaper-search")
        self.entry_search_wp.set_placeholder_text("Dosya veya klasör adı ara…")
        self.entry_search_wp.set_hexpand(True)
        self.entry_search_wp.connect("search-changed", self._on_search_wallpaper)
        self.wp_count_label = _plain_label("", "hs-muted", "label-wallpaper-count")
        self.wp_count_label.set_valign(Gtk.Align.CENTER)
        search_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        search_row.append(self.entry_search_wp)
        search_row.append(self.wp_count_label)
        card.append(search_row)

        self.wp_grid = Gtk.FlowBox()
        self.wp_grid.set_name("list-wallpapers")
        self.wp_grid.set_selection_mode(Gtk.SelectionMode.NONE)
        self.wp_grid.set_homogeneous(True)
        self.wp_grid.set_max_children_per_line(4)
        self.wp_grid.set_min_children_per_line(1)
        self.wp_grid.set_row_spacing(10)
        self.wp_grid.set_column_spacing(10)
        self.wp_grid.set_valign(Gtk.Align.START)
        self.wp_grid.set_halign(Gtk.Align.FILL)
        self.wp_grid.set_hexpand(True)
        self.wp_grid.set_margin_start(2)
        self.wp_grid.set_margin_end(2)
        self.wp_grid.set_margin_top(2)
        self.wp_grid.set_margin_bottom(2)
        self.wp_grid.set_filter_func(self._filter_wallpaper_child)
        self.wp_empty_label = _plain_label("Aramayla eşleşen duvar kağıdı yok.", "hs-helper", "label-wallpaper-empty")
        self.wp_empty_label.set_visible(False)
        wp_sw = Gtk.ScrolledWindow()
        wp_sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        # Tam 2 satır görünür; yarım kalan satır olmaz.
        wp_sw.set_min_content_height(250)
        wp_sw.set_max_content_height(250)
        wp_sw.set_child(self.wp_grid)
        grid_wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        grid_wrap.append(self.wp_empty_label)
        grid_wrap.append(wp_sw)
        card.append(grid_wrap)

        # Listede olmayan dosya (katlanır)
        self.wp_path_expander = Gtk.Expander(label="Listede olmayan bir dosya yolu var mı?")
        self.wp_path_expander.set_name("expander-wallpaper-path")
        path_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        path_box.set_margin_top(6)
        self.entry_wp = Gtk.Entry()
        self.entry_wp.set_name("entry-wallpaper-path")
        self.entry_wp.set_placeholder_text("Tam dosya yolu (örn. ~/Pictures/…/duvar.png)")
        self.entry_wp.set_hexpand(True)
        self.entry_wp.connect("changed", self._on_any_change)
        path_box.append(self.entry_wp)
        self.wp_path_expander.set_child(path_box)
        card.append(self.wp_path_expander)
        container.append(card)

        self._populate_wallpaper_tiles(token)

        # ---- Yerleşim ve kırpma ----------------------------------------------
        g3 = self.group(
            "Yerleşim ve kırpma",
            "Sığdırma modunu seçin. Doldur (kırp) modunda monitör çerçevesini duvar kağıdının üzerinde sürükleyin.",
            container=container,
        )
        flbl = _plain_label("Sığdırma modu", "hs-field-label")
        self.mode_buttons = {}
        mdb = []
        for label, key, desc in WALLPAPER_MODES:
            b = _seg_button(MODE_SHORT[key], f"btn-mode-{key}", desc)
            b.connect("toggled", self._on_mode_toggled, key)
            self.mode_buttons[key] = b
            mdb.append(b)
        self.editor = WallpaperCropEditor(self._on_editor_offsets, self._on_editor_zoom)
        self.editor.set_name("preview-wallpaper-editor")
        self.editor.set_content_height(360)
        self.editor_hint = _plain_label("", "hs-helper", "label-wallpaper-hint", wrap=True)
        g3.add(_vbox([flbl, flow_box(mdb, 5), self.editor, self.editor_hint], spacing=10))

        # ---- Kaydırma ---------------------------------------------------------
        g4 = self.group(
            "İnce ayar",
            "Görüntüyü ekranda kaydırmak için yüzde değerleri. + sağa/aşağı, − sola/yukarı yönlendirir.",
            container=container,
        )
        self.spin_ox = add_spin(
            g4, "Yatay kaydırma (%)", "Pozitif değer görüntüyü sağa kaydırır",
            0, -100, 100, 5, 0, "f-wallpaper-offset-x",
        )
        self.spin_oy = add_spin(
            g4, "Dikey kaydırma (%)", "Pozitif değer görüntüyü aşağı kaydırır",
            0, -100, 100, 5, 0, "f-wallpaper-offset-y",
        )
        self.spin_ox.connect("value-changed", self._on_spin_changed)
        self.spin_oy.connect("value-changed", self._on_spin_changed)

    def _build_theme_tab(self, container, theme):
        # ---- Tema vurgusu -----------------------------------------------------
        g5 = self.group(
            "Tema vurgusu",
            "Duvar kağıdından türetilen vurgu rengi. Duvar kağıdını Kaydet ile uyguladığınızda renkler otomatik yenilenir.",
            container=container,
        )
        pal = getattr(self.app, "theme", None)
        active = pal.palette.get("active", "#B0A6DD") if pal else "#B0A6DD"
        accent_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        accent_row.set_margin_start(4)
        accent_row.set_margin_top(4)
        accent_row.set_margin_bottom(4)
        swatch = Gtk.DrawingArea()
        swatch.set_content_width(22)
        swatch.set_content_height(22)
        swatch.set_valign(Gtk.Align.CENTER)
        swatch.set_draw_func(self._draw_swatch, active)
        accent_row.append(swatch)
        accent_lbl = _plain_label(f"Etkin vurgu rengi: {active}", "hs-muted", "label-theme-accent")
        accent_lbl.set_valign(Gtk.Align.CENTER)
        accent_row.append(accent_lbl)
        g5.add(accent_row)

        # ---- Tema ayarları ----------------------------------------------------
        g6 = self.group(
            "Tema ayarları",
            "Pencere kenarlık rengi, yazı tipi ve GTK, ikon, imleç tercihleri. Değişiklikler Kaydet'e basınca uygulanır.",
            container=container,
        )
        choices = self._load_theme_choices()
        self._loading = True
        for f in THEME_FIELDS:
            val = theme.get(f["key"])
            if val is None:
                val = THEME_DEFAULTS.get(f["key"], "" if f["kind"] == "str" else 0)
            if f["key"] in choices:
                w = self._build_theme_combo(g6, f, choices[f["key"]], val)
            else:
                w = build_field_widget(g6, f, val, "f-theme")
            self.theme_widgets[f["key"]] = w
            self.widgets[f["key"]] = w
            if getattr(w, "_theme_options", None) is not None:
                w.connect("notify::selected", self._on_theme_combo_changed)
            elif f["kind"] in ("int", "float"):
                w.connect("value-changed", self._on_changed)
            elif f["kind"] == "bool":
                w.connect("notify::active", self._on_changed)
            else:
                w.connect("changed", self._on_changed)
        refresh_row = Adw.ActionRow(
            title=GLib.markup_escape_text("Kurulu paketler"),
            subtitle=GLib.markup_escape_text(
                "Yeni kurulan GTK, ikon, imleç ve yazı tipi paketlerini listeye ekle"
            ),
        )
        refresh_row.set_activatable(False)
        btn_refresh = Gtk.Button(label="Yenile")
        btn_refresh.set_valign(Gtk.Align.CENTER)
        btn_refresh.set_tooltip_text("Kurulu tema, ikon, imleç ve yazı tiplerini yeniden tara")
        btn_refresh.connect("clicked", lambda *_a: self._refresh_theme_choices(manual=True))
        refresh_row.add_suffix(btn_refresh)
        g6.add(refresh_row)
        self._loading = False
        self._start_theme_monitors()

    # -- tema paket seçenekleri / otomatik yenileme ----------------------------
    def _load_theme_choices(self):
        choices = {}
        for key, method in (
            ("gtk_theme", "gtk_themes"),
            ("icon_theme", "icon_themes"),
            ("cursor_theme", "cursor_themes"),
            ("font_family", "font_families"),
        ):
            try:
                choices[key] = list(getattr(self.backend, method)())
            except Exception:
                choices[key] = []
        self._theme_choices = choices
        return choices

    @staticmethod
    def _build_theme_combo(group, f, options, current):
        cur = str(current or "").strip()
        opts = [str(o) for o in (options or []) if str(o).strip()]
        if cur and cur not in opts:
            opts.insert(0, cur)
        if not opts:
            opts = [cur or "-"]
        row = Adw.ComboRow(
            title=esc_markup(f["title"]),
            subtitle=esc_markup(f.get("sub", "")),
        )
        row._theme_options = opts
        row.set_model(Gtk.StringList.new(opts))
        row.set_selected(opts.index(cur) if cur in opts else 0)
        row.set_name(f"f-theme-{f['key']}")
        group.add(row)
        return row

    def _on_theme_combo_changed(self, _row, _pspec):
        if self._loading or self._updating:
            return
        self._on_changed()

    def _refresh_theme_choices(self, manual=False):
        if not self.theme_widgets:
            return
        choices = self._load_theme_choices()
        old_updating = self._updating
        self._updating = True
        try:
            for key, row in self.theme_widgets.items():
                if key not in choices or getattr(row, "_theme_options", None) is None:
                    continue
                cur = combo_value(row, row._theme_options)
                opts = [str(o) for o in choices.get(key) or []]
                if cur and cur not in opts:
                    opts.insert(0, cur)
                if not opts:
                    opts = [cur or "-"]
                if opts == row._theme_options:
                    continue
                row._theme_options = opts
                row.set_model(Gtk.StringList.new(opts))
                try:
                    row.set_selected(opts.index(cur) if cur in opts else 0)
                except Exception:
                    pass
            self._theme_choices = choices
        finally:
            self._updating = old_updating
        if manual:
            self.status("Kurulu paket listeleri yenilendi.", "info")

    def _stop_theme_monitors(self):
        if getattr(self, "_theme_monitor_timer", 0):
            try:
                GLib.source_remove(self._theme_monitor_timer)
            except Exception:
                pass
            self._theme_monitor_timer = 0
        for mon in getattr(self, "_theme_monitors", []) or []:
            try:
                mon.cancel()
            except Exception:
                pass
        self._theme_monitors = []

    def _start_theme_monitors(self):
        self._stop_theme_monitors()
        try:
            dirs = self.backend.theme_watch_dirs()
        except Exception:
            dirs = []
        for path in dirs:
            try:
                mon = Gio.File.new_for_path(str(path)).monitor_directory(
                    Gio.FileMonitorFlags.WATCH_MOVES, None
                )
                mon.connect("changed", self._on_theme_dir_changed)
                self._theme_monitors.append(mon)
            except Exception:
                continue

    def _on_theme_dir_changed(self, *_args):
        if getattr(self, "_theme_monitor_timer", 0):
            return
        self._theme_monitor_timer = GLib.timeout_add(350, self._on_theme_refresh_timeout)

    def _on_theme_refresh_timeout(self):
        self._theme_monitor_timer = 0
        try:
            self._refresh_theme_choices(manual=False)
        except Exception:
            pass
        return False

    # -- duvar kağıdı ızgarası -------------------------------------------------
    def _populate_wallpaper_tiles(self, token):
        try:
            paths = self.backend.wallpapers()
        except BackendError:
            paths = []
        self._all_wallpapers = paths
        self._pending_thumbs = []
        if self._thumb_pool is not None:
            try:
                self._thumb_pool.shutdown(wait=False, cancel_futures=True)
            except Exception:
                pass
            self._thumb_pool = None
        for path in paths:
            p = os.path.basename(path)
            folder = os.path.basename(os.path.dirname(path)) or "Duvar kağıtları"
            btn = Gtk.Button()
            btn.add_css_class("hs-wallpaper-tile")
            btn.set_tooltip_text("Duvar kağıdını seç")
            btn.set_size_request(180, 116)
            thumb = WallpaperThumb(200, 116)
            thumb.set_hexpand(True)
            thumb.set_vexpand(True)
            thumb.set_halign(Gtk.Align.FILL)
            thumb.set_valign(Gtk.Align.FILL)
            thumb_overlay = Gtk.Overlay()
            thumb_overlay.set_child(thumb)
            thumb_overlay.set_hexpand(True)
            thumb_overlay.set_vexpand(True)
            check = _plain_label("✓", "hs-tile-check")
            check.set_halign(Gtk.Align.END)
            check.set_valign(Gtk.Align.START)
            check.set_margin_top(7)
            check.set_margin_end(7)
            check.set_visible(False)
            thumb_overlay.add_overlay(check)
            btn.set_child(thumb_overlay)
            btn.wp_path = path
            btn.connect("clicked", self._on_tile_clicked, path)
            self.wp_grid.append(btn)
            search_text = self._norm_text(f"{p} {folder} {path}")
            self._tiles.append((btn, path, search_text, check))
            self._pending_thumbs.append((thumb, path))
        if self._pending_thumbs:
            # Minyatürleri arka planda üret; büyük görseller UI'yi dondurmasın.
            try:
                pool = concurrent.futures.ThreadPoolExecutor(
                    max_workers=3, thread_name_prefix="hs-thumb"
                )
                self._thumb_pool = pool
                for thumb, path in self._pending_thumbs:
                    fut = pool.submit(self._load_thumb_pixbuf, path)
                    fut.add_done_callback(
                        lambda f, t=thumb, tok=token: self._on_thumb_done(f, t, tok)
                    )
            except Exception:
                self._thumb_pool = None
            self._pending_thumbs = []
        self._update_wp_count()

    @staticmethod
    def _norm_text(text):
        return str(text or "").lower().replace("ı", "i").replace("İ", "i")

    def _load_thumb_pixbuf(self, path):
        # Tam yol + mtime anahtarlı kendi önbelleğimiz (basename çakışması yok).
        try:
            thumb = self.backend.wallpaper_thumb(path, 200, 116)
            return GdkPixbuf.Pixbuf.new_from_file(str(thumb))
        except Exception:
            return None

    def _on_thumb_done(self, fut, thumb, token):
        if token != getattr(self, "_thumb_token", -1):
            return
        try:
            pb = fut.result()
        except Exception:
            pb = None
        if pb is not None:
            GLib.idle_add(self._apply_thumb, thumb, pb, token)

    def _apply_thumb(self, thumb, pb, token):
        if token != getattr(self, "_thumb_token", -1):
            return False
        try:
            thumb.set_pixbuf(pb)
        except Exception:
            pass
        return False

    def _filter_wallpaper_child(self, child):
        q = getattr(self, "_wp_query", "")
        btn = child.get_child() if isinstance(child, Gtk.FlowBoxChild) else child
        path = getattr(btn, "wp_path", "")
        return (not q) or (q in self._norm_text(path))

    def _update_wp_count(self):
        if not hasattr(self, "wp_count_label"):
            return
        total = len(self._tiles)
        if self._wp_query:
            vis = sum(1 for _b, _p, text, _c in self._tiles if self._wp_query in text)
            self.wp_count_label.set_text(f"{vis} sonuç")
        else:
            self.wp_count_label.set_text(f"{total} görsel")

    def _on_search_wallpaper(self, entry):
        q = self._norm_text(entry.get_text().strip())
        self._wp_query = q
        try:
            self.wp_grid.invalidate_filter()
        except Exception:
            pass
        any_visible = any((not q) or (q in search_text) for _btn, _path, search_text, _chk in self._tiles)
        self.wp_empty_label.set_visible(bool(q) and not any_visible)
        self._update_wp_count()

    def _on_tile_clicked(self, _btn, path):
        if self._updating:
            return
        self.entry_wp.set_text(path)

    def _update_tile_selection(self):
        if not hasattr(self, "entry_wp"):
            return
        current = self.entry_wp.get_text().strip()
        for btn, path, _search, chk in self._tiles:
            selected = (path == current)
            if selected:
                btn.add_css_class("hs-wallpaper-tile-selected")
            else:
                btn.remove_css_class("hs-wallpaper-tile-selected")
            chk.set_visible(selected)

    def _copy_to_other_outputs(self):
        if not self.current_output:
            return
        self._store_form()
        src = dict(self.wp_state.get(self.current_output, {}))
        if not src.get("path"):
            self.status("Kopyalanacak duvar kağıdı seçili değil.", "error")
            return
        for out in self.outputs:
            name = out["output"]
            if name == self.current_output:
                continue
            self.wp_state[name] = {
                "path": src.get("path", ""), "mode": src.get("mode", "crop"),
                "offset_x": int(src.get("offset_x", 0)), "offset_y": int(src.get("offset_y", 0)),
                "zoom": float(src.get("zoom", 1.0) or 1.0),
                "current": self.wp_state.get(name, {}).get("current", ""),
            }
        self._on_changed()
        self.status("Duvar kağıdı, mod ve kaydırma diğer ekrana kopyalandı (Kaydet'e basınca uygulanır).", "info")

    # -- form / durum ----------------------------------------------------------
    def _load_form(self):
        if not self.current_output or not self.wp_state.get(self.current_output):
            return
        st = self.wp_state[self.current_output]
        self.current_mode = st.get("mode", "crop") if st.get("mode") in MODE_KEYS else "crop"
        self._updating = True
        try:
            for name, btn in self.monitor_buttons.items():
                btn.set_active(name == self.current_output)
            for key, btn in self.mode_buttons.items():
                btn.set_active(key == self.current_mode)
            self.entry_wp.set_text(str(st.get("path", "")))
            self.spin_ox.set_value(float(st.get("offset_x", 0)))
            self.spin_oy.set_value(float(st.get("offset_y", 0)))
            self._update_active_label()
            self._update_offset_sensitivity()
        finally:
            self._updating = False
        self._update_tile_selection()
        self._refresh_preview()

    def _update_offset_sensitivity(self):
        if hasattr(self, "spin_ox"):
            enabled = self.current_mode != "stretch"
            self.spin_ox.set_sensitive(enabled)
            self.spin_oy.set_sensitive(enabled)

    def _store_form(self):
        if self._updating or not self.current_output or not hasattr(self, "entry_wp"):
            return
        st = self.wp_state.setdefault(self.current_output, {})
        st["path"] = self.entry_wp.get_text().strip()
        st["mode"] = self.current_mode
        st["offset_x"] = int(self.spin_ox.get_value())
        st["offset_y"] = int(self.spin_oy.get_value())
        try:
            st["zoom"] = max(1.0, min(4.0, round(float(st.get("zoom") or 1.0), 3)))
        except (TypeError, ValueError):
            st["zoom"] = 1.0

    def _update_active_label(self):
        if not hasattr(self, "lbl_active"):
            return
        st = self.wp_state.get(self.current_output, {})
        out = next((o for o in self.outputs if o["output"] == self.current_output), None)
        res = f" · {int(out['width'])}×{int(out['height'])}" if out else ""
        selected = bool(str(st.get("path") or "").strip())
        self.lbl_active.set_text(
            f"{self.current_output}{res}" if selected else f"{self.current_output}{res} · duvar kağıdı seçilmedi"
        )

    # -- olaylar ---------------------------------------------------------------
    def _on_monitor_toggled(self, btn, name):
        if self._updating:
            return
        if not btn.get_active():
            if self.current_output == name:
                self._updating = True
                btn.set_active(True)
                self._updating = False
            return
        if name == self.current_output:
            return
        self._store_form()
        self.current_output = name
        self._load_form()

    def _on_mode_toggled(self, btn, key):
        if self._updating or self._loading:
            return
        if not btn.get_active():
            if self.current_mode == key:
                self._updating = True
                btn.set_active(True)
                self._updating = False
            return
        if key == self.current_mode:
            return
        self._store_form()
        self.current_mode = key
        self._updating = True
        try:
            for k, b in self.mode_buttons.items():
                b.set_active(k == key)
            self._update_offset_sensitivity()
        finally:
            self._updating = False
        self._store_form()
        self._refresh_preview()
        self._on_changed()

    def _on_any_change(self, _widget=None, _pspec=None):
        if self._updating or self._loading:
            return
        self._store_form()
        self._update_tile_selection()
        self._refresh_preview()
        self._on_changed()

    def _on_spin_changed(self, _spin):
        if self._updating or self._loading:
            return
        self._store_form()
        self.editor.set_offsets(self.spin_ox.get_value(), self.spin_oy.get_value())
        if self.current_mode != "crop":
            self._refresh_preview()
        self._on_changed()

    def _on_editor_offsets(self, ox, oy):
        self._updating = True
        try:
            self.spin_ox.set_value(float(ox))
            self.spin_oy.set_value(float(oy))
        finally:
            self._updating = False
        if self.current_output:
            st = self.wp_state.setdefault(self.current_output, {})
            st["offset_x"] = int(ox)
            st["offset_y"] = int(oy)
        self._on_changed()

    def _on_editor_zoom(self, zoom):
        try:
            z = max(1.0, min(4.0, round(float(zoom), 3)))
        except (TypeError, ValueError):
            z = 1.0
        if self.current_output:
            st = self.wp_state.setdefault(self.current_output, {})
            st["zoom"] = z
        self._update_crop_hint()
        self._on_changed()

    def _update_crop_hint(self):
        if not hasattr(self, "editor_hint"):
            return
        out = next((o for o in self.outputs if o["output"] == self.current_output), None)
        if not out or self.current_mode != "crop":
            return
        try:
            z = float(self.wp_state.get(self.current_output, {}).get("zoom", 1.0) or 1.0)
        except (TypeError, ValueError):
            z = 1.0
        self.editor_hint.set_text(
            "Çerçeveyi içinden sürükleyerek taşıyın; kenar veya köşe tutamaçlarından "
            f"sürükleyerek kırpmayı küçültüp büyütün. Yakınlaştırma: %{round(z * 100)} · "
            f"Görünür alan: {int(out['width'])}×{int(out['height'])}."
        )

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        self.set_dirty(self._raw_state() != self._baseline)

    def _refresh_preview(self):
        if not hasattr(self, "editor") or not self.current_output:
            return
        out = next((o for o in self.outputs if o["output"] == self.current_output), None)
        if not out:
            return
        path = self.entry_wp.get_text().strip()
        mode = self.current_mode
        ox = int(self.spin_ox.get_value())
        oy = int(self.spin_oy.get_value())
        try:
            zoom = max(1.0, min(4.0, float(self.wp_state.get(self.current_output, {}).get("zoom", 1.0) or 1.0)))
        except (TypeError, ValueError):
            zoom = 1.0
        self.editor.set_monitor(out["width"], out["height"])
        self.editor.set_mode(mode)
        self.editor.set_zoom(zoom, emit=False)
        self.editor.set_offsets(ox, oy, emit=False)
        if mode == "crop":
            self.editor.set_source(path if path and os.path.isfile(path) else None)
            self._update_crop_hint()
        else:
            extra = " Esnet modunda kaydırma gerekmez." if mode == "stretch" else ""
            self.editor_hint.set_text(
                f"Önizleme: {MODE_LABELS.get(mode, mode)} · {int(out['width'])}×{int(out['height'])}.{extra}"
            )
            if path and os.path.isfile(path):
                try:
                    thumb = self.backend.wallpaper_preview(
                        path, int(out["width"]), int(out["height"]), mode, ox, oy,
                        tag=f"{self.current_output}-{mode}", zoom=zoom,
                    )
                    pb = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(thumb), 620, 360, True)
                    self.editor.set_preview(pb)
                except (BackendError, GLib.Error):
                    self.editor.set_preview(None)
            else:
                self.editor.set_preview(None)

    # -- taslak / doğrulama ----------------------------------------------------
    def _raw_state(self):
        if self._loading and self._baseline is None and not self.theme_widgets:
            return None
        theme = {}
        for f in THEME_FIELDS:
            w = self.theme_widgets.get(f["key"])
            if w is None:
                continue
            if getattr(w, "_theme_options", None) is not None:
                val = combo_value(w, w._theme_options)
            else:
                val = read_field_widget(w, f)
            if f["kind"] == "str":
                val = str(val).strip()
            theme[f["key"]] = val
        wps = {}
        for o in self.outputs:
            cfg = self.wp_state.get(o["output"], {})
            wps[o["output"]] = {
                "path": str(cfg.get("path") or "").strip(),
                "mode": cfg.get("mode", "crop"),
                "offset_x": int(cfg.get("offset_x", 0) or 0),
                "offset_y": int(cfg.get("offset_y", 0) or 0),
                "zoom": round(float(cfg.get("zoom", 1.0) or 1.0), 3),
            }
        return {"wallpapers": wps, "theme": theme}

    def _validated_theme(self, theme):
        ab = str(theme.get("active_border") or "").strip()
        if ab != "auto" and not re.match(r"^#[0-9a-fA-F]{6}$", ab):
            raise ValueError("Pencere kenarlık rengi 'auto' veya '#rrggbb' biçiminde olmalı (örn. #b0a6dd).")
        out = dict(theme)
        out["active_border"] = ab
        for key, label in (("font_family", "Yazı tipi"), ("gtk_theme", "GTK teması"),
                           ("icon_theme", "İkon teması"), ("cursor_theme", "İmleç teması")):
            val = str(out.get(key) or "").strip()
            if not val:
                raise ValueError(f"{label} boş olamaz.")
            out[key] = val
        return out

    def _validated_wallpapers(self):
        result = {}
        for o in self.outputs:
            out = o["output"]
            cfg = self.wp_state.get(out, {}) or {}
            path = str(cfg.get("path") or "").strip()
            if not path:
                raise ValueError(f"{out} için listeden bir duvar kağıdı seçin.")
            if not os.path.isfile(path):
                raise ValueError(f"{out} için duvar kağıdı dosyası bulunamadı: {path}")
            mode = cfg.get("mode") if cfg.get("mode") in MODE_KEYS else "crop"
            try:
                zoom = max(1.0, min(4.0, round(float(cfg.get("zoom", 1.0) or 1.0), 3)))
            except (TypeError, ValueError):
                zoom = 1.0
            result[out] = {
                "path": path,
                "mode": mode,
                "offset_x": int(cfg.get("offset_x", 0) or 0),
                "offset_y": int(cfg.get("offset_y", 0) or 0),
                "zoom": zoom,
            }
        return result

    def save(self):
        if not self.theme_widgets:
            return
        self._store_form()
        raw = self._raw_state()
        try:
            theme = self._validated_theme(raw["theme"])
            configs = self._validated_wallpapers()
        except ValueError as ex:
            self.status(str(ex), "error")
            return
        try:
            self.backend.settings_patch({"theme": theme})
        except BackendError as ex:
            self.status(f"Tema ayarları kaydedilemedi: {ex}", "error")
            return
        gtk_error = ""
        try:
            self.backend.apply_theme_settings(theme)
            try:
                self.backend.set_cursor(theme.get("cursor_theme", "default"), theme.get("cursor_size", 24))
            except BackendError:
                pass
        except BackendError as ex:
            gtk_error = str(ex)
        if configs:
            try:
                self.backend.apply_wallpapers(configs)
            except BackendError as ex:
                self.status(f"Duvar kağıtları uygulanamadı: {ex}", "error")
                return
        else:
            try:
                self.backend.theme_generate()
            except BackendError as ex:
                self.status(f"Tema renkleri yenilenemedi: {ex}", "error")
                return
        try:
            self.backend.reload_hyprland()
        except BackendError as ex:
            self._baseline = self._raw_state()
            self.set_dirty(False)
            self.status(f"Kaydedildi ancak Hyprland yeniden yüklenemedi: {ex}", "error")
            return
        errors = self.backend.config_errors()
        self._baseline = self._raw_state()
        self.set_dirty(False)
        if errors:
            self.status("Kaydedildi ancak Hyprland yapılandırma hatası: " + " · ".join(errors[:2]), "error")
            return
        if gtk_error:
            self.status(f"Kaydedildi ancak GTK ayarları yazılamadı: {gtk_error}", "error")
        else:
            self.status("Duvar kağıtları ve tema kaydedildi ve uygulandı.", "ok")
            self.toast("Değişiklikler kaydedildi")

    # -- tema swatch -----------------------------------------------------------
    def _draw_swatch(self, _area, cr, width, height, color_hex):
        h = str(color_hex or "#B0A6DD").lstrip("#")
        try:
            r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
        except (ValueError, IndexError):
            r, g, b = 0.69, 0.65, 0.87
        radius = min(width, height) / 2.0
        cr.arc(width / 2.0, height / 2.0, radius - 1, 0, 6.283185)
        cr.set_source_rgb(r, g, b)
        cr.fill_preserve()
        cr.set_source_rgba(1, 1, 1, 0.28)
        cr.set_line_width(1.2)
        cr.stroke()


def _vbox(children, spacing=10):
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=spacing)
    for c in children:
        box.append(c)
    return box
