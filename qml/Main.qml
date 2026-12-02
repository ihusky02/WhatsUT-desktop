import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15
import QtQuick.Window 2.15

ApplicationWindow {
    id: root
    objectName: "mainWindow"
    visible: true
    width: 1120
    height: 740
    minimumWidth: 900
    minimumHeight: 620
    title: WhatsutBridge.totalUnread > 0
           ? ("(" + WhatsutBridge.totalUnread + ") WhatsUT")
           : "WhatsUT"

    Material.theme: Material.Light
    Material.primary: waPrimary
    Material.accent: waAccent

    // WhatsApp Desktop palette
    readonly property color waPrimary: "#075E54"
    readonly property color waPrimaryDark: "#054D44"
    readonly property color waAccent: "#25D366"
    readonly property color waBubbleOut: "#DCF8C6"
    readonly property color waBubbleIn: "#FFFFFF"
    readonly property color waChatBg: "#ECE5DD"
    readonly property color waPanelBg: "#FFFFFF"
    readonly property color waHeaderBg: "#F0F2F5"
    readonly property color waBorder: "#E0E4E8"

    property string activeChatJid: ""
    property string activeChatName: ""
    property bool minimizeToTrayEnabled: true
    property int settingsLoadReqId: -1

    function pushAppStateToDaemon() {
        if (!WhatsutBridge.daemonConnected) return
        var isActive = root.visible && root.active && (Qt.application.state === Qt.ApplicationActive)
        WhatsutBridge.call("set_app_state", {
            "active": isActive,
            "active_chat_jid": isActive ? root.activeChatJid : ""
        })
    }

    function selectChat(jid, name) {
        if (!jid) return
        root.activeChatJid = jid
        root.activeChatName = name || jid
        WhatsutBridge.call("mark_read", { "jid": jid })
        chatViewPane.openChat(jid, root.activeChatName)
        pushAppStateToDaemon()
    }

    function raiseMainWindow() {
        root.show()
        root.raise()
        root.requestActivate()
        pushAppStateToDaemon()
    }

    function openSettings() {
        settingsDialog.openAndReload()
    }

    function showToast(msg) {
        callOverlay.showErrorToast(msg)
    }

    function networkBadgeText() {
        if (!WhatsutBridge.daemonConnected) {
            return qsTr("Łączenie z demonem...")
        }
        if (WhatsutBridge.networkType === "wifi") {
            if (!WhatsutBridge.loggedIn) return qsTr("Online • Gotowy do parowania")
            return WhatsutBridge.waConnected ? qsTr("Online • Połączono") : qsTr("Online • Łączenie...")
        }
        if (WhatsutBridge.networkType === "mobile") {
            if (!WhatsutBridge.loggedIn) return qsTr("Dane kom. • Gotowy do parowania")
            return WhatsutBridge.waConnected ? qsTr("Dane kom. • Połączono") : qsTr("Dane kom. • Łączenie...")
        }
        return qsTr("Offline • Brak sieci")
    }

    function networkBadgeColor() {
        if (!WhatsutBridge.daemonConnected || WhatsutBridge.networkType === "none") {
            return "#C62828"
        }
        if (WhatsutBridge.networkType === "wifi") {
            return "#2E7D32"
        }
        return "#EF6C00"
    }

    function avatarColorFor(text) {
        var palette = [
            "#075E54", "#128C7E", "#1976D2", "#5E35B1",
            "#00897B", "#D84315", "#2E7D32", "#0277BD"
        ]
        var str = text || ""
        var hash = 0
        for (var i = 0; i < str.length; i++) {
            hash = ((hash << 5) - hash) + str.charCodeAt(i)
            hash |= 0
        }
        return palette[Math.abs(hash) % palette.length]
    }

    function hasEmoji(text) {
        if (!text) return false
        return /[\uD800-\uDFFF\u2600-\u27BF\uFE0F]/.test(text)
    }

    onActiveChanged: pushAppStateToDaemon()
    onVisibleChanged: pushAppStateToDaemon()
    onActiveChatJidChanged: pushAppStateToDaemon()

    onClosing: function(close) {
        if (WhatsutBridge.trayAvailable && root.minimizeToTrayEnabled) {
            close.accepted = false
            root.hide()
            pushAppStateToDaemon()
        } else {
            close.accepted = false
            WhatsutBridge.quitApplication()
        }
    }

    // Desktop keyboard shortcuts
    Shortcut {
        sequence: "Ctrl+F"
        enabled: WhatsutBridge.loggedIn
        onActivated: chatListPane.focusSearch()
    }
    Shortcut {
        sequence: "Ctrl+N"
        enabled: WhatsutBridge.loggedIn
        onActivated: chatListPane.openNewChatDialog()
    }
    Shortcut {
        sequence: "Ctrl+,"
        onActivated: root.openSettings()
    }
    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: WhatsutBridge.quitApplication()
    }

    Connections {
        target: Qt.application
        function onStateChanged() {
            root.pushAppStateToDaemon()
        }
    }

    Connections {
        target: WhatsutBridge
        function onDaemonConnectedChanged() {
            if (WhatsutBridge.daemonConnected) {
                root.pushAppStateToDaemon()
                root.settingsLoadReqId = WhatsutBridge.call("get_settings")
            }
        }
        function onRpcResult(id, result) {
            if (id === root.settingsLoadReqId && result) {
                root.settingsLoadReqId = -1
                if (result.minimize_to_tray !== undefined) {
                    root.minimizeToTrayEnabled = !!result.minimize_to_tray
                }
            }
        }
        function onWaStatusChanged() {
            if (!WhatsutBridge.loggedIn) {
                root.activeChatJid = ""
                root.activeChatName = ""
            }
        }
        function onChatDeleted(jid) {
            if (root.activeChatJid === jid) {
                root.activeChatJid = ""
                root.activeChatName = ""
            }
        }
        function onShowWindowRequested() {
            root.raiseMainWindow()
        }
        function onCallStateChanged(callState) {
            callOverlay.applyState(callState)
            if (callState && (callState.state === "INCOMING" || callState.state === "INCOMING_WA")) {
                root.raiseMainWindow()
            }
        }
    }

    // Unpaired state: centered PairingView
    PairingView {
        id: pairingView
        anchors.fill: parent
        visible: !WhatsutBridge.loggedIn
        onOpenSettingsRequested: root.openSettings()
    }

    // Paired desktop state: two-column SplitView
    SplitView {
        id: desktopSplit
        anchors.fill: parent
        visible: WhatsutBridge.loggedIn
        orientation: Qt.Horizontal

        handle: Rectangle {
            implicitWidth: 1
            implicitHeight: 1
            color: SplitHandle.pressed ? root.waPrimary : root.waBorder
        }

        ChatListPane {
            id: chatListPane
            SplitView.preferredWidth: 340
            SplitView.minimumWidth: 260
            SplitView.maximumWidth: 460
            SplitView.fillHeight: true
            selectedJid: root.activeChatJid
            onChatSelected: function(jid, name) {
                root.selectChat(jid, name)
            }
            onOpenSettingsRequested: root.openSettings()
        }

        ChatViewPane {
            id: chatViewPane
            SplitView.fillWidth: true
            SplitView.fillHeight: true
            onCallError: function(msg) {
                root.showToast(msg)
            }
        }
    }

    SettingsDialog {
        id: settingsDialog
        anchors.centerIn: Overlay.overlay
        onMinimizeToTrayUpdated: function(enabled) {
            root.minimizeToTrayEnabled = enabled
        }
    }

    CallOverlay {
        id: callOverlay
        anchors.fill: parent
    }
}
