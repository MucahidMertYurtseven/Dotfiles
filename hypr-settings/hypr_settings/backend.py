"""Dış dünyaya yapılan tüm çağrıların tek adaptör katmanı.

Ortam değişkenleriyle yönlendirilebilir: XDG_CONFIG_HOME, HOME, QS_CORE_BIN,
QS_CORE_SOCK, HYPRCTL_BIN, WPCTL_BIN, PACTL_BIN, AWWW_BIN, MEDIA_CTL_BIN,
THEME_JSON_PATH, BATTERY_SYSFS_DIR, AWWW_QUERY. Testler bu yollara stub koyar; gerçek
oturum/cgihazlara hiç dokunulmaz.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import threading
from pathlib import Path

IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp", ".bmp"}
DEFAULT_BAR_MODULES = {
    "workspaces": True,
    "sysmon": True,
    "right_capsule": True,
    "notifications": True,
    "media": True,
    "weather": True,
    "clock": True,
}
PROFILE_NOTE = (
    "local.json (monitör yerleşimi, duvar kağıdı yolu, cihazlar, kampüs servisleri) "
    "ve mutlak/kişisel yollar profillere ve dışa aktarılan .json dosyasına DAHİL EDİLMEZ."
)


class BackendError(Exception):
    pass


class Backend:
    def __init__(self, env=None):
        e = dict(os.environ if env is None else env)
        self.env = e
        self.home = Path(e.get("HOME") or str(Path.home()))
        cfg = e.get("XDG_CONFIG_HOME")
        self.config_home = Path(cfg) if cfg else self.home / ".config"
        self.qs_dir = self.config_home / "qs-core"
        self.theme_json_path = Path(e.get("THEME_JSON_PATH") or "/tmp/qs_theme.json")
        self.battery_dir = Path(e.get("BATTERY_SYSFS_DIR") or "/sys/class/power_supply/BAT0")
        self.favorites_path = self.config_home / "quickshell" / "app_favorites.json"
        self.current_wallpaper_path = Path(e.get("QS_CURRENT_WALLPAPER_PATH") or "/tmp/qs_current_wallpaper.png")
        self.greeter_wallpaper_path = Path(e.get("QS_GREETER_WALLPAPER_PATH") or "/etc/greetd/wallpaper")
        self.crop_state_path = self.config_home / "hypr-settings" / "wallpaper_crops.json"

        def pick(key, default):
            v = e.get(key)
            if v:
                return v
            # Launcher/Quickshell ortamında PATH'te ~/.local/bin olmayabilir;
            # önce PATH, sonra ~/.local/bin, en son çıplak komut adı.
            w = shutil.which(default, path=e.get("PATH"))
            if w:
                return w
            local = self.home / ".local" / "bin" / default
            if local.exists():
                return str(local)
            return default

        self.qs_core_bin = pick("QS_CORE_BIN", "qs-core")
        self.hyprctl_bin = pick("HYPRCTL_BIN", "hyprctl")
        self.wpctl_bin = pick("WPCTL_BIN", "wpctl")
        self.pactl_bin = pick("PACTL_BIN", "pactl")
        self.awww_bin = pick("AWWW_BIN", "awww")
        # AWWW_QUERY: "awww query" için kullanılacak ikili (salt-okunur tespit; mocklanabilir)
        self.awww_query_bin = e.get("AWWW_QUERY") or self.awww_bin
        self.media_ctl_bin = pick("MEDIA_CTL_BIN", "media-ctl")
        self.gsettings_bin = pick("GSETTINGS_BIN", "gsettings")
        rt = e.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        self.qs_sock = Path(e.get("QS_CORE_SOCK") or Path(rt) / "qs-core.sock")

    # -- alt seviye çalıştırma -------------------------------------------------
    def _run(self, argv, timeout=6, check=True):
        try:
            p = subprocess.run(
                argv, capture_output=True, text=True, timeout=timeout,
                env=self.env, stdin=subprocess.DEVNULL,
            )
        except FileNotFoundError as ex:
            raise BackendError(f"komut bulunamadı: {argv[0]}") from ex
        except subprocess.TimeoutExpired as ex:
            raise BackendError(f"zaman aşımı: {' '.join(argv)}") from ex
        if check and p.returncode != 0:
            msg = (p.stderr or p.stdout or "").strip() or f"çıkış kodu {p.returncode}"
            raise BackendError(msg)
        return p

    def _split(self, bin_setting):
        parts = shlex.split(bin_setting)
        if not parts:
            raise BackendError("boş komut yolu")
        return parts

    # -- qs-core ctl (settings / profiller / tema) ----------------------------
    def qs_ctl(self, cmd, args=None):
        argv = self._split(self.qs_core_bin) + ["ctl", cmd] + [str(a) for a in (args or [])]
        p = self._run(argv, timeout=15)
        out = (p.stdout or "").strip()
        if not out:
            return {}
        try:
            return json.loads(out)
        except json.JSONDecodeError as ex:
            raise BackendError(f"qs-core yanıtı JSON değil: {out[:160]}") from ex

    def settings_get(self):
        d = self.qs_ctl("settings_get")
        if not isinstance(d, dict) or "settings" not in d:
            raise BackendError("qs-core settings_get beklenmeyen yanıt")
        return d

    def settings_patch(self, patch):
        return self.qs_ctl("settings_patch", [json.dumps(patch)])

    def local_patch(self, patch):
        return self.qs_ctl("local_patch", [json.dumps(patch)])

    def profile_list(self):
        return self.qs_ctl("profile_list")

    def profile_save(self, name):
        return self.qs_ctl("profile_save", [name])

    def profile_load(self, name):
        return self.qs_ctl("profile_load", [name])

    def profile_rename(self, old, new):
        return self.qs_ctl("profile_rename", [old, new])

    def profile_delete(self, name):
        return self.qs_ctl("profile_delete", [name])

    def profile_export(self, name, path=None):
        args = [name] + ([path] if path else [])
        return self.qs_ctl("profile_export", args)

    def profile_import(self, path, name=None):
        args = [path] + ([name] if name else [])
        return self.qs_ctl("profile_import", args)

    def theme_generate(self, color=None):
        return self.qs_ctl("theme_generate", [color] if color else [])

    # -- hyprctl ---------------------------------------------------------------
    def hyprctl(self, *args, json_out=False, check=False):
        argv = self._split(self.hyprctl_bin)
        if json_out:
            argv += ["-j", *args]
        else:
            argv += list(args)
        p = self._run(argv, timeout=5, check=check)
        if not json_out:
            return (p.stdout or "").strip()
        out = (p.stdout or "").strip()
        if not out:
            return None
        try:
            return json.loads(out)
        except json.JSONDecodeError:
            return None

    def binds(self):
        data = self.hyprctl("binds", json_out=True)
        return data if isinstance(data, list) else []

    def hyprctl_keyword(self, key, value):
        return self.hyprctl("keyword", key, str(value))

    def set_cursor(self, theme, size):
        """Canlı cursor değişimi (hyprctl setcursor); yeni oturum env'i misc.lua'dan gelir."""
        return self.hyprctl("setcursor", str(theme), str(int(size)))

    def reload_hyprland(self):
        """Hyprland yapılandırmasını yeniden yükle (kullanıcı açıkça istediğinde)."""
        argv = self._split(self.hyprctl_bin) + ["reload"]
        p = self._run(argv, timeout=8, check=True)
        return (p.stdout or "").strip()

    def config_errors(self):
        """hyprctl configerrors çıktısındaki gerçek hata satırlarını döndür."""
        try:
            p = self._run(self._split(self.hyprctl_bin) + ["configerrors"], timeout=5, check=False)
        except BackendError:
            return []
        out = (p.stdout or "").strip()
        if not out:
            return []
        lines = []
        for line in out.splitlines():
            t = line.strip()
            if not t:
                continue
            low = t.lower()
            if low in ("no errors", "ok", "nil", "[]"):
                continue
            lines.append(t)
        return lines

    # -- monitör modları / Hz doğrulaması -------------------------------------
    def monitors(self):
        data = self.hyprctl("monitors", json_out=True)
        return data if isinstance(data, list) else []

    def clients(self):
        data = self.hyprctl("clients", json_out=True)
        return data if isinstance(data, list) else []

    @staticmethod
    def parse_mode(mode):
        m = re.match(r"^(\d+)x(\d+)@([\d.]+)", str(mode or ""))
        if not m:
            return None
        return int(m.group(1)), int(m.group(2)), float(m.group(3))

    def _local_external(self):
        try:
            d = json.loads((self.qs_dir / "local.json").read_text())
            return d.get("monitors", {}).get("external", {}) or {}
        except (OSError, json.JSONDecodeError):
            return {}

    def external_monitor(self, output=None):
        ext = self._local_external()
        out = output or ext.get("output") or "HDMI-A-1"
        for m in self.monitors():
            if m.get("name") == out:
                return m
        return None

    def valid_modes_for(self, output):
        """Belirtilen çıkışın availableModes listesini 'WxH@Hz' biçiminde verir."""
        name = str(output or "").strip()
        if not name:
            return []
        target = None
        for m in self.monitors():
            if m.get("name") == name:
                target = m
                break
        if not target:
            return []
        out, seen = [], set()
        for s in target.get("availableModes") or []:
            parsed = self.parse_mode(s)
            if not parsed:
                continue
            w, h, hz = parsed
            label = f"{w}x{h}@{int(hz) if abs(hz - round(hz)) < 0.01 else hz:g}"
            if label not in seen:
                seen.add(label); out.append(label)
        return out

    def valid_external_modes(self, output=None):
        """Harici monitörün kullanılabilir modları."""
        ext = self._local_external()
        out = output or ext.get("output") or "HDMI-A-1"
        return self.valid_modes_for(out)

    def valid_refresh_rates(self, output=None, resolution=None):
        """Seçili çözünürlük için geçerli Hz listesi (yoksa [])."""
        m = self.external_monitor(output)
        if not m:
            return []
        ext = self._local_external()
        if not resolution:
            for key in ("ac_mode", "battery_mode", "mode"):
                parsed = self.parse_mode(ext.get(key))
                if parsed:
                    resolution = (parsed[0], parsed[1]); break
        rates = []
        for s in m.get("availableModes") or []:
            parsed = self.parse_mode(s)
            if not parsed:
                continue
            w, h, hz = parsed
            if resolution and (w, h) != resolution:
                continue
            val = int(round(hz)) if abs(hz - round(hz)) < 0.01 else round(hz, 2)
            if val not in rates:
                rates.append(val)
        return sorted(rates)

    # -- GTK / ikon / cursor / font yazıcı (tek yardımcı) ----------------------
    def _atomic_write_prev(self, path: Path, text: str):
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            try:
                os.fsync(f.fileno())
            except OSError:
                pass
        if path.exists():
            prev_tmp = path.with_name(f".{path.name}.prev.tmp.{os.getpid()}")
            prev_tmp.write_text(path.read_text(errors="replace"), encoding="utf-8")
            os.replace(prev_tmp, path.with_name(path.name + ".prev"))
        os.replace(tmp, path)

    @staticmethod
    def _update_keyval(text: str, updates: dict, header=None, sep="=", quoted=False):
        """Satır bazlı key=value (veya key "value") güncelle; diğer satırları koru."""
        lines = text.splitlines() if text else []
        if header and not any(l.strip() == header for l in lines):
            lines.insert(0, header)
        result = []
        seen = set()
        def fmt(k, v):
            if quoted:
                if str(v).isdigit():
                    return f"{k}{sep}{v}"
                return f'{k}{sep}"{v}"'
            return f"{k}{sep}{v}"
        for line in lines:
            stripped = line.strip()
            matched = False
            for k, v in updates.items():
                if stripped.startswith(k + sep) or (quoted and stripped.startswith(k + " ")):
                    result.append(fmt(k, v))
                    seen.add(k); matched = True; break
            if not matched:
                result.append(line)
        for k, v in updates.items():
            if k not in seen:
                result.append(fmt(k, v))
        return "\n".join(result) + "\n"

    def apply_theme_settings(self, theme: dict):
        """theme.* alanlarını gtk-3.0/4.0 settings.ini, varsa xsettingsd ve
        opsiyonel gsettings'e atomic (+ .prev yedekli) yazar."""
        gt = str(theme.get("gtk_theme") or "")
        icon = str(theme.get("icon_theme") or "")
        cursor = str(theme.get("cursor_theme") or "")
        csize = str(int(theme.get("cursor_size") or 24))
        font = str(theme.get("font_family") or "Inter")
        font_name = f"{font} 10"
        written = []
        ini_updates = {
            "gtk-theme-name": gt,
            "gtk-icon-theme-name": icon,
            "gtk-cursor-theme-name": cursor,
            "gtk-cursor-theme-size": csize,
            "gtk-font-name": font_name,
            # Olay/girdi sesleri kalıcı olarak kapalı kalsın (tema kaydetmek sıfırlamasın).
            "gtk-enable-event-sounds": "0",
            "gtk-enable-input-feedback-sounds": "0",
        }
        for ver in ("gtk-3.0", "gtk-4.0"):
            p = self.config_home / ver / "settings.ini"
            old = p.read_text(errors="replace") if p.exists() else "[Settings]\n"
            # Kullanılmayan 'ocean' ses teması satırını temizle.
            keep_lines = []
            for line in old.splitlines():
                st = line.strip()
                if st.startswith("gtk-sound-theme-name") and "=" in st:
                    if st.split("=", 1)[1].strip().strip('"').lower() == "ocean":
                        continue
                keep_lines.append(line)
            old = "\n".join(keep_lines) + "\n" if keep_lines else "[Settings]\n"
            updates = dict(ini_updates)
            if ver == "gtk-4.0":
                # GTK4 hata zili (ok tuşu sınırı/boş Enter vb.) sesini kapat.
                updates["gtk-error-bell"] = "0"
            new = self._update_keyval(old, updates, header="[Settings]")
            self._atomic_write_prev(p, new)
            written.append(str(p))
        xdg = self.config_home / "xsettingsd" / "xsettingsd.conf"
        if xdg.exists():
            updates = {
                "Net/ThemeName": gt, "Net/IconThemeName": icon,
                "Gtk/CursorThemeName": cursor, "Gtk/CursorThemeSize": csize,
                "Gtk/FontName": font_name,
            }
            self._atomic_write_prev(xdg, self._update_keyval(xdg.read_text(errors="replace"), updates, sep=" ", quoted=True))
            written.append(str(xdg))
        gs = {"called": 0, "errors": []}
        if shutil.which(self.gsettings_bin.split()[0], path=self.env.get("PATH")) or Path(self.gsettings_bin).exists():
            argv = self._split(self.gsettings_bin) + ["set", "org.gnome.desktop.interface"]
            for key, val in (("gtk-theme", gt), ("icon-theme", icon), ("cursor-theme", cursor),
                             ("cursor-size", csize), ("font-name", font_name)):
                try:
                    self._run(argv + [key, val], timeout=4, check=True)
                    gs["called"] += 1
                except BackendError as ex:
                    gs["errors"].append(f"{key}: {ex}")
        return {"files": written, "gsettings": gs}

    # -- pil (salt okunur) -----------------------------------------------------
    def battery_info(self):
        def rd(name, default=""):
            try:
                return (self.battery_dir / name).read_text().strip()
            except OSError:
                return default
        cap = rd("capacity", "?")
        status = rd("status", "?")
        limit = rd("charge_control_end_threshold", "")
        return {
            "capacity": cap,
            "status": status,
            "charge_limit": limit,
            "charge_limit_supported": limit != "",
        }

    # -- ses / medya -----------------------------------------------------------
    def _wp_volume(self, target):
        p = self._run([self.wpctl_bin, "get-volume", target], check=False)
        out = (p.stdout or "").strip()
        vol, muted = 0.0, False
        for tok in out.replace(":", " ").split():
            if tok == "[MUTED]":
                muted = True
            else:
                try:
                    vol = float(tok)
                except ValueError:
                    pass
        return vol, muted

    def _pactl_descriptions(self, what):
        p = self._run([self.pactl_bin, "list", what], check=False)
        result = {}
        name = None
        for line in (p.stdout or "").splitlines():
            s = line.strip()
            if s.startswith("Name:"):
                name = s.split(":", 1)[1].strip()
            elif s.startswith("Description:") and name:
                result[name] = s.split(":", 1)[1].strip()
        return result

    def _pactl_active_profile(self, card):
        if not card:
            return ""
        p = self._run([self.pactl_bin, "list", "cards"], check=False)
        in_card = False
        for line in (p.stdout or "").splitlines():
            s = line.strip()
            if s.startswith("Name:"):
                in_card = s.split(":", 1)[1].strip() == card
            elif in_card and s.startswith("Active Profile:"):
                return s.split(":", 1)[1].strip()
        return ""

    def audio_status(self):
        vol, muted = self._wp_volume("@DEFAULT_AUDIO_SINK@")
        mic_vol, mic_muted = self._wp_volume("@DEFAULT_AUDIO_SOURCE@")
        sinks = self._pactl_list("sinks")
        sources = self._pactl_list("sources")
        sink_desc = self._pactl_descriptions("sinks")
        source_desc = self._pactl_descriptions("sources")
        default_sink = self._run([self.pactl_bin, "get-default-sink"], check=False).stdout.strip()
        default_source = self._run([self.pactl_bin, "get-default-source"], check=False).stdout.strip()
        if not default_sink and sinks:
            default_sink = sinks[0]
        if not default_source and sources:
            default_source = sources[0]
        card = ""
        try:
            cards = self._pactl_list("cards")
            card = next((c for c in cards if c.startswith("bluez_card.")), "")
        except BackendError:
            cards = []
        return {
            "volume": vol, "muted": muted,
            "mic_muted": mic_muted,
            "sinks": sinks, "sources": sources,
            "sink_desc": sink_desc, "source_desc": source_desc,
            "default_sink": default_sink, "default_source": default_source,
            "bt_card": card,
            "bt_profile": self._pactl_active_profile(card),
        }

    def _pactl_list(self, what):
        p = self._run([self.pactl_bin, "list", "short", what], check=True)
        names = []
        for line in (p.stdout or "").splitlines():
            cols = line.split("\t")
            if len(cols) >= 2 and cols[1]:
                names.append(cols[1])
        return names

    def audio_set_volume(self, frac):
        pct = max(0, min(150, round(float(frac) * 100)))
        return self._run([self.wpctl_bin, "set-volume", "@DEFAULT_AUDIO_SINK@", f"{pct}%"])

    def audio_set_mute(self, muted):
        return self._run([self.wpctl_bin, "set-mute", "@DEFAULT_AUDIO_SINK@", "1" if muted else "0"])

    def audio_set_mic_mute(self, muted):
        return self._run([self.wpctl_bin, "set-mute", "@DEFAULT_AUDIO_SOURCE@", "1" if muted else "0"])

    def audio_set_default_sink(self, name):
        return self._run([self.pactl_bin, "set-default-sink", name])

    def audio_set_default_source(self, name):
        return self._run([self.pactl_bin, "set-default-source", name])

    def bt_set_profile(self, mode):
        st = self.audio_status()
        card = st.get("bt_card") or ""
        if not card:
            raise BackendError("Bluetooth ses kartı bulunamadı (bluez_card.*)")
        if mode == "call":
            return self._run([self.pactl_bin, "set-card-profile", card, "headset-head-unit"])
        # music: SBC-XQ varsa o, yoksa a2dp-sink
        p = self._run([self.pactl_bin, "set-card-profile", card, "a2dp-sink-sbc_xq"], check=False)
        if p.returncode != 0:
            p = self._run([self.pactl_bin, "set-card-profile", card, "a2dp-sink"])
        return p

    def media_module_enabled(self):
        try:
            s = json.loads((self.qs_dir / "settings.json").read_text())
            mods = ((s.get("bar") or {}).get("modules") if isinstance(s.get("bar"), dict) else None) or {}
            return mods.get("media", True) is not False
        except (OSError, json.JSONDecodeError, AttributeError):
            return True

    def media_ctl(self, *args):
        if not self.media_module_enabled():
            raise BackendError("Medya modülü kapalı. Önce Bar & Dynamic Island bölümünden Medya'yı açın.")
        return self._run([self.media_ctl_bin, *args])

    # -- duvar kağıdı ----------------------------------------------------------
    def wallpaper_dirs(self):
        dirs = []
        for d in [self.home / "Pictures" / "Wallpapers", Path("/usr/share/wallpapers/hyprland_wallpapers")]:
            if d.is_dir():
                dirs.append(d)
        return dirs

    def wallpapers(self):
        """Duvar kağıdı klasörlerini alt klasörleriyle birlikte tara."""
        out = []
        seen = set()
        for base in self.wallpaper_dirs():
            if not base.is_dir():
                continue
            for root, dirs, files in os.walk(base):
                rel_depth = len(Path(root).relative_to(base).parts)
                if rel_depth >= 4:
                    dirs[:] = []
                else:
                    dirs[:] = sorted(d for d in dirs if not d.startswith("."))
                for name in sorted(files):
                    if name.startswith("."):
                        continue
                    p = Path(root) / name
                    if p.suffix.lower() in IMAGE_EXT:
                        sp = str(p)
                        if sp not in seen:
                            seen.add(sp)
                            out.append(sp)
        return out

    WALLPAPER_MODES = ("crop", "fit", "stretch", "center", "tile")

    def wallpaper_apply(self, path):
        """Geriye uyumluluk: tüm çıkışlara kırp/ortala ile uygula."""
        outs = self.wallpaper_outputs()
        if outs:
            cfg = {"path": path, "mode": "crop", "offset_x": 0, "offset_y": 0}
            return self.apply_wallpapers({o["output"]: dict(cfg) for o in outs})
        self._run([self.awww_bin, "img", "--transition-type", "fade",
                   "--transition-duration", "1.5", path], check=False)
        self.local_patch({"wallpaper": path})
        self._sync_current_wallpaper(path)
        self.theme_generate()

    def _parse_awww_query(self, text):
        outs = []
        for line in (text or "").splitlines():
            line = line.strip()
            if not line:
                continue
            m = re.match(
                r"^(?::\s*)?([^:\s]+):\s*(\d+)x(\d+),\s*scale:\s*([\d.]+)"
                r"(?:.*?currently displaying:\s*(?:image:\s*)?(.*?))?\s*$",
                line,
            )
            if not m:
                continue
            lw, lh = int(m.group(2)), int(m.group(3))
            sc = float(m.group(4) or 1.0) or 1.0
            # awww query mantıksal boyut verir; arayüz ve bileşim fiziksel boyutu kullanır.
            outs.append({
                "output": m.group(1),
                "width": max(1, round(lw * sc)),
                "height": max(1, round(lh * sc)),
                "render_width": lw,
                "render_height": lh,
                "scale": sc,
                "current": (m.group(5) or "").strip(),
            })
        return outs

    def wallpaper_outputs(self):
        """Bağlı çıkışlar: awww query (mantıksal boyut) yoksa hyprctl monitors."""
        try:
            p = self._run(self._split(self.awww_query_bin) + ["query"], timeout=3, check=False)
            if p.returncode == 0:
                outs = self._parse_awww_query(p.stdout)
                if outs:
                    return outs
        except BackendError:
            pass
        try:
            mons = self.monitors()
        except BackendError:
            mons = []
        outs = []
        for m in mons:
            name = str(m.get("name") or "").strip()
            if not name or m.get("disabled"):
                continue
            w = int(m.get("width") or 0)
            h = int(m.get("height") or 0)
            sc = float(m.get("scale") or 1.0) or 1.0
            # hyprctl fiziksel piksel verir; awww'a mantıksal (fiziksel/scale) gider.
            lw = max(1, round(w / sc)) if w > 0 else 0
            lh = max(1, round(h / sc)) if h > 0 else 0
            if w and h and lw and lh:
                outs.append({
                    "output": name, "width": w, "height": h,
                    "render_width": lw, "render_height": lh,
                    "scale": sc, "current": "",
                })
        return outs

    # -- kırpma yakınlaştırması (uygulamaya özel yan dosya) --------------------
    @staticmethod
    def _clamp_zoom(value):
        try:
            z = float(value if value is not None else 1.0)
        except (TypeError, ValueError):
            z = 1.0
        return max(1.0, min(4.0, round(z, 3)))

    def crop_state_load(self):
        try:
            data = json.loads(self.crop_state_path.read_text())
            return data if isinstance(data, dict) else {}
        except (OSError, json.JSONDecodeError):
            return {}

    def _crop_zoom_from(self, state, output, path):
        if not output or not path:
            return 1.0
        ent = state.get(str(output)) if isinstance(state, dict) else None
        if isinstance(ent, dict) and str(ent.get("path") or "") == str(path):
            return self._clamp_zoom(ent.get("zoom", 1.0))
        return 1.0

    def crop_zoom(self, output, path):
        return self._crop_zoom_from(self.crop_state_load(), output, path)

    def crop_state_save(self, updates):
        """updates: {output: (path, zoom)}. zoom=1.0 kaydı siler."""
        state = self.crop_state_load()
        for out, pair in (updates or {}).items():
            try:
                path, zoom = pair
            except Exception:
                continue
            z = self._clamp_zoom(zoom)
            if z <= 1.0001:
                state.pop(str(out), None)
            else:
                state[str(out)] = {"path": str(path), "zoom": z}
        try:
            self.crop_state_path.parent.mkdir(parents=True, exist_ok=True)
            tmp = self.crop_state_path.with_name(
                f".{self.crop_state_path.name}.tmp.{os.getpid()}.{threading.get_ident()}"
            )
            tmp.write_text(json.dumps(state, ensure_ascii=False, indent=2) + "\n")
            os.replace(tmp, self.crop_state_path)
        except OSError:
            pass

    def effective_wallpapers(self):
        """Tüm çıkışlar için etkin duvar kağıdı yapılandırmasını döndür.

        Bağlı çıkışlarda canlı awww görüntüsü önceliklidir: Quickshell duvar
        kağıdı seçicisi yalnızca awww'ye uygular, local.json bayat kalabilir.
        awww bir hypr-settings önbellek çıktısı gösteriyorsa local.json'daki
        kaynak yol/mod/offset değerleri kullanılır. Bağlı olmayan çıkışların
        kayıtlı ayarları korunur.
        """
        local = {}
        try:
            local = json.loads((self.qs_dir / "local.json").read_text())
        except (OSError, json.JSONDecodeError):
            pass
        raw_wps = local.get("wallpapers") if isinstance(local.get("wallpapers"), dict) else {}
        global_wp = str(local.get("wallpaper") or "").strip()
        crop_state = self.crop_state_load()

        def clean(cfg, out=""):
            if not isinstance(cfg, dict):
                cfg = {"path": cfg}
            path = str(cfg.get("path") or "").strip()
            if not path or not Path(path).is_file():
                return None
            mode = cfg.get("mode") if cfg.get("mode") in self.WALLPAPER_MODES else "crop"
            try:
                ox = float(cfg.get("offset_x", 0) or 0)
                oy = float(cfg.get("offset_y", 0) or 0)
            except (TypeError, ValueError):
                ox = oy = 0.0
            zoom = self._crop_zoom_from(crop_state, out, path)
            return {
                "path": path,
                "mode": mode,
                "offset_x": max(-100.0, min(100.0, round(ox, 2))),
                "offset_y": max(-100.0, min(100.0, round(oy, 2))),
                "zoom": zoom,
            }

        try:
            outputs = self.wallpaper_outputs()
        except BackendError:
            outputs = []
        connected = {str(o.get("output") or ""): o for o in outputs if o.get("output")}
        result = {}
        # Önce bağlı olmayan kayıtlı çıkışları koru.
        for out, cfg in raw_wps.items():
            if out in connected:
                continue
            c = clean(cfg, str(out))
            if c:
                result[str(out)] = c

        cache_dir = self.home / ".cache" / "hypr-settings" / "wallpapers"
        try:
            cache_resolved = cache_dir.resolve()
        except OSError:
            cache_resolved = cache_dir

        def from_cache(path):
            try:
                return Path(path).resolve().parent == cache_resolved
            except OSError:
                return False

        for out, o in connected.items():
            current = str(o.get("current") or "").strip()
            local_cfg = clean(raw_wps.get(out), out) if out in raw_wps else None
            chosen = None
            if current and Path(current).is_file() and not from_cache(current):
                # Canlı duvar kağıdı gerçek bir kaynak dosya: onu esas al.
                if local_cfg and local_cfg["path"] == current:
                    chosen = local_cfg
                else:
                    chosen = clean({"path": current}, out)
            elif local_cfg:
                # awww önbellek çıktısı veya sorgu yok: local kaydı geçerli.
                chosen = local_cfg
            elif global_wp:
                chosen = clean({"path": global_wp}, out)
            elif current and Path(current).is_file():
                chosen = clean({"path": current}, out)
            if chosen:
                result[out] = chosen
        return result

    def active_wallpaper(self, output=None):
        """Aktif duvar kağıdını salt-okunur tespit et: local.json → awww query."""
        try:
            d = json.loads((self.qs_dir / "local.json").read_text())
            if output:
                per = (d.get("wallpapers") or {}).get(output) or {}
                if isinstance(per, dict) and str(per.get("path") or "").strip():
                    return str(per["path"]).strip()
            local = str(d.get("wallpaper") or "").strip()
            if local:
                return local
        except (OSError, json.JSONDecodeError):
            pass
        for o in self.wallpaper_outputs():
            if (output is None or o["output"] == output) and o.get("current"):
                return o["current"]
        return ""

    def _render_wallpaper(self, src, tw, th, mode, offset_x, offset_y, output, out_w=None, out_h=None, zoom=1.0):
        """Duvar kağıdını çıkışa tam oturan PNG'ye dönüştür (Pillow; önbellekli)."""
        try:
            from PIL import Image, ImageOps
        except ImportError as ex:
            raise BackendError("python-pillow gerekli (duvar kağıdı kırpma/ölçekleme için)") from ex
        src_path = Path(src)
        if not src_path.is_file():
            raise BackendError(f"duvar kağıdı dosyası bulunamadı: {src}")
        if tw <= 0 or th <= 0:
            raise BackendError("geçersiz ekran boyutu")
        out_w = int(out_w or tw)
        out_h = int(out_h or th)
        if out_w <= 0 or out_h <= 0:
            raise BackendError("geçersiz çıktı boyutu")
        ox = max(-100.0, min(100.0, float(offset_x)))
        oy = max(-100.0, min(100.0, float(offset_y)))
        zoom = self._clamp_zoom(zoom)
        st = src_path.stat()
        key = hashlib.sha1(
            f"{src_path}|{st.st_mtime_ns}|{st.st_size}|{tw}x{th}|{out_w}x{out_h}|{mode}|{ox:.2f}|{oy:.2f}|z{zoom:.3f}|v4".encode()
        ).hexdigest()[:14]
        safe_out = re.sub(r"[^A-Za-z0-9_.-]", "_", str(output))
        cache_dir = self.home / ".cache" / "hypr-settings" / "wallpapers"
        cache_dir.mkdir(parents=True, exist_ok=True)
        out_path = cache_dir / f"{safe_out}-{key}.png"
        if out_path.exists():
            return out_path
        try:
            im = Image.open(src_path)
            im = ImageOps.exif_transpose(im)
            if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
                rgba = im.convert("RGBA")
                bg = Image.new("RGBA", rgba.size, (0, 0, 0, 255))
                im = Image.alpha_composite(bg, rgba).convert("RGB")
            else:
                im = im.convert("RGB")
        except Exception as ex:
            raise BackendError(f"görsel açılamadı: {ex}") from ex
        sw, sh = im.size
        if sw < 1 or sh < 1:
            raise BackendError("boş görsel")
        resample = getattr(Image, "Resampling", Image).LANCZOS
        avg = im.resize((1, 1), getattr(Image, "Resampling", Image).BILINEAR).getpixel((0, 0))
        if mode == "crop":
            s = max(tw / sw, th / sh) * zoom
            nw, nh = max(tw, round(sw * s)), max(th, round(sh * s))
            rs = im.resize((nw, nh), resample)
            ex, ey = nw - tw, nh - th
            x0 = round(ex * (100.0 - ox) / 200.0)
            y0 = round(ey * (100.0 - oy) / 200.0)
            canvas = rs.crop((x0, y0, x0 + tw, y0 + th))
        elif mode == "fit":
            s = min(tw / sw, th / sh)
            nw, nh = max(1, round(sw * s)), max(1, round(sh * s))
            rs = im.resize((nw, nh), resample)
            canvas = Image.new("RGB", (tw, th), avg)
            px = round((tw - nw) / 2.0 + (tw - nw) / 2.0 * ox / 100.0)
            py = round((th - nh) / 2.0 + (th - nh) / 2.0 * oy / 100.0)
            canvas.paste(rs, (px, py))
        elif mode == "stretch":
            canvas = im.resize((tw, th), resample)
        elif mode == "center":
            # Orijinal boyut: büyükse kırp/ kaydır, küçükse ortala/ kaydır.
            if sw > tw:
                x0 = round((sw - tw) * (100.0 - ox) / 200.0)
                crop_w = tw
            else:
                x0, crop_w = 0, sw
            if sh > th:
                y0 = round((sh - th) * (100.0 - oy) / 200.0)
                crop_h = th
            else:
                y0, crop_h = 0, sh
            sub = im.crop((x0, y0, x0 + crop_w, y0 + crop_h))
            canvas = Image.new("RGB", (tw, th), avg)
            px = round((tw - sw) / 2.0 + (tw - sw) / 2.0 * ox / 100.0) if sw < tw else 0
            py = round((th - sh) / 2.0 + (th - sh) / 2.0 * oy / 100.0) if sh < th else 0
            canvas.paste(sub, (px, py))
        elif mode == "tile":
            canvas = Image.new("RGB", (tw, th), avg)
            start_x = round(ox / 100.0 * sw) - sw
            start_y = round(oy / 100.0 * sh) - sh
            y = start_y
            while y < th:
                x = start_x
                while x < tw:
                    canvas.paste(im, (x, y))
                    x += sw
                y += sh
        else:
            raise BackendError(f"geçersiz duvar kağıdı modu: {mode}")
        if (out_w, out_h) != (tw, th):
            canvas = canvas.resize((out_w, out_h), resample)
        tmp = out_path.with_name(f".{out_path.name}.tmp.{os.getpid()}")
        canvas.save(tmp, format="PNG")
        os.replace(tmp, out_path)
        # Aynı çıkış için eski önbellekleri sınırlı tut (en yeni 6).
        try:
            olds = sorted(cache_dir.glob(f"{safe_out}-*.png"), key=lambda q: q.stat().st_mtime, reverse=True)
            for old_file in olds[6:]:
                old_file.unlink(missing_ok=True)
        except OSError:
            pass
        return out_path

    def wallpaper_preview(self, src, tw, th, mode, ox, oy, tag="preview", zoom=1.0):
        """Düşük çözünürlüklü çıktı önizlemesi (kırp dışı modlar için)."""
        if not str(src or "").strip() or not Path(src).is_file():
            raise BackendError("duvar kağıdı bulunamadı")
        safe = re.sub(r"[^A-Za-z0-9_.-]", "_", str(tag))
        tw = int(tw or 0)
        th = int(th or 0)
        if tw <= 0 or th <= 0:
            raise BackendError("geçersiz ekran boyutu")
        # Önizleme yalnızca kartta gösterilecek; tam çözünürlükte render etme.
        if tw > 640:
            pth = max(1, int(round(th * 640.0 / tw)))
            ptw = 640
        elif th > 400:
            ptw = max(1, int(round(tw * 400.0 / th)))
            pth = 400
        else:
            ptw, pth = tw, th
        rendered = self._render_wallpaper(src, ptw, pth, mode, ox, oy, f"prev-{safe}", zoom=zoom)
        thumb = rendered.with_name(rendered.stem + ".thumb.png")
        if not thumb.exists() or thumb.stat().st_mtime < rendered.stat().st_mtime:
            try:
                from PIL import Image
            except ImportError as ex:
                raise BackendError("python-pillow gerekli") from ex
            im = Image.open(rendered)
            im.thumbnail((560, 320))
            tmp = thumb.with_name(f".{thumb.name}.tmp.{os.getpid()}")
            im.save(tmp, format="PNG")
            os.replace(tmp, thumb)
        return thumb

    def wallpaper_thumb(self, src, w=180, h=112):
        """Kart/önizleme listeleri için hızlı, önbellekli kapak kırpma minyatürü."""
        src_path = Path(str(src or ""))
        if not src_path.is_file():
            raise BackendError("duvar kağıdı bulunamadı")
        try:
            st = src_path.stat()
            key = hashlib.sha1(
                f"{src_path}|{st.st_mtime_ns}|{st.st_size}|{int(w)}x{int(h)}|cover-v1".encode()
            ).hexdigest()[:16]
            cache_dir = self.home / ".cache" / "hypr-settings" / "thumbs"
            cache_dir.mkdir(parents=True, exist_ok=True)
            out = cache_dir / f"{key}.png"
            if out.exists():
                return out
            try:
                from PIL import Image, ImageOps
            except ImportError as ex:
                raise BackendError("python-pillow gerekli") from ex
            im = Image.open(src_path)
            im = ImageOps.exif_transpose(im)
            if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
                rgba = im.convert("RGBA")
                bg = Image.new("RGBA", rgba.size, (0, 0, 0, 255))
                im = Image.alpha_composite(bg, rgba).convert("RGB")
            else:
                im = im.convert("RGB")
            im = ImageOps.fit(im, (max(16, int(w) * 2), max(16, int(h) * 2)),
                              method=getattr(Image, "Resampling", Image).LANCZOS)
            tmp = out.with_name(f".{out.name}.tmp.{os.getpid()}.{threading.get_ident()}")
            im.save(tmp, format="PNG")
            os.replace(tmp, out)
            return out
        except BackendError:
            raise
        except Exception as ex:
            raise BackendError(f"minyatür oluşturulamadı: {ex}") from ex

    def apply_wallpapers(self, configs):
        """configs: {output: {path, mode, offset_x, offset_y}}.
        Her çıkış için görüntüyü hazırlar, `awww img -o <out> --resize no` ile
        uygular, local.json wallpapers kaydını günceller ve temayı tazeler."""
        outputs = {o["output"]: o for o in self.wallpaper_outputs()}
        if not outputs:
            raise BackendError("bağlı monitör bulunamadı")
        normalized, targets = {}, []
        crop_updates = {}
        for out, cfg in configs.items():
            if out not in outputs:
                raise BackendError(f"monitör bağlı değil: {out}")
            path = str(cfg.get("path") or "").strip()
            if not path or not Path(path).is_file():
                raise BackendError(f"duvar kağıdı dosyası bulunamadı: {path}")
            mode = str(cfg.get("mode") or "crop")
            if mode not in self.WALLPAPER_MODES:
                raise BackendError(f"geçersiz mod: {mode}")
            ox = max(-100.0, min(100.0, float(cfg.get("offset_x") or 0)))
            oy = max(-100.0, min(100.0, float(cfg.get("offset_y") or 0)))
            zoom = self._clamp_zoom(cfg.get("zoom", 1.0))
            o = outputs[out]
            # awww --resize no görüntüyü fiziksel 1:1 piksel basar; bu yüzden
            # bileşim ve çıktı fiziksel çözünürlükte (ör. 1920x1200) olmalı.
            rendered = self._render_wallpaper(
                path, int(o["width"]), int(o["height"]), mode, ox, oy, out, zoom=zoom
            )
            normalized[out] = {"path": path, "mode": mode,
                               "offset_x": round(ox, 2), "offset_y": round(oy, 2)}
            crop_updates[out] = (path, zoom)
            targets.append((out, rendered, path))
        # Quickshell barındaki duvar kağıdı değişimiyle aynı sakin fade (1.5 sn).
        transition = ["--transition-type", "fade", "--transition-duration", "1.5"]
        for out, rendered, _path in targets:
            self._run(
                self._split(self.awww_bin) + ["img", "-o", out, "--resize", "no", *transition, str(rendered)],
                timeout=15, check=True,
            )
        patch = {"wallpapers": normalized}
        if targets:
            patch["wallpaper"] = targets[-1][2]
        self.local_patch(patch)
        if crop_updates:
            self.crop_state_save(crop_updates)
        if targets:
            self._sync_current_wallpaper(targets[0][2])
        self.theme_generate()
        return normalized

    def _sync_current_wallpaper(self, path):
        """Kilit ekranı/greeter için /tmp/qs_current_wallpaper.png + greetd kopyası."""
        try:
            src = Path(str(path or ""))
            if not src.is_file():
                return
            data = src.read_bytes()
            # qs-core ile aynı sözleşme: güncel duvar kağıdının PNG kopyası.
            dest = self.current_wallpaper_path
            try:
                dest.parent.mkdir(parents=True, exist_ok=True)
                tmp = dest.with_name(f".{dest.name}.tmp.{os.getpid()}.{threading.get_ident()}")
                tmp.write_bytes(data)
                os.replace(tmp, dest)
            except OSError:
                pass
            gdest = self.greeter_wallpaper_path
            if gdest.exists():
                try:
                    gtmp = Path("/tmp/qs_greeter_wallpaper.tmp")
                    gtmp.write_bytes(data)
                    gtmp.replace(gdest)
                    os.chmod(gdest, 0o644)
                except OSError:
                    pass
        except Exception:
            pass

    # -- görünüm profilleri (yalnızca görsel anlık görüntü; JSON arayüzü yok) ---
    VISUAL_THEME_KEYS = ("active_border", "font_family", "gtk_theme", "icon_theme", "cursor_theme", "cursor_size")

    def visual_profile_dir(self):
        return self.config_home / "hypr-settings" / "profiles"

    @staticmethod
    def _valid_profile_name(name):
        import re as _re
        return bool(_re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$", name or "")) and ".." not in name

    def visual_profile_path(self, name):
        if not self._valid_profile_name(name):
            raise BackendError("geçersiz profil adı")
        return self.visual_profile_dir() / f"{name}.json"

    def visual_profiles(self):
        d = self.visual_profile_dir()
        if not d.is_dir():
            return []
        return sorted(p.stem for p in d.glob("*.json") if self._valid_profile_name(p.stem))

    def visual_profile_read(self, name):
        p = self.visual_profile_path(name)
        if not p.is_file():
            raise BackendError(f"profil yok: {name}")
        try:
            data = json.loads(p.read_text())
        except json.JSONDecodeError as ex:
            raise BackendError(f"profil bozuk: {ex}") from ex
        if not isinstance(data, dict):
            raise BackendError("profil biçimi geçersiz")
        return data

    def visual_snapshot(self):
        """Yalnızca görünüşsel alanlar: tema, pencere çerçevesi, bar modülleri, duvar kağıtları."""
        st = self.settings_get()
        settings = st.get("settings") or {}
        local = st.get("local") or {}
        theme = settings.get("theme") or {}
        bar = settings.get("bar") or {}
        modules = dict(bar.get("modules") or {})
        for key, default in DEFAULT_BAR_MODULES.items():
            modules.setdefault(key, default)
        effective = self.effective_wallpapers()
        legacy = str(local.get("wallpaper") or "").strip()
        if not legacy and effective:
            legacy = next(iter(effective.values()), {}).get("path", "")
        return {
            "version": 1,
            "theme": {k: theme.get(k) for k in self.VISUAL_THEME_KEYS if k in theme},
            "window": dict(settings.get("window") or {}),
            "bar": {"modules": modules},
            "wallpapers": effective,
            "wallpaper": legacy,
        }

    def visual_profile_save(self, name):
        if not self._valid_profile_name(name):
            raise BackendError("profil adı harf/rakamla başlamalı; boşluk ve / kullanılamaz")
        data = self.visual_snapshot()
        p = self.visual_profile_path(name)
        self._atomic_write_prev(p, json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        return name

    def visual_profile_write(self, name, data):
        """Mevcut profilin görünüm anlık görüntüsünü yerinde güncelle."""
        if not self._valid_profile_name(name):
            raise BackendError("profil adı geçersiz")
        if not isinstance(data, dict):
            raise BackendError("profil verisi nesne olmalı")
        p = self.visual_profile_path(name)
        if not p.exists():
            raise BackendError(f"profil yok: {name}")
        self._atomic_write_prev(p, json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        return name

    def visual_profile_delete(self, name):
        p = self.visual_profile_path(name)
        if p.exists():
            p.unlink()
        return self.visual_profiles()

    def visual_profile_rename(self, old, new):
        if not self._valid_profile_name(new):
            raise BackendError("yeni profil adı geçersiz")
        src = self.visual_profile_path(old)
        dst = self.visual_profile_path(new)
        if not src.exists():
            raise BackendError(f"profil yok: {old}")
        if dst.exists():
            raise BackendError(f"bu ad zaten var: {new}")
        os.replace(src, dst)
        return new

    def visual_profile_load(self, name):
        data = self.visual_profile_read(name)
        theme = data.get("theme") if isinstance(data.get("theme"), dict) else {}
        window = data.get("window") if isinstance(data.get("window"), dict) else {}
        raw_modules = ((data.get("bar") or {}).get("modules")
                       if isinstance(data.get("bar"), dict) else None)
        modules = None
        if isinstance(raw_modules, dict):
            modules = {
                key: bool(raw_modules.get(key, default))
                for key, default in DEFAULT_BAR_MODULES.items()
            }
            for key, val in raw_modules.items():
                if key not in modules and isinstance(val, bool):
                    modules[key] = val

        old_theme = {}
        old_window = {}
        try:
            cur = self.settings_get()
            cur_settings = cur.get("settings") or {}
            old_theme = cur_settings.get("theme") or {}
            old_window = cur_settings.get("window") or {}
        except BackendError:
            pass

        # 1) ayarlar (tema + pencere + bar modülleri)
        patch = {}
        if theme:
            patch["theme"] = {k: theme[k] for k in self.VISUAL_THEME_KEYS if k in theme}
        if window:
            patch["window"] = window
        if modules is not None:
            patch["bar"] = {"modules": modules}
        if patch:
            self.settings_patch(patch)

        # 2) duvar kağıtları: profili TÜM bağlı çıkışlara uygula.
        wps = data.get("wallpapers") if isinstance(data.get("wallpapers"), dict) else {}
        outputs = {o["output"]: o for o in self.wallpaper_outputs()}
        profile_cfgs = {}
        for out, cfg in wps.items():
            if not isinstance(cfg, dict):
                continue
            path = str(cfg.get("path") or "").strip()
            if path and Path(path).is_file():
                mode = cfg.get("mode") if cfg.get("mode") in self.WALLPAPER_MODES else "crop"
                profile_cfgs[str(out)] = {
                    "path": path, "mode": mode,
                    "offset_x": cfg.get("offset_x", 0), "offset_y": cfg.get("offset_y", 0),
                    "zoom": self._clamp_zoom(cfg.get("zoom", 1.0)),
                }
        legacy = str(data.get("wallpaper") or "").strip()
        fallback_cfg = None
        if "eDP-1" in profile_cfgs:
            fallback_cfg = dict(profile_cfgs["eDP-1"])
        elif profile_cfgs:
            fallback_cfg = dict(next(iter(profile_cfgs.values())))
        elif legacy and Path(legacy).is_file():
            fallback_cfg = {"path": legacy, "mode": "crop", "offset_x": 0, "offset_y": 0, "zoom": 1.0}
        targets = {}
        for out in outputs:
            if out in profile_cfgs:
                targets[out] = dict(profile_cfgs[out])
            elif fallback_cfg:
                targets[out] = {
                    "path": fallback_cfg["path"], "mode": "crop",
                    "offset_x": 0, "offset_y": 0,
                    "zoom": self._clamp_zoom(fallback_cfg.get("zoom", 1.0)),
                }
        # Profil yükleme/güncelleme her zaman tüm bağlı çıkışlara yeniden uygulanır.
        # Yalnız dosya yoluna bakıp aynıysa atlamak, manuel değiştirilmiş kırpma/
        # offset/zoom (özellikle ikinci ekran) yüzünden bozuk görüntü bırakıyordu.
        wallpapers_applied = False
        if targets:
            self.apply_wallpapers(targets)
            wallpapers_applied = True
        elif legacy and Path(legacy).is_file():
            self.wallpaper_apply(legacy)
            wallpapers_applied = True

        # 3) GTK/ikon/cursor/font + tema paleti (yalnızca değişen alanlar)
        theme_changed = bool(theme) and any(old_theme.get(k) != v for k, v in theme.items())
        if theme_changed:
            try:
                self.apply_theme_settings(theme)
            except BackendError:
                pass
            try:
                self.set_cursor(theme.get("cursor_theme", "default"), theme.get("cursor_size", 24))
            except BackendError:
                pass
        if not wallpapers_applied:
            try:
                self.theme_generate()
            except BackendError:
                pass
        window_changed = bool(window) and any(old_window.get(k) != v for k, v in window.items())
        border_changed = bool(theme) and old_theme.get("active_border") != theme.get("active_border")
        if window_changed or border_changed:
            try:
                self.reload_hyprland()
            except BackendError:
                pass
        return data

    # -- masaüstü uygulamaları (favori seçici) ---------------------------------
    def desktop_apps(self):
        """Freedesktop .desktop girdilerini tara: ad, ikon, açıklama, dosya kimliği."""
        data_home = self.env.get("XDG_DATA_HOME") or str(self.home / ".local" / "share")
        dirs = []
        for p in (
            Path(data_home) / "applications",
            self.home / ".local/share/flatpak/exports/share/applications",
            Path("/var/lib/flatpak/exports/share/applications"),
            Path("/usr/local/share/applications"),
            Path("/usr/share/applications"),
        ):
            sp = str(p)
            if sp not in dirs:
                dirs.append(sp)
        files = {}
        for d in dirs:
            dp = Path(d)
            if not dp.is_dir():
                continue
            try:
                for entry in sorted(dp.iterdir()):
                    if entry.is_file() and entry.name.endswith(".desktop"):
                        files[entry.name] = entry
            except OSError:
                continue
        out = []
        for fname, path in files.items():
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            in_entry = False
            name = exec_line = icon = comment = None
            no_display = hidden = False
            for raw in text.splitlines():
                line = raw.rstrip()
                if line.startswith("["):
                    if in_entry:
                        break
                    in_entry = line == "[Desktop Entry]"
                    continue
                if not in_entry or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                if key == "Name" and name is None:
                    name = value
                elif key == "Exec":
                    exec_line = value
                elif key == "Icon":
                    icon = value
                elif key == "Comment":
                    comment = value
                elif key == "NoDisplay":
                    no_display = value.strip().lower() == "true"
                elif key == "Hidden":
                    hidden = value.strip().lower() == "true"
            if no_display or hidden or not name or not exec_line:
                continue
            lowfile = fname.lower()
            if "trash" in lowfile or "screensaver" in lowfile:
                continue
            if name.strip().lower() in ("uuctl", "xgps", "xgpsspeed", "lstopo"):
                continue
            out.append({
                "file": fname,
                "name": name.strip(),
                "icon": (icon or "").strip(),
                "comment": (comment or "").strip(),
                "exec": exec_line.strip(),
            })
        out.sort(key=lambda a: a["name"].casefold())
        return out

    # -- kurulu tema / ikon / imleç adları ------------------------------------
    @staticmethod
    def _theme_scan(bases, predicate):
        names = set()
        for base in bases:
            try:
                if not base.is_dir():
                    continue
                for entry in base.iterdir():
                    if not entry.is_dir() or entry.name.startswith("."):
                        continue
                    try:
                        if predicate(entry):
                            names.add(entry.name)
                    except OSError:
                        continue
            except OSError:
                continue
        return sorted(names, key=str.casefold)

    def _theme_bases(self, kind):
        local_share = self.home / ".local" / "share"
        if kind == "gtk":
            return [
                self.home / ".themes",
                local_share / "themes",
                Path("/usr/local/share/themes"),
                Path("/usr/share/themes"),
            ]
        bases = [
            self.home / ".icons",
            local_share / "icons",
            Path("/usr/local/share/icons"),
            Path("/usr/share/icons"),
        ]
        if kind == "cursor":
            extra = (self.env.get("XCURSOR_PATH") or "").split(":")
            for raw in extra:
                if raw.strip():
                    bases.append(Path(raw.strip()).expanduser())
        return bases

    @staticmethod
    def _is_gtk_theme(d):
        return any((d / sub).is_dir() for sub in ("gtk-3.0", "gtk-4.0", "gtk-2.0"))

    @staticmethod
    def _is_icon_theme(d):
        if d.name.lower() in ("hicolor", "default"):
            return False
        if not (d / "index.theme").is_file():
            return False
        icon_dirs = {
            "actions", "animations", "apps", "categories", "devices", "emblems",
            "emotes", "intl", "mimetypes", "notifications", "panel", "places",
            "preferences", "status", "ui", "scalable", "symbolic",
        }
        size_re = re.compile(r"^\d+x\d+(?:@\d+x?)?$")
        try:
            for child in d.iterdir():
                if not child.is_dir():
                    continue
                n = child.name
                if n in ("cursors", "hyprcursors"):
                    continue
                if n in icon_dirs or size_re.match(n) or n.startswith("scalable"):
                    return True
        except OSError:
            return False
        return False

    @staticmethod
    def _is_cursor_theme(d):
        cur = d / "cursors"
        try:
            if not cur.is_dir():
                return False
            next(cur.iterdir(), None)
            return True
        except OSError:
            return False

    def gtk_themes(self):
        return self._theme_scan(self._theme_bases("gtk"), self._is_gtk_theme)

    def icon_themes(self):
        return self._theme_scan(self._theme_bases("icon"), self._is_icon_theme)

    def cursor_themes(self):
        return self._theme_scan(self._theme_bases("cursor"), self._is_cursor_theme)

    def font_families(self):
        """fontconfig'deki kurulu yazı tipi aileleri (ilk tercih adıyla)."""
        fc = shutil.which("fc-list", path=self.env.get("PATH"))
        if not fc:
            return []
        try:
            p = self._run([fc, ":", "family"], timeout=6, check=False)
        except BackendError:
            return []
        names = set()
        for line in (p.stdout or "").splitlines():
            for part in line.split(","):
                s = part.strip()
                if s and not s.startswith("."):
                    names.add(s)
                    break
        return sorted(names, key=str.casefold)

    def theme_watch_dirs(self):
        """Tema/ikon/imleç/yazı tipi paket klasörleri (otomatik liste yenileme)."""
        dirs = []
        seen = set()
        for kind in ("gtk", "icon", "cursor"):
            for base in self._theme_bases(kind):
                key = str(base)
                if key not in seen and base.is_dir():
                    seen.add(key)
                    dirs.append(base)
        for base in (
            self.home / ".fonts",
            self.home / ".local" / "share" / "fonts",
            Path("/usr/local/share/fonts"),
            Path("/usr/share/fonts"),
        ):
            key = str(base)
            if key not in seen and base.is_dir():
                seen.add(key)
                dirs.append(base)
        return dirs

    # -- app_favorites.json ----------------------------------------------------
    def favorites_get(self):
        try:
            data = json.loads(self.favorites_path.read_text())
            if isinstance(data, list):
                return [str(x) for x in data]
        except (OSError, json.JSONDecodeError):
            pass
        return []

    def favorites_set(self, items):
        self.favorites_path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.favorites_path.with_name(f".{self.favorites_path.name}.tmp.{os.getpid()}")
        tmp.write_text(json.dumps(items, indent=2) + "\n")
        os.replace(tmp, self.favorites_path)
        return items
