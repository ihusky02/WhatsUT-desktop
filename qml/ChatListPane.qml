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
                if (Array.isArray(result)) {
                    for (var i = 0; i < result.length; i++) {
                        chatsModel.append(result[i])
                    }
                }
            } else if (id === chatListPane.startChatReqId) {
                chatListPane.startChatReqId = -1
                if (result && result.jid) {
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

                        Label {
                            text: "🔍"
                            font.pixelSize: 13
                            color: "#77838B"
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
                    readonly property bool matchesFilter: {
                        if (chatListPane.searchQuery.length === 0) return true
                        var nm = (model.name || "").toLowerCase()
                        var lm = (model.last_message || "").toLowerCase()
                        return nm.indexOf(chatListPane.searchQuery) !== -1 || lm.indexOf(chatListPane.searchQuery) !== -1
                    }
                    readonly property bool isSelected: model.jid === chatListPane.selectedJid

                    visible: matchesFilter
                    width: chatsListView.width
                    height: matchesFilter ? 70 : 0
                    color: isSelected
                           ? "#E7F3F0"
                           : (rowMouse.containsMouse ? "#F5F6F6" : "#FFFFFF")

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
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

                        // Name & preview
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Label {
                                    Layout.fillWidth: true
                                    text: model.name || model.jid
                                    font.pixelSize: 14
                                    font.bold: model.unread_count > 0
                                    color: "#111B21"
                                    elide: Text.ElideRight
                                }

                                Label {
                                    text: chatListPane.formatTime(model.last_timestamp)
                                    font.pixelSize: 11
                                    color: model.unread_count > 0 ? root.waPrimary : "#667781"
                                    font.bold: model.unread_count > 0
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Label {
                                    Layout.fillWidth: true
                                    text: model.last_message || qsTr("Brak wiadomości")
                                    font.pixelSize: 13
                                    color: model.unread_count > 0 ? "#111B21" : "#667781"
                                    font.bold: model.unread_count > 0
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: model.unread_count > 0
                                    Layout.preferredWidth: Math.max(20, unreadLbl.implicitWidth + 10)
                                    Layout.preferredHeight: 20
                                    radius: 10
                                    color: root.waAccent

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
