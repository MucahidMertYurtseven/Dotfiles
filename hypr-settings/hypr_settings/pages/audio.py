"""Ses & Medya — çıkış, mikrofon, Bluetooth ses profili ve medya kontrolleri."""
from __future__ import annotations

from gi.repository import Gtk

from ..backend import BackendError
from ..schema import PAGE_SUBTITLES
from ..widgets import (BasePage, add_combo, add_slider, add_switch, button, flow_box)

PROFILE_MUSIC = "Müzik (yüksek kalite)"
PROFILE_CALL = "Görüşme (mikrofonlu)"


def _device_labels(names, descriptions):
    labels = []
    counts = {}
    for name in names:
        label = str(descriptions.get(name) or name)
        counts[label] = counts.get(label, 0) + 1
    for name in names:
        label = str(descriptions.get(name) or name)
        if counts.get(label, 1) > 1:
            label = f"{label} ({name})"
        labels.append(label)
    return labels


class AudioPage(BasePage):
    def __init__(self, app):
        super().__init__(app, "audio", "Ses & Medya", subtitle=PAGE_SUBTITLES["audio"])
        self.status_data = {}
        self._loading = False
        self._baseline = None
        self._sink_names = []
        self._source_names = []
        self._current_sink = ""
        self._current_source = ""
        self.bt_card = ""
        self.bt_actual = ""
        self.bt_selected = ""
        self.media_enabled = True

    def reload(self):
        self.clear()
        try:
            st = self.backend.audio_status()
        except BackendError as ex:
            self.status(f"Ses durumu okunamadı. Ses servisi çalışıyor mu? ({ex})", "error")
            st = {"volume": 0.0, "muted": False, "mic_muted": False, "sinks": [], "sources": [],
                  "sink_desc": {}, "source_desc": {}, "default_sink": "", "default_source": "",
                  "bt_card": "", "bt_profile": ""}
        self.status_data = st
        self._current_sink = str(st.get("default_sink") or "")
        self._current_source = str(st.get("default_source") or "")
        self.bt_card = str(st.get("bt_card") or "").strip()
        raw_profile = str(st.get("bt_profile") or "")
        if raw_profile.startswith("a2dp"):
            self.bt_actual = "music"
        elif raw_profile.startswith("headset"):
            self.bt_actual = "call"
        else:
            self.bt_actual = ""
        self.bt_selected = self.bt_actual
        # Medya modülü kapalıysa medya kontrol bölümü devre dışı kalır.
        self.media_enabled = True
        try:
            data = self.backend.settings_get()
            mods = ((data.get("settings") or {}).get("bar") or {}).get("modules") or {}
            self.media_enabled = mods.get("media", True) is not False
        except BackendError:
            pass

        # ---- Çıkış ------------------------------------------------------------
        g = self.group("Çıkış", "Hoparlör veya kulaklık ses düzeyi ve varsayılan çıkış aygıtı. Değişiklikler Kaydet'e basınca uygulanır.")
        vol_pct = int(round(float(st.get("volume", 0.0)) * 100))
        self._loading = True
        try:
            self.volume = add_slider(
                g, "Ses düzeyi", "Hoparlör veya kulaklık sesi",
                vol_pct, 0, 150, 5, 0, "f-audio-volume", suffix="%",
            )
            self.mute_sw = add_switch(
                g, "Sesi kapat", "Çıkışı sessize al",
                bool(st.get("muted", False)), "sw-audio-mute",
            )
            sinks = list(st.get("sinks") or [])
            self._sink_names = sinks
            sink_labels = _device_labels(sinks, st.get("sink_desc") or {})
            if not sink_labels:
                sink_labels = ["(çıkış aygıtı yok)"]
            selected_sink = None
            for name, label in zip(sinks, sink_labels):
                if name == self._current_sink:
                    selected_sink = label
                    break
            self.sink_combo = add_combo(
                g, "Varsayılan çıkış", "Sesin çalınacağı aygıt",
                sink_labels, selected_sink or sink_labels[0], "combo-default-sink",
            )
            self.sink_combo.set_tooltip_text("\n".join(sinks) if sinks else "Çıkış aygıtı bulunamadı")
            if not sinks:
                self.sink_combo.set_sensitive(False)
        finally:
            self._loading = False

        # ---- Giriş ------------------------------------------------------------
        g = self.group("Giriş", "Mikrofon sessize alma ve varsayılan giriş aygıtı.")
        self._loading = True
        try:
            self.mic_mute_sw = add_switch(
                g, "Mikrofonu kapat", "Mikrofonu sessize al",
                bool(st.get("mic_muted", False)), "sw-mic-mute",
            )
            sources = list(st.get("sources") or [])
            self._source_names = sources
            source_labels = _device_labels(sources, st.get("source_desc") or {})
            if not source_labels:
                source_labels = ["(giriş aygıtı yok)"]
            selected_source = None
            for name, label in zip(sources, source_labels):
                if name == self._current_source:
                    selected_source = label
                    break
            self.source_combo = add_combo(
                g, "Varsayılan giriş", "Sesin kaydedileceği aygıt",
                source_labels, selected_source or source_labels[0], "combo-default-source",
            )
            self.source_combo.set_tooltip_text("\n".join(sources) if sources else "Giriş aygıtı bulunamadı")
            if not sources:
                self.source_combo.set_sensitive(False)
        finally:
            self._loading = False

        # ---- Bluetooth --------------------------------------------------------
        g = self.group("Bluetooth ses profili", "Bağlı Bluetooth kulaklık veya hoparlör için ses kalitesi. Seçim Kaydet ile uygulanır.")
        if not self.bt_card:
            note = Gtk.Label(
                label="Bağlı Bluetooth ses aygıtı bulunamadı. Bir aygıt bağlayınca seçenekler burada görünür.",
                xalign=0.0, wrap=True,
            )
            note.set_use_markup(False)
            note.add_css_class("hs-muted")
            note.set_margin_start(4)
            g.add(note)
            self.btn_bt_music = None
            self.btn_bt_call = None
        else:
            actual_label = PROFILE_MUSIC if self.bt_actual == "music" else (PROFILE_CALL if self.bt_actual == "call" else "Bilinmiyor")
            cur = Gtk.Label(label=f"Uygulanan profil: {actual_label}", xalign=0.0, wrap=True)
            cur.set_use_markup(False)
            cur.add_css_class("hs-muted")
            cur.set_margin_start(4)

            self.btn_bt_music = Gtk.ToggleButton(label=PROFILE_MUSIC)
            self.btn_bt_music.set_name("btn-bt-music")
            self.btn_bt_music.add_css_class("hs-segment")
            self.btn_bt_music.set_active(self.bt_selected == "music")
            self.btn_bt_music.connect("toggled", self._on_bt_toggled, "music")
            self.btn_bt_call = Gtk.ToggleButton(label=PROFILE_CALL)
            self.btn_bt_call.set_name("btn-bt-call")
            self.btn_bt_call.add_css_class("hs-segment")
            self.btn_bt_call.set_active(self.bt_selected == "call")
            self.btn_bt_call.connect("toggled", self._on_bt_toggled, "call")

            box = flow_box([self.btn_bt_music, self.btn_bt_call], 2)
            note = Gtk.Label(
                label="Müzik profili yüksek kaliteli tek yönlü ses, görüşme profili mikrofonlu iki yönlü ses sağlar.",
                xalign=0.0, wrap=True,
            )
            note.set_use_markup(False)
            note.add_css_class("hs-helper")
            wrapper = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
            wrapper.set_margin_top(4)
            wrapper.append(cur)
            wrapper.append(box)
            wrapper.append(note)
            g.add(wrapper)

        # ---- Medya ------------------------------------------------------------
        g = self.group("Medya kontrolleri", "Şu anda çalan veya son kullanılan oynatıcıyı kontrol eder.")
        self.btn_media_prev = button("Önceki", "btn-media-prev", None, lambda: self._media("previous"))
        self.btn_media_play = button("Oynat / Duraklat", "btn-media-play", "suggested-action", lambda: self._media("play-pause"))
        self.btn_media_next = button("Sonraki", "btn-media-next", None, lambda: self._media("next"))
        for b in (self.btn_media_prev, self.btn_media_play, self.btn_media_next):
            b.set_sensitive(self.media_enabled)
        box = flow_box([self.btn_media_prev, self.btn_media_play, self.btn_media_next], 3)
        g.add(box)
        if not self.media_enabled:
            off = Gtk.Label(
                label="Medya modülü kapalı olduğu için medya kontrolleri devre dışı. Açmak için Bar & Dynamic Island → Medya seçeneğini açın.",
                xalign=0.0, wrap=True,
            )
            off.set_use_markup(False)
            off.add_css_class("hs-helper")
            off.set_name("label-media-disabled")
            off.set_margin_top(4)
            g.add(off)

        self.volume.connect("value-changed", self._on_changed)
        self.mute_sw.connect("notify::active", self._on_changed)
        self.sink_combo.connect("notify::selected", self._on_changed)
        self.mic_mute_sw.connect("notify::active", self._on_changed)
        self.source_combo.connect("notify::selected", self._on_changed)

        self._loading = True
        try:
            pass
        finally:
            self._loading = False
        self._baseline = self._collect()
        self.set_dirty(False)

    # -- taslak durumu ---------------------------------------------------------
    def _collect(self):
        if not hasattr(self, "volume"):
            return None
        si = self.sink_combo.get_selected()
        sink = self._sink_names[si] if si is not None and 0 <= si < len(self._sink_names) else ""
        src_i = self.source_combo.get_selected()
        source = self._source_names[src_i] if src_i is not None and 0 <= src_i < len(self._source_names) else ""
        return {
            "volume": int(round(self.volume.get_value())),
            "muted": bool(self.mute_sw.get_active()),
            "mic_muted": bool(self.mic_mute_sw.get_active()),
            "sink": sink,
            "source": source,
            "bt": self.bt_selected if self.bt_card else "",
        }

    def _on_changed(self, *_args):
        if self._loading or self._baseline is None:
            return
        self.set_dirty(self._collect() != self._baseline)

    def _on_bt_toggled(self, btn, mode):
        if self._loading:
            return
        if not btn.get_active():
            # Seçili olan profile tekrar tıklanınca boş kalmasın.
            self._loading = True
            btn.set_active(True)
            self._loading = False
            return
        self.bt_selected = mode
        self._loading = True
        try:
            if mode == "music" and self.btn_bt_call is not None:
                self.btn_bt_call.set_active(False)
            elif mode == "call" and self.btn_bt_music is not None:
                self.btn_bt_music.set_active(False)
        finally:
            self._loading = False
        self._on_changed()
        self.status(
            f"{PROFILE_MUSIC if mode == 'music' else PROFILE_CALL} seçildi. Kaydet'e basınca uygulanır.",
            "info",
        )

    # -- kaydet / komutlar -----------------------------------------------------
    def save(self):
        if not hasattr(self, "volume") or self._baseline is None:
            return
        data = self._collect()
        try:
            self.backend.audio_set_volume(data["volume"] / 100.0)
            self.backend.audio_set_mute(data["muted"])
            self.backend.audio_set_mic_mute(data["mic_muted"])
            if data["sink"] and data["sink"] != self._current_sink:
                self.backend.audio_set_default_sink(data["sink"])
            if data["source"] and data["source"] != self._current_source:
                self.backend.audio_set_default_source(data["source"])
            if self.bt_card and data["bt"] and data["bt"] != self.bt_actual:
                self.backend.bt_set_profile(data["bt"])
        except BackendError as ex:
            self.status(f"Ses ayarları uygulanamadı: {ex}", "error")
            return
        self.reload()
        self.status("Ses ayarları kaydedildi ve uygulandı.", "ok")
        self.toast("Ses ayarları kaydedildi")

    def _media(self, action):
        if not self.media_enabled:
            self.status("Medya modülü kapalı. Önce Bar & Dynamic Island bölümünden Medya'yı açın.", "error")
            return
        try:
            self.backend.media_ctl(action)
            self.status("Medya komutu gönderildi.", "ok")
        except BackendError as ex:
            self.status(f"Medya kontrolü başarısız: {ex}", "error")
