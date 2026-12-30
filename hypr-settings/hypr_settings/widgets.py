"""GTK4 / libadwaita widget yardımcıları ve ortak sayfa tabanı."""
from __future__ import annotations

import sys

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, GLib, Gtk, Pango  # noqa: E402


def set_name(w, name):
    if name:
        w.set_name(name)
    return w


def esc_markup(v):
    """Adw başlık/alt başlık/açıklamaları Pango markup yorumlar; & < > kaçır."""
    return GLib.markup_escape_text("" if v is None else str(v))


class BasePage(Gtk.Box):
    """Ortak sayfa iskeleti: başlık, durum şeridi, kaydırılabilir içerik.

    Tüm sayfalar aynı genişlikte okunaklı bir içerik alanı kullanır; Libadwaita
    satırları (Adw.ActionRow/SwitchRow/EntryRow...) korunur, böylece klavye ve
    erişilebilirlik davranışı platform standardında kalır.
    """

    def __init__(self, app, page_id: str, title: str, subtitle: str = "",
                 max_width: int = 920):
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.set_vexpand(True)
        self.set_hexpand(True)
        self.app = app
        self.page_id = page_id
        self.title = title
        self.backend = app.backend
        self._groups = []
        self._timers = {}
        self._dirty = False
        self.supports_header_actions = True

        self.scroll = Gtk.ScrolledWindow()
        self.scroll.set_vexpand(True)
        self.scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        clamp = Adw.Clamp()
        clamp.set_maximum_size(int(max_width))
        clamp.set_tightening_threshold(max(520, int(max_width) - 180))
        self.content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        self.content.add_css_class("hs-page-content")

        header = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        title_lbl = Gtk.Label(label=title, xalign=0.0)
        title_lbl.set_use_markup(False)
        title_lbl.add_css_class("hs-page-title")
        header.append(title_lbl)
        if subtitle:
            sub_lbl = Gtk.Label(label=subtitle, xalign=0.0, wrap=True)
            sub_lbl.set_use_markup(False)
            sub_lbl.add_css_class("hs-page-sub")
            header.append(sub_lbl)
        self.content.append(header)

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        self.content.append(self.body)

        clamp.set_child(self.content)
        self.scroll.set_child(clamp)

        # Durum/uyarı şeridi sayfa kaydırılsa bile görünür kalır (sabit üstte).
        self.status_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.status_box.add_css_class("hs-banner")
        self.status_box.set_valign(Gtk.Align.START)
        self.status_box.set_margin_start(26)
        self.status_box.set_margin_end(26)
        self.status_box.set_margin_top(10)
        self.status_icon = Gtk.Image.new_from_icon_name("dialog-information-symbolic")
        self.status_icon.set_valign(Gtk.Align.START)
        self.status_label = Gtk.Label(xalign=0.0, wrap=True)
        self.status_label.set_use_markup(False)
        self.status_label.set_hexpand(True)
        self.status_label.set_text("")
        self.status_box.append(self.status_icon)
        self.status_box.append(self.status_label)
        self.status_clamp = Adw.Clamp()
        self.status_clamp.set_maximum_size(min(int(max_width), 520))
        self.status_clamp.set_tightening_threshold(min(420, max(280, int(max_width) - 180)))
        self.status_clamp.set_child(self.status_box)
        self.status_clamp.set_valign(Gtk.Align.START)
        self.status_clamp.set_halign(Gtk.Align.END)
        self.status_clamp.set_hexpand(False)
        self.status_clamp.set_margin_start(18)
        self.status_clamp.set_margin_end(18)
        self.status_clamp.set_margin_top(10)
        self.status_clamp.set_can_target(False)
        self.status_clamp.set_visible(True)
        # Durum şeridi overlay'de: görünüp kaybolurken sayfa içeriğini itmez.
        self.status_revealer = Gtk.Revealer()
        self.status_revealer.set_transition_type(Gtk.RevealerTransitionType.CROSSFADE)
        self.status_revealer.set_transition_duration(180)
        self.status_revealer.set_reveal_child(False)
        self.status_revealer.set_can_target(False)
        self.status_revealer.set_halign(Gtk.Align.END)
        self.status_revealer.set_valign(Gtk.Align.START)
        self.status_revealer.set_hexpand(False)
        self.status_revealer.set_vexpand(False)
        self.status_revealer.set_child(self.status_clamp)
        self.overlay = Gtk.Overlay()
        self.overlay.set_vexpand(True)
        self.overlay.set_hexpand(True)
        self.overlay.set_child(self.scroll)
        self.overlay.add_overlay(self.status_revealer)
        self.append(self.overlay)

    def clear(self):
        while True:
            child = self.body.get_first_child()
            if child is None:
                break
            self.body.remove(child)
        self._groups = []
        try:
            self.scroll.get_vadjustment().set_value(0)
        except Exception:
            pass

    def group(self, title, description=None, container=None):
        g = Adw.PreferencesGroup(
            title=esc_markup(title),
            description=esc_markup(description) if description else None,
        )
        (container if container is not None else self.body).append(g)
        self._groups.append(g)
        return g

    # -- durum / bildirim ------------------------------------------------------
    def status(self, msg, kind="info", auto_hide=True):
        msg = "" if msg is None else str(msg)
        if not msg:
            self.status_revealer.set_reveal_child(False)
            return
        self.status_label.set_text(msg)
        for c in ("hs-banner-info", "hs-banner-ok", "hs-banner-error"):
            self.status_box.remove_css_class(c)
        icon = {
            "ok": "emblem-ok-symbolic",
            "error": "dialog-error-symbolic",
        }.get(kind, "dialog-information-symbolic")
        self.status_icon.set_from_icon_name(icon)
        self.status_box.add_css_class(f"hs-banner-{kind if kind in ('ok', 'error') else 'info'}")
        self.status_clamp.set_visible(True)
        self.status_revealer.set_reveal_child(True)
        # Önceki otomatik gizleme zamanlayıcısını iptal et.
        old = self._timers.pop("status_hide", None)
        if old:
            try:
                GLib.source_remove(old)
            except Exception:
                pass
        if auto_hide and kind != "error":
            def _hide():
                self._timers.pop("status_hide", None)
                self.status_revealer.set_reveal_child(False)
                return False
            self._timers["status_hide"] = GLib.timeout_add(6500, _hide)
        print(f"hypr-settings[{self.page_id}]: {msg}", file=sys.stderr, flush=True)

    def toast(self, msg):
        cb = getattr(self.app, "show_toast", None)
        if callable(cb):
            cb(msg)

    def schedule(self, key, ms, fn):
        """Aynı anahtardaki hızlı değişiklikleri geciktirip tek seferde uygula."""
        old = self._timers.pop(key, None)
        if old:
            try:
                GLib.source_remove(old)
            except Exception:
                pass

        def _run():
            self._timers.pop(key, None)
            try:
                fn()
            except Exception as ex:  # zamanlayıcı içindeki hata akışı kesmesin
                self.status(f"Değişiklik uygulanamadı: {ex}", "error")
            return False

        self._timers[key] = GLib.timeout_add(int(ms), _run)

    # -- taslak / kaydetme durumu ---------------------------------------------
    def is_dirty(self):
        return bool(getattr(self, "_dirty", False))

    def set_dirty(self, dirty=True):
        dirty = bool(dirty)
        if getattr(self, "_dirty", False) == dirty:
            return
        self._dirty = dirty
        try:
            if hasattr(self.app, "update_header_actions"):
                self.app.update_header_actions()
        except Exception:
            pass

    def mark_saved(self):
        self._dirty = False
        try:
            if hasattr(self.app, "update_header_actions"):
                self.app.update_header_actions()
        except Exception:
            pass

    def reset(self):
        self.reload()
        self.mark_saved()
        self.status("Son kaydedilen durum geri yüklendi.", "info")
        self.toast("Değişiklikler geri alındı")

    def reload(self):
        pass

    def save(self):
        return None


def disable_wheel_scroll(widget):
    """Fare tekerleğiyle değer/konum kaymasını engelle (sayfayı kaydırmak için tüketir)."""
    try:
        ctrl = Gtk.EventControllerScroll.new(Gtk.EventControllerScrollFlags.VERTICAL)
        ctrl.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        ctrl.connect("scroll", lambda *_a: True)
        widget.add_controller(ctrl)
    except Exception:
        pass
    return widget


def add_spin(group, title, subtitle, value, lo, hi, step=1, digits=0, name=None):
    row = Adw.ActionRow(title=esc_markup(title), subtitle=esc_markup(subtitle or ""))
    spin = Gtk.SpinButton.new_with_range(lo, hi, step)
    spin.set_digits(digits)
    spin.set_value(float(value if value is not None else lo))
    spin.set_valign(Gtk.Align.CENTER)
    disable_wheel_scroll(spin)
    spin.set_name(name) if name else None
    row.add_suffix(spin)
    row.set_activatable_widget(spin)
    group.add(row)
    return spin


def add_slider(group, title, subtitle, value, lo, hi, step=1, digits=0, name=None, suffix=""):
    """Yüzde gibi kaba ayarlar için yatay kaydırıcı satırı."""
    row = Adw.ActionRow(title=esc_markup(title), subtitle=esc_markup(subtitle or ""))
    box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    box.set_valign(Gtk.Align.CENTER)
    scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, lo, hi, step)
    scale.set_digits(int(digits))
    scale.set_draw_value(True)
    scale.set_value(float(value if value is not None else lo))
    scale.set_size_request(220, -1)
    scale.set_valign(Gtk.Align.CENTER)
    disable_wheel_scroll(scale)
    if name:
        scale.set_name(name)
    box.append(scale)
    if suffix:
        lbl = Gtk.Label(label=suffix)
        lbl.set_use_markup(False)
        lbl.add_css_class("hs-muted")
        box.append(lbl)
    row.add_suffix(box)
    row.set_activatable_widget(scale)
    group.add(row)
    return scale


def add_switch(group, title, subtitle, active, name=None):
    row = Adw.SwitchRow(title=esc_markup(title), subtitle=esc_markup(subtitle or ""))
    row.set_active(bool(active))
    if name:
        row.set_name(name)
    group.add(row)
    return row


def add_entry(group, title, value, placeholder="", name=None):
    row = Adw.EntryRow(title=esc_markup(title))
    row.set_text(str(value if value is not None else ""))
    if placeholder:
        row.set_show_apply_button(False)
        row.set_tooltip_text(str(placeholder))
    if name:
        row.set_name(name)
    group.add(row)
    return row


def add_combo(group, title, subtitle, options, selected=None, name=None):
    row = Adw.ComboRow(title=esc_markup(title), subtitle=esc_markup(subtitle or ""))
    row.set_model(Gtk.StringList.new([str(o) for o in options]))
    idx = 0
    if selected in options:
        idx = options.index(selected)
    row.set_selected(idx)
    if name:
        row.set_name(name)
    group.add(row)
    return row


def combo_value(row, options):
    i = row.get_selected()
    return options[i] if 0 <= i < len(options) else options[0]


def button(label, name=None, css=None, on_click=None):
    b = Gtk.Button(label=label)
    if css:
        b.add_css_class(css)
    if name:
        b.set_name(name)
    if on_click:
        b.connect("clicked", lambda *_a: on_click())
    return b


def flow_box(children, max_per_line=3):
    """Sabit HBox yerine taşmadan alt satıra saran buton kabı."""
    fb = Gtk.FlowBox()
    fb.set_selection_mode(Gtk.SelectionMode.NONE)
    fb.set_max_children_per_line(max_per_line)
    fb.set_min_children_per_line(1)
    fb.set_row_spacing(6)
    fb.set_column_spacing(8)
    fb.set_homogeneous(False)
    try:
        fb.set_valign(Gtk.Align.START)
        fb.set_halign(Gtk.Align.START)
        fb.set_hexpand(False)
    except Exception:
        pass
    for c in children:
        try:
            c.set_halign(Gtk.Align.START)
        except Exception:
            pass
        fb.append(c)
    return fb


def fit_scrolled_rows(sw, listbox, max_height=240, max_rows=None, min_height=48):
    """Liste kutusunu tam satırlar gösterecek yüksekliğe sabitle (yarım satır kesilmesin)."""
    def _apply():
        try:
            total = 0
            child = listbox.get_first_child()
            while child is not None:
                if child.get_visible():
                    total += 1
                child = child.get_next_sibling()
            if total <= 0:
                h = int(min_height)
            else:
                _min, nat, _mb, _nb = listbox.measure(Gtk.Orientation.VERTICAL, -1)
                nat = max(1.0, float(nat))
                row_h = nat / float(total)
                mr = max_rows
                fit_rows = max(1, int((max_height - 2) // max(1.0, row_h)))
                if mr is None or mr <= 0:
                    mr = fit_rows
                else:
                    mr = min(int(mr), fit_rows)
                mr = max(1, int(mr))
                if total <= mr:
                    h = nat + 2
                else:
                    h = row_h * mr + 2
                h = max(int(min_height), min(int(max_height), int(round(h))))
            sw.set_propagate_natural_height(False)
            sw.set_min_content_height(int(h))
            sw.set_max_content_height(int(h))
        except Exception:
            pass
        return False
    try:
        GLib.idle_add(_apply)
    except Exception:
        _apply()


def ellipsize_label(label, tooltip=None, hexpand=True):
    """Uzun yol/kural satırlarını ortadan kısalt; tam metni tooltip'e koy."""
    label.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
    if hexpand:
        label.set_hexpand(True)
    if tooltip is not None:
        label.set_tooltip_text(str(tooltip))
    return label


def vbox(children, spacing=8, margin_top=0, margin_start=0, margin_end=0):
    """İlgili özel (row olmayan) widget'ları düzenli aralıkla tek blok yapar."""
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=spacing)
    box.set_margin_top(margin_top)
    box.set_margin_start(margin_start)
    box.set_margin_end(margin_end)
    for c in children:
        box.append(c)
    return box


def action_row_with(group, title, subtitle, widgets, name=None):
    row = Adw.ActionRow(title=esc_markup(title), subtitle=esc_markup(subtitle or ""))
    box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    box.set_valign(Gtk.Align.CENTER)
    for w in widgets:
        box.append(w)
    row.add_suffix(box)
    if name:
        row.set_name(name)
    group.add(row)
    return row


def get_path(d, path, default=None):
    cur = d
    for part in path.split("."):
        if isinstance(cur, dict) and part in cur:
            cur = cur[part]
        else:
            return default
    return cur


def set_path(d, path, value):
    parts = path.split(".")
    cur = d
    for p in parts[:-1]:
        if not isinstance(cur.get(p), dict):
            cur[p] = {}
        cur = cur[p]
    cur[parts[-1]] = value


def build_field_widget(group, f, value, name_prefix="f"):
    """Şema girdisinden (kind'a göre) satır üretir; widget'ı döndürür."""
    key = f["key"]
    name = f"{name_prefix}-{key.replace('.', '-')}"
    kind = f["kind"]
    title, sub = f["title"], f.get("sub", "")
    if kind == "int":
        return add_spin(group, title, sub, value, f.get("min", 0), f.get("max", 1000), f.get("step", 1), 0, name=name)
    if kind == "float":
        return add_spin(group, title, sub, value, f.get("min", 0.0), f.get("max", 1.0), f.get("step", 0.05), f.get("digits", 2), name=name)
    if kind == "bool":
        return add_switch(group, title, sub, value, name=name)
    if kind == "combo":
        return add_combo(group, title, sub, f["options"], value, name=name)
    return add_entry(group, title, value, f.get("placeholder", ""), name=name)


def read_field_widget(w, f):
    kind = f["kind"]
    if kind in ("int", "float"):
        return int(w.get_value()) if kind == "int" else float(w.get_value())
    if kind == "bool":
        return bool(w.get_active())
    if kind == "combo":
        return combo_value(w, f["options"])
    return w.get_text()
