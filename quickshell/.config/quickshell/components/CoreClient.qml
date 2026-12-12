// ============================================================
// qs-core Unix socket istemcisi — NDJSON satır protokolü
// Her servis kendi CoreClient'ını kullanır; bağlantı koparsa
// 1 sn sonra yeniden bağlanır.
// ============================================================
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property string socketPath: (Quickshell.env("XDG_RUNTIME_DIR")
        || ("/run/user/" + (Quickshell.env("UID") || "1000"))) + "/qs-core.sock"

    property bool ready: false
    signal message(string topic, var data)

    function send(cmd, args) {
        if (!sock.connected) return false
        sock.write(JSON.stringify({ cmd: cmd, args: args || {} }) + "\n")
        // Kısa ömürlü istemciler (ör. ada yüzü) hemen yok edilse bile
        // NDJSON satırının çekirdeğe iletilmesini garanti et.
        sock.flush()
        return true
    }

    Socket {
        id: sock
        path: root.socketPath
        connected: true

        parser: SplitParser {
            onRead: function(line) {
                var t = String(line || "").trim()
                if (t === "") return
                try {
                    var m = JSON.parse(t)
                    if (m && m.topic !== undefined)
                        root.message(String(m.topic), m.data)
                } catch (e) {
                    console.log("qs-core parse:", String(e))
                }
            }
        }

        onConnectionStateChanged: {
            root.ready = connected
        }

        onError: function(error) {
            root.ready = false
            // Bazı QLocalSocket hatalarında connected bayrağı true kalıyor;
            // temiz bir yeniden bağlanma için sıfırla.
            if (sock.connected)
                sock.connected = false
            retryTimer.restart()
        }
    }

    Timer {
        id: retryTimer
        interval: 1000
        repeat: true
        running: !sock.connected
        onTriggered: {
            if (!sock.connected)
                sock.connected = true
        }
    }

    Component.onCompleted: sock.connected = true
}
