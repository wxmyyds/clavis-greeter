// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Clavis 2026.9.12 DefaultLock and widgets (see licenses/README.md).
import QtQuick

// Always reserves its layout slot. Only the existing spinner changes visibility.
Item {
    id: root

    property bool busy: false
    property color spinnerColor: "white"

    implicitWidth: 24
    implicitHeight: 24
    Accessible.ignored: true

    BrailleSpinner {
        anchors.centerIn: parent
        visible: root.busy
        running: root.busy && root.visible
        dotColor: root.spinnerColor
    }

}
