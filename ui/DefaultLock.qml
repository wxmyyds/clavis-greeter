// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Clavis 2026.9.12 DefaultLock and widgets (see licenses/README.md).
import QtQuick
import QtQuick.Effects

Window {
    id: window
    width: 1280
    height: 800
    visibility: previewMode ? Window.Windowed : Window.FullScreen
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "#15191D"
    title: "Clavis Greeter"
    onClosing: close => close.accepted = previewMode || ctx.exiting
    onActiveChanged: if (active) content.forceAuthFocus()

    QtObject {
        id: ctx
        property string user: targetUser
        property bool twelveHour: useTwelveHour
        property bool authRevealed: startAtAuth
        property string currentText: ""
        property bool unlockInProgress: false
        property bool showFailure: false
        property bool exiting: false
        signal unlockFailed()
        function tryUnlock() {
            if (previewMode || unlockInProgress || !currentText.length) return
            unlockInProgress = true
            showFailure = false
            greeter.login(user, currentText)
        }
    }
    Connections {
        target: greeter
        function onReady(user, auth) {
            if (!ctx.user) ctx.user = user
            if (auth) ctx.authRevealed = true
        }
        function onFailed() {
            ctx.unlockInProgress = false
            ctx.currentText = ""
            ctx.showFailure = true
            ctx.unlockFailed()
        }
        function onAccepted() {
            ctx.exiting = true
            ctx.currentText = ""
            fade.start()
        }
    }
    Item {
        id: scene
        anchors.fill: parent
        Image {
            anchors.fill: parent
            source: wallpaperSource
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            onStatusChanged: if (status === Image.Error) console.warn("Wallpaper unavailable, using solid background")
            layer.enabled: status === Image.Ready
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 64
                blur: 1
                blurMultiplier: 1
                saturation: -0.2
            }
        }
        Rectangle { anchors.fill: parent; color: "#66000000" }
        DefaultLockContent {
            id: content
            anchors.fill: parent
            enabled: !ctx.exiting
            context: ctx
        }
    }
    NumberAnimation {
        id: fade
        target: scene
        property: "opacity"
        to: 0
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.3, 0, 1, 1, 1, 1]
        onFinished: Qt.quit()
    }
}
