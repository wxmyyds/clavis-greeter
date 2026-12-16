// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Clavis 2026.9.12 DefaultLock and widgets (see licenses/README.md).
import QtQuick

Row {
    id: row
    spacing: 8
    height: 40
    property var state: greeter.status()
    Timer {
        running: true
        repeat: true
        interval: 2000
        onTriggered: row.state = greeter.status()
    }
    // There is no desktop player or weather provider in a login session.
    Row {
        visible: row.parent.width > 680
        spacing: 8
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: 8
                Rectangle { width: 4; height: 2; radius: 1; color: "#F5F7FA" }
            }
        }
        Icon { text: "\ue045"; opacity: 0.35 }
        Icon { text: "\ue037"; opacity: 0.35 }
        Icon { text: "\ue044"; opacity: 0.35 }
        Label { text: qsTr("No media"); width: Math.min(220, row.parent.width - 540) }
        Icon { text: "\ue2c1"; Accessible.name: qsTr("Weather unavailable") }
        Label { text: "—" }
    }
    Icon {
        text: row.state.wired ? "\ue8be" : row.state.wifi ? "\uf065" : "\ue648"
        opacity: row.state.wired || row.state.wifi ? 1 : 0.5
        Accessible.name: opacity === 1 ? qsTr("Connected") : qsTr("Disconnected")
    }
    Icon { visible: row.state.caps !== undefined; text: "\ue318"; opacity: row.state.caps ? 1 : 0.5; Accessible.name: "Caps Lock" }
    Icon { visible: row.state.num !== undefined; text: "\uf045"; opacity: row.state.num ? 1 : 0.5; Accessible.name: "Num Lock" }
    Row {
        visible: row.state.charge !== undefined
        spacing: 4
        Icon {
            text: row.state.charging ? "\uf24f" : row.state.charge >= 95 ? "\uf304" :
                  String.fromCharCode(0xf30d - Math.max(1, Math.ceil((row.state.charge || 0) * 6 / 95)))
            Accessible.name: row.state.charging ? qsTr("Charging") : qsTr("Battery")
        }
        Label { text: (row.state.charge || 0) + "%"; font.family: clockFont }
    }
    component Label: Text {
        color: "#F5F7FA"
        font.family: uiFont
        font.pixelSize: 16
        height: 40
        verticalAlignment: Text.AlignVCenter
    }
    component Icon: Label {
        width: 28
        horizontalAlignment: Text.AlignHCenter
        font.family: iconFont
        font.pixelSize: 24
        font.variableAxes: ({"FILL": 1, "opsz": 24})
        renderType: Text.NativeRendering
    }
}
