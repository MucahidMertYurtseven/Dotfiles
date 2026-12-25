#!/usr/bin/env python3
"""Kilitli popup davranışı denetimi (AGENTS.md §1C / git etiketi `popup-kilit`).

Popup animasyonları (ada morph, Kontrol Merkezi kapsülü, genel popup penceresi)
ve dış tıklamayla kapatma zinciri (qs-core evdev+geometry -> shell.qml) için
kritik kod parçalarının yerinde durduğunu doğrular. Kod DEĞİŞTİRMEZ.

Kullanım: python3 ~/dotfiles/docs/check_popup_lock.py
Çıkış kodu: 0 = tüm kontroller geçti, 1 = en az bir kilit ihlali var.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
QS = "quickshell/.config/quickshell"
QS_CORE = "qs-core/src/modules"

FILES = {
    "shell": f"{QS}/shell.qml",
    "island": f"{QS}/bar/DynamicIsland.qml",
    "cc": f"{QS}/popups/ControlCenterPopup.qml",
    "appstate": f"{QS}/services/AppState.qml",
    "geometry": f"{QS_CORE}/geometry.rs",
    "input": f"{QS_CORE}/input.rs",
}

failures: list[str] = []
checks = 0


def collapse(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def load(key: str) -> str:
    path = ROOT / FILES[key]
    if not path.is_file():
        failures.append(f"[{key}] dosya yok: {path}")
        return ""
    return path.read_text(encoding="utf-8")


def expect(key: str, label: str, needle: str, *, raw: str = "") -> None:
    """needle, boşluklar tek boşluğa indirgenmiş ham içerikte geçmeli."""
    global checks
    checks += 1
    if collapse(needle) not in collapse(raw):
        failures.append(f"[{key}] eksik/bozulmuş: {label}")


def main() -> int:
    global checks
    text = {k: load(k) for k in FILES}

    # ------------------------------------------------------------
    # 1) Ada içi morph animasyonu (DynamicIsland.qml)
    # ------------------------------------------------------------
    isl = text["island"]
    for prop in ("width", "height", "cornerRadius", "anchorShift"):
        expect(
            "island",
            f"Behavior on {prop}: 400 ms OutBack overshoot 0.92",
            f"""Behavior on {prop} {{
                NumberAnimation {{
                    duration: 400
                    easing.type: Easing.OutBack
                    easing.overshoot: 0.92
                }}
            }}""",
            raw=isl,
        )
    expect(
        "island",
        "içerik gecikmesi 200 ms (contentDelay)",
        """id: contentDelay
           interval: 200
           repeat: false
           onTriggered: root._contentVisible = true""",
        raw=isl,
    )
    expect(
        "island",
        "expandedHost opacity 200 ms",
        """opacity: root._contentVisible ? 1 : 0
           Behavior on opacity { NumberAnimation { duration: 200 } }""",
        raw=isl,
    )
    expect(
        "island",
        "Keys.onEscapePressed -> closeRequested (expanded)",
        """Keys.onEscapePressed: (event) => {
            if (root.expanded) {
                root.closeRequested()
                event.accepted = true
            }
        }""",
        raw=isl,
    )
    expect("island", "ortak closeHandle", "id: closeHandle", raw=isl)
    expect("island", "closeHandle tıklaması", "onClicked: root.closeRequested()", raw=isl)

    # ------------------------------------------------------------
    # 2) Kontrol Merkezi kapsül animasyonu (ControlCenterPopup.qml)
    # ------------------------------------------------------------
    cc = text["cc"]
    expect(
        "cc",
        "capsule başlangıç durumu (scale 0.82, y -8)",
        """transformOrigin: Item.TopRight
           scale: 0.82
           opacity: 1
           y: -8""",
        raw=cc,
    )
    expect(
        "cc",
        "capsule Behavior on height: 400 ms OutBack overshoot 1.4",
        """Behavior on height {
            NumberAnimation {
                duration: 400
                easing.type: Easing.OutBack
                easing.overshoot: 1.4
            }
        }""",
        raw=cc,
    )
    expect(
        "cc",
        "capsuleOpenAnim: scale 0.82->1 ve y -8->0, 400 ms OutBack 1.4",
        """id: capsuleOpenAnim
           NumberAnimation {
               target: capsule
               property: "scale"
               from: 0.82
               to: 1
               duration: 400
               easing.type: Easing.OutBack
               easing.overshoot: 1.4
           }
           NumberAnimation {
               target: capsule
               property: "y"
               from: -8
               to: 0
               duration: 400
               easing.type: Easing.OutBack
               easing.overshoot: 1.4
           }""",
        raw=cc,
    )
    expect(
        "cc",
        "contentOpenAnim: 60 ms bekleme + 180 ms OutCubic fade",
        """id: contentOpenAnim
           PauseAnimation { duration: 60 }
           NumberAnimation {
               target: pageClip
               property: "opacity"
               from: 0
               to: 1
               duration: 180
               easing.type: Easing.OutCubic
           }""",
        raw=cc,
    )
    expect(
        "cc",
        "capsuleCloseAnim: scale 1->0.88, opacity 1->0, 160 ms InCubic",
        """id: capsuleCloseAnim
           NumberAnimation {
               target: capsule
               property: "scale"
               from: 1
               to: 0.88
               duration: 160
               easing.type: Easing.InCubic
           }
           NumberAnimation {
               target: capsule
               property: "opacity"
               from: 1
               to: 0
               duration: 160
               easing.type: Easing.InCubic
           }""",
        raw=cc,
    )
    expect(
        "cc",
        "_animateOpen başlangıç durumunu sıfırlayıp iki animasyonu başlatır",
        """capsule.scale = 0.82
           capsule.y = -8
           capsule.opacity = 1
           pageClip.opacity = 0
           capsuleOpenAnim.start()
           contentOpenAnim.start()""",
        raw=cc,
    )
    expect(
        "cc",
        "_animateClose yalnız kapanış animasyonunu çalıştırır",
        """capsuleOpenAnim.stop()
           contentOpenAnim.stop()
           capsuleCloseAnim.start()""",
        raw=cc,
    )
    expect(
        "cc",
        "onVisibleChanged -> _animateOpen / _animateClose",
        """_maybeScan()
           _animateOpen()
       } else {
           _cancelWifiPassword()
           armedAction = ""
           AppState.controlCenterKeyboard = false
           _maybeScan()
           _animateClose()
       }""",
        raw=cc,
    )
    expect(
        "cc",
        "closePanel activePopup'ı temizler",
        """function closePanel() {
            armedAction = ""
            AppState.controlCenterKeyboard = false
            AppState.activePopup = ""
        }""",
        raw=cc,
    )

    # ------------------------------------------------------------
    # 3) Genel popup penceresi + dış tıklama kapatma (shell.qml)
    # ------------------------------------------------------------
    sh = text["shell"]
    expect("shell", "ada maskesi: Region { item: island }", "mask: Region { item: island }", raw=sh)
    checks += 1
    if re.search(r"^\s*HyprlandFocusGrab\s*\{", sh, re.MULTILINE):
        failures.append("[shell] yasak: HyprlandFocusGrab kullanılmış")

    expect("shell", "ada penceresi 1400x640 üst sınırı", "_maxW: Math.min(1400, modelData.width - 2)", raw=sh)
    expect("shell", "ada penceresi yükseklik sınırı", "_maxH: Math.min(640, modelData.height - 16)", raw=sh)
    expect("shell", "ada margins.top: -44", "margins.top: -44", raw=sh)
    expect("shell", "ada exclusiveZone: 0", "exclusiveZone: 0", raw=sh)
    expect("shell", "ada ExclusionMode.Ignore", "exclusionMode: ExclusionMode.Ignore", raw=sh)
    expect("shell", "ada namespace", 'WlrLayershell.namespace: "quickshell:island"', raw=sh)
    expect("shell", "ada Overlay katmanı", "WlrLayershell.layer: WlrLayer.Overlay", raw=sh)
    expect("shell", "popup namespace", 'WlrLayershell.namespace: "quickshell:popup"', raw=sh)
    expect(
        "shell",
        "ada keyboardFocus: Exclusive yüzler + OnDemand + kapalıyken None",
        """if (!island.expanded) return WlrKeyboardFocus.None
           // Yazı gereken yüzler klavyeyi alır; diğer açık yüzler
           // Esc gibi tuşları alabilmek için OnDemand kullanır.
           if (island.activeName === "launcher" || island.activeName === "calendar"
                   || island.activeName === "wallpaper" || island.activeName === "clipboard")
               return WlrKeyboardFocus.Exclusive
           return WlrKeyboardFocus.OnDemand""",
        raw=sh,
    )
    expect(
        "shell",
        "ada Shortcut Escape (calendarAddOpen iken kapalı)",
        """sequence: "Escape"
           enabled: island.expanded && !(island.calendarAddOpen)
           onActivated: root.closeActivePopup()""",
        raw=sh,
    )
    expect(
        "shell",
        "popupWindow Shortcut Escape",
        """sequence: "Escape"
           enabled: popupWindow.visible
           onActivated: root.closeActivePopup()""",
        raw=sh,
    )
    expect(
        "shell",
        "popupItem açılış/kapanış varsayılan durumu",
        """opacity: AppState.activePopup !== "" ? 1 : 0
           scale: AppState.activePopup !== "" ? 1 : 0.88
           transformOrigin: Item.Top""",
        raw=sh,
    )
    expect(
        "shell",
        "popupOpenAnim: scale 0.92->1 280 ms OutBack 1.15 + opacity 0->1 170 ms OutCubic",
        """id: popupOpenAnim
           running: false
           NumberAnimation {
               target: popupItem
               property: "scale"
               from: 0.92
               to: 1
               duration: 280
               easing.type: Easing.OutBack
               easing.overshoot: 1.15
           }
           NumberAnimation {
               target: popupItem
               property: "opacity"
               from: 0
               to: 1
               duration: 170
               easing.type: Easing.OutCubic
           }""",
        raw=sh,
    )
    expect(
        "shell",
        "popupCloseAnim: scale 1->0.96 140 ms InCubic + opacity 1->0 120 ms",
        """id: popupCloseAnim
           running: false
           NumberAnimation {
               target: popupItem
               property: "scale"
               from: 1
               to: 0.96
               duration: 140
               easing.type: Easing.InCubic
           }
           NumberAnimation {
               target: popupItem
               property: "opacity"
               from: 1
               to: 0
               duration: 120
           }""",
        raw=sh,
    )
    expect(
        "shell",
        "controlcenter kendi animasyonlarını kullanır (genel animasyonlar devre dışı)",
        """if (popupWindow._type === "controlcenter") {
            popupOpenAnim.stop()
            popupCloseAnim.stop()
            if (AppState.activePopup !== "")
                popupItem.forceActiveFocus()
            return
        }""",
        raw=sh,
    )
    expect(
        "shell",
        "qs-core popup close olayı -> closeIfPopup",
        """if (topic !== "popup" || !data || data.action !== "close") return
           root.closeIfPopup(String(data.type || ""), String(data.screen || ""))""",
        raw=sh,
    )
    expect(
        "shell",
        "closeIfPopup yalnız isim+ekran eşleşince kapatır",
        """if (AppState.activePopup === name
               && (!screen || AppState.popupScreen === screen))
               root.closeActivePopup()""",
        raw=sh,
    )
    expect(
        "shell",
        "closeActivePopup: lastClosedPopup/lastClosedAt yazar ve activePopup temizler",
        """AppState.lastClosedPopup = AppState.activePopup
           AppState.lastClosedAt = Date.now()
       }
       AppState.activePopup = """,
        raw=sh,
    )
    expect(
        "shell",
        "openPopup aynı isim+ekranda toggle yapar",
        """if (AppState.activePopup === name && AppState.popupScreen === target) {
            AppState.activePopup = ""
            return
        }""",
        raw=sh,
    )
    expect(
        "shell",
        "openPopup 300 ms lastClosedPopup yarış koruması",
        """if (name === AppState.lastClosedPopup && (Date.now() - AppState.lastClosedAt) < 300) {
            AppState.lastClosedPopup = ""
            return
        }""",
        raw=sh,
    )
    expect(
        "shell",
        "openPopup popupOpenedAt ve activePopup ayarı",
        """AppState.popupOpenedAt = Date.now()
           AppState.activePopup = name""",
        raw=sh,
    )
    expect(
        "shell",
        "ada rect yayını: ekran dışıysa temizle, genişlememişse island rect_clear",
        """if (AppState.popupScreen !== modelData.name) return
           if (!island.expanded) {
               coreClient.send("rect_clear", { kind: "island" })
               return
           }""",
        raw=sh,
    )
    expect(
        "shell",
        "ada rect koordinatı: modelData.x + margins.left + island.x, y: +46 + margins.top",
        """var ax = (modelData.x || 0) + margins.left + island.x
           var ay = (modelData.y || 0) + 46 + margins.top + island.y""",
        raw=sh,
    )
    expect(
        "shell",
        "ada rect_update alanları (kind island, type/screen/xywh/opened_at)",
        """coreClient.send("rect_update", {
               kind: "island",
               type: AppState.activePopup,
               screen: modelData.name,
               x: Math.round(ax),
               y: Math.round(ay),
               w: Math.round(island.width),
               h: Math.round(island.height),
               opened_at: AppState.popupOpenedAt
           })""",
        raw=sh,
    )
    expect(
        "shell",
        "ada rect 60 ms debounce timer",
        """id: rectTimer
           interval: 60
           repeat: false
           onTriggered: islandWindow._publishIslandRect()""",
        raw=sh,
    )
    expect(
        "shell",
        "ada rect tetikleyicileri: width/height, expanded, activePopup",
        """function onWidthChanged() { rectTimer.restart() }
           function onHeightChanged() { rectTimer.restart() }
           function onExpandedChanged() { islandWindow._publishIslandRect() }""",
        raw=sh,
    )
    expect(
        "shell",
        "popup pencere görünürlüğünde rect yayını/temizliği",
        """onVisibleChanged: {
            if (visible) _publishRect()
            else _clearRect()
        }""",
        raw=sh,
    )
    expect(
        "shell",
        "popup rect_clear kind popup",
        'coreClient.send("rect_clear", { kind: "popup" })',
        raw=sh,
    )
    expect(
        "shell",
        "controlcenter rect kutusu: ox 4, ow 304, oh controlCenterHeight",
        """if (popupWindow._type === "controlcenter") {
            ox = 4
            ow = 304
            oh = AppState.controlCenterHeight
        }""",
        raw=sh,
    )
    expect(
        "shell",
        "popup rect_update alanları (kind popup, type/screen/xywh/opened_at)",
        """coreClient.send("rect_update", {
               kind: "popup",
               type: popupWindow._type,
               screen: modelData.name,
               x: Math.round(ax + ox),
               y: Math.round(ay),
               w: Math.round(ow),
               h: Math.round(oh),
               opened_at: AppState.popupOpenedAt
           })""",
        raw=sh,
    )
    expect(
        "shell",
        "Kontrol Merkezi yükseklik değişiminde popup rect güncellenir",
        """function onControlCenterHeightChanged() {
               if (popupWindow.visible && popupWindow._type === "controlcenter")
                   popupWindow._publishRect()
           }""",
        raw=sh,
    )

    # ------------------------------------------------------------
    # 4) AppState alanları
    # ------------------------------------------------------------
    ast = text["appstate"]
    expect("appstate", "activePopup alanı", 'property string activePopup: ""', raw=ast)
    expect("appstate", "popupScreen alanı", 'property string popupScreen: ""', raw=ast)
    expect("appstate", "lastClosedPopup alanı", 'property string lastClosedPopup: ""', raw=ast)
    expect("appstate", "lastClosedAt alanı", "property double lastClosedAt: 0", raw=ast)
    expect("appstate", "popupOpenedAt alanı", "property double popupOpenedAt: 0", raw=ast)

    # ------------------------------------------------------------
    # 5) qs-core geometry.rs — dış tıklama geometrisi
    # ------------------------------------------------------------
    geo = text["geometry"]
    expect(
        "geometry",
        "outside(): boş rect listesi kapatmaz",
        """if rects.is_empty() {
            return false;
        }""",
        raw=geo,
    )
    expect(
        "geometry",
        "outside(): üst bar bandı (y < 60) popup kapatmaz",
        """if y < 60.0 {
            return false;
        }""",
        raw=geo,
    )
    expect(
        "geometry",
        "outside(): rect + margin içi kapatmaz, dışı true",
        """if x >= r.x - margin
            && x <= r.x + r.w + margin
            && y >= r.y - margin
            && y <= r.y + r.h + margin
        {
            return false;
        }""",
        raw=geo,
    )
    expect(
        "geometry",
        "close_event: action close + type + screen",
        """pub fn close_event(popup_type: &str, screen: &str) -> Value {
            json!({"action": "close", "type": popup_type, "screen": screen})
        }""",
        raw=geo,
    )
    expect(
        "geometry",
        "update(): popup ve island kind'ları",
        """"popup" => {
               state.popup = Some(rect);
               Ok(())
           }
           "island" => {
               state.island = Some(rect);
               Ok(())
           }""",
        raw=geo,
    )
    expect(
        "geometry",
        "clear(): popup ve island kind'ları",
        """"popup" => state.popup = None,
           "island" => state.island = None,""",
        raw=geo,
    )
    expect(
        "geometry",
        "snapshot(): opened_at + popup_type + screen taşınır",
        """popup_type = r.popup_type.clone();
           screen = r.screen.clone();
           opened_at = r.opened_at;""",
        raw=geo,
    )

    # ------------------------------------------------------------
    # 6) qs-core input.rs — evdev dış tıklama / ESC / dokunma
    # ------------------------------------------------------------
    inp = text["input"]
    expect("input", "TAP_MAX_MS = 1200", "const TAP_MAX_MS: u64 = 1200;", raw=inp)
    expect("input", "TAP_MAX_PX = 30.0", "const TAP_MAX_PX: f64 = 30.0;", raw=inp)
    expect("input", "TOUCH_MARGIN = 6.0", "const TOUCH_MARGIN: f64 = 6.0;", raw=inp)
    expect(
        "input",
        "Esc: rect varsa snapshot'taki tür/ekranı kapatır",
        """DeviceEvent::Esc => {
            if geometry::has_rects(&self.geometry).await {
                let (_, typ, screen, opened) = geometry::snapshot(&self.geometry).await;
                eprintln!("input: ESC close {typ}/{screen} opened={opened}");
                self.close(&typ, &screen).await;
            }
        }""",
        raw=inp,
    )
    expect(
        "input",
        "Fare butonu: cursor_pos ile maybe_close(x, y, 0.0)",
        """DeviceEvent::Button => {
            if let Some(pos) = self.hypr.cursor_pos().await {
                self.maybe_close(pos.0 as f64, pos.1 as f64, 0.0).await;
            }
        }""",
        raw=inp,
    )
    expect(
        "input",
        "Tap: süre 0 veya > TAP_MAX_MS reddedilir",
        """if duration_ms == 0 || duration_ms > TAP_MAX_MS {
            continue;
        }""",
        raw=inp,
    )
    expect(
        "input",
        "Tap: TAP_MAX_PX üstü hareket reddedilir",
        """if (dx * dx + dy * dy).sqrt() > TAP_MAX_PX {
            continue;
        }""",
        raw=inp,
    )
    expect(
        "input",
        "Tap: maybe_close(x, y, TOUCH_MARGIN)",
        """if let Some(pos) = self.hypr.cursor_pos().await {
            self.maybe_close(pos.0 as f64, pos.1 as f64, TOUCH_MARGIN).await;
        }""",
        raw=inp,
    )
    expect(
        "input",
        "Direct touch: normalize -> maybe_close(x, y, TOUCH_MARGIN)",
        """DeviceEvent::Touch { x_norm, y_norm } => {
            if let Some((sx, sy, sw, sh)) = self.hypr.screen_rect() {
                let x = sx as f64 + x_norm * sw as f64;
                let y = sy as f64 + y_norm * sh as f64;
                self.maybe_close(x, y, TOUCH_MARGIN).await;
            }
        }""",
        raw=inp,
    )
    expect(
        "input",
        "maybe_close: rects dolu ve outside ise popup close publish",
        """async fn maybe_close(&self, x: f64, y: f64, margin: f64) {
            let (rects, typ, screen, opened) = geometry::snapshot(&self.geometry).await;
            if rects.is_empty() {
                return;
            }
            if geometry::outside(&rects, x, y, margin) {
                eprintln!(
                    "input: OUTSIDE close {typ}/{screen} pos=({x:.0},{y:.0}) opened={opened}"
                );
                self.close(&typ, &screen).await;
            }
        }""",
        raw=inp,
    )
    expect(
        "input",
        "close(): popup topic + geometry::close_event",
        'publish("popup", geometry::close_event(typ, screen))',
        raw=inp,
    )
    expect(
        "input",
        "Fare sol/sağ/orta tuşu (value 1) Button olayı üretir",
        """if (mouse || touchpad)
               && ev.value() == 1
               && (code == KeyCode::BTN_LEFT.0
                   || code == KeyCode::BTN_RIGHT.0
                   || code == KeyCode::BTN_MIDDLE.0)
           {
               if external_mouse {
                   let _ = tx.send(DeviceEvent::MouseActivity);
               }
               let _ = tx.send(DeviceEvent::Button);
           }""",
        raw=inp,
    )
    expect(
        "input",
        "touchpad Tap olayı (BTN_TOUCH fallback)",
        """let _ = tx.send(DeviceEvent::Tap {
                   duration_ms,
                   dx_norm: dx,
                   dy_norm: dy,
               });""",
        raw=inp,
    )

    # ------------------------------------------------------------
    # Rapor
    # ------------------------------------------------------------
    if failures:
        print(f"POPUP KİLİDİ İHLALİ — {len(failures)}/{checks} kontrol başarısız:")
        for f in failures:
            print(f"  - {f}")
        print("\nAGENTS.md §1C: bu davranışlar kullanıcı onayı olmadan değiştirilemez.")
        return 1
    print(f"OK — popup kilidi geçerli ({checks}/{checks} kontrol).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
