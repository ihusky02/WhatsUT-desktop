import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Dialog {
    id: settingsDialog
    title: qsTr("Ustawienia WhatsUT")
    modal: true
    width: Math.min(580, root.width - 48)
    height: Math.min(680, root.height - 64)
    standardButtons: Dialog.Close

    signal minimizeToTrayUpdated(bool enabled)

    property int loadReqId: -1
    property bool loaded: false

    property bool wifiImages: true
    property bool wifiAudio: true
    property bool wifiVideo: true
    property bool wifiDocuments: true

    property bool mobileImages: false
    property bool mobileAudio: true
    property bool mobileVideo: false
    property bool mobileDocuments: false

    property bool uploadMobileImages: true
    property bool uploadMobileAudio: true
    property bool uploadMobileVideo: false
    property bool uploadMobileDocuments: true

    property bool syncHistoryOnMobile: false
    property bool minimizeToTray: true
    property string turnUrl: ""
    property string turnUsername: ""
    property string turnPassword: ""
    property bool copiedMicCmd: false
    property bool savedTurnNotice: false

    function openAndReload() {
        loaded = false
        copiedMicCmd = false
        savedTurnNotice = false
        if (WhatsutBridge.daemonConnected) {
            loadReqId = WhatsutBridge.call("get_settings")
        }
        open()
    }

    function saveSettings() {
        if (!loaded || !WhatsutBridge.daemonConnected) return
        WhatsutBridge.call("update_settings", {
            "auto_download_wifi": {
                "images": wifiImages,
                "audio": wifiAudio,
                "video": wifiVideo,
                "documents": wifiDocuments
            },
            "auto_download_mobile": {
                "images": mobileImages,
                "audio": mobileAudio,
                "video": mobileVideo,
                "documents": mobileDocuments
            },
            "allow_upload_mobile": {
                "images": uploadMobileImages,
                "audio": uploadMobileAudio,
                "video": uploadMobileVideo,
                "documents": uploadMobileDocuments
            },
            "sync_history_on_mobile": syncHistoryOnMobile,
            "minimize_to_tray": minimizeToTray,
            "turn_url": turnUrl.trim(),
            "turn_username": turnUsername.trim(),
            "turn_password": turnPassword
        })
        minimizeToTrayUpdated(minimizeToTray)
    }

    Connections {
        target: WhatsutBridge
        function onRpcResult(id, result) {
            if (id === settingsDialog.loadReqId && result) {
                settingsDialog.loadReqId = -1
                if (result.auto_download_wifi) {
                    wifiImages = !!result.auto_download_wifi.images
                    wifiAudio = !!result.auto_download_wifi.audio
                    wifiVideo = !!result.auto_download_wifi.video
                    wifiDocuments = !!result.auto_download_wifi.documents
                }
                if (result.auto_download_mobile) {
                    mobileImages = !!result.auto_download_mobile.images
                    mobileAudio = !!result.auto_download_mobile.audio
                    mobileVideo = !!result.auto_download_mobile.video
                    mobileDocuments = !!result.auto_download_mobile.documents
                }
                if (result.allow_upload_mobile) {
                    uploadMobileImages = !!result.allow_upload_mobile.images
                    uploadMobileAudio = !!result.allow_upload_mobile.audio
                    uploadMobileVideo = !!result.allow_upload_mobile.video
                    uploadMobileDocuments = !!result.allow_upload_mobile.documents
                }
                syncHistoryOnMobile = !!result.sync_history_on_mobile
                minimizeToTray = (result.minimize_to_tray !== undefined) ? !!result.minimize_to_tray : true
                turnUrl = result.turn_url || ""
                turnUsername = result.turn_username || ""
                turnPassword = result.turn_password || ""
                loaded = true
                minimizeToTrayUpdated(minimizeToTray)
            }
        }
    }

    contentItem: ScrollView {
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: parent.width - 12
            spacing: 10

            // Connection status card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: connCol.implicitHeight + 20
                radius: 8
                color: "#F4F7F6"
                border.color: "#DCE3E1"

                ColumnLayout {
                    id: connCol
                    anchors {
                        fill: parent
                        margins: 10
                    }
                    spacing: 4

                    Label {
                        text: qsTr("Aktualne połączenie")
                        font.bold: true
                        font.pixelSize: 13
                        color: root.waPrimary
                    }
                    Label {
                        text: root.networkBadgeText()
                        font.pixelSize: 13
                        color: "#333333"
                    }
                }
            }

            // Section: Desktop & Notifications
            Label {
                text: qsTr("Aplikacja desktopowa i powiadomienia")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 6
            }

            SwitchDelegate {
                Layout.fillWidth: true
                text: qsTr("Minimalizuj do zasobnika przy zamknięciu okna")
                checked: settingsDialog.minimizeToTray
                enabled: WhatsutBridge.trayAvailable
                onToggled: {
                    settingsDialog.minimizeToTray = checked
                    settingsDialog.saveSettings()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Button {
                    text: qsTr("Testuj powiadomienie desktopowe")
                    highlighted: true
                    Material.background: root.waPrimary
                    Material.foreground: "#FFFFFF"
                    enabled: WhatsutBridge.daemonConnected
                    onClicked: WhatsutBridge.call("test_notification")
                }

                Button {
                    text: settingsDialog.copiedMicCmd
                          ? qsTr("Skopiowano komendę ✓")
                          : qsTr("Kopiuj komendę mikrofonu (Snap)")
                    onClicked: {
                        WhatsutBridge.copyToClipboard("sudo snap connect whatsut:audio-record")
                        settingsDialog.copiedMicCmd = true
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pixelSize: 11
                color: "#667781"
                text: qsTr("Aby korzystać z połączeń głosowych P2P w paczce Snap, upewnij się, że mikrofon jest podłączony: sudo snap connect whatsut:audio-record")
            }

            // Section: Auto-download on Wi-Fi / Ethernet
            Label {
                text: qsTr("Automatyczne pobieranie (Wi-Fi / Ethernet)")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 8
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 16
                rowSpacing: 2

                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Zdjęcia")
                    checked: settingsDialog.wifiImages
                    onToggled: { settingsDialog.wifiImages = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Audio")
                    checked: settingsDialog.wifiAudio
                    onToggled: { settingsDialog.wifiAudio = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Wideo")
                    checked: settingsDialog.wifiVideo
                    onToggled: { settingsDialog.wifiVideo = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Dokumenty")
                    checked: settingsDialog.wifiDocuments
                    onToggled: { settingsDialog.wifiDocuments = checked; settingsDialog.saveSettings() }
                }
            }

            // Section: Auto-download on Mobile Data (e.g., LTE modem / tethering)
            Label {
                text: qsTr("Automatyczne pobieranie (Dane komórkowe)")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 8
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 16
                rowSpacing: 2

                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Zdjęcia")
                    checked: settingsDialog.mobileImages
                    onToggled: { settingsDialog.mobileImages = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Audio")
                    checked: settingsDialog.mobileAudio
                    onToggled: { settingsDialog.mobileAudio = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Wideo")
                    checked: settingsDialog.mobileVideo
                    onToggled: { settingsDialog.mobileVideo = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Dokumenty")
                    checked: settingsDialog.mobileDocuments
                    onToggled: { settingsDialog.mobileDocuments = checked; settingsDialog.saveSettings() }
                }
            }

            // Section: Upload on Mobile Data
            Label {
                text: qsTr("Wysyłanie przez dane komórkowe")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 8
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 16
                rowSpacing: 2

                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Zdjęcia")
                    checked: settingsDialog.uploadMobileImages
                    onToggled: { settingsDialog.uploadMobileImages = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Audio")
                    checked: settingsDialog.uploadMobileAudio
                    onToggled: { settingsDialog.uploadMobileAudio = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Wideo")
                    checked: settingsDialog.uploadMobileVideo
                    onToggled: { settingsDialog.uploadMobileVideo = checked; settingsDialog.saveSettings() }
                }
                SwitchDelegate {
                    Layout.fillWidth: true
                    text: qsTr("Dokumenty")
                    checked: settingsDialog.uploadMobileDocuments
                    onToggled: { settingsDialog.uploadMobileDocuments = checked; settingsDialog.saveSettings() }
                }
            }

            SwitchDelegate {
                Layout.fillWidth: true
                text: qsTr("Synchronizuj pełną historię na danych komórkowych")
                checked: settingsDialog.syncHistoryOnMobile
                onToggled: {
                    settingsDialog.syncHistoryOnMobile = checked
                    settingsDialog.saveSettings()
                }
            }

            // Section: Optional TURN server for P2P calls behind strict symmetric NAT
            Label {
                text: qsTr("Opcjonalny serwer TURN (połączenia audio P2P)")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 8
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pixelSize: 11
                color: "#667781"
                text: qsTr("Domyślnie połączenia używają publicznych serwerów STUN. Podaj własny TURN tylko jeśli rozmawiasz zza restrykcyjnego firewalla / symetrycznego NAT.")
            }

            TextField {
                Layout.fillWidth: true
                placeholderText: qsTr("turn:twoj-serwer.pl:3478 (opcjonalnie)")
                text: settingsDialog.turnUrl
                selectByMouse: true
                onTextEdited: {
                    settingsDialog.turnUrl = text
                    settingsDialog.savedTurnNotice = false
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextField {
                    Layout.fillWidth: true
                    placeholderText: qsTr("Login TURN")
                    text: settingsDialog.turnUsername
                    selectByMouse: true
                    onTextEdited: {
                        settingsDialog.turnUsername = text
                        settingsDialog.savedTurnNotice = false
                    }
                }
                TextField {
                    Layout.fillWidth: true
                    placeholderText: qsTr("Hasło TURN")
                    echoMode: TextInput.Password
                    text: settingsDialog.turnPassword
                    selectByMouse: true
                    onTextEdited: {
                        settingsDialog.turnPassword = text
                        settingsDialog.savedTurnNotice = false
                    }
                }
                Button {
                    text: settingsDialog.savedTurnNotice ? qsTr("Zapisano ✓") : qsTr("Zapisz TURN")
                    onClicked: {
                        settingsDialog.saveSettings()
                        settingsDialog.savedTurnNotice = true
                    }
                }
            }

            // Section: Account
            Label {
                visible: WhatsutBridge.loggedIn
                text: qsTr("Konto WhatsApp")
                font.bold: true
                font.pixelSize: 14
                color: root.waPrimary
                Layout.topMargin: 8
            }

            RowLayout {
                visible: WhatsutBridge.loggedIn
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        text: qsTr("Zalogowane konto:")
                        font.pixelSize: 12
                        color: "#667781"
                    }
                    Label {
                        text: WhatsutBridge.ownJid || "-"
                        font.pixelSize: 13
                        font.bold: true
                        color: "#111B21"
                    }
                }

                Button {
                    text: qsTr("Wyloguj urządzenie")
                    highlighted: true
                    Material.background: "#C62828"
                    Material.foreground: "#FFFFFF"
                    onClicked: logoutConfirmDialog.open()
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }

    Dialog {
        id: logoutConfirmDialog
        title: qsTr("Wylogować WhatsUT?")
        modal: true
        anchors.centerIn: Overlay.overlay
        width: 400
        standardButtons: Dialog.Cancel

        ColumnLayout {
            width: parent.width
            spacing: 14

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: qsTr("Spowoduje to rozłączenie sesji urządzenia towarzyszącego. Aby ponownie korzystać z aplikacji, konieczne będzie sparowanie kodem.")
            }

            Button {
                Layout.fillWidth: true
                text: qsTr("Wyloguj")
                highlighted: true
                Material.background: "#C62828"
                Material.foreground: "#FFFFFF"
                onClicked: {
                    WhatsutBridge.call("logout")
                    logoutConfirmDialog.close()
                    settingsDialog.close()
                }
            }
        }
    }
}
