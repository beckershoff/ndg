// Android Auto page card (slot "aa", module ssh = developer tools): SSH on the projection hotspot (AA_AP_SSH). The same
// switch sits on Projection settings › Advanced. Loaded by NdgSlot with pg + hub; the slot shows it only with DEBUG_TOOLS=1.
import QtQuick 2.3

Item {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 400
    height: 150
    NdgCard {
        width: cc.width; height: cc.height; title: "SSH on the hotspot"; note: "developer tools"
        help: "While the phone-projection hotspot is up, the car's own Wi-Fi client is off, so SSH over the home network is gone. With this on, a key-only SSH (key from <stick>/ndg-private.conf) also listens on 10.10.0.1:22, for a laptop or the phone on the hotspot. Off by default."
        Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "ssh root@10.10.0.1 (key-only)" }
        NdgToggle { x: parent.width - 86; y: -8; on: !!cc.pg && (cc.pg.set.AA_AP_SSH || 0) === 1; onToggled: if (cc.pg) cc.pg.pick("AA_AP_SSH", on ? 0 : 1) }
        Text { x: 0; y: 46; width: parent.width - 10; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
               text: "Needs SSH_PUBKEY in ndg-private.conf. Applies the next time the hotspot starts; only from the hotspot." }
    }
}
