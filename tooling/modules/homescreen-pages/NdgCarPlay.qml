// Wireless CarPlay through the factory AppProjection receiver. Settings are saved to the stick;
// the worker, SPP bridge and shared AP exist only in RAM and revert at reboot.
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    property var set: ({ CP_WIRELESS_AUTO: 0 })
    property string statusText: ""
    property string pidText: ""
    property string pending: ""
    property bool noWifi: !!(hub && hub.sup && hub.sup.wifi === 0)
    property bool running: pidText.replace(/\s/g, "") !== ""

    function readFile(path, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) cb(x.responseText || "") }
        try { x.open("GET", "file://" + path, true); x.send() } catch (e) { cb("") }
    }
    function refresh() {
        readFile("/tmp/.ndg_settings.conf", function(t) {
            if (t === "" || pg.pending !== "") return
            var s = {}, l = t.split("\n")
            for (var i = 0; i < l.length; i++) {
                var m = l[i].match(/^(CP_[A-Z_]+)=(\d+)/)
                if (m) s[m[1]] = Number(m[2])
            }
            if (s.CP_WIRELESS_AUTO === undefined) s.CP_WIRELESS_AUTO = 0
            pg.set = s
        })
        readFile("/tmp/.ndg_carplay_status", function(t) { pg.statusText = t.replace(/\s+$/, "") })
        readFile("/tmp/.ndg_carplay.pid", function(t) { pg.pidText = t.replace(/\s+$/, "") })
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: pg.refresh() }
    Timer { id: pendT; interval: 4000; onTriggered: pg.pending = "" }
    function pick(key, value) {
        var s = {}; for (var k in pg.set) s[k] = pg.set[k]
        s[key] = value; pg.set = s; pg.pending = key; pendT.restart()
        readFile("/tmp/.ndg_tap/aa/" + key + "_" + value, function(t) {
            if (t === "") { if (pg.hub) pg.hub.tapMsg = "choice file missing — re-plug the stick"; return }
            if (pg.hub) pg.hub.tap("core.settings-apply")
        })
    }

    Text { x: 0; y: 0; text: "CarPlay"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 34 }
    Text { x: 150; y: 12; text: "wireless · factory receiver · runtime changes revert on reboot"; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 19 }

    NdgCard {
        x: 0; y: 52; width: (pg.width - 18) / 2; height: 330
        title: "Wireless CarPlay"; note: pg.noWifi ? "no Wi-Fi radio on this head unit" : "experimental · on-car validation pending"
        accent: pg.running
        help: "The iAP2 worker advertises CarPlay over the factory Bluetooth adapter, then sends the iPhone the credentials for the shared Android Auto / CarPlay hotspot. The factory AppProjection handles AirPlay. The AP and worker run from RAM; a reboot returns to factory. The CarPlay worker and AP do not stop when the stick is removed."
        Text { x: 0; y: 0; width: parent.width; color: pg.running ? "#D9A441" : (pg.noWifi ? "#F07A6A" : "#A3A8AE"); font.family: "HKMC_FONT_B"; font.pixelSize: 27
               text: pg.running ? (pg.statusText.replace(/^\S+\s+/, "") || "Starting CarPlay…") : (pg.noWifi ? "Wireless CarPlay unavailable" : "CarPlay worker stopped") }
        Text { x: 0; y: 42; width: parent.width; height: 50; wrapMode: Text.WordWrap; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 17
               text: pg.running ? "Pair the phone with the car over Bluetooth, then open CarPlay on the phone." : "Start now for this boot. Enable auto-start to run it on the next plug-in." }
        Row { x: 0; y: 105; spacing: 12
            Rectangle { width: 170; height: 48; radius: 24; color: startMa.pressed ? "#2E5E3A" : "#1F3626"; border.color: "#4CAF62"; opacity: pg.running || pg.noWifi ? 0.4 : 1
                Text { anchors.centerIn: parent; text: "Start now"; color: "#E6F4EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21 }
                MouseArea { id: startMa; anchors.fill: parent; enabled: !pg.running && !pg.noWifi; onClicked: if (pg.hub) pg.hub.tap("carplay.start") } }
            Rectangle { width: 170; height: 48; radius: 24; color: stopMa.pressed ? "#5A2A26" : "#3A1E1E"; border.color: "#B0503F"
                Text { anchors.centerIn: parent; text: "Stop"; color: "#F4D8D2"; font.family: "HKMC_FONT_R"; font.pixelSize: 21 }
                MouseArea { id: stopMa; anchors.fill: parent; enabled: pg.running; onClicked: if (pg.hub) pg.hub.tap("carplay.stop") } } }
        Text { x: 0; y: 174; width: parent.width - 100; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 20; text: "Start automatically when the stick is plugged in" }
        NdgToggle { x: parent.width - 78; y: 166; on: pg.set.CP_WIRELESS_AUTO === 1; onToggled: pg.pick("CP_WIRELESS_AUTO", on ? 0 : 1) }
        Text { x: 0; y: 224; width: parent.width; height: 68; wrapMode: Text.WordWrap; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
               text: "Needs a Wi-Fi equipped head unit and the validated vbtd-51 build. This worker currently disables CarPlay EV routing and cluster/HUD output." }
    }

    NdgCard {
        x: pg.width / 2 + 6; y: 52; width: pg.width / 2 - 6; height: 330
        title: "Shared hotspot"; note: "same SSID, key and channel as Android Auto"
        help: "Wireless CarPlay and wireless Android Auto share ONE 5 GHz hotspot (InsterAA): one per-stick WPA2 key, one channel, one name. The hotspot runs only while a projection is using it. The settings for it (channel, hide-name) are on the Wireless projection page, because they are common to both."
        Text { x: 0; y: 6; width: parent.width - 20; wrapMode: Text.WordWrap; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
               text: "Android Auto and CarPlay use the same hotspot. The shared settings (5 GHz channel, hide-name) live on their own page so neither menu hides them." }
        Rectangle { x: 0; y: 92; width: 280; height: 50; radius: 25; color: openMa.pressed ? "#243042" : "#1B2430"; border.color: "#3C5574"
            Text { anchors.centerIn: parent; text: "Wireless projection settings  ›"; color: "#CFE0F2"; font.family: "HKMC_FONT_R"; font.pixelSize: 19 }
            MouseArea { id: openMa; anchors.fill: parent; onClicked: if (pg.hub) pg.hub.page = "NdgProjection.qml" } }
        Text { x: 0; y: 162; width: parent.width - 10; height: 120; wrapMode: Text.WordWrap; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
               text: "While either wireless projection owns the hotspot, the head unit's normal Wi-Fi connection is off. The phone receives the current hotspot credentials over Bluetooth, so you never type the key." }
    }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
