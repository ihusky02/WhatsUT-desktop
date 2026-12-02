import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: chatListPane
    color: root.waPanelBg

    property string selectedJid: ""
    property int chatsReqId: -1
    property int startChatReqId: -1
    property string searchQuery: ""

    // Archive view & counters
    property bool showArchived: false
    property int archivedCount: 0
    property int archivedUnreadCount: 0

    // Context menu target chat
    property string ctxChatJid: ""
    property string ctxChatName: ""
    property bool ctxChatArchived: false
    property bool ctxChatMuted: false
    property bool ctxChatPinned: false
    property int ctxChatUnread: 0

    signal chatSelected(string jid, string name)
    signal openSettingsRequested()

    function focusSearch() {
        searchField.forceActiveFocus()
        searchField.selectAll()
    }

    function openNewChatDialog() {
        dlgPhone.text = ""
        dlgName.text = ""
        newChatDialog.open()
        dlgPhone.forceActiveFocus()
    }

    function refreshChats() {
        if (!WhatsutBridge.daemonConnected) return
        chatsReqId = WhatsutBridge.call("get_chats")
    }

    function openChatContextMenu(jid, name, archived, muted, pinned, unread, targetItem, posX, posY) {
        ctxChatJid = jid || ""
        ctxChatName = name || jid || ""
        ctxChatArchived = !!archived
        ctxChatMuted = !!muted
        ctxChatPinned = !!pinned
        ctxChatUnread = unread || 0
        chatContextMenu.popup(targetItem, posX, posY)
    }

    function singleLinePreview(text) {
        if (!text) return qsTr("Brak wiadomości")
        return text.replace(/[\r\n]+/g, " ").trim()
    }

    function formatTime(unixSec) {
        if (!unixSec || unixSec <= 0) return ""
        var d = new Date(unixSec * 1000)
        var now = new Date()
        var hh = ("0" + d.getHours()).slice(-2)
        var mm = ("0" + d.getMinutes()).slice(-2)
        if (d.toDateString() === now.toDateString()) {
            return hh + ":" + mm
        }
        var dd = ("0" + d.getDate()).slice(-2)
        var mo = ("0" + (d.getMonth() + 1)).slice(-2)
        return dd + "." + mo
    }

    ListModel {
        id: chatsModel
    }

    Connections {
        target: WhatsutBridge
        function onRpcResult(id, result) {
            if (id === chatListPane.chatsReqId) {
                chatListPane.chatsReqId = -1
                chatsModel.clear()
                var archCnt = 0
                var archUnread = 0
                if (Array.isArray(result)) {
                    for (var i = 0; i < result.length; i++) {
                        var item = result[i]
                        if (item.archived === undefined) item.archived = false
                        if (item.muted === undefined) item.muted = false
                        if (item.pinned === undefined) item.pinned = false
                        if (item.archived) {
                            archCnt++
                            if (item.unread_count > 0) archUnread += item.unread_count
                        }
                        chatsModel.append(item)
                    }
                }
                chatListPane.archivedCount = archCnt
                chatListPane.archivedUnreadCount = archUnread
                if (archCnt === 0 && chatListPane.showArchived) {
                    chatListPane.showArchived = false
                }
            } else if (id === chatListPane.startChatReqId) {
                chatListPane.startChatReqId = -1
                if (result && result.jid) {
                    chatListPane.showArchived = false
                    chatListPane.refreshChats()
                    chatListPane.chatSelected(result.jid, result.name || result.jid)
                }
            }
        }
        function onChatsUpdated() {
            chatListPane.refreshChats()
        }
        function onNewMessage(message) {
            chatListPane.refreshChats()
        }
        function onDaemonConnectedChanged() {
            if (WhatsutBridge.daemonConnected) {
                chatListPane.refreshChats()
            }
        }
        function onWaStatusChanged() {
            if (WhatsutBridge.loggedIn && WhatsutBridge.daemonConnected && chatsModel.count === 0) {
                chatListPane.refreshChats()
            }
        }
    }

    Component.onCompleted: {
        if (WhatsutBridge.daemonConnected && WhatsutBridge.loggedIn) {
            refreshChats()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top sidebar header
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            color: root.waPrimary

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 14
                    rightMargin: 8
                }
                spacing: 8

                Image {
                    source: "qrc:/assets/logo.svg"
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    sourceSize: Qt.size(64, 64)
                }

                Label {
                    text: "WhatsUT"
                    color: "#FFFFFF"
                    font.pixelSize: 18
                    font.bold: true
                    Layout.fillWidth: true
                }

                ToolButton {
                    text: "↻"
                    font.pixelSize: 18
                    contentItem: Text {
                        text: parent.text
                        font: parent.font
                        color: "#FFFFFF"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Synchronizuj kontakty i czaty")
                    onClicked: {
                        WhatsutBridge.call("sync_contacts")
                        chatListPane.refreshChats()
                    }
                }

                ToolButton {
                    text: "+"
                    font.pixelSize: 22
                    font.bold: true
                    contentItem: Text {
                        text: parent.text
                        font: parent.font
                        color: "#FFFFFF"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Nowa konwersacja (Ctrl+N)")
                    onClicked: chatListPane.openNewChatDialog()
                }

                ToolButton {
                    text: "⚙"
                    font.pixelSize: 18
                    contentItem: Text {
                        text: parent.text
                        font: parent.font
                        color: "#FFFFFF"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Ustawienia (Ctrl+,)")
                    onClicked: chatListPane.openSettingsRequested()
                }
            }
        }

        // Compact network status strip
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            color: root.networkBadgeColor()

            Label {
                anchors.centerIn: parent
                text: root.networkBadgeText()
                color: "#FFFFFF"
                font.pixelSize: 11
                font.bold: true
            }
        }

        // Search bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            color: "#F7F8FA"

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                    topMargin: 6
                    bottomMargin: 6
                }
                spacing: 4

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: "#FFFFFF"
                    border.color: searchField.activeFocus ? root.waPrimary : "#DCE1E5"
                    border.width: 1

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 6
                        }
                        spacing: 6

                        Text {
                            text: "🔍"
                            renderType: Text.NativeRendering
                            font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                            font.pixelSize: 13
                        }

                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: 13
                            color: "#111B21"
                            selectByMouse: true
                            clip: true
                            onTextChanged: chatListPane.searchQuery = text.trim().toLowerCase()
                            Keys.onEscapePressed: {
                                text = ""
                                focus = false
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: qsTr("Szukaj konwersacji... (Ctrl+F)")
                                color: "#8696A0"
                                font.pixelSize: 13
                                visible: searchField.text.length === 0
                            }
                        }

                        ToolButton {
                            visible: searchField.text.length > 0
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            text: "✕"
                            font.pixelSize: 12
                            onClicked: searchField.text = ""
                        }
                    }
                }
            }

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 1
                color: root.waBorder
            }
        }

        // Archive entry row (visible in main view when at least 1 chat is archived)
        Rectangle {
            visible: !chatListPane.showArchived && chatListPane.archivedCount > 0 && chatListPane.searchQuery.length === 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 46 : 0
            color: archiveEntryMouse.containsMouse ? "#EDF5F3" : "#F8FAFA"

            MouseArea {
                id: archiveEntryMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chatListPane.showArchived = true
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 16
                    rightMargin: 16
                }
                spacing: 12

                Text {
                    text: "📦"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.pixelSize: 16
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                }

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Zarchiwizowane")
                    font.pixelSize: 14
                    font.bold: true
                    color: root.waPrimary
                }

                Rectangle {
                    visible: chatListPane.archivedUnreadCount > 0
                    Layout.preferredWidth: Math.max(20, archUnreadLbl.implicitWidth + 10)
                    Layout.preferredHeight: 20
                    radius: 10
                    color: root.waAccent

                    Label {
                        id: archUnreadLbl
                        anchors.centerIn: parent
                        text: chatListPane.archivedUnreadCount > 99 ? "99+" : String(chatListPane.archivedUnreadCount)
                        color: "#FFFFFF"
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                Label {
                    text: String(chatListPane.archivedCount)
                    font.pixelSize: 12
                    font.bold: true
                    color: "#667781"
                }
            }

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 1
                color: root.waBorder
            }
        }

        // Back-from-Archive header bar (visible when viewing archived chats)
        Rectangle {
            visible: chatListPane.showArchived
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 46 : 0
            color: "#E7F3F0"

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 8
                    rightMargin: 14
                }
                spacing: 6

                ToolButton {
                    text: "←"
                    font.pixelSize: 18
                    font.bold: true
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Powrót do wszystkich konwersacji")
                    onClicked: chatListPane.showArchived = false
                }

                Label {
                    Layout.fillWidth: true
                    text: qsTr("Zarchiwizowane (%1)").arg(chatListPane.archivedCount)
                    font.pixelSize: 14
                    font.bold: true
                    color: root.waPrimary
                }
            }

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 1
                color: root.waBorder
            }
        }

        // Chat list
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: chatsListView
                anchors.fill: parent
                clip: true
                model: chatsModel
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                delegate: Rectangle {
                    id: chatRow
                    readonly property bool isArchived: model.archived === true
                    readonly property bool isMuted: model.muted === true
                    readonly property bool isPinned: model.pinned === true
                    readonly property bool matchesFilter: {
                        if (chatListPane.searchQuery.length > 0) {
                            var nm = (model.name || "").toLowerCase()
                            var lm = (model.last_message || "").toLowerCase()
                            return nm.indexOf(chatListPane.searchQuery) !== -1 || lm.indexOf(chatListPane.searchQuery) !== -1
                        }
                        return isArchived === chatListPane.showArchived
                    }
                    readonly property bool isSelected: model.jid === chatListPane.selectedJid

                    visible: matchesFilter
                    width: chatsListView.width
                    height: matchesFilter ? 70 : 0
                    clip: true
                    color: isSelected
                           ? "#E7F3F0"
                           : (rowMouse.containsMouse ? "#F5F6F6" : (isPinned ? "#FAFDFB" : "#FFFFFF"))

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                chatListPane.openChatContextMenu(
                                    model.jid,
                                    model.name || model.jid,
                                    model.archived === true,
                                    model.muted === true,
                                    model.pinned === true,
                                    model.unread_count || 0,
                                    chatRow,
                                    mouse.x,
                                    mouse.y
                                )
                                return
                            }
                            chatListPane.chatSelected(model.jid, model.name || model.jid)
                        }
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 14
                            topMargin: 8
                            bottomMargin: 8
                        }
                        spacing: 12

                        // Avatar circle
                        Rectangle {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            radius: 23
                            color: root.avatarColorFor(model.name || model.jid)

                            Label {
                                anchors.centerIn: parent
                                text: (model.name && model.name.length > 0)
                                      ? model.name.charAt(0).toUpperCase()
                                      : "?"
                                color: "#FFFFFF"
                                font.pixelSize: 18
                                font.bold: true
                            }
                        }

                        // Name & single-line preview
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Label {
                                    Layout.fillWidth: true
                                    text: model.name || model.jid
                                    textFormat: Text.PlainText
                                    renderType: root.hasEmoji(text) ? Text.NativeRendering : Text.QtRendering
                                    font.hintingPreference: Font.PreferNoHinting
                                    font.pixelSize: 14
                                    font.bold: model.unread_count > 0
                                    color: "#111B21"
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: chatRow.isArchived && chatListPane.searchQuery.length > 0
                                    Layout.preferredWidth: archChipLbl.implicitWidth + 10
                                    Layout.preferredHeight: 18
                                    radius: 4
                                    color: "#E3F2EF"

                                    Label {
                                        id: archChipLbl
                                        anchors.centerIn: parent
                                        text: qsTr("Archiwum")
                                        font.pixelSize: 10
                                        color: root.waPrimary
                                    }
                                }

                                Label {
                                    text: chatListPane.formatTime(model.last_timestamp)
                                    font.pixelSize: 11
                                    color: (model.unread_count > 0 && !chatRow.isMuted) ? root.waPrimary : "#667781"
                                    font.bold: model.unread_count > 0 && !chatRow.isMuted
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Label {
                                    Layout.fillWidth: true
                                    text: chatListPane.singleLinePreview(model.last_message)
                                    textFormat: Text.PlainText
                                    renderType: root.hasEmoji(text) ? Text.NativeRendering : Text.QtRendering
                                    font.hintingPreference: Font.PreferNoHinting
                                    font.pixelSize: 13
                                    color: model.unread_count > 0 ? "#111B21" : "#667781"
                                    font.bold: model.unread_count > 0
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: chatRow.isPinned
                                    text: "📌"
                                    textFormat: Text.PlainText
                                    renderType: Text.NativeRendering
                                    font.pixelSize: 13
                                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                                }

                                Text {
                                    visible: chatRow.isMuted
                                    text: "🔇"
                                    textFormat: Text.PlainText
                                    renderType: Text.NativeRendering
                                    font.pixelSize: 13
                                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                                    opacity: 0.78
                                }

                                Rectangle {
                                    visible: model.unread_count > 0
                                    Layout.preferredWidth: Math.max(20, unreadLbl.implicitWidth + 10)
                                    Layout.preferredHeight: 20
                                    radius: 10
                                    color: chatRow.isMuted ? "#90A4AE" : root.waAccent

                                    Label {
                                        id: unreadLbl
                                        anchors.centerIn: parent
                                        text: model.unread_count > 99 ? "99+" : String(model.unread_count)
                                        color: "#FFFFFF"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors {
                            left: parent.left
                            leftMargin: 70
                            right: parent.right
                            bottom: parent.bottom
                        }
                        height: 1
                        color: "#EEF1F3"
                    }
                }
            }

            // Empty placeholder
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 48
                visible: chatsModel.count === 0
                spacing: 10

                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: "#667781"
                    font.pixelSize: 13
                    text: qsTr("Brak konwersacji.\nKliknij '+' w górnym pasku (Ctrl+N), aby rozpocząć nowy czat lub poczekaj na synchronizację historii.")
                }
            }
        }
    }

    // Compact single-line right-click context menu for conversations
    Menu {
        id: chatContextMenu
        width: 184

        MenuItem {
            height: 40
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "📌"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: chatListPane.ctxChatPinned ? qsTr("Odepnij") : qsTr("Przypnij")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: {
                WhatsutBridge.call("pin_chat", {
                    "jid": chatListPane.ctxChatJid,
                    "pinned": !chatListPane.ctxChatPinned
                })
            }
        }

        MenuItem {
            height: 40
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: chatListPane.ctxChatMuted ? "🔔" : "🔇"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: chatListPane.ctxChatMuted ? qsTr("Odcisz") : qsTr("Wycisz")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: {
                WhatsutBridge.call("mute_chat", {
                    "jid": chatListPane.ctxChatJid,
                    "muted": !chatListPane.ctxChatMuted
                })
            }
        }

        MenuItem {
            height: 40
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: chatListPane.ctxChatArchived ? "📤" : "📦"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: chatListPane.ctxChatArchived ? qsTr("Przywróć") : qsTr("Archiwizuj")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: {
                WhatsutBridge.call("archive_chat", {
                    "jid": chatListPane.ctxChatJid,
                    "archived": !chatListPane.ctxChatArchived
                })
            }
        }

        MenuItem {
            visible: chatListPane.ctxChatUnread > 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Label {
                    text: "✓"
                    font.pixelSize: 15
                    font.bold: true
                    color: root.waPrimary
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Przeczytane")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: {
                WhatsutBridge.call("mark_read", { "jid": chatListPane.ctxChatJid })
            }
        }

        MenuSeparator {}

        MenuItem {
            height: 40
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "🗑"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Usuń")
                    font.pixelSize: 13
                    font.bold: true
                    color: "#C62828"
                    maximumLineCount: 1
                }
            }
            onTriggered: deleteChatDialog.open()
        }
    }

    // Delete conversation confirmation dialog
    Dialog {
        id: deleteChatDialog
        title: qsTr("Usunąć konwersację?")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: 420
        standardButtons: Dialog.Cancel

        ColumnLayout {
            width: parent.width
            spacing: 14

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                color: "#333333"
                text: qsTr("Czy na pewno chcesz usunąć konwersację z „%1”?\nUsunie to lokalną historię wiadomości i pobrane załączniki w aplikacji WhatsUT.").arg(chatListPane.ctxChatName)
            }

            Button {
                Layout.fillWidth: true
                text: qsTr("Usuń")
                highlighted: true
                Material.background: "#C62828"
                Material.foreground: "#FFFFFF"
                onClicked: {
                    WhatsutBridge.call("delete_chat", {
                        "jid": chatListPane.ctxChatJid
                    })
                    deleteChatDialog.close()
                }
            }
        }
    }

    // New Chat dialog
    Dialog {
        id: newChatDialog
        title: qsTr("Nowa konwersacja")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: 400
        standardButtons: Dialog.Cancel

        ColumnLayout {
            width: parent.width
            spacing: 12

            Label {
                Layout.fillWidth: true
                text: qsTr("Podaj numer telefonu w formacie międzynarodowym bez znaku plus:")
                font.pixelSize: 13
                color: "#54656F"
                wrapMode: Text.WordWrap
            }

            TextField {
                id: dlgPhone
                Layout.fillWidth: true
                placeholderText: qsTr("np. 48500123456")
                selectByMouse: true
                onAccepted: {
                    if (dlgPhone.text.trim().length >= 7) {
                        openChatBtn.clicked()
                    }
                }
            }

            TextField {
                id: dlgName
                Layout.fillWidth: true
                placeholderText: qsTr("Nazwa kontaktu (opcjonalnie)")
                selectByMouse: true
                onAccepted: {
                    if (dlgPhone.text.trim().length >= 7) {
                        openChatBtn.clicked()
                    }
                }
            }

            Button {
                id: openChatBtn
                Layout.fillWidth: true
                text: qsTr("Otwórz czat")
                highlighted: true
                Material.background: root.waPrimary
                Material.foreground: "#FFFFFF"
                enabled: dlgPhone.text.trim().length >= 7
                onClicked: {
                    chatListPane.startChatReqId = WhatsutBridge.call("start_chat", {
                        "phone": dlgPhone.text.trim(),
                        "name": dlgName.text.trim()
                    })
                    newChatDialog.close()
                }
            }
        }
    }
}
