// ============================================================
// SİLİNDİRİK TEKERLEK SÜTUNU — PathView tabanlı, sonsuz döngülü
// Tek sütun: 00..maximum değerlerini silindirik perspektifle çizer.
// Deformasyon her karede delegate'in canlı PathView konumundan gelir.
// ============================================================
import QtQuick

Item {
    id: wheel

    property int maximum: 59
    property int value: 0
    property int visibleSlots: 7
    property real stepRad: 0.42
    property real drumHeight: 148
    property int fontSize: 28
    property string fontFamily: "Inter"
    property bool interactive: true
    property real trackpadGain: 3.1
    property int wheelBurstWindowMs: 150
    property int wheelBurstEvery: 2
    property int wheelMaxBurstStep: 2

    // Sınırsız (modulo'suz) mantıksal offset: value = wrapIndex(-offsetPos).
    // PathView offset'i her zaman wrapOffset(offsetPos) olarak beslenir.
    property real offsetPos: 0
    property real targetOffset: 0

    signal changed(int value)
    signal interacted()

    readonly property int modelCount: maximum + 1
    readonly property real rowSpacing: Math.max(1, (drumHeight / 2) * Math.sin(stepRad))
    readonly property real pathSpan: rowSpacing * visibleSlots

    property bool _syncing: false
    property bool _updatingValue: false
    property bool _tracking: false
    property bool _applyingOffset: false
    property real _trackBasePos: 0
    property real _trackAccumPx: 0
    property real _wheelAccum: 0
    property int _wheelBurstDir: 0
    property int _wheelBurstCount: 0
    property double _wheelLastTickMs: 0
    property real _glide: 0

    clip: true

    function wrapIndex(v) {
        var n = modelCount
        return ((Math.round(v) % n) + n) % n
    }
    function wrapOffset(v) {
        var n = modelCount
        return ((v % n) + n) % n
    }
    function _unwrapOffset(val, ref) {
        var n = modelCount
        return val + Math.round((ref - val) / n) * n
    }
    function _lerpColor(c1, c2, t) {
        var k = Math.max(0, Math.min(1, t))
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * k,
            c1.g + (c2.g - c1.g) * k,
            c1.b + (c2.b - c1.b) * k,
            1.0)
    }
    function colorForDistance(ad) {
        if (ad <= 1.0) return _lerpColor(Qt.rgba(245 / 255, 245 / 255, 247 / 255, 1), Qt.rgba(161 / 255, 161 / 255, 170 / 255, 1), ad)
        if (ad <= 2.0) return _lerpColor(Qt.rgba(161 / 255, 161 / 255, 170 / 255, 1), Qt.rgba(113 / 255, 113 / 255, 122 / 255, 1), ad - 1.0)
        if (ad <= 3.0) return _lerpColor(Qt.rgba(113 / 255, 113 / 255, 122 / 255, 1), Qt.rgba(72 / 255, 72 / 255, 79 / 255, 1), ad - 2.0)
        return Qt.rgba(72 / 255, 72 / 255, 79 / 255, 1)
    }

    function _applyOffsetToView() {
        var want = wrapOffset(offsetPos)
        if (Math.abs(want - view.offset) > 0.0000001) {
            _applyingOffset = true
            view.offset = want
            _applyingOffset = false
        }
    }
    onOffsetPosChanged: _applyOffsetToView()

    function _syncValueFromView() {
        if (_syncing)
            return
        var idx = wrapIndex(view.currentIndex)
        if (idx !== value) {
            _updatingValue = true
            value = idx
            _updatingValue = false
            changed(idx)
        }
    }

    function _stopMotion() {
        offsetAnim.stop()
        trackTimer.stop()
        _tracking = false
        _trackAccumPx = 0
        _wheelAccum = 0
        targetOffset = offsetPos
    }

    function _stopForDirectDrag() {
        _stopMotion()
    }

    function _playGlide(start) {
        glideAnim.stop()
        _glide = start
        glideAnim.from = start
        glideAnim.to = 0
        glideAnim.start()
    }

    function _animateOffsetTo(target, duration) {
        offsetAnim.stop()
        targetOffset = target
        if (Math.abs(target - offsetPos) < 0.0001) {
            offsetPos = target
            _applyOffsetToView()
            _syncValueFromView()
            return
        }
        _playGlide(target < offsetPos ? -3 : 3)
        offsetAnim.from = offsetPos
        offsetAnim.to = target
        offsetAnim.duration = duration
        offsetAnim.start()
    }

    function _finishOffsetAnim() {
        _applyOffsetToView()
        _syncValueFromView()
    }

    function setValue(v, immediate) {
        var idx = wrapIndex(v)
        if (immediate === false) {
            if (idx !== wrapIndex(view.currentIndex)) {
                var base = Math.round(offsetPos)
                var cur = wrapIndex(-base)
                var delta = idx - cur
                if (delta > modelCount / 2) delta -= modelCount
                if (delta < -modelCount / 2) delta += modelCount
                _animateOffsetTo(base - delta, 160)
            }
            return
        }
        // Aynı değerdeyse (ör. syncTumblers) konumu/animasyonu bozma.
        if (idx === value)
            return
        _stopMotion()
        _syncing = true
        _applyingOffset = true
        view.currentIndex = idx
        view.positionViewAtIndex(idx, PathView.Center)
        view.offset = wrapOffset(-idx)
        offsetPos = -idx
        targetOffset = -idx
        value = idx
        _applyingOffset = false
        _syncing = false
    }

    function _animateToIndex(idx) {
        if (!interactive || !enabled)
            return
        if (_tracking) {
            _tracking = false
            trackTimer.stop()
            _trackAccumPx = 0
        }
        offsetAnim.stop()
        _wheelAccum = 0
        var base = Math.round(offsetPos)
        var cur = wrapIndex(-base)
        var target = wrapIndex(idx)
        var delta = target - cur
        if (delta > modelCount / 2) delta -= modelCount
        if (delta < -modelCount / 2) delta += modelCount
        if (delta === 0) {
            if (Math.abs(offsetPos - base) > 0.0001)
                _animateOffsetTo(base, 115)
            else {
                offsetPos = base
                _applyOffsetToView()
                _syncValueFromView()
            }
            return
        }
        _animateOffsetTo(base - delta, 160)
    }

    function _finishTrackpad() {
        _tracking = false
        var target = Math.round(offsetPos)
        if (Math.abs(target - offsetPos) < 0.0001) {
            offsetPos = target
            targetOffset = target
            _applyOffsetToView()
            _syncValueFromView()
            return
        }
        _animateOffsetTo(target, 115)
    }

    function _handleWheel(ay, py) {
        if (!interactive || !enabled)
            return
        interacted()
        // Diskret fare tekerleği (angleDelta >= 60) her zaman tekerlek
        // adımı yolundan gider; Wayland'ın eşlik eden pixelDelta'sı onu
        // trackpad gibi anında zıplatmasın.
        if (Math.abs(ay) < 60 && py !== 0) {
            // Trackpad: 1 satır hareketi 3.1 satır döndürür, offset'e anında yansır.
            if (!_tracking) {
                _tracking = true
                offsetAnim.stop()
                _trackAccumPx = 0
                _trackBasePos = offsetPos
                targetOffset = offsetPos
                _wheelAccum = 0
            }
            _trackAccumPx += py
            offsetPos = _trackBasePos + (_trackAccumPx * trackpadGain) / rowSpacing
            targetOffset = offsetPos
            trackTimer.restart()
            return
        }
        if (ay === 0)
            return
        _wheelAccum += ay
        var ticks = Math.trunc(_wheelAccum / 120)
        if (ticks === 0)
            return
        _wheelAccum -= ticks * 120
        if (_tracking) {
            _tracking = false
            trackTimer.stop()
            _trackAccumPx = 0
        }
        var dir = ticks > 0 ? 1 : -1
        var units = Math.abs(ticks)
        var now = Date.now()
        if (dir !== _wheelBurstDir || now - _wheelLastTickMs >= wheelBurstWindowMs) {
            _wheelBurstDir = dir
            _wheelBurstCount = 0
        }
        var burstSteps = 0
        var every = Math.max(1, wheelBurstEvery)
        var maxStep = Math.max(1, wheelMaxBurstStep)
        for (var u = 0; u < units; u++) {
            _wheelBurstCount += 1
            burstSteps += Math.min(maxStep, 1 + Math.floor((_wheelBurstCount - 1) / every))
        }
        _wheelLastTickMs = now
        wheelBurstResetTimer.restart()
        var delta = dir * burstSteps
        if (offsetAnim.running) {
            // Devam eden hedefin üstüne birikimli ekle; sıfırlama/takılma yok.
            targetOffset += delta
        } else {
            var base = Math.abs(offsetPos - Math.round(offsetPos)) > 0.0001
                ? Math.round(offsetPos) : offsetPos
            targetOffset = base + delta
        }
        _animateOffsetTo(targetOffset, 320)
    }

    NumberAnimation {
        id: offsetAnim
        target: wheel
        property: "offsetPos"
        duration: 130
        easing.type: Easing.OutCubic
        onFinished: wheel._finishOffsetAnim()
    }

    NumberAnimation {
        id: glideAnim
        target: wheel
        property: "_glide"
        duration: 230
        easing.type: Easing.OutBack
        easing.overshoot: 1.12
    }

    Timer {
        id: trackTimer
        interval: 60
        repeat: false
        onTriggered: wheel._finishTrackpad()
    }

    Timer {
        id: wheelBurstResetTimer
        interval: wheel.wheelBurstWindowMs
        repeat: false
        onTriggered: {
            wheel._wheelBurstDir = 0
            wheel._wheelBurstCount = 0
            wheel._wheelLastTickMs = 0
        }
    }

    PathView {
        id: view
        anchors.fill: parent
        model: wheel.modelCount
        pathItemCount: wheel.visibleSlots
        currentIndex: 0
        interactive: wheel.interactive
        dragMargin: Math.max(width, height)
        snapMode: PathView.SnapToItem
        highlightRangeMode: PathView.StrictlyEnforceRange
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightMoveDuration: 110
        flickDeceleration: 600
        maximumFlickVelocity: 4000
        clip: false

        onCurrentIndexChanged: wheel._syncValueFromView()
        onOffsetChanged: {
            if (wheel._applyingOffset || wheel.offsetAnim.running)
                return
            var u = wheel._unwrapOffset(view.offset, wheel.offsetPos)
            if (Math.abs(u - wheel.offsetPos) > 0.0001) {
                wheel.offsetPos = u
                wheel.targetOffset = u
            }
        }
        onDraggingChanged: if (dragging) wheel.interacted()
        onDragStarted: {
            wheel.interacted()
            wheel._stopForDirectDrag()
        }
        onFlickStarted: wheel._stopForDirectDrag()

        path: Path {
            startX: view.width / 2
            startY: view.height / 2 - wheel.pathSpan / 2
            PathLine {
                x: view.width / 2
                y: view.height / 2 + wheel.pathSpan / 2
            }
        }

        delegate: Item {
            id: slot
            width: view.width
            height: view.height

            // Canlı konum: PathView delegate'i doğrusal y'de taşır; gerçek
            // silindir deformasyonu aşağıdaki d'den her karede hesaplanır.
            readonly property real d: slot.y / wheel.rowSpacing
            readonly property real theta: Math.max(-1.45, Math.min(1.45, d * wheel.stepRad))
            readonly property real yOffset: Math.sin(theta) * (wheel.drumHeight / 2)
            readonly property real yScale: Math.max(0.16, Math.cos(theta))
            readonly property real xScale: 1.0 - Math.min(0.14, Math.abs(theta) * 0.09)
            readonly property real slotOpacity: Math.max(0.0, Math.pow(Math.max(0, Math.cos(theta)), 1.35))
            readonly property real ad: Math.abs(d)

            visible: slotOpacity > 0.002

            Item {
                id: digit
                width: slot.width
                height: Math.max(20, wheel.fontSize * 1.38)
                anchors.horizontalCenter: parent.horizontalCenter
                y: slot.height / 2 + slot.yOffset - slot.y - height / 2 + wheel._glide
                transformOrigin: Item.Center

                transform: Scale {
                    origin.x: digit.width / 2
                    origin.y: digit.height / 2
                    xScale: slot.xScale
                    yScale: slot.yScale
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width
                    text: String(index).padStart(2, "0")
                    color: wheel.colorForDistance(slot.ad)
                    opacity: slot.slotOpacity
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.family: wheel.fontFamily
                    font.pixelSize: wheel.fontSize
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                TapHandler {
                    enabled: wheel.interactive && wheel.enabled && slot.slotOpacity > 0.04
                    acceptedButtons: Qt.LeftButton
                    onPressedChanged: if (pressed) wheel._stopForDirectDrag()
                    onTapped: {
                        wheel.interacted()
                        wheel._animateToIndex(index)
                    }
                }
            }
        }
    }

    WheelHandler {
        id: wheelHandler
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: true
        onWheel: (event) => {
            var ay = event.angleDelta ? event.angleDelta.y : 0
            var py = event.pixelDelta ? event.pixelDelta.y : 0
            wheel._handleWheel(ay, py)
            event.accepted = true
        }
    }

    Component.onCompleted: setValue(value, true)
}
