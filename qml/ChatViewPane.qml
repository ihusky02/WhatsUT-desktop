import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: chatViewPane
    color: root.waChatBg

    property string chatJid: ""
    property string chatName: ""
    property int loadReqId: -1
    property int olderReqId: -1
    property int presenceReqId: -1
    property int callReqId: -1
    property int messageLimit: 100
    property bool keepScrollOnReload: false
    property string historyHint: ""

    // Context menu target message
    property string ctxMsgId: ""
    property string ctxMsgText: ""
    property string ctxLocalPath: ""

    // Contact live presence state
    property bool contactOnline: false
    property double contactLastSeen: 0
    property string contactChatState: ""
    property bool contactPresenceKnown: false
    readonly property bool isGroupChat: chatJid.indexOf("@g.us") !== -1

    signal callError(string msg)

    ListModel {
        id: messagesModel
    }

    function openChat(jid, name) {
        if (!jid) return
        if (chatJid === jid) {
            chatName = name || chatName || jid
            msgInput.forceActiveFocus()
            return
        }
        chatJid = jid
        chatName = name || jid
        messageLimit = 100
        historyHint = ""
        contactOnline = false
        contactLastSeen = 0
        contactChatState = ""
        contactPresenceKnown = false
        messagesModel.clear()
        loadMessages(true)
        requestPresence()
        msgInput.forceActiveFocus()
    }

    function requestPresence() {
        if (!chatJid || isGroupChat || !WhatsutBridge.daemonConnected) return
        presenceReqId = WhatsutBridge.call("subscribe_presence", { "jid": chatJid })
    }

    function applyPresence(p) {
        if (!p || (p.jid && p.jid !== chatViewPane.chatJid)) return
        contactOnline = !!p.online
        contactLastSeen = p.last_seen || 0
        contactChatState = p.chat_state || ""
        contactPresenceKnown = !!p.known || contactOnline || contactLastSeen > 0 || contactChatState.length > 0
    }

    function formatLastSeen(unixSec) {
        if (!unixSec || unixSec <= 0) return ""
        var d = new Date(unixSec * 1000)
        var now = new Date()
        var hh = ("0" + d.getHours()).slice(-2)
        var mm = ("0" + d.getMinutes()).slice(-2)
        if (d.toDateString() === now.toDateString()) {
            return qsTr("ostatnio aktywny dziś o ") + hh + ":" + mm
        }
        var yesterday = new Date(now.getTime() - 86400000)
        if (d.toDateString() === yesterday.toDateString()) {
            return qsTr("ostatnio aktywny wczoraj o ") + hh + ":" + mm
        }
        var dd = ("0" + d.getDate()).slice(-2)
        var mo = ("0" + (d.getMonth() + 1)).slice(-2)
        return qsTr("ostatnio aktywny ") + dd + "." + mo + " o " + hh + ":" + mm
    }

    function presenceSubtitleText() {
        if (!WhatsutBridge.daemonConnected || !WhatsutBridge.waConnected) {
            return root.networkBadgeText()
        }
        if (!isGroupChat && contactPresenceKnown) {
            if (contactChatState === "composing") return qsTr("pisze...")
            if (contactChatState === "recording") return qsTr("nagrywa audio...")
            if (contactOnline) return qsTr("aktywny teraz")
            if (contactLastSeen > 0) return formatLastSeen(contactLastSeen)
        }
        return isGroupChat ? qsTr("Czat grupowy") : root.networkBadgeText()
    }

    function applyReceiptUpdate(receipt) {
        if (!receipt || receipt.chat_jid !== chatViewPane.chatJid) return
        var ids = receipt.message_ids
        var status = receipt.status || ""
        if (!Array.isArray(ids) || ids.length === 0 || status.length === 0) return
        var idSet = {}
        for (var k = 0; k < ids.length; k++) {
            idSet[ids[k]] = true
        }
        for (var i = 0; i < messagesModel.count; i++) {
            var cur = messagesModel.get(i)
            if (idSet[cur.id]) {
                messagesModel.setProperty(i, "receipt_status", status)
            }
        }
    }

    function applyReactionUpdate(reaction) {
        if (!reaction || (reaction.chat_jid && reaction.chat_jid !== chatViewPane.chatJid)) return
        var mid = reaction.message_id || ""
        if (mid.length === 0) return
        var rxText = reaction.reactions || ""
        for (var i = 0; i < messagesModel.count; i++) {
            var cur = messagesModel.get(i)
            if (cur.id === mid) {
                messagesModel.setProperty(i, "reactions", rxText)
                return
            }
        }
    }

    function sendReaction(msgId, emoji) {
        if (!msgId || msgId.indexOf("local-") === 0) return
        WhatsutBridge.call("send_reaction", {
            "jid": chatViewPane.chatJid,
            "message_id": msgId,
            "emoji": emoji
        })
    }

    function openContextMenuFor(msgId, msgText, localPath, targetItem, posX, posY) {
        ctxMsgId = msgId || ""
        ctxMsgText = msgText || ""
        ctxLocalPath = localPath || ""
        if (targetItem) {
            msgContextMenu.popup(targetItem, posX, posY)
        } else {
            msgContextMenu.popup()
        }
    }

    function openQuickReactionPopup(msgId, targetItem) {
        if (!msgId || msgId.indexOf("local-") === 0) return
        ctxMsgId = msgId
        if (targetItem) {
            var mapped = targetItem.mapToItem(chatViewPane, 0, 0)
            var px = Math.max(12, Math.min(chatViewPane.width - quickReactionPopup.width - 12, mapped.x - quickReactionPopup.width / 2 + targetItem.width / 2))
            var py = Math.max(66, mapped.y - quickReactionPopup.height - 6)
            quickReactionPopup.x = px
            quickReactionPopup.y = py
        }
        quickReactionPopup.open()
    }

    function openReactionEmojiPicker(msgId) {
        if (!msgId || msgId.indexOf("local-") === 0) return
        ctxMsgId = msgId
        reactionEmojiPicker.x = Math.max(16, (chatViewPane.width - reactionEmojiPicker.width) / 2)
        reactionEmojiPicker.y = Math.max(70, (chatViewPane.height - reactionEmojiPicker.height) / 2)
        reactionEmojiPicker.open()
    }

    function insertComposerEmoji(emoji) {
        if (!emoji) return
        var pos = msgInput.cursorPosition
        msgInput.insert(pos, emoji)
        msgInput.forceActiveFocus()
    }

    function loadMessages(scrollToBottom) {
        if (!chatJid || !WhatsutBridge.daemonConnected) return
        keepScrollOnReload = (scrollToBottom === false)
        loadReqId = WhatsutBridge.call("get_messages", {
            "jid": chatJid,
            "limit": messageLimit,
            "offset": 0
        })
    }

    function requestOlderHistory() {
        if (!chatJid || !WhatsutBridge.daemonConnected) return
        messageLimit = Math.min(messageLimit + 100, 500)
        historyHint = qsTr("Pobieranie starszych wiadomości z telefonu głównego...")
        olderReqId = WhatsutBridge.call("request_older_history", {
            "jid": chatJid,
            "count": 50
        })
        loadMessages(false)
    }

    function upsertMessage(msg) {
        if (!msg || msg.chat_jid !== chatViewPane.chatJid) return

        // Update existing bubble in-place (by id or old_id) so ListView never jumps to top
        var oldId = msg.old_id || ""
        for (var i = 0; i < messagesModel.count; i++) {
            var curId = messagesModel.get(i).id
            if (curId === msg.id || (oldId !== "" && curId === oldId)) {
                messagesModel.set(i, msg)
                return
            }
        }

        // Brand-new message: append and auto-scroll only if mine or user is near bottom
        var distFromBottom = msgListView.contentHeight - (msgListView.contentY + msgListView.height)
        var shouldScroll = (msg.from_me === true) || msgListView.atYEnd || distFromBottom < 140
        messagesModel.append(msg)
        if (shouldScroll) {
            Qt.callLater(function() {
                msgListView.positionViewAtEnd()
            })
        }
    }

    function mergeMessages(result, scrollToBottom) {
        if (!Array.isArray(result)) return

        if (messagesModel.count === 0) {
            for (var i = 0; i < result.length; i++) {
                messagesModel.append(result[i])
            }
            Qt.callLater(function() {
                msgListView.positionViewAtEnd()
            })
            return
        }

        var savedY = msgListView.contentY
        var savedH = msgListView.contentHeight
        var wasAtEnd = msgListView.atYEnd

        var existing = {}
        for (var k = 0; k < messagesModel.count; k++) {
            existing[messagesModel.get(k).id] = k
        }
        var firstTs = messagesModel.get(0).timestamp
        var insertAt = 0

        for (var j = 0; j < result.length; j++) {
            var m = result[j]
            if (existing[m.id] !== undefined) {
                var idx = existing[m.id]
                var cur = messagesModel.get(idx)
                if (cur.media_status !== m.media_status || cur.local_path !== m.local_path ||
                    cur.text !== m.text || cur.receipt_status !== m.receipt_status ||
                    (cur.reactions || "") !== (m.reactions || "")) {
                    messagesModel.set(idx, m)
                }
            } else if (m.timestamp <= firstTs) {
                messagesModel.insert(insertAt, m)
                insertAt++
                existing = {}
                for (var r = 0; r < messagesModel.count; r++) {
                    existing[messagesModel.get(r).id] = r
                }
            } else {
                messagesModel.append(m)
                existing[m.id] = messagesModel.count - 1
            }
        }

        Qt.callLater(function() {
            if (scrollToBottom || wasAtEnd) {
                msgListView.positionViewAtEnd()
            } else {
                var deltaH = msgListView.contentHeight - savedH
                if (deltaH > 0) {
                    msgListView.contentY = savedY + deltaH
                }
            }
        })
    }

    function mediaTypeLabel(mt) {
        if (mt === "image") return qsTr("Zdjęcie")
        if (mt === "video") return qsTr("Wideo")
        if (mt === "audio") return qsTr("Audio")
        return qsTr("Dokument")
    }

    function formatClock(unixSec) {
        if (!unixSec || unixSec <= 0) return ""
        var d = new Date(unixSec * 1000)
        return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
    }

    function receiptTooltip(rs) {
        if (rs === "READ") return qsTr("Odczytano")
        if (rs === "DELIVERED") return qsTr("Dostarczono na urządzenie")
        return qsTr("Wysłano na serwer")
    }

    function pickAndSendMedia(mediaType) {
        if (!chatJid) return
        var path = WhatsutBridge.pickFile(mediaType)
        if (!path || path.length === 0) return
        var actualType = (mediaType === "all") ? WhatsutBridge.detectMediaType(path) : mediaType
        WhatsutBridge.call("send_media", {
            "jid": chatViewPane.chatJid,
            "file_path": path,
            "media_type": actualType,
            "caption": msgInput.text.trim(),
            "force": false
        })
        if (msgInput.text.trim().length > 0) {
            msgInput.text = ""
        }
    }

    function sendCurrentText() {
        var txt = msgInput.text.trim()
        if (txt.length === 0 || !chatJid) return
        msgInput.text = ""
        WhatsutBridge.call("send_text", {
            "jid": chatViewPane.chatJid,
            "text": txt
        })
    }

    Connections {
        target: WhatsutBridge
        function onRpcResult(id, result) {
            if (id === chatViewPane.loadReqId) {
                chatViewPane.loadReqId = -1
                chatViewPane.mergeMessages(result, !chatViewPane.keepScrollOnReload)
            } else if (id === chatViewPane.olderReqId) {
                chatViewPane.olderReqId = -1
                chatViewPane.historyHint = qsTr("Wysłano żądanie do głównego urządzenia — wiadomości pojawią się za chwilę")
            } else if (id === chatViewPane.presenceReqId) {
                chatViewPane.presenceReqId = -1
                chatViewPane.applyPresence(result)
            } else if (id === chatViewPane.callReqId) {
                chatViewPane.callReqId = -1
            }
        }
        function onRpcError(id, message) {
            if (id === chatViewPane.olderReqId) {
                chatViewPane.olderReqId = -1
                chatViewPane.historyHint = message
            } else if (id === chatViewPane.callReqId) {
                chatViewPane.callReqId = -1
                chatViewPane.callError(message)
            }
        }
        function onWaStatusChanged() {
            if (WhatsutBridge.waConnected && chatViewPane.chatJid.length > 0) {
                chatViewPane.requestPresence()
            }
        }
        function onNewMessage(message) {
            chatViewPane.upsertMessage(message)
        }
        function onMediaUpdated(message) {
            chatViewPane.upsertMessage(message)
        }
        function onPresenceUpdated(presence) {
            chatViewPane.applyPresence(presence)
        }
        function onReceiptUpdated(receipt) {
            chatViewPane.applyReceiptUpdate(receipt)
        }
        function onReactionUpdated(reaction) {
            chatViewPane.applyReactionUpdate(reaction)
        }
        function onChatDeleted(jid) {
            if (jid && jid === chatViewPane.chatJid) {
                chatViewPane.chatJid = ""
                chatViewPane.chatName = ""
                chatViewPane.historyHint = ""
                messagesModel.clear()
            }
        }
        function onHistorySynced(chatJids) {
            if (chatViewPane.chatJid.length > 0 &&
                (!chatJids || chatJids.length === 0 || chatJids.indexOf(chatViewPane.chatJid) !== -1)) {
                chatViewPane.historyHint = ""
                chatViewPane.loadMessages(false)
            }
        }
    }

    // Empty state when no conversation is selected
    Rectangle {
        anchors.fill: parent
        visible: chatViewPane.chatJid.length === 0
        color: "#F0F2F5"

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(460, parent.width - 64)
            spacing: 16

            Image {
                Layout.alignment: Qt.AlignHCenter
                source: "qrc:/assets/logo.svg"
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                sourceSize: Qt.size(256, 256)
                opacity: 0.92
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "WhatsUT dla Ubuntu"
                font.pixelSize: 26
                font.bold: true
                color: "#2A3942"
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                font.pixelSize: 14
                color: "#667781"
                text: qsTr("Wybierz konwersację z listy po lewej stronie lub rozpocznij nową (Ctrl+N).\n\nObsługuje wiadomości w czasie rzeczywistym, reakcje emoji, kropki statusu doręczenia/odczytania, przeciąganie plików oraz szyfrowane połączenia audio P2P z WhatsUT na Ubuntu Touch.")
            }
        }
    }

    // Active chat layout
    ColumnLayout {
        anchors.fill: parent
        visible: chatViewPane.chatJid.length > 0
        spacing: 0

        // Chat top header bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            color: root.waHeaderBg

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 16
                    rightMargin: 12
                }
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 20
                    color: root.avatarColorFor(chatViewPane.chatName || chatViewPane.chatJid)

                    Label {
                        anchors.centerIn: parent
                        text: (chatViewPane.chatName && chatViewPane.chatName.length > 0)
                              ? chatViewPane.chatName.charAt(0).toUpperCase()
                              : "?"
                        color: "#FFFFFF"
                        font.pixelSize: 16
                        font.bold: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: chatViewPane.chatName || chatViewPane.chatJid
                        textFormat: Text.PlainText
                        renderType: root.hasEmoji(text) ? Text.NativeRendering : Text.QtRendering
                        font.pixelSize: 15
                        font.bold: true
                        color: "#111B21"
                        elide: Text.ElideRight
                    }

                    Label {
                        Layout.fillWidth: true
                        text: chatViewPane.presenceSubtitleText()
                        font.pixelSize: 12
                        color: (chatViewPane.contactOnline || chatViewPane.contactChatState.length > 0)
                               ? root.waPrimary
                               : "#667781"
                        font.bold: chatViewPane.contactChatState.length > 0
                        elide: Text.ElideRight
                    }
                }

                Button {
                    visible: !chatViewPane.isGroupChat
                    enabled: WhatsutBridge.daemonConnected && WhatsutBridge.waConnected
                    flat: true
                    text: qsTr("📞 Zadzwoń (P2P)")
                    font.pixelSize: 13
                    Material.foreground: root.waPrimary
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Szyfrowane połączenie audio WhatsUT-do-WhatsUT")
                    onClicked: {
                        chatViewPane.callReqId = WhatsutBridge.call("start_audio_call", {
                            "jid": chatViewPane.chatJid,
                            "name": chatViewPane.chatName
                        })
                    }
                }

                ToolButton {
                    id: headerAttachBtn
                    text: "📎"
                    font.pixelSize: 18
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Wyślij załącznik")
                    onClicked: attachMenu.popup(headerAttachBtn, 0, headerAttachBtn.height)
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

        // Messages area
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: msgListView
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                topMargin: 10
                bottomMargin: 12
                spacing: 8
                clip: true
                model: messagesModel
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                header: Item {
                    width: msgListView.width
                    height: olderCol.implicitHeight + 14

                    ColumnLayout {
                        id: olderCol
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                        }
                        spacing: 6

                        Button {
                            Layout.alignment: Qt.AlignHCenter
                            text: qsTr("Załaduj starsze wiadomości")
                            highlighted: true
                            Material.background: root.waPrimary
                            Material.foreground: "#FFFFFF"
                            font.pixelSize: 12
                            onClicked: chatViewPane.requestOlderHistory()
                        }

                        Label {
                            visible: chatViewPane.historyHint.length > 0
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            color: "#54656F"
                            text: chatViewPane.historyHint
                        }
                    }
                }

                delegate: Item {
                    id: msgRow
                    width: msgListView.width
                    height: bubble.height + (hasReactions ? 22 : 4)

                    readonly property bool isMine: model.from_me === true
                    readonly property bool hasMedia: (model.media_type || "") !== ""
                    readonly property bool hasReactions: (model.reactions || "").length > 0
                    readonly property bool canReact: (model.id || "").indexOf("local-") !== 0

                    readonly property real maxBubbleWidth: Math.min(msgListView.width * 0.68, 560)

                    TextMetrics {
                        id: textMeasure
                        font.pixelSize: 14
                        text: model.text || ""
                    }

                    HoverHandler {
                        id: rowHover
                    }

                    // Subtle hover quick-react button beside the bubble
                    ToolButton {
                        id: quickReactBtn
                        visible: rowHover.hovered && msgRow.canReact
                        anchors.verticalCenter: bubble.verticalCenter
                        anchors.right: isMine ? bubble.left : undefined
                        anchors.rightMargin: isMine ? 4 : 0
                        anchors.left: isMine ? undefined : bubble.right
                        anchors.leftMargin: isMine ? 0 : 4
                        width: 32
                        height: 32
                        contentItem: Text {
                            text: "😊"
                            textFormat: Text.PlainText
                            renderType: Text.NativeRendering
                            font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                            font.pixelSize: 16
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Zareaguj emoji")
                        onClicked: chatViewPane.openQuickReactionPopup(model.id, quickReactBtn)
                    }

                    Rectangle {
                        id: bubble
                        width: {
                            var desired = Math.max(
                                hasMedia ? 300 : 0,
                                textMeasure.width + 28,
                                150
                            )
                            return Math.min(msgRow.maxBubbleWidth, desired)
                        }
                        height: contentCol.implicitHeight + 16
                        radius: 10
                        color: isMine ? root.waBubbleOut : root.waBubbleIn
                        border.color: isMine ? "#C8E6B3" : "#E4E6E8"
                        border.width: 1
                        anchors.right: isMine ? parent.right : undefined
                        anchors.left: isMine ? undefined : parent.left

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: function(mouse) {
                                chatViewPane.openContextMenuFor(model.id, model.text, model.local_path, bubble, mouse.x, mouse.y)
                            }
                        }

                        Column {
                            id: contentCol
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: 10
                            }
                            spacing: 6

                            // Sender name inside group chats
                            Label {
                                visible: chatViewPane.isGroupChat && !isMine && (model.sender_name || "").length > 0
                                width: parent.width
                                text: model.sender_name || ""
                                font.pixelSize: 12
                                font.bold: true
                                color: root.avatarColorFor(model.sender_name || model.sender)
                                elide: Text.ElideRight
                            }

                            // Media attachment card
                            Item {
                                visible: hasMedia
                                width: parent.width
                                height: hasMedia ? mediaBox.height : 0

                                Rectangle {
                                    id: mediaBox
                                    width: parent.width
                                    height: {
                                        if (model.media_type === "image" && (model.media_status === "DOWNLOADED" || model.media_status === "SENT") && model.local_path) {
                                            return 240
                                        }
                                        if (model.media_type === "image" || model.media_type === "video") {
                                            return 180
                                        }
                                        return 72
                                    }
                                    radius: 8
                                    color: "#263238"
                                    clip: true

                                    // Downloaded / sent local image
                                    Image {
                                        anchors.fill: parent
                                        visible: model.media_type === "image" &&
                                                 (model.media_status === "DOWNLOADED" || model.media_status === "SENT") &&
                                                 (model.local_path || "") !== ""
                                        source: visible ? ("file://" + model.local_path) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                    }

                                    // Blurred-look JPEGThumbnail while pending download
                                    Image {
                                        anchors.fill: parent
                                        visible: (model.media_status === "PENDING_DOWNLOAD" || model.media_status === "DOWNLOADING") &&
                                                 (model.thumbnail_b64 || "") !== ""
                                        source: visible ? ("data:image/jpeg;base64," + model.thumbnail_b64) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                        opacity: 0.45
                                    }

                                    // Status overlay for pending/uploading/non-image
                                    Rectangle {
                                        anchors.fill: parent
                                        visible: !(model.media_type === "image" &&
                                                   (model.media_status === "DOWNLOADED" || model.media_status === "SENT") &&
                                                   (model.local_path || "") !== "")
                                        color: "#8C000000"

                                        Column {
                                            anchors.centerIn: parent
                                            width: parent.width - 20
                                            spacing: 4

                                            Label {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                font.pixelSize: 22
                                                color: "#FFFFFF"
                                                text: {
                                                    if (model.media_status === "PENDING_DOWNLOAD") return "⬇"
                                                    if (model.media_status === "WAITING_FOR_WIFI") return "⏳"
                                                    if (model.media_status === "DOWNLOADING" || model.media_status === "UPLOADING") return "⟳"
                                                    if (model.media_status === "FAILED") return "⚠"
                                                    if (model.media_type === "video") return "🎥"
                                                    if (model.media_type === "audio") return "🎵"
                                                    return "📄"
                                                }
                                            }

                                            Label {
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.WordWrap
                                                color: "#FFFFFF"
                                                font.pixelSize: 12
                                                font.bold: true
                                                text: {
                                                    var sz = WhatsutBridge.formatFileSize(model.file_size || 0)
                                                    var kind = chatViewPane.mediaTypeLabel(model.media_type)
                                                    if (model.media_status === "PENDING_DOWNLOAD") {
                                                        return kind + " • " + sz + "\n" + qsTr("Kliknij, aby pobrać")
                                                    }
                                                    if (model.media_status === "DOWNLOADING") {
                                                        return qsTr("Pobieranie...") + " (" + sz + ")"
                                                    }
                                                    if (model.media_status === "WAITING_FOR_WIFI") {
                                                        return qsTr("Oczekiwanie na Wi-Fi (kliknij, aby wysłać teraz)")
                                                    }
                                                    if (model.media_status === "UPLOADING") {
                                                        return qsTr("Wysyłanie...") + " (" + sz + ")"
                                                    }
                                                    if (model.media_status === "FAILED") {
                                                        return qsTr("Błąd wysyłania — kliknij, aby ponowić")
                                                    }
                                                    return (model.file_name || kind) + " • " + sz + " (kliknij, aby otworzyć)"
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            if (mouse.button === Qt.RightButton) {
                                                chatViewPane.openContextMenuFor(model.id, model.text, model.local_path, mediaBox, mouse.x, mouse.y)
                                                return
                                            }
                                            if (model.media_status === "PENDING_DOWNLOAD") {
                                                WhatsutBridge.call("force_download_media", { "msg_id": model.id })
                                            } else if (model.media_status === "WAITING_FOR_WIFI" || model.media_status === "FAILED") {
                                                WhatsutBridge.call("force_send_media", { "msg_id": model.id })
                                            } else if (model.local_path) {
                                                WhatsutBridge.openLocalFile(model.local_path)
                                            }
                                        }
                                    }
                                }
                            }

                            // Message text / caption
                            Label {
                                visible: (model.text || "").length > 0
                                width: parent.width
                                text: model.text || ""
                                textFormat: Text.PlainText
                                renderType: root.hasEmoji(text) ? Text.NativeRendering : Text.QtRendering
                                font.hintingPreference: Font.PreferNoHinting
                                wrapMode: Text.Wrap
                                font.pixelSize: 14
                                color: "#111B21"
                            }

                            // Timestamp & delivery/read receipt dot footer
                            Row {
                                anchors.right: parent.right
                                spacing: 6

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.pixelSize: 11
                                    color: "#667781"
                                    text: {
                                        var t = chatViewPane.formatClock(model.timestamp)
                                        if (isMine && model.media_status === "WAITING_FOR_WIFI") {
                                            return t + " • ⏳ Wi-Fi"
                                        }
                                        if (isMine && model.media_status === "UPLOADING") {
                                            return t + " • ↑"
                                        }
                                        return t
                                    }
                                }

                                // Outgoing receipt status dot:
                                // white = SENT, dark grey (#555555) = DELIVERED, blue (#1E88E5) = READ
                                Rectangle {
                                    id: receiptDot
                                    visible: isMine
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: {
                                        var rs = model.receipt_status || "SENT"
                                        if (rs === "READ") return "#1E88E5"
                                        if (rs === "DELIVERED") return "#555555"
                                        return "#FFFFFF"
                                    }
                                    border.width: (model.receipt_status || "SENT") === "SENT" ? 1.2 : 0
                                    border.color: "#8E8E8E"

                                    MouseArea {
                                        id: dotHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }
                                    ToolTip.visible: dotHover.containsMouse
                                    ToolTip.text: chatViewPane.receiptTooltip(model.receipt_status || "SENT")
                                }
                            }
                        }

                        // Emoji reaction pill badge on bottom corner of bubble
                        Rectangle {
                            id: reactionBadge
                            visible: hasReactions
                            anchors {
                                top: parent.bottom
                                topMargin: -9
                                right: isMine ? parent.right : undefined
                                rightMargin: isMine ? 8 : 0
                                left: isMine ? undefined : parent.left
                                leftMargin: isMine ? 0 : 8
                            }
                            width: Math.max(32, reactionLbl.implicitWidth + 14)
                            height: 24
                            radius: 12
                            color: "#FFFFFF"
                            border.width: 1
                            border.color: "#D0D7DE"
                            z: 2

                            Label {
                                id: reactionLbl
                                anchors.centerIn: parent
                                font.pixelSize: 14
                                font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                                textFormat: Text.PlainText
                                renderType: Text.NativeRendering
                                color: "#111B21"
                                text: model.reactions || ""
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    chatViewPane.openQuickReactionPopup(model.id, reactionBadge)
                                }
                            }
                        }
                    }
                }
            }

            // Drag & Drop overlay for sending files
            DropArea {
                id: fileDropArea
                anchors.fill: parent
                enabled: chatViewPane.chatJid.length > 0
                onDropped: function(drop) {
                    if (drop.hasUrls && drop.urls.length > 0) {
                        for (var i = 0; i < drop.urls.length; i++) {
                            var localPath = WhatsutBridge.urlToLocalFile(drop.urls[i])
                            if (localPath && localPath.length > 0) {
                                var mtype = WhatsutBridge.detectMediaType(localPath)
                                WhatsutBridge.call("send_media", {
                                    "jid": chatViewPane.chatJid,
                                    "file_path": localPath,
                                    "media_type": mtype,
                                    "caption": "",
                                    "force": false
                                })
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: fileDropArea.containsDrag
                color: "#CC075E54"
                z: 20

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(380, parent.width - 48)
                    height: 150
                    radius: 16
                    color: "#FFFFFF"
                    border.color: root.waAccent
                    border.width: 3

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: "📎"
                            font.pixelSize: 34
                        }
                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: qsTr("Upuść plik, aby wysłać do ") + (chatViewPane.chatName || chatViewPane.chatJid)
                            font.pixelSize: 14
                            font.bold: true
                            color: root.waPrimary
                        }
                    }
                }
            }
        }

        // Bottom desktop message composer (Enter sends, Shift+Enter inserts newline)
        Rectangle {
            id: inputBar
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(130, Math.max(58, msgScroll.implicitHeight + 16))
            color: root.waHeaderBg

            Rectangle {
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: 1
                color: root.waBorder
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 12
                    topMargin: 8
                    bottomMargin: 8
                }
                spacing: 8

                ToolButton {
                    id: composerAttachBtn
                    Layout.alignment: Qt.AlignBottom
                    text: "📎"
                    font.pixelSize: 18
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Dodaj załącznik")
                    onClicked: attachMenu.popup(composerAttachBtn, 0, -attachMenu.height)
                }

                ToolButton {
                    id: composerEmojiBtn
                    Layout.alignment: Qt.AlignBottom
                    contentItem: Text {
                        text: "😊"
                        textFormat: Text.PlainText
                        renderType: Text.NativeRendering
                        font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                        font.pixelSize: 19
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Wstaw emoji")
                    onClicked: {
                        composerEmojiPicker.x = 12
                        composerEmojiPicker.y = Math.max(66, inputBar.y - composerEmojiPicker.height - 8)
                        composerEmojiPicker.open()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: "#FFFFFF"
                    border.color: msgInput.activeFocus ? root.waPrimary : "#D5DCE0"
                    border.width: 1

                    ScrollView {
                        id: msgScroll
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        clip: true
                        implicitHeight: Math.min(112, Math.max(40, msgInput.contentHeight + 16))

                        TextArea {
                            id: msgInput
                            width: msgScroll.availableWidth
                            placeholderText: qsTr("Napisz wiadomość... (Enter = wyślij, Shift+Enter = nowa linia)")
                            renderType: root.hasEmoji(text) ? Text.NativeRendering : Text.QtRendering
                            font.hintingPreference: Font.PreferNoHinting
                            wrapMode: TextArea.Wrap
                            selectByMouse: true
                            font.pixelSize: 14
                            color: "#111B21"
                            background: null
                            topPadding: 9
                            bottomPadding: 9

                            Keys.onPressed: function(event) {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) &&
                                    !(event.modifiers & Qt.ShiftModifier)) {
                                    event.accepted = true
                                    chatViewPane.sendCurrentText()
                                }
                            }
                        }
                    }
                }

                Button {
                    id: sendBtn
                    Layout.alignment: Qt.AlignBottom
                    Layout.preferredHeight: 40
                    text: qsTr("Wyślij")
                    highlighted: true
                    Material.background: root.waPrimary
                    Material.foreground: "#FFFFFF"
                    enabled: msgInput.text.trim().length > 0
                    onClicked: chatViewPane.sendCurrentText()
                }
            }
        }
    }

    // Attachment type menu (uses native XDG Desktop Portal via QFileDialog)
    Menu {
        id: attachMenu
        MenuItem {
            text: qsTr("📷  Zdjęcie")
            onTriggered: chatViewPane.pickAndSendMedia("image")
        }
        MenuItem {
            text: qsTr("🎥  Wideo")
            onTriggered: chatViewPane.pickAndSendMedia("video")
        }
        MenuItem {
            text: qsTr("🎵  Audio")
            onTriggered: chatViewPane.pickAndSendMedia("audio")
        }
        MenuItem {
            text: qsTr("📄  Dokument")
            onTriggered: chatViewPane.pickAndSendMedia("document")
        }
        MenuSeparator {}
        MenuItem {
            text: qsTr("📁  Dowolny plik...")
            onTriggered: chatViewPane.pickAndSendMedia("all")
        }
    }

    // Floating quick-reaction pill bar (6 preset emojis + '+' for full emoji picker)
    Popup {
        id: quickReactionPopup
        width: 316
        height: 48
        padding: 4
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: "#FFFFFF"
            radius: 24
            border.color: "#D0D7DE"
            border.width: 1
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 2

            Repeater {
                model: ["👍", "❤️", "😂", "😮", "😢", "🙏"]
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 18
                    color: qrMouse.containsMouse ? "#E7F3F0" : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        textFormat: Text.PlainText
                        renderType: Text.NativeRendering
                        font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                        font.pixelSize: 20
                    }

                    MouseArea {
                        id: qrMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            chatViewPane.sendReaction(chatViewPane.ctxMsgId, modelData)
                            quickReactionPopup.close()
                        }
                    }
                }
            }

            // Open full Emoji Picker for any reaction
            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 18
                color: moreQrMouse.containsMouse ? "#E7F3F0" : "#F2F4F6"

                Label {
                    anchors.centerIn: parent
                    text: "+"
                    font.pixelSize: 18
                    font.bold: true
                    color: root.waPrimary
                }

                MouseArea {
                    id: moreQrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        quickReactionPopup.close()
                        chatViewPane.openReactionEmojiPicker(chatViewPane.ctxMsgId)
                    }
                }

                ToolTip.visible: moreQrMouse.containsMouse
                ToolTip.text: qsTr("Więcej emoji...")
            }
        }
    }

    // Full Emoji Picker for composing messages
    EmojiPickerPopup {
        id: composerEmojiPicker
        onEmojiSelected: function(emoji) {
            chatViewPane.insertComposerEmoji(emoji)
        }
    }

    // Full Emoji Picker for reacting to messages
    EmojiPickerPopup {
        id: reactionEmojiPicker
        onEmojiSelected: function(emoji) {
            chatViewPane.sendReaction(chatViewPane.ctxMsgId, emoji)
        }
    }

    // Bubble right-click context menu
    Menu {
        id: msgContextMenu
        width: 210

        MenuItem {
            visible: chatViewPane.ctxMsgId.indexOf("local-") !== 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "😊"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Zareaguj emoji...")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: chatViewPane.openReactionEmojiPicker(chatViewPane.ctxMsgId)
        }

        MenuItem {
            visible: chatViewPane.ctxMsgId.indexOf("local-") !== 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "👍"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Lubię to")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: chatViewPane.sendReaction(chatViewPane.ctxMsgId, "👍")
        }

        MenuItem {
            visible: chatViewPane.ctxMsgId.indexOf("local-") !== 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "❤️"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Serduszko")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: chatViewPane.sendReaction(chatViewPane.ctxMsgId, "❤️")
        }

        MenuItem {
            visible: chatViewPane.ctxMsgId.indexOf("local-") !== 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Label {
                    text: "✕"
                    font.pixelSize: 14
                    font.bold: true
                    color: "#667781"
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Usuń reakcję")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: chatViewPane.sendReaction(chatViewPane.ctxMsgId, "")
        }

        MenuSeparator {
            visible: chatViewPane.ctxMsgId.indexOf("local-") !== 0
            height: visible ? implicitHeight : 0
        }

        MenuItem {
            visible: chatViewPane.ctxMsgText.length > 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "📋"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Kopiuj tekst")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: WhatsutBridge.copyToClipboard(chatViewPane.ctxMsgText)
        }

        MenuItem {
            visible: chatViewPane.ctxLocalPath.length > 0
            height: visible ? 40 : 0
            contentItem: RowLayout {
                spacing: 10
                Text {
                    text: "📂"
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 15
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: qsTr("Otwórz załącznik")
                    font.pixelSize: 13
                    color: "#111B21"
                    maximumLineCount: 1
                }
            }
            onTriggered: WhatsutBridge.openLocalFile(chatViewPane.ctxLocalPath)
        }
    }
}
