// ============================================================
// MINI GRAPH — hafif, teması canlı bir sparkline
// Canvas ile çizilir; değerler dışarıdan verilir.
// ============================================================
import QtQuick

Item {
    id: root

    property var values: []
    property color lineColor: "#ffffff"
    property real lineWidth: 1.8
    property real minValue: 0
    property real maxValue: 100
    property bool smooth: true

    implicitHeight: 44

    onValuesChanged: canvas.requestPaint()
    onLineColorChanged: canvas.requestPaint()
    onMaxValueChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var vals = root.values
            if (!vals || vals.length < 2)
                return

            var w = width, h = height
            var pad = 3
            var n = vals.length
            var mn = root.minValue
            var mx = root.maxValue
            var span = (mx - mn) || 1

            function px(i) { return pad + i * (w - pad * 2) / (n - 1) }
            function py(v) {
                var t = (v - mn) / span
                t = Math.max(0, Math.min(1, t))
                return h - pad - t * (h - pad * 2)
            }

            // Dolgu
            ctx.beginPath()
            ctx.moveTo(px(0), h)
            for (var i = 0; i < n; i++)
                ctx.lineTo(px(i), py(vals[i]))
            ctx.lineTo(px(n - 1), h)
            ctx.closePath()

            var g = ctx.createLinearGradient(0, 0, 0, h)
            g.addColorStop(0, Qt.rgba(root.lineColor.r, root.lineColor.g, root.lineColor.b, 0.32))
            g.addColorStop(0.65, Qt.rgba(root.lineColor.r, root.lineColor.g, root.lineColor.b, 0.08))
            g.addColorStop(1, Qt.rgba(root.lineColor.r, root.lineColor.g, root.lineColor.b, 0.0))
            ctx.fillStyle = g
            ctx.fill()

            // Çizgi
            ctx.beginPath()
            ctx.moveTo(px(0), py(vals[0]))
            if (root.smooth) {
                for (var j = 1; j < n; j++) {
                    var x0 = px(j - 1), y0 = py(vals[j - 1])
                    var x1 = px(j), y1 = py(vals[j])
                    var cx = (x0 + x1) / 2
                    ctx.bezierCurveTo(cx, y0, cx, y1, x1, y1)
                }
            } else {
                for (var k = 1; k < n; k++)
                    ctx.lineTo(px(k), py(vals[k]))
            }
            ctx.strokeStyle = root.lineColor
            ctx.lineWidth = root.lineWidth
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.stroke()

            // Son nokta
            ctx.beginPath()
            ctx.arc(px(n - 1), py(vals[n - 1]), root.lineWidth + 1.1, 0, Math.PI * 2)
            ctx.fillStyle = root.lineColor
            ctx.fill()
        }
    }
}
