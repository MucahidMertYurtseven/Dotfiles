"""Bar & Dynamic Island — modüller, sistem izleme, şarkı sözleri ve favoriler."""
from __future__ import annotations

from pathlib import Path

import cairo
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Adw, Gdk, GLib, Gtk, Pango  # noqa: E402

from ..backend import BackendError, DEFAULT_BAR_MODULES
from ..schema import BAR_MODULES, PAGE_SUBTITLES, BAR_INTEGRATION_NOTE
from ..widgets import BasePage, add_spin, add_switch, add_entry, button, get_path, fit_scrolled_rows


def _draw_drag_lines(_area, cr, width, height):
    """Favori sıralama tutamacı: yuvarlak uçlu 3 yatay çizgi."""
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    cr.set_line_width(1.8)
    cr.set_source_rgb(0.63, 0.63, 0.68)
    cy = height / 2.0
    for dy in (-4.8, 0.0, 4.8):
        cr.move_to(7.0, cy + dy)
        cr.line_to(max(8.0, width - 7.0), cy + dy)
        cr.stroke()


class BarPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "bar", "Bar & Dynamic Island", subtitle=PAGE_SUBTITLES["bar"])
        self.mod_sw = {}
        self.favorites = []
        self._all_apps = []
        self._apps_by_file = {}
        self._loading = False
        self._baseline = None
        self._lyrics_value = True
        self._syncing_lyrics = False
        self._lyrics_sub = "Müzik çalarken sözleri yükle"

    def reload(self):
        self.clear()
        self.mod_sw = {}
        try:
            data = self.backend.settings_get()
        except BackendError as ex:
            self.status(f"Ayarlar okunamadı. qs-core servisi çalışıyor mu? ({ex})", "error")
            return
        self.app.state = data
        bar = get_path(data, "settings.bar", {}) or {}
        mods = bar.get("modules", {}) or {}
        try:
            self.favorites = self.backend.favorites_get()
        except Exception as ex:
            self.favorites = []
            self.status(f"Uygulama favorileri okunamadı: {ex}", "error")
        try:
            self._all_apps = self.backend.desktop_apps()
        except Exception:
            self._all_apps = []
        self._apps_by_file = {a.get("file"): a for a in self._all_apps if a.get("file")}

        self._loading = True
        try:
            g = self.group(
                "Bar bölümleri",
                "Sol ve sağ üst bölümler ayrı ayrı kapatılabilir. Değişiklikler Kaydet'e basınca uygulanır.",
            )
            for key in ("workspaces", "sysmon", "right_capsule"):
                meta = BAR_MODULES[key]
                sw = add_switch(
                    g, meta["title"], meta.get("sub", ""),
                    bool(mods.get(key, DEFAULT_BAR_MODULES.get(key, True))), f"sw-bar-{key}",
                )
                self.mod_sw[key] = sw
                sw.connect("notify::active", self._on_changed)
            note = Gtk.Label(
                label="Sağ üst kapsül kapalıyken ağ, Bluetooth, pil, parlaklık, ses, güç ve bildirim simgeleri gizlenir.",
                xalign=0.0, wrap=True,
            )
            note.set_use_markup(False)
            note.add_css_class("hs-helper")
            note.set_name("label-bar-right-note")
            note.set_margin_start(4)
            note.set_margin_top(2)
            g.add(note)

            g2 = self.group("Dynamic Island", BAR_INTEGRATION_NOTE)
            for key in ("clock", "media", "weather"):
                meta = BAR_MODULES[key]
                sw = add_switch(
                    g2, meta["title"], meta.get("sub", ""),
                    bool(mods.get(key, DEFAULT_BAR_MODULES.get(key, True))), f"sw-bar-{key}",
                )
                self.mod_sw[key] = sw
                if key == "media":
                    sw.connect("notify::active", self._on_media_toggled)
                else:
                    sw.connect("notify::active", self._on_changed)

            g3 = self.group(
                "Bildirimler",
                "Bildirim zili sağ üst kapsülün içinde görünür; sağ üst kapsül kapalıysa zil de gizlenir.",
            )
            sw = add_switch(
                g3, BAR_MODULES["notifications"]["title"], BAR_MODULES["notifications"]["sub"],
                bool(mods.get("notifications", True)), "sw-bar-notifications",
            )
            self.mod_sw["notifications"] = sw
            sw.connect("notify::active", self._on_changed)

            g4 = self.group(
                "Sistem durumu ve şarkı sözleri",
                "Sistem durumu ölçüm sıklığı priz ve batarya için ayrıdır. Şarkı sözleri yalnızca medya modülü açıkken ve müzik çalarken yüklenir.",
            )
            self.ac_iv = add_spin(
                g4, "Ölçüm aralığı (prizde)", "Saniye",
                bar.get("sysmon_interval_ac", 2), 1, 60, 1, 0, "f-bar-sysmon-ac",
            )
            self.bat_iv = add_spin(
                g4, "Ölçüm aralığı (bataryada)", "Saniye",
                bar.get("sysmon_interval_battery", 5), 1, 60, 1, 0, "f-bar-sysmon-bat",
            )
            self._lyrics_value = bool(bar.get("lyrics", True))
            media_on = bool(self.mod_sw["media"].get_active())
            self.lyrics_sw = add_switch(
                g4, "Şarkı sözlerini göster", self._lyrics_sub,
                bool(self._lyrics_value and media_on), "sw-bar-lyrics",
            )
            self._sync_lyrics_control()
        finally:
            self._loading = False
        self.ac_iv.connect("value-changed", self._on_changed)
        self.bat_iv.connect("value-changed", self._on_changed)
        self.lyrics_sw.connect("notify::active", self._on_lyrics_toggled)

        g5 = self.group(
            "Uygulama favorileri",
            "Uygulama başlatıcıda öne çıkan uygulamalar. Listeden ekleyip çıkarın; "
            "sıralamak için soldaki 3 çizgili tutamaçı yukarı/aşağı sürükleyin. Kaydet ile uygulanır.",
        )
        fav_tools = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.btn_fav_picker = self._icon_button(
            "list-add-symbolic", "Uygulama Ekle", "btn-fav-picker",
            self._open_favorite_picker,
        )
        self.btn_fav_picker.set_tooltip_text("Yüklü uygulamalar listesinden favori seç")
        fav_tools.append(self.btn_fav_picker)
        fav_tools.set_margin_top(4)
        g5.add(fav_tools)

        self.listbox = Gtk.ListBox()
        self.listbox.set_name("list-favorites")
        self.listbox.add_css_class("hs-rule-list")
        self.listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        self._fav_drag = None
        self._attach_favorites_drag_controller()
        fav_sw = Gtk.ScrolledWindow()
        fav_sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        fav_sw.set_child(self.listbox)
        self.fav_sw = fav_sw
        self._populate_favorites()
        wrapper = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        wrapper.set_margin_top(4)
        wrapper.append(fav_sw)
        g5.add(wrapper)

        self._baseline = self._collect()
        self.set_dirty(False)

    # -- taslak durumu ---------------------------------------------------------
    def _collect(self):
        if not self.mod_sw:
            return None
        return {
            "modules": {k: bool(sw.get_active()) for k, sw in self.mod_sw.items()},
            "sysmon_interval_ac": int(self.ac_iv.get_value()),
            "sysmon_interval_battery": int(self.bat_iv.get_value()),
            "lyrics": bool(self._lyrics_value) if not self._media_on() else bool(self.lyrics_sw.get_active()),
            "favorites": list(self.favorites),
        }

    def _media_on(self):
        sw = self.mod_sw.get("media")
        return bool(sw.get_active()) if sw is not None else True

    def _sync_lyrics_control(self):
        if not hasattr(self, "lyrics_sw"):
            return
        media_on = self._media_on()
        old = self._syncing_lyrics
        self._syncing_lyrics = True
        try:
            self.lyrics_sw.set_sensitive(media_on)
            if media_on:
                self.lyrics_sw.set_subtitle(self._lyrics_sub)
                if bool(self.lyrics_sw.get_active()) != bool(self._lyrics_value):
                    self.lyrics_sw.set_active(bool(self._lyrics_value))
            else:
                self.lyrics_sw.set_subtitle("Medya modülü kapalıyken kullanılamaz")
                if self.lyrics_sw.get_active():
                    self.lyrics_sw.set_active(False)
        finally:
            self._syncing_lyrics = old

    def _on_lyrics_toggled(self, sw, *_args):
        if self._loading or self._syncing_lyrics:
            return
        if self._media_on():
            self._lyrics_value = bool(sw.get_active())
        self._on_changed()

    def _on_media_toggled(self, *_args):
        if self._loading:
            return
        self._sync_lyrics_control()
        self._on_changed()

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        self.set_dirty(self._collect() != self._baseline)

    def save(self):
        if not self.mod_sw or self._baseline is None:
            return
        data = self._collect()
        try:
            self.backend.settings_patch({"bar": {
                "modules": data["modules"],
                "sysmon_interval_ac": data["sysmon_interval_ac"],
                "sysmon_interval_battery": data["sysmon_interval_battery"],
                "lyrics": data["lyrics"],
                "favorites": data["favorites"],
            }})
            self.backend.favorites_set(data["favorites"])
        except Exception as ex:
            self.status(f"Bar ayarları kaydedilemedi: {ex}", "error")
            return
        self._baseline = data
        self.set_dirty(False)
        island_off = not any(data["modules"].get(k) for k in ("clock", "media", "weather"))
        extra = " Dynamic Island gizli." if island_off else ""
        self.status("Bar ve Dynamic Island ayarları kaydedildi." + extra, "ok")
        self.toast("Bar ayarları kaydedildi")

    # -- favoriler (taslak) ----------------------------------------------------
    @staticmethod
    def _icon_button(icon_name, label, name, on_click, css=None):
        b = Gtk.Button()
        hb = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        hb.append(Gtk.Image.new_from_icon_name(icon_name))
        lbl = Gtk.Label(label=label)
        lbl.set_use_markup(False)
        hb.append(lbl)
        b.set_child(hb)
        if name:
            b.set_name(name)
        if css:
            for c in css.split():
                b.add_css_class(c)
        b.connect("clicked", lambda *_a: on_click())
        return b

    def _app_info(self, file):
        info = self._apps_by_file.get(str(file))
        if info:
            return info
        name = str(file or "")
        if name.endswith(".desktop"):
            name = name[:-8]
        return {"file": str(file or ""), "name": name or "Bilinmeyen uygulama",
                "icon": "", "comment": "", "exec": ""}

    def _app_icon(self, icon, size=28):
        icon = str(icon or "").strip()
        if icon and (icon.startswith("/") or icon.startswith("~")):
            try:
                p = icon.replace("~", str(Path.home()), 1) if icon.startswith("~") else icon
                img = Gtk.Image.new_from_file(p)
                img.set_pixel_size(size)
                return img
            except Exception:
                pass
        name = icon or "application-x-executable"
        try:
            disp = self.get_display() or Gdk.Display.get_default()
            theme = Gtk.IconTheme.get_for_display(disp)
            paintable = theme.lookup_icon(name, None, size, 1, Gtk.TextDirection.NONE, 0)
            if paintable is None and name != "application-x-executable":
                paintable = theme.lookup_icon("application-x-executable", None, size, 1,
                                              Gtk.TextDirection.NONE, 0)
            if paintable is not None:
                img = Gtk.Image.new_from_paintable(paintable)
                img.set_pixel_size(size)
                return img
        except Exception:
            pass
        img = Gtk.Image.new_from_icon_name("application-x-executable-symbolic")
        img.set_pixel_size(size)
        return img

    def _populate_favorites(self):
        lb = self.listbox
        while True:
            child = lb.get_first_child()
            if child is None:
                break
            lb.remove(child)
        if not self.favorites:
            row = Gtk.ListBoxRow()
            row.set_activatable(False)
            row.set_selectable(False)
            lbl = Gtk.Label(label="Henüz favori uygulama yok. “Uygulama Ekle” ile listeden seçin.", xalign=0.0, wrap=True)
            lbl.set_use_markup(False)
            lbl.add_css_class("hs-empty")
            lbl.set_margin_start(12)
            lbl.set_margin_end(12)
            lbl.set_margin_top(12)
            lbl.set_margin_bottom(12)
            row.set_child(lbl)
            lb.append(row)
            self._fit_favorites()
            return
        for item in self.favorites:
            info = self._app_info(item)
            row = Gtk.ListBoxRow()
            row.set_activatable(False)
            row.set_selectable(False)
            row.fav_value = item
            hb = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            hb.set_margin_start(6)
            hb.set_margin_end(6)
            hb.set_margin_top(6)
            hb.set_margin_bottom(6)
            handle = Gtk.DrawingArea()
            handle.set_content_width(26)
            handle.set_content_height(28)
            handle.set_valign(Gtk.Align.CENTER)
            handle.add_css_class("hs-drag-handle")
            handle.set_tooltip_text("3 çizgiden tutup yukarı/aşağı sürükleyerek sıralayın")
            handle.set_draw_func(_draw_drag_lines)
            hb.append(handle)
            icon = self._app_icon(info.get("icon"), 28)
            icon.set_valign(Gtk.Align.CENTER)
            hb.append(icon)
            vb = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
            vb.set_hexpand(True)
            vb.set_valign(Gtk.Align.CENTER)
            name_lbl = Gtk.Label(label=info.get("name") or item, xalign=0.0)
            name_lbl.set_use_markup(False)
            name_lbl.set_ellipsize(Pango.EllipsizeMode.END)
            name_lbl.add_css_class("hs-row-title")
            sub_text = info.get("comment") or info.get("file") or item
            sub_lbl = Gtk.Label(label=sub_text, xalign=0.0)
            sub_lbl.set_use_markup(False)
            sub_lbl.set_ellipsize(Pango.EllipsizeMode.END)
            sub_lbl.add_css_class("hs-row-sub")
            sub_lbl.set_tooltip_text(info.get("file") or item)
            vb.append(name_lbl)
            vb.append(sub_lbl)
            hb.append(vb)
            rm = Gtk.Button.new_from_icon_name("user-trash-symbolic")
            rm.add_css_class("flat")
            rm.add_css_class("hs-icon-button")
            rm.set_valign(Gtk.Align.CENTER)
            rm.set_tooltip_text(f"{info.get('name') or item} favorilerden çıkar")
            rm.connect("clicked", lambda _b, f=item: self._remove_favorite(f))
            hb.append(rm)
            row.set_child(hb)
            lb.append(row)
        self._fit_favorites()

    def _clear_fav_drop_marks(self):
        for row in self._favorite_rows():
            try:
                row.remove_css_class("hs-drop-target")
            except Exception:
                pass

    def _favorite_rows(self):
        rows = []
        try:
            child = self.listbox.get_first_child()
            while child is not None:
                if hasattr(child, "fav_value"):
                    rows.append(child)
                child = child.get_next_sibling()
        except Exception:
            pass
        return rows

    @staticmethod
    def _widget_xy(widget, target, x=0.0, y=0.0):
        try:
            res = widget.translate_coordinates(target, x, y)
        except Exception:
            return None
        if res is None:
            return None
        if len(res) == 2:
            return float(res[0]), float(res[1])
        if len(res) == 3 and res[0]:
            return float(res[1]), float(res[2])
        return None

    def _favorite_row_at(self, x, y):
        for row in self._favorite_rows():
            pos = self._widget_xy(row, self.listbox, 0, 0)
            if pos is None:
                continue
            rx, ry = pos
            rh = max(1.0, float(row.get_height()))
            if ry <= y <= ry + rh:
                return row, x - rx
        return None, 0.0

    def _attach_favorites_drag_controller(self):
        gesture = Gtk.GestureDrag.new()
        gesture.set_button(1)
        # Satır çocuklarının üstünde de çalışsın diye yakalama (capture) fazı.
        gesture.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        gesture.connect("drag-begin", self._fav_drag_begin)
        gesture.connect("drag-update", self._fav_drag_update)
        gesture.connect("drag-end", self._fav_drag_end)
        self.listbox.add_controller(gesture)

    def _fav_drag_begin(self, _gesture, sx, sy):
        self._fav_drag = None
        row, local_x = self._favorite_row_at(sx, sy)
        if row is None:
            return
        item = getattr(row, "fav_value", None)
        if not item or item not in self.favorites:
            return
        try:
            if local_x > max(1.0, row.get_width()) - 44.0:
                return  # çöp kutusu düğmesi bölgesi
        except Exception:
            pass
        self._fav_drag = {
            "item": item, "row": row, "start_y": float(sy),
            "moved": False, "orig_order": list(self.favorites),
        }

    def _fav_drag_update(self, _gesture, ox, oy):
        d = getattr(self, "_fav_drag", None)
        if not d:
            return
        if not d["moved"]:
            if abs(ox) < 3 and abs(oy) < 3:
                return
            d["moved"] = True
            try:
                d["row"].add_css_class("hs-fav-dragging")
            except Exception:
                pass
        pointer_y = d["start_y"] + float(oy)
        self._reorder_favorites_live(d, pointer_y)

    def _fav_drag_end(self, _gesture, _ox, _oy):
        d = getattr(self, "_fav_drag", None)
        self._fav_drag = None
        if not d:
            return
        try:
            d["row"].remove_css_class("hs-fav-dragging")
        except Exception:
            pass
        if not d.get("moved"):
            return
        if self.favorites != d.get("orig_order"):
            self._on_changed()
            self.status("Favori sırası değişti (Kaydet'e basınca uygulanır).", "info")

    def _reorder_favorites_live(self, d, pointer_y):
        rows = [r for r in self._favorite_rows() if r is not d["row"]]
        others = []
        target = 0
        for row in rows:
            val = getattr(row, "fav_value", None)
            if val:
                others.append(val)
            pos = self._widget_xy(row, self.listbox, 0, 0)
            if pos is None:
                continue
            _rx, ry = pos
            rh = max(1.0, float(row.get_height()))
            if pointer_y > ry + rh / 2.0:
                target += 1
        if not others or d["item"] in others:
            return
        new_order = others[:target] + [d["item"]] + others[target:]
        if new_order == self.favorites:
            return
        self.favorites = new_order
        try:
            self.listbox.remove(d["row"])
            self.listbox.insert(d["row"], max(0, min(target, len(others))))
        except Exception:
            pass

    def _fit_favorites(self):
        if hasattr(self, "fav_sw"):
            fit_scrolled_rows(self.fav_sw, self.listbox, max_height=280, min_height=56)

    def _remove_favorite(self, item):
        if item not in self.favorites:
            return
        info = self._app_info(item)
        self.favorites.remove(item)
        self._populate_favorites()
        self._on_changed()
        self.status(f"“{info.get('name') or item}” favorilerden çıkarıldı. Kaydet'e basınca uygulanır.", "info")

    def _open_favorite_picker(self):
        try:
            if not self._all_apps:
                self._all_apps = self.backend.desktop_apps()
                self._apps_by_file = {a.get("file"): a for a in self._all_apps if a.get("file")}
        except Exception:
            pass
        apps = list(self._all_apps)
        if not apps:
            self.status("Uygulama listesi okunamadı.", "error")
            return
        dlg = Adw.Dialog()
        dlg.set_title("Favori Uygulama Ekle")
        try:
            dlg.set_content_width(500)
            dlg.set_content_height(600)
        except Exception:
            pass
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        box.add_css_class("hs-dialog-box")
        head = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        head.set_margin_start(16)
        head.set_margin_end(10)
        head.set_margin_top(12)
        head.set_margin_bottom(8)
        title = Gtk.Label(label="Favori Uygulama Ekle", xalign=0.0)
        title.set_use_markup(False)
        title.add_css_class("hs-card-title")
        head.append(title)
        sp = Gtk.Box()
        sp.set_hexpand(True)
        head.append(sp)
        close_btn = Gtk.Button.new_from_icon_name("window-close-symbolic")
        close_btn.add_css_class("flat")
        close_btn.add_css_class("hs-icon-button")
        close_btn.set_tooltip_text("Kapat")
        close_btn.connect("clicked", lambda *_a: dlg.close())
        head.append(close_btn)
        box.append(head)

        search = Gtk.SearchEntry()
        search.set_placeholder_text("Uygulama ara…")
        search.set_margin_start(16)
        search.set_margin_end(16)
        search.set_margin_bottom(8)
        box.append(search)

        pick_list = Gtk.ListBox()
        pick_list.set_selection_mode(Gtk.SelectionMode.NONE)
        pick_list.add_css_class("hs-rule-list")
        pick_list.set_activate_on_single_click(True)
        pick_rows = []

        def toggle_row(_lb, row):
            f = getattr(row, "fav_file", "")
            if not f:
                return
            info = self._app_info(f)
            if f in self.favorites:
                self.favorites.remove(f)
                added = False
            else:
                self.favorites.append(f)
                added = True
            try:
                row.pick_check.set_visible(added)
                row.pick_check.remove_css_class("hs-picker-added")
                if added:
                    row.pick_check.add_css_class("hs-picker-added")
                row.pick_add.set_visible(not added)
            except Exception:
                pass
            self._populate_favorites()
            self._on_changed()
            self.status(
                f"“{info.get('name') or f}” favorilere {'eklendi' if added else 'çıkarıldı'} (Kaydet'e basınca uygulanır).",
                "info",
            )

        pick_list.connect("row-activated", toggle_row)
        for app in apps:
            row = Gtk.ListBoxRow()
            f = app.get("file") or ""
            row.fav_file = f
            row.pick_search = f"{app.get('name','')} {app.get('comment','')} {f}".casefold()
            hb = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            hb.set_margin_start(12)
            hb.set_margin_end(12)
            hb.set_margin_top(7)
            hb.set_margin_bottom(7)
            icon = self._app_icon(app.get("icon"), 32)
            icon.set_valign(Gtk.Align.CENTER)
            hb.append(icon)
            vb = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
            vb.set_hexpand(True)
            vb.set_valign(Gtk.Align.CENTER)
            nm = Gtk.Label(label=app.get("name") or f, xalign=0.0)
            nm.set_use_markup(False)
            nm.set_ellipsize(Pango.EllipsizeMode.END)
            nm.add_css_class("hs-row-title")
            sub_text = app.get("comment") or f
            sb = Gtk.Label(label=sub_text, xalign=0.0)
            sb.set_use_markup(False)
            sb.set_ellipsize(Pango.EllipsizeMode.END)
            sb.add_css_class("hs-row-sub")
            sb.set_tooltip_text(f)
            vb.append(nm)
            vb.append(sb)
            hb.append(vb)
            added = f in self.favorites
            chk = Gtk.Image.new_from_icon_name("object-select-symbolic")
            chk.set_valign(Gtk.Align.CENTER)
            chk.set_visible(added)
            if added:
                chk.add_css_class("hs-picker-added")
            add_ic = Gtk.Image.new_from_icon_name("list-add-symbolic")
            add_ic.set_valign(Gtk.Align.CENTER)
            add_ic.add_css_class("hs-picker-add")
            add_ic.set_visible(not added)
            hb.append(chk)
            hb.append(add_ic)
            row.pick_check = chk
            row.pick_add = add_ic
            row.set_child(hb)
            pick_list.append(row)
            pick_rows.append(row)

        sw = Gtk.ScrolledWindow()
        sw.set_vexpand(True)
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sw.set_child(pick_list)
        box.append(sw)
        empty_lbl = Gtk.Label(label="Aramayla eşleşen uygulama yok.", xalign=0.5)
        empty_lbl.set_use_markup(False)
        empty_lbl.add_css_class("hs-muted")
        empty_lbl.set_margin_top(16)
        empty_lbl.set_margin_bottom(16)
        empty_lbl.set_visible(False)
        box.append(empty_lbl)

        def filter_rows(entry):
            q = entry.get_text().strip().casefold()
            shown = 0
            for row in pick_rows:
                vis = (not q) or (q in row.pick_search)
                row.set_visible(vis)
                if vis:
                    shown += 1
            empty_lbl.set_visible(shown == 0)
            sw.set_visible(shown > 0)

        search.connect("search-changed", filter_rows)
        foot = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        foot.set_margin_start(16)
        foot.set_margin_end(12)
        foot.set_margin_top(8)
        foot.set_margin_bottom(12)
        hint = Gtk.Label(label="Seçimler taslakta tutulur; Kaydet ile uygulanır.", xalign=0.0, wrap=True)
        hint.set_use_markup(False)
        hint.add_css_class("hs-helper")
        hint.set_hexpand(True)
        foot.append(hint)
        done = Gtk.Button(label="Kapat")
        done.connect("clicked", lambda *_a: dlg.close())
        foot.append(done)
        box.append(foot)
        dlg.set_child(box)
        dlg.present(self)

