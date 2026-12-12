// Wireless projection (shared hotspot) page: the settings common to BOTH wireless Android Auto and wireless CarPlay,
// which both use ONE 5 GHz hotspot (InsterAA) with the same key, channel and name. Previously these lived only on the
// CarPlay page; they belong to both, so they have their own page. Android Auto and CarPlay pages keep their own
// start/stop/auto controls and link here for the shared bits. Low-level / developer options are at the BOTTOM.
// Settings persist on the stick; the AP itself is RAM-only and reverts on reboot. Channel/name changes apply the next
// time a projection starts.
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    property var set: ({ PROJ_AP_CH: 149, AA_AP_HIDDEN: 0, AA_AP_SSH: 0 })
    property string pending: ""
    property bool noWifi: !!(hub && hub.sup && hub.sup.wifi === 0)
    property bool dev: !!(hub && hub.debug)          // developer tools on = show the low-level card

    function readFile(path, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) cb(x.responseText || "") }
        try { x.open("GET", "file://" + path, true); x.send() } catch (e) { cb("") }
    }
    function refresh() {
        readFile("/tmp/.ndg_settings.conf", function(t) {
            if (t === "" || pg.pending !== "") return
            var s = {}, l = t.split("\n")
            for (var i = 0; i < l.length; i++) { var m = l[i].match(/^((PROJ_AP_CH|AA_AP_HIDDEN|AA_AP_SSH))=(\d+)/); if (m) s[m[1]] = Number(m[3]) }
            if (s.PROJ_AP_CH === undefined) s.PROJ_AP_CH = 149
            if (s.AA_AP_HIDDEN === undefined) s.AA_AP_HIDDEN = 0
            if (s.AA_AP_SSH === undefined) s.AA_AP_SSH = 0
            pg.set = s
        })
    }
    Timer { interval: 2000; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.refresh() }
    Timer { id: pendT; interval: 4000; onTriggered: pg.pending = "" }
    function pick(key, value) {
        var s = {}; for (var k in pg.set) s[k] = pg.set[k]
        s[key] = value; pg.set = s; pg.pending = key; pendT.restart()
        readFile("/tmp/.ndg_tap/aa/" + key + "_" + value, function(t) {
            if (t === "") { if (pg.hub) pg.hub.tapMsg = "choice file missing - re-plug the stick"; return }
            if (pg.hub) pg.hub.tap("core.settings-apply")
        })
    }
    function chip(on) { return on ? "#2E7D3E" : "#2B2D33" }

    Text { x: 0; y: 0; text: "Wireless projection"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 34 }
    Text { x: 300; y: 12; text: "shared hotspot for Android Auto + CarPlay"; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 19 }

    Flickable {
        x: 0; y: 52; width: parent.width; height: parent.height - 74; contentHeight: col.height + 20; clip: true
        Column {
            id: col; width: parent.width - 14; spacing: 14

            NdgCard {
                width: parent.width; height: pg.noWifi ? 120 : 300
                title: "Shared hotspot"; note: pg.noWifi ? "no Wi-Fi radio on this head unit" : "InsterAA · 5 GHz · one key for both"
                help: "Wireless Android Auto and wireless CarPlay use the SAME 5 GHz hotspot (InsterAA): one WPA2 key (generated once per stick), one channel, one name. The hotspot runs only while a projection is using it and reverts on reboot. Changes here apply the next time a projection starts. The phone receives the current key over Bluetooth, so you never type it. Optional <stick>/ndg-projection.conf can set SSID/CHANNEL/HIDDEN/NAME."
                Text { visible: pg.noWifi; x: 0; y: 44; width: parent.width - 20; wrapMode: Text.WordWrap; color: "#F07A6A"; font.family: "HKMC_FONT_R"; font.pixelSize: 17
                       text: "This head unit has no Wi-Fi radio, so wireless projection and its hotspot are not available. Android Auto / CarPlay over the USB cable still work." }

                Text { visible: !pg.noWifi; x: 0; y: 44; width: parent.width; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 20; text: "5 GHz channel (applies on next start)" }
                Grid { visible: !pg.noWifi; x: 0; y: 80; columns: 8; spacing: 8
                    Repeater { model: [36, 40, 44, 48, 149, 153, 157, 161]
                        Rectangle { width: Math.min(110, (parent.parent.width - 56) / 8); height: 44; radius: 12; color: pg.chip(pg.set.PROJ_AP_CH === modelData); border.color: pg.set.PROJ_AP_CH === modelData ? "#4CAF62" : "#43464D"
                            Text { anchors.centerIn: parent; text: "CH " + modelData; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 17 }
                            MouseArea { anchors.fill: parent; onClicked: pg.pick("PROJ_AP_CH", modelData) } } } }

                Text { visible: !pg.noWifi; x: 0; y: 150; width: parent.width - 100; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 20; text: "Hide the hotspot name" }
                NdgToggle { visible: !pg.noWifi; x: parent.width - 86; y: 142; on: pg.set.AA_AP_HIDDEN === 1; onToggled: pg.pick("AA_AP_HIDDEN", on ? 0 : 1) }
                Text { visible: !pg.noWifi; x: 0; y: 192; width: parent.width - 20; wrapMode: Text.WordWrap; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
                       text: "Visible is recommended. Hiding the name is untested: the phone must then actively probe for the hotspot. While a wireless projection owns the hotspot, the head unit's normal Wi-Fi connection is off." }
            }

            // ---- low-level / developer options at the very bottom ----
            NdgCard {
                visible: pg.dev && !pg.noWifi; width: parent.width; height: 150
                title: "Advanced (developer)"; note: "low-level · leave off unless you know why"
                help: "Developer-only options for the shared hotspot. SSH-on-hotspot runs a key-only dropbear on 10.10.0.1:22 while the hotspot is up (key from <stick>/ndg-private.conf), reachable only from the hotspot subnet and torn down with the AP. Off by default."
                Text { x: 0; y: 44; width: parent.width - 100; wrapMode: Text.WordWrap; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 20; text: "SSH on the hotspot (10.10.0.1:22, key-only)" }
                NdgToggle { x: parent.width - 86; y: 44; on: pg.set.AA_AP_SSH === 1; onToggled: pg.pick("AA_AP_SSH", on ? 0 : 1) }
                Text { x: 0; y: 96; width: parent.width - 20; wrapMode: Text.WordWrap; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
                       text: "Needs the full build and SSH_PUBKEY in ndg-private.conf. Only from 10.10.0.0/24; removed when the hotspot stops." }
            }
        }
    }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
