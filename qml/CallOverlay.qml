import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Item {
    id: callOverlay
    z: 200

    property string callState: "IDLE"
    property string callId: ""
    property string peerJid: ""
    property string peerName: ""
    property bool muted: false
    property double connectedAt: 0
    property string statusText: ""
    property bool isNativeWa: false
    property int elapsedSeconds: 0

    // Brief end-of-call or error toast banner
    property string toastText: ""

    readonly property bool isActiveCallUi: callState !== "IDLE" && callState !== ""
    readonly property bool isRinging: callState === "CALLING" || callState === "RINGING_OUT" || callState === "INCOMING" || callState === "INCOMING_WA"

    function applyState(st) {
        if (!st) return
        var prevState = callState
        var nextState = st.state || "IDLE"
        var nextStatus = st.status_text || ""

        callState = nextState
        callId = st.call_id || ""
        peerJid = st.peer_jid || ""
        peerName = st.peer_name || ""
        muted = !!st.muted
        connectedAt = st.connected_at || 0
        statusText = nextStatus
        isNativeWa = !!st.is_native_wa

        if (nextState === "ACTIVE" && connectedAt > 0) {
            elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000 - connectedAt))
        } else {
            elapsedSeconds = 0
        }

        if (nextState !== "IDLE") {
            toastTimer.stop()
            toastText = ""
        } else if (prevState !== "IDLE" && nextStatus.length > 0) {
            toastText = nextStatus
            toastTimer.restart()
        }
    }

    function showErrorToast(msg) {
        if (!msg || msg.length === 0) return
        toastText = msg
        toastTimer.restart()
    }

    function formatElapsed(sec) {
        var s = Math.max(0, Math.floor(sec))
        var m = Math.floor(s / 60)
        var r = s % 60
        return ("0" + m).slice(-2) + ":" + ("0" + r).slice(-2)
    }

    Timer {
        id: durationTimer
        interval: 1000
        repeat: true
        running: callOverlay.callState === "ACTIVE"
        onTriggered: {
            if (callOverlay.connectedAt > 0) {
                callOverlay.elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000 - callOverlay.connectedAt))
            } else {
                callOverlay.elapsedSeconds += 1
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 4500
        repeat: false
        onTriggered: callOverlay.toastText = ""
    }

    // Full-window active / incoming / outgoing call UI
    Rectangle {
        anchors.fill: parent
        visible: callOverlay.isActiveCallUi
        color: "#F20B2E29"

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(520, parent.width - 64)
            spacing: 18

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 13
                font.bold: true
                color: "#80CBC4"
                text: callOverlay.isNativeWa
                      ? qsTr("Połączenie z oficjalnego WhatsApp")
                      : qsTr("Połączenie audio WhatsUT • P2P E2EE")
            }

            // Contact avatar with subtle pulsing ring while ringing
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 148
                Layout.preferredHeight: 148

                Rectangle {
                    id: pulseRing
                    anchors.centerIn: parent
                    width: 120
                    height: 120
                    radius: width / 2
                    color: "transparent"
                    border.color: "#25D366"
                    border.width: 3
                    visible: callOverlay.isRinging
                    opacity: 0.7

                    ParallelAnimation {
                        running: callOverlay.isRinging && callOverlay.isActiveCallUi
                        loops: Animation.Infinite
                        NumberAnimation {
                            target: pulseRing
                            property: "width"
                            from: 116
                            to: 148
                            duration: 1300
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: pulseRing
                            property: "height"
                            from: 116
                            to: 148
                            duration: 1300
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: pulseRing
                            property: "opacity"
                            from: 0.75
                            to: 0.0
                            duration: 1300
                            easing.type: Easing.OutQuad
                        }
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 116
                    height: 116
                    radius: 58
                    color: "#128C7E"
                    border.width: 2.5
                    border.color: "#25D366"

                    Label {
                        anchors.centerIn: parent
                        text: (callOverlay.peerName && callOverlay.peerName.length > 0)
                              ? callOverlay.peerName.charAt(0).toUpperCase()
                              : "?"
                        color: "#FFFFFF"
                        font.pixelSize: 48
                        font.bold: true
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: "#FFFFFF"
                font.pixelSize: 28
                font.bold: true
                text: callOverlay.peerName || callOverlay.peerJid
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: callOverlay.callState === "ACTIVE" ? "#25D366" : "#E0F2F1"
                font.pixelSize: callOverlay.callState === "ACTIVE" ? 18 : 15
                font.bold: callOverlay.callState === "ACTIVE"
                text: {
                    if (callOverlay.callState === "ACTIVE") {
                        var base = callOverlay.formatElapsed(callOverlay.elapsedSeconds) + " • " + qsTr("Połączono")
                        if (callOverlay.statusText && callOverlay.statusText.indexOf("Brak dostępu") !== -1) {
                            return base + "\n" + callOverlay.statusText
                        }
                        return base
                    }
                    return callOverlay.statusText || qsTr("Łączenie...")
                }
            }

            Item { Layout.preferredHeight: 16 }

            // Call action buttons
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 18

                Button {
                    visible: callOverlay.callState === "INCOMING"
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 50
                    highlighted: true
                    Material.background: "#25D366"
                    Material.foreground: "#FFFFFF"
                    text: qsTr("📞 Odbierz")
                    font.bold: true
                    onClicked: WhatsutBridge.call("accept_audio_call")
                }

                Button {
                    visible: callOverlay.callState === "INCOMING" || callOverlay.callState === "INCOMING_WA"
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 50
                    highlighted: true
                    Material.background: "#D32F2F"
                    Material.foreground: "#FFFFFF"
                    text: qsTr("✕ Odrzuć")
                    font.bold: true
                    onClicked: WhatsutBridge.call("reject_audio_call")
                }

                Button {
                    visible: callOverlay.callState === "INCOMING_WA"
                    Layout.preferredWidth: 120
                    Layout.preferredHeight: 50
                    highlighted: true
                    Material.background: "#455A64"
                    Material.foreground: "#FFFFFF"
                    text: qsTr("Ukryj")
                    onClicked: WhatsutBridge.call("end_audio_call")
                }

                Button {
                    visible: callOverlay.callState === "CALLING"
                          || callOverlay.callState === "RINGING_OUT"
                          || callOverlay.callState === "CONNECTING"
                          || callOverlay.callState === "ACTIVE"
                    Layout.preferredWidth: 155
                    Layout.preferredHeight: 50
                    highlighted: true
                    Material.background: callOverlay.muted ? "#EF6C00" : "#37474F"
                    Material.foreground: "#FFFFFF"
                    text: callOverlay.muted ? qsTr("🔇 Wyciszono") : qsTr("🎙 Wycisz")
                    font.bold: true
                    onClicked: WhatsutBridge.call("set_call_muted", { "muted": !callOverlay.muted })
                }

                Button {
                    visible: callOverlay.callState === "CALLING"
                          || callOverlay.callState === "RINGING_OUT"
                          || callOverlay.callState === "CONNECTING"
                          || callOverlay.callState === "ACTIVE"
                    Layout.preferredWidth: 155
                    Layout.preferredHeight: 50
                    highlighted: true
                    Material.background: "#D32F2F"
                    Material.foreground: "#FFFFFF"
                    text: qsTr("📞 Zakończ")
                    font.bold: true
                    onClicked: WhatsutBridge.call("end_audio_call")
                }
            }
        }
    }

    // Floating post-call / error toast banner
    Rectangle {
        visible: !callOverlay.isActiveCallUi && callOverlay.toastText.length > 0
        anchors {
            bottom: parent.bottom
            bottomMargin: 28
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.min(parent.width - 48, toastLbl.implicitWidth + 32)
        height: toastLbl.implicitHeight + 20
        radius: 10
        color: "#EB263238"

        Label {
            id: toastLbl
            anchors.centerIn: parent
            width: Math.min(callOverlay.width - 80, implicitWidth)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#FFFFFF"
            font.pixelSize: 13
            text: callOverlay.toastText
        }
    }
}
