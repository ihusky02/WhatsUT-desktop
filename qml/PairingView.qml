import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: pairingView
    color: "#E8F0EE"

    signal openSettingsRequested()

    property string pairingCode: ""
    property string errorText: ""
    property bool busy: false
    property bool copied: false
    property int pendingReqId: -1

    // QR pairing state
    property string qrImageSource: ""
    property string qrStatusText: ""
    property bool qrLoading: false
    property int qrReqId: -1

    function requestCode() {
        var phone = phoneInput.text.trim()
        if (pairingView.busy || !WhatsutBridge.daemonConnected || phone.length < 7) return
        pairingView.busy = true
        pairingView.errorText = ""
        pairingView.pairingCode = ""
        pairingView.copied = false
        pairingView.pendingReqId = WhatsutBridge.call("request_pairing_code", {
            "phone": phone
        })
    }

    function startQrPairing() {
        if (!WhatsutBridge.daemonConnected || WhatsutBridge.loggedIn) return
        pairingView.qrLoading = true
        pairingView.qrStatusText = qsTr("Łączenie z WhatsApp i generowanie kodu QR...")
        pairingView.errorText = ""
        pairingView.qrImageSource = ""
        pairingView.qrReqId = WhatsutBridge.call("start_qr_pairing")
    }

    onVisibleChanged: {
        if (visible && modeTabs.currentIndex === 0 && WhatsutBridge.daemonConnected && !WhatsutBridge.loggedIn && qrImageSource.length === 0 && !qrLoading) {
            startQrPairing()
        }
    }

    Connections {
        target: WhatsutBridge
        function onDaemonConnectedChanged() {
            if (WhatsutBridge.daemonConnected && pairingView.visible && !WhatsutBridge.loggedIn && modeTabs.currentIndex === 0) {
                pairingView.startQrPairing()
            }
        }
        function onRpcResult(id, result) {
            if (id === pairingView.pendingReqId) {
                pairingView.busy = false
                pairingView.pendingReqId = -1
                if (result && result.code) {
                    pairingView.pairingCode = result.code
                    pairingView.errorText = ""
                    pairingView.copied = false
                }
            } else if (id === pairingView.qrReqId) {
                pairingView.qrReqId = -1
            }
        }
        function onRpcError(id, message) {
            if (id === pairingView.pendingReqId) {
                pairingView.busy = false
                pairingView.pendingReqId = -1
                pairingView.errorText = message
            } else if (id === pairingView.qrReqId) {
                pairingView.qrReqId = -1
                pairingView.qrLoading = false
                pairingView.errorText = message
            }
        }
        function onQrCodeUpdated(imageDataUrl, timeoutSec) {
            pairingView.qrLoading = false
            pairingView.qrImageSource = imageDataUrl
            pairingView.qrStatusText = qsTr("Zeskanuj kod QR w aplikacji WhatsApp na głównym telefonie (odświeża się automatycznie)")
            pairingView.errorText = ""
        }
        function onQrTimeout(reason) {
            pairingView.qrLoading = false
            pairingView.qrImageSource = ""
            pairingView.qrStatusText = qsTr("Kod QR wygasł — kliknij poniżej, aby wygenerować nowy.")
        }
        function onPairingError(message) {
            pairingView.busy = false
            pairingView.qrLoading = false
            pairingView.errorText = qsTr("Błąd parowania: ") + message
        }
    }

    // Top brand header band
    Rectangle {
        id: topBanner
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: 170
        color: root.waPrimary

        RowLayout {
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 16
            }
            spacing: 12

            RowLayout {
                spacing: 10
                Image {
                    source: "qrc:/assets/logo.svg"
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    sourceSize: Qt.size(64, 64)
                }
                Label {
                    text: "WhatsUT"
                    color: "#FFFFFF"
                    font.pixelSize: 20
                    font.bold: true
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: netBadgeLbl.implicitWidth + 24
                radius: 14
                color: root.networkBadgeColor()

                Label {
                    id: netBadgeLbl
                    anchors.centerIn: parent
                    text: root.networkBadgeText()
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.bold: true
                }
            }

            ToolButton {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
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
                onClicked: pairingView.openSettingsRequested()
            }
        }
    }

    // Centered elevated pairing card
    ScrollView {
        anchors {
            fill: parent
            topMargin: 66
            bottomMargin: 20
        }
        clip: true
        contentWidth: availableWidth

        Item {
            width: parent.width
            implicitHeight: card.implicitHeight + 28

            Pane {
                id: card
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(560, parent.width - 48)
                padding: 28
                Material.elevation: 4
                background: Rectangle {
                    color: "#FFFFFF"
                    radius: 14
                    border.color: "#DCE3E1"
                    border.width: 1
                }

                ColumnLayout {
                    width: parent.width
                    spacing: 14

                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        source: "qrc:/assets/logo.svg"
                        Layout.preferredWidth: 68
                        Layout.preferredHeight: 68
                        sourceSize: Qt.size(256, 256)
                    }

                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("Połącz WhatsUT z kontem WhatsApp")
                        font.pixelSize: 21
                        font.bold: true
                        color: "#1B2A28"
                        wrapMode: Text.WordWrap
                    }

                    // Mode switcher: QR Code vs 8-character Phone Code
                    TabBar {
                        id: modeTabs
                        Layout.fillWidth: true
                        currentIndex: 0
                        onCurrentIndexChanged: {
                            pairingView.errorText = ""
                            if (currentIndex === 0) {
                                if (pairingView.qrImageSource.length === 0 && !pairingView.qrLoading) {
                                    pairingView.startQrPairing()
                                }
                            } else {
                                WhatsutBridge.call("stop_qr_pairing")
                                pairingView.qrLoading = false
                                pairingView.qrImageSource = ""
                            }
                        }

                        TabButton {
                            text: qsTr("Kod QR")
                            font.bold: true
                        }
                        TabButton {
                            text: qsTr("Numer telefonu (8-znakowy kod)")
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        visible: pairingView.errorText.length > 0
                        implicitHeight: errLbl.implicitHeight + 18
                        radius: 8
                        color: "#FFEBEE"
                        border.color: "#EF9A9A"

                        Label {
                            id: errLbl
                            anchors {
                                fill: parent
                                margins: 9
                            }
                            text: pairingView.errorText
                            color: "#B71C1C"
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    // TAB 0: Standard WhatsApp QR Code pairing
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: modeTabs.currentIndex === 0
                        spacing: 12

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 244
                            Layout.preferredHeight: 244
                            radius: 12
                            color: "#FFFFFF"
                            border.color: "#DCE3E1"
                            border.width: 1.5

                            Image {
                                anchors.centerIn: parent
                                width: 224
                                height: 224
                                visible: pairingView.qrImageSource.length > 0
                                source: pairingView.qrImageSource
                                fillMode: Image.PreserveAspectFit
                                smooth: false
                            }

                            BusyIndicator {
                                anchors.centerIn: parent
                                running: pairingView.qrLoading
                                visible: pairingView.qrLoading && pairingView.qrImageSource.length === 0
                            }

                            Button {
                                anchors.centerIn: parent
                                visible: !pairingView.qrLoading && pairingView.qrImageSource.length === 0
                                text: qsTr("Wygeneruj kod QR")
                                highlighted: true
                                Material.background: root.waPrimary
                                Material.foreground: "#FFFFFF"
                                enabled: WhatsutBridge.daemonConnected
                                onClicked: pairingView.startQrPairing()
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            color: "#54656F"
                            text: pairingView.qrStatusText.length > 0
                                  ? pairingView.qrStatusText
                                  : qsTr("Otwórz WhatsApp na głównym telefonie → Połączone urządzenia → Połącz urządzenie i zeskanuj powyższy kod QR.")
                        }

                        Button {
                            Layout.alignment: Qt.AlignHCenter
                            flat: true
                            text: qsTr("↻ Odśwież kod QR")
                            Material.foreground: root.waPrimary
                            enabled: WhatsutBridge.daemonConnected && !pairingView.qrLoading
                            onClicked: pairingView.startQrPairing()
                        }
                    }

                    // TAB 1: Phone-number 8-character code pairing
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: modeTabs.currentIndex === 1
                        spacing: 12

                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("Wpisz swój numer telefonu w formacie międzynarodowym bez znaku plus (np. 48500123456), aby wygenerować 8-znakowy kod parowania.")
                            font.pixelSize: 13
                            color: "#54656F"
                            wrapMode: Text.WordWrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            TextField {
                                id: phoneInput
                                Layout.fillWidth: true
                                placeholderText: qsTr("np. 48500123456")
                                font.pixelSize: 15
                                selectByMouse: true
                                enabled: !pairingView.busy && WhatsutBridge.daemonConnected
                                onAccepted: pairingView.requestCode()
                            }

                            Button {
                                id: requestCodeBtn
                                text: pairingView.busy ? qsTr("Generowanie...") : qsTr("Generuj kod")
                                highlighted: true
                                Material.background: root.waPrimary
                                Material.foreground: "#FFFFFF"
                                enabled: !pairingView.busy && WhatsutBridge.daemonConnected && phoneInput.text.trim().length >= 7
                                onClicked: pairingView.requestCode()
                            }
                        }

                        BusyIndicator {
                            Layout.alignment: Qt.AlignHCenter
                            running: pairingView.busy
                            visible: pairingView.busy
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            visible: pairingView.pairingCode.length > 0
                            implicitHeight: codeCol.implicitHeight + 26
                            radius: 12
                            color: "#E8F5E9"
                            border.color: root.waPrimary
                            border.width: 1.5

                            ColumnLayout {
                                id: codeCol
                                anchors {
                                    fill: parent
                                    margins: 14
                                }
                                spacing: 10

                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: qsTr("Twój 8-znakowy kod parowania:")
                                    font.pixelSize: 13
                                    color: root.waPrimary
                                }

                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: pairingView.pairingCode
                                    font.pixelSize: 32
                                    font.bold: true
                                    font.family: "monospace"
                                    font.letterSpacing: 4
                                    color: root.waPrimary
                                }

                                Button {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.minimumWidth: 220
                                    highlighted: true
                                    Material.background: root.waAccent
                                    Material.foreground: "#FFFFFF"
                                    text: pairingView.copied ? qsTr("Skopiowano do schowka ✓") : qsTr("Kopiuj kod do schowka")
                                    onClicked: {
                                        WhatsutBridge.copyToClipboard(pairingView.pairingCode)
                                        pairingView.copied = true
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 12
                                    color: "#2D3B38"
                                    text: qsTr("W głównej aplikacji WhatsApp na telefonie otwórz:\nPołączone urządzenia → Połącz urządzenie → Połącz za pomocą numeru telefonu i wpisz powyższy kod.")
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: tipLbl.implicitHeight + 18
                        radius: 8
                        color: "#F5F7F8"

                        Label {
                            id: tipLbl
                            anchors {
                                fill: parent
                                margins: 9
                            }
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            color: "#54656F"
                            text: qsTr("Wskazówka: WhatsUT Desktop po sparowaniu z głównym WhatsAppem działa niezależnie i równocześnie z WhatsUT na Ubuntu Touch (wiadomości, statusy odczytania, reakcje i szyfrowane rozmowy audio P2P).")
                        }
                    }
                }
            }
        }
    }
}
