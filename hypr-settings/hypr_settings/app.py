"""hypr-settings — kullanıcı dostu GTK4/libadwaita ayar uygulaması."""
from __future__ import annotations

import os
import sys

# GTK 4.24 her Wayland yüzeyi için ext-background-effect-v1 bağlıyor ve boş blur
# bölgesi bildiriyor; Hyprland 0.57 bu yüzden GTK4 pencerelerini bulanıklaştırmıyor.
# Opaklık < 1 iken arka planın bulanık görünmesi için Hyprland altında XWayland kullan.
if (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and os.environ.get("DISPLAY")
        and os.environ.get("HYPR_SETTINGS_GDK_BACKEND") != "wayland"):
    os.environ["GDK_BACKEND"] = "x11"

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Gdk", "4.0")
from gi.repository import Adw, Gdk, GLib, Gtk, Pango  # noqa: E402

from .backend import Backend
from .schema import SIDEBAR, SIDEBAR_GROUPS, search_settings
from .theme import ThemeController
from .pages.profiles import ProfilesPage
from .pages.general import GeneralPage
from .pages.displays import DisplaysPage
from .pages.window import WindowPage
from .pages.shortcuts import ShortcutsPage
from .pages.bar import BarPage
from .pages.audio import AudioPage
from .pages.appearance import AppearancePage

PAGE_CLASSES = {
    "profiles": ProfilesPage,
    "general": GeneralPage,
    "displays": DisplaysPage,
    "window": WindowPage,
    "shortcuts": ShortcutsPage,
    "bar": BarPage,
    "audio": AudioPage,
    "appearance": AppearancePage,
}

MODIFIER_KEYS = {
    Gdk.KEY_Shift_L, Gdk.KEY_Shift_R, Gdk.KEY_Control_L, Gdk.KEY_Control_R,
    Gdk.KEY_Alt_L, Gdk.KEY_Alt_R, Gdk.KEY_Super_L, Gdk.KEY_Super_R,
    Gdk.KEY_Meta_L, Gdk.KEY_Meta_R, Gdk.KEY_Caps_Lock,
}


def log(msg: str):
    print(f"hypr-settings: {msg}", file=sys.stderr, flush=True)


def _logo_asset(name: str) -> str:
    """Repo içi logo dosyasını bul (kurulum gerekmeden sidebar için)."""
    base = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    path = os.path.join(base, "assets", "logo", name)
    return path if os.path.isfile(path) else ""


class MainWindow(Adw.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app)
        self.app = app
        self.backend = app.backend
        self.state = {}
        self._capture_cb = None
        self._allow_close = False
        self._confirm_open = False
        self._dump_enabled = bool(os.environ.get("HYPR_SETTINGS_DUMP"))
        self.set_title("hypr-settings")
        self.set_default_size(1220, 860)
        self.set_decorated(False)
        self.add_css_class("hs-window")
        self._sidebar_compact = False

        self.theme = ThemeController(self.backend.theme_json_path, log=lambda m: log(m))
        app.theme = self.theme
        display = self.get_display() or Gdk.Display.get_default()
        if display is not None:
            self.theme.attach(display)
        self.connect("close-request", self._on_close)

        self.overlay = Adw.ToastOverlay()
        self.overlay.set_vexpand(True)
        self.overlay.set_hexpand(True)

        self.split = Adw.NavigationSplitView()
        self.split.set_vexpand(True)
        self.split.set_hexpand(True)
        self.split.set_min_sidebar_width(244)
        self.split.set_max_sidebar_width(286)
        self.split.connect("notify::collapsed", self._on_split_collapsed)
        self.split.connect("notify::show-content", lambda *_a: self._sync_narrow_ui())
        # Dar pencerede kenar çubuğunu başlıktaki düğmeyle açılır sayfaya çevir.
        try:
            bp = Adw.Breakpoint.new(Adw.BreakpointCondition.parse("max-width: 900px"))
            bp.add_setter(self.split, "collapsed", True)
            self.add_breakpoint(bp)
            self._narrow_breakpoint = bp
        except Exception:
            pass

        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        sidebar.set_vexpand(True)
        sidebar.add_css_class("hs-sidebar")
        self.sidebar = sidebar

        brand_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        brand_row.set_halign(Gtk.Align.FILL)
        brand_row.set_margin_start(16)
        brand_row.set_margin_end(10)
        brand_row.set_margin_top(12)
        brand_row.set_margin_bottom(8)
        brand_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        brand_text.set_hexpand(True)
        logo_path = _logo_asset("hypr-settings-symbolic.svg")
        if logo_path:
            brand_logo = Gtk.Image.new_from_file(logo_path)
        else:
            brand_logo = Gtk.Image.new_from_icon_name("io.github.hyprsettings")
        brand_logo.set_pixel_size(30)
        brand_logo.set_valign(Gtk.Align.CENTER)
        brand_logo.add_css_class("hs-sidebar-logo")
        brand_logo.set_tooltip_text("hypr-settings")
        brand_row.append(brand_logo)
        self._brand_logo = brand_logo
        brand_title = Gtk.Label(label="hypr-settings", xalign=0.0)
        brand_title.set_use_markup(False)
        brand_title.add_css_class("hs-sidebar-title")
        brand_sub = Gtk.Label(label="Sistem Ayarları", xalign=0.0)
        brand_sub.set_use_markup(False)
        brand_sub.add_css_class("hs-sidebar-subtitle")
        brand_text.append(brand_title)
        brand_text.append(brand_sub)
        brand_row.append(brand_text)
        self._brand_text = brand_text
        self._brand_row = brand_row
        self.btn_sidebar_compact = Gtk.Button.new_from_icon_name("sidebar-show-symbolic")
        self.btn_sidebar_compact.add_css_class("flat")
        self.btn_sidebar_compact.add_css_class("hs-icon-button")
        self.btn_sidebar_compact.set_valign(Gtk.Align.CENTER)
        self.btn_sidebar_compact.set_tooltip_text("Menüyü daralt")
        self.btn_sidebar_compact.connect("clicked", lambda *_a: self._toggle_sidebar_compact())
        brand_row.append(self.btn_sidebar_compact)
        brand_handle = Gtk.WindowHandle()
        brand_handle.set_child(brand_row)
        sidebar.append(brand_handle)

        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_name("entry-global-search")
        self.search_entry.set_placeholder_text("Ayar ara…")
        self.search_entry.set_margin_start(10)
        self.search_entry.set_margin_end(10)
        self.search_entry.set_margin_bottom(8)
        self.search_entry.connect("search-changed", self._on_search_changed)
        self.search_entry.connect("stop-search", self._clear_search)
        self.search_entry.connect("activate", self._on_search_activate_first)
        sidebar.append(self.search_entry)

        self.nav = Gtk.ListBox()
        self.nav.set_name("nav-list")
        self.nav.add_css_class("hs-nav")
        self.nav.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self._nav_rows = {}
        self._nav_text_labels = []
        self._nav_row_boxes = []
        self._nav_row_images = []
        self._section_rows = []
        for group_title, items in SIDEBAR_GROUPS:
            sec_row = Gtk.ListBoxRow()
            sec_row.add_css_class("hs-section-row")
            sec_row.set_activatable(False)
            sec_row.set_selectable(False)
            sec_label = Gtk.Label(label=group_title, xalign=0.0)
            sec_label.set_use_markup(False)
            sec_label.add_css_class("hs-sidebar-section")
            sec_row.set_child(sec_label)
            self.nav.append(sec_row)
            self._section_rows.append(sec_row)
            for pid, label, icon_name in items:
                row = Gtk.ListBoxRow()
                row.set_name(f"nav-{pid}")
                row.page_id = pid
                row.set_tooltip_text(label)
                box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
                box.set_margin_start(10)
                box.set_margin_end(10)
                box.set_margin_top(7)
                box.set_margin_bottom(7)
                img = Gtk.Image.new_from_icon_name(icon_name)
                box.append(img)
                lbl = Gtk.Label(label=label, xalign=0.0)
                lbl.set_use_markup(False)
                lbl.set_ellipsize(Pango.EllipsizeMode.END)
                box.append(lbl)
                row.set_child(box)
                self.nav.append(row)
                self._nav_rows[pid] = row
                self._nav_text_labels.append(lbl)
                self._nav_row_boxes.append(box)
                self._nav_row_images.append(img)
        self.nav.connect("row-activated", self._on_nav)

        self.nav_scroll = Gtk.ScrolledWindow()
        self.nav_scroll.set_vexpand(True)
        self.nav_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.nav_scroll.set_child(self.nav)
        # Arama sonuçları (sidebar içinde gezinme listesinin yerini alır).
        self.search_results = Gtk.ListBox()
        self.search_results.set_name("list-search-results")
        self.search_results.add_css_class("hs-search-results")
        self.search_results.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.search_results.connect("row-activated", self._on_search_activate)
        self.search_scroll = Gtk.ScrolledWindow()
        self.search_scroll.set_vexpand(True)
        self.search_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.search_scroll.set_child(self.search_results)
        self.nav_stack = Gtk.Stack()
        self.nav_stack.set_vexpand(True)
        self.nav_stack.set_hexpand(True)
        self.nav_stack.set_hhomogeneous(False)
        self.nav_stack.set_vhomogeneous(False)
        self.nav_stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.nav_stack.set_transition_duration(180)
        self.nav_stack.add_named(self.nav_scroll, "nav")
        self.nav_stack.add_named(self.search_scroll, "search")
        self.nav_stack.set_visible_child_name("nav")
        sidebar.append(self.nav_stack)

        self.stack = Gtk.Stack()
        self.stack.set_vexpand(True)
        self.stack.set_hexpand(True)
        # Homojen olmayan yığın: gizli sayfaların min genişliği pencereyi kısıtlamasın.
        self.stack.set_hhomogeneous(False)
        self.stack.set_vhomogeneous(False)
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_transition_duration(200)
        self.pages = {}
        for pid, _label, _icon in SIDEBAR:
            page = PAGE_CLASSES[pid](self)
            self.pages[pid] = page
            self.stack.add_named(page, pid)

        # Başlık çubuğu yok: yalnızca dar pencerede kenar çubuğu düğmesi ve sayfa
        # Kaydet/Sıfırla aksiyonları için ince, arka plansız bir üst şerit.
        content_wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        content_wrap.set_vexpand(True)
        content_wrap.set_hexpand(True)
        self.topbar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.topbar.add_css_class("hs-topbar")
        self.btn_sidebar = Gtk.Button.new_from_icon_name("sidebar-show-symbolic")
        self.btn_sidebar.add_css_class("flat")
        self.btn_sidebar.add_css_class("hs-icon-button")
        self.btn_sidebar.set_tooltip_text("Kenar çubuğunu aç")
        self.btn_sidebar.set_visible(False)
        self.btn_sidebar.connect("clicked", lambda *_a: self._toggle_sidebar())
        self.topbar.append(self.btn_sidebar)
        tb_spacer = Gtk.Box()
        tb_spacer.set_hexpand(True)
        self.topbar.append(tb_spacer)

        self.header_actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.header_actions.add_css_class("hs-header-actions")
        self.header_actions.set_valign(Gtk.Align.CENTER)
        self.lbl_dirty = Gtk.Label(label="Kaydedilmemiş değişiklikler")
        self.lbl_dirty.set_use_markup(False)
        self.lbl_dirty.add_css_class("hs-dirty-label")
        self.lbl_dirty.set_visible(False)
        self.btn_reset = Gtk.Button(label="Sıfırla")
        self.btn_reset.set_name("btn-global-reset")
        self.btn_reset.set_tooltip_text("Son kaydedilen duruma geri dön")
        self.btn_reset.connect("clicked", lambda *_a: self._on_reset())
        self.btn_save = Gtk.Button(label="Kaydet")
        self.btn_save.set_name("btn-global-save")
        self.btn_save.add_css_class("suggested-action")
        self.btn_save.set_tooltip_text("Değişiklikleri kaydet (Ctrl+S)")
        self.btn_save.connect("clicked", lambda *_a: self._on_save())
        self.header_actions.append(self.lbl_dirty)
        self.header_actions.append(self.btn_reset)
        self.header_actions.append(self.btn_save)
        self.topbar.append(self.header_actions)

        self._topbar_handle = Gtk.WindowHandle()
        self._topbar_handle.set_hexpand(True)
        self._topbar_handle.set_child(self.topbar)
        self._topbar_handle.set_visible(False)
        content_wrap.append(self._topbar_handle)
        content_wrap.append(self.stack)

        self.content_page = Adw.NavigationPage(child=content_wrap, title="hypr-settings")
        self.split.set_sidebar(Adw.NavigationPage(child=sidebar, title="hypr-settings"))
        self.split.set_content(self.content_page)
        self.overlay.set_child(self.split)
        self.set_content(self.overlay)

        key = Gtk.EventControllerKey()
        key.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        key.connect("key-pressed", self._on_key)
        self.add_controller(key)

        self.current_id = None
        self.show_page("profiles")
        self._sync_narrow_ui()
        self._dump_source = 0
        if self._dump_enabled:
            self._dump_source = GLib.timeout_add(350, self._dump_tick)

    # -- geri bildirim ---------------------------------------------------------
    def show_toast(self, message: str):
        try:
            toast = Adw.Toast(title=str(message))
            toast.set_timeout(3)
            self.overlay.add_toast(toast)
        except Exception:
            pass

    # -- dar pencere / kenar çubuğu --------------------------------------------
    def _on_split_collapsed(self, *_args):
        # Pencere daralınca mevcut sayfa görünür kalsın; menü üstteki düğmeyle açılır.
        try:
            if self.split.get_collapsed() and getattr(self, "current_id", None):
                if not self.split.get_show_content():
                    self.split.set_show_content(True)
            elif not self.split.get_collapsed():
                self._apply_sidebar_compact(self._sidebar_compact)
        except Exception:
            pass
        self._sync_narrow_ui()

    def _showing_narrow_sidebar(self):
        try:
            return bool(self.split.get_collapsed() and not self.split.get_show_content())
        except Exception:
            return False

    def _toggle_sidebar(self):
        try:
            if not self.split.get_collapsed():
                return
            self.split.set_show_content(not self.split.get_show_content())
        except Exception:
            pass
        self._sync_narrow_ui()

    def _update_topbar_visibility(self):
        show = False
        try:
            show = bool(self.btn_sidebar.get_visible() or self.header_actions.get_visible())
        except Exception:
            show = False
        try:
            self._topbar_handle.set_visible(show)
            self.topbar.set_visible(show)
        except Exception:
            pass

    def _apply_sidebar_compact(self, compact):
        compact = bool(compact)
        self._sidebar_compact = compact
        try:
            if compact:
                self.split.set_min_sidebar_width(68)
                self.split.set_max_sidebar_width(76)
            else:
                self.split.set_min_sidebar_width(244)
                self.split.set_max_sidebar_width(286)
        except Exception:
            pass
        try:
            self._brand_text.set_visible(not compact)
            if getattr(self, "_brand_logo", None) is not None:
                self._brand_logo.set_pixel_size(24 if compact else 30)
            self._brand_row.set_halign(Gtk.Align.CENTER if compact else Gtk.Align.FILL)
            self._brand_row.set_margin_start(0 if compact else 16)
            self._brand_row.set_margin_end(0 if compact else 10)
            self.btn_sidebar_compact.set_tooltip_text("Menüyü genişlet" if compact else "Menüyü daralt")
            self.search_entry.set_visible(not compact)
            for sec in self._section_rows:
                sec.set_visible(not compact)
            for lbl in self._nav_text_labels:
                lbl.set_visible(not compact)
            for box, img in zip(self._nav_row_boxes, self._nav_row_images):
                if compact:
                    box.set_margin_start(0)
                    box.set_margin_end(0)
                    img.set_hexpand(True)
                    img.set_halign(Gtk.Align.CENTER)
                else:
                    box.set_margin_start(10)
                    box.set_margin_end(10)
                    img.set_hexpand(False)
                    img.set_halign(Gtk.Align.FILL)
            if compact:
                self.sidebar.add_css_class("hs-sidebar-compact")
            else:
                self.sidebar.remove_css_class("hs-sidebar-compact")
        except Exception:
            pass

    def _toggle_sidebar_compact(self):
        try:
            if self.split.get_collapsed():
                return
        except Exception:
            pass
        self._apply_sidebar_compact(not self._sidebar_compact)

    def _sync_narrow_ui(self):
        try:
            collapsed = bool(self.split.get_collapsed())
        except Exception:
            collapsed = False
        side = self._showing_narrow_sidebar()
        try:
            self.btn_sidebar.set_visible(collapsed)
            self.btn_sidebar.set_icon_name("go-previous-symbolic" if side else "sidebar-show-symbolic")
            self.btn_sidebar.set_tooltip_text("İçeriğe dön" if side else "Kenar çubuğunu aç")
            self.btn_sidebar_compact.set_visible(not collapsed)
        except Exception:
            pass
        if collapsed and self._sidebar_compact:
            self._apply_sidebar_compact(False)
        if side:
            self.header_actions.set_visible(False)
            self._update_topbar_visibility()
        else:
            self.update_header_actions()

    # -- gezinme ---------------------------------------------------------------
    def _on_nav(self, _box, row):
        pid = getattr(row, "page_id", None)
        if pid:
            self.show_page(pid)

    def show_page(self, pid, force=False):
        if pid not in self.pages:
            return
        if not force and self.current_id == pid:
            try:
                if self.split.get_collapsed() and not self.split.get_show_content():
                    self.split.set_show_content(True)
            except Exception:
                pass
            self._sync_narrow_ui()
            return
        if not force and self.current_id and pid != self.current_id:
            cur = self.pages.get(self.current_id)
            if cur is not None and cur.supports_header_actions and cur.is_dirty():
                # Tıklama ListBox seçimini değiştirdiyse mevcut sayfaya geri al.
                cur_row = self._nav_rows.get(self.current_id)
                if cur_row is not None and self.nav.get_selected_row() is not cur_row:
                    self.nav.select_row(cur_row)
                self._confirm_discard(lambda: self.show_page(pid, force=True))
                return
        try:
            if self.split.get_collapsed() and not self.split.get_show_content():
                self.split.set_show_content(True)
        except Exception:
            pass
        self.current_id = pid
        self.stack.set_visible_child_name(pid)
        row = self._nav_rows.get(pid)
        if row is not None and self.nav.get_selected_row() is not row:
            self.nav.select_row(row)
        page = self.pages[pid]
        try:
            page.reload()
        except Exception as ex:  # sayfa yükleme hatası başlık güncellemesini engellemesin
            log(f"sayfa yüklenemedi ({pid}): {ex}")
            try:
                page.status(f"Sayfa yüklenemedi: {ex}", "error")
            except Exception:
                pass
        page.set_dirty(False)
        self.content_page.set_title(page.title)
        self._sync_narrow_ui()

    # -- kaydet / sıfırla / taslak koruması ------------------------------------
    def update_header_actions(self):
        page = self.pages.get(getattr(self, "current_id", ""))
        if page is None:
            return
        if self._showing_narrow_sidebar():
            self.header_actions.set_visible(False)
            self._update_topbar_visibility()
            return
        supported = bool(getattr(page, "supports_header_actions", True))
        self.header_actions.set_visible(supported)
        self._update_topbar_visibility()
        if not supported:
            return
        dirty = bool(page.is_dirty())
        self.btn_save.set_sensitive(dirty)
        self.btn_reset.set_sensitive(dirty)
        narrow = False
        try:
            narrow = bool(self.split.get_collapsed())
        except Exception:
            pass
        self.lbl_dirty.set_visible(dirty and not narrow)

    def _on_save(self):
        page = self.pages.get(self.current_id)
        if page is None or not page.supports_header_actions or not page.is_dirty():
            return
        try:
            page.save()
        except Exception as ex:
            log(f"save hatası ({self.current_id}): {ex}")
            try:
                page.status(f"Kaydedilemedi: {ex}", "error")
            except Exception:
                pass
        self.update_header_actions()

    def _on_reset(self):
        page = self.pages.get(self.current_id)
        if page is None or not page.supports_header_actions or not page.is_dirty():
            return
        if self._confirm_open:
            return
        self._confirm_open = True
        dlg = Adw.AlertDialog(
            heading="Değişiklikler geri alınsın mı?",
            body="Kaydedilmemiş değişiklikler silinecek ve son kaydedilen duruma dönülecek.",
        )
        dlg.add_response("cancel", "Vazgeç")
        dlg.add_response("reset", "Sıfırla")
        dlg.set_response_appearance("reset", Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("cancel")
        dlg.set_close_response("cancel")

        def _resp(_d, response):
            self._confirm_open = False
            if response != "reset":
                return
            try:
                page.reset()
            except Exception as ex:
                log(f"reset hatası ({self.current_id}): {ex}")
                try:
                    page.status(f"Sıfırlanamadı: {ex}", "error")
                except Exception:
                    pass
            self.update_header_actions()
        dlg.connect("response", _resp)
        dlg.present(self)

    def _confirm_discard(self, on_discard):
        if self._confirm_open:
            return
        self._confirm_open = True
        dlg = Adw.AlertDialog(
            heading="Kaydedilmemiş değişiklikler var",
            body="Bu sayfadaki değişiklikler henüz kaydedilmedi. Ayrılırsanız değişiklikler kaybolur.",
        )
        dlg.add_response("stay", "Vazgeç")
        dlg.add_response("discard", "Çık")
        dlg.set_response_appearance("discard", Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("stay")
        dlg.set_close_response("stay")

        def _resp(_d, response):
            self._confirm_open = False
            if response == "discard":
                on_discard()
        dlg.connect("response", _resp)
        dlg.present(self)

    # -- arama -----------------------------------------------------------------
    def _on_search_changed(self, entry):
        query = entry.get_text().strip()
        if not query:
            self._show_search(False)
            return
        results = search_settings(query)
        while True:
            child = self.search_results.get_first_child()
            if child is None:
                break
            self.search_results.remove(child)
        if not results:
            row = Gtk.ListBoxRow()
            row.set_activatable(False)
            row.set_selectable(False)
            lbl = Gtk.Label(label="Ayar bulunamadı", xalign=0.0, wrap=True)
            lbl.set_use_markup(False)
            lbl.add_css_class("hs-empty")
            row.set_child(lbl)
            self.search_results.append(row)
        else:
            for entry in results:
                row = Gtk.ListBoxRow()
                row.page_id = entry["page_id"]
                box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
                box.set_margin_start(10)
                box.set_margin_end(10)
                box.set_margin_top(6)
                box.set_margin_bottom(6)
                title = Gtk.Label(label=entry["title"], xalign=0.0)
                title.set_use_markup(False)
                title.set_ellipsize(Pango.EllipsizeMode.END)
                title.add_css_class("hs-search-title")
                page_lbl = Gtk.Label(label=entry["page_title"], xalign=0.0)
                page_lbl.set_use_markup(False)
                page_lbl.set_ellipsize(Pango.EllipsizeMode.END)
                page_lbl.add_css_class("hs-search-page")
                box.append(title)
                box.append(page_lbl)
                row.set_child(box)
                row.set_tooltip_text(entry.get("detail") or entry["title"])
                self.search_results.append(row)
        self._show_search(True)

    def _show_search(self, active: bool):
        try:
            self.nav_stack.set_visible_child_name("search" if active else "nav")
        except Exception:
            self.nav_scroll.set_visible(not active)
            self.search_scroll.set_visible(active)

    def _clear_search(self, *_args):
        if self.search_entry.get_text():
            self.search_entry.set_text("")
        self._show_search(False)

    def _on_search_activate(self, _box, row):
        pid = getattr(row, "page_id", None)
        if not pid:
            return
        self.search_entry.set_text("")
        self._show_search(False)
        self.show_page(pid)

    def _on_search_activate_first(self, _entry):
        row = self.search_results.get_first_child()
        if row is not None and getattr(row, "page_id", None):
            self._on_search_activate(self.search_results, row)

    # -- klavye: tuş yakalayıcı + Ctrl+F + Ctrl+1..8 ---------------------------
    def begin_capture(self, cb):
        self._capture_cb = cb

    def _on_key(self, _controller, keyval, _keycode, state):
        if self._capture_cb is not None:
            if keyval in MODIFIER_KEYS:
                return True
            parts = []
            if state & Gdk.ModifierType.CONTROL_MASK:
                parts.append("CTRL")
            if state & Gdk.ModifierType.ALT_MASK:
                parts.append("ALT")
            if state & Gdk.ModifierType.SHIFT_MASK:
                parts.append("SHIFT")
            if state & Gdk.ModifierType.SUPER_MASK:
                parts.append("SUPER")
            name = Gdk.keyval_name(Gdk.keyval_to_upper(keyval)) or Gdk.keyval_name(keyval) or ""
            if name:
                parts.append(name)
            keys = " + ".join(parts)
            cb, self._capture_cb = self._capture_cb, None
            cb(keys)
            return True
        mods = state & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.ALT_MASK | Gdk.ModifierType.SUPER_MASK)
        if mods == Gdk.ModifierType.CONTROL_MASK:
            if keyval == getattr(Gdk, "KEY_f", -1) or keyval == getattr(Gdk, "KEY_F", -1):
                self.search_entry.grab_focus()
                return True
            if keyval == getattr(Gdk, "KEY_s", -1) or keyval == getattr(Gdk, "KEY_S", -1):
                self._on_save()
                return True
            if keyval in (getattr(Gdk, "KEY_q", -1), getattr(Gdk, "KEY_Q", -1),
                          getattr(Gdk, "KEY_w", -1), getattr(Gdk, "KEY_W", -1)):
                self.close()
                return True
            ids = [p[0] for p in SIDEBAR]
            for i, pid in enumerate(ids, start=1):
                if keyval == getattr(Gdk, f"KEY_{i}", -1):
                    self.show_page(pid)
                    return True
        return False

    # -- tema / yaşam döngüsü --------------------------------------------------
    def _on_close(self, *_a):
        if not self._allow_close:
            page = self.pages.get(self.current_id)
            if page is not None and page.supports_header_actions and page.is_dirty():
                if not self._confirm_open:
                    self._confirm_open = True
                    dlg = Adw.AlertDialog(
                        heading="Kaydedilmemiş değişikliklerle çıkılsın mı?",
                        body="Kaydedilmemiş değişiklikler kaybolacak.",
                    )
                    dlg.add_response("cancel", "Vazgeç")
                    dlg.add_response("close", "Çık")
                    dlg.set_response_appearance("close", Adw.ResponseAppearance.DESTRUCTIVE)
                    dlg.set_default_response("cancel")
                    dlg.set_close_response("cancel")

                    def _resp(_d, response):
                        self._confirm_open = False
                        if response == "close":
                            self._allow_close = True
                            self.close()
                    dlg.connect("response", _resp)
                    dlg.present(self)
                return True
        self.theme.stop()
        if self._dump_source:
            GLib.source_remove(self._dump_source)
            self._dump_source = 0
        return False

    # -- yalnızca HYPR_SETTINGS_DUMP=1 iken widget koordinat dökümü (test aracı) --
    def _dump_tick(self):
        if not self._dump_enabled:
            return False
        try:
            h = self.get_height()
        except Exception:
            h = 860
        print(f"HS_PAGE {self.current_id}", file=sys.stderr, flush=True)
        self._walk(self, h, top=True)
        return True

    def _walk(self, w, win_h, top=False):
        try:
            if not top and not w.get_mapped():
                return
        except Exception:
            pass
        try:
            name = w.get_name()
        except Exception:
            name = None
        if name and not top and name.startswith(("btn-", "entry-", "f-", "combo-", "sw-", "nav-", "list-", "preview-", "label-", "expander-")):
            try:
                ok, rect = w.compute_bounds(self)
                if ok and rect.get_width() > 1 and rect.get_height() > 1:
                    ry, rh = rect.get_y(), rect.get_height()
                    if ry + rh > 0 and ry < win_h:
                        print(
                            f"HS_WIDGET {name} {int(rect.get_x())} {int(rect.get_y())} "
                            f"{int(rect.get_width())} {int(rect.get_height())}",
                            file=sys.stderr, flush=True,
                        )
            except Exception:
                pass
        try:
            child = w.get_first_child()
        except Exception:
            child = None
        while child is not None:
            self._walk(child, win_h)
            try:
                child = child.get_next_sibling()
            except Exception:
                break


def _disable_gtk_sounds():
    """GTK'nın olay/girdi seslerini bu uygulama için kapat (silme/uyarı sesleri)."""
    try:
        settings = Gtk.Settings.get_default()
        if settings is None:
            return
        for prop in ("gtk-enable-event-sounds", "gtk-enable-input-feedback-sounds",
                     "gtk-error-bell"):
            try:
                if settings.find_property(prop) is not None:
                    settings.set_property(prop, False)
            except Exception:
                pass
    except Exception:
        pass


class HyprSettingsApplication(Adw.Application):
    def __init__(self, backend=None):
        super().__init__(application_id="io.github.hyprsettings", flags=0)
        try:
            self.connect("startup", lambda *_a: _disable_gtk_sounds())
        except Exception:
            pass
        # Uygulama her zaman koyu Bento görünümünde; sistem teması açık olsa bile
        # diyaloglar, açılır listeler ve toast'lar aynı koyu paleti kullanır.
        try:
            Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
        except Exception:
            pass
        _disable_gtk_sounds()
        try:
            Gtk.Window.set_default_icon_name("io.github.hyprsettings")
        except Exception:
            pass
        self.backend = backend or Backend()
        self.window = None
        self.theme = None

    def do_activate(self):
        _disable_gtk_sounds()
        try:
            Gtk.Window.set_default_icon_name("io.github.hyprsettings")
        except Exception:
            pass
        if self.window is None:
            self.window = MainWindow(self)
        self.window.present()

    def do_shutdown(self):
        if self.theme is not None:
            self.theme.stop()
        Adw.Application.do_shutdown(self)


def main(argv=None):
    app = HyprSettingsApplication()
    return app.run(argv if argv is not None else sys.argv)


if __name__ == "__main__":
    raise SystemExit(main())
