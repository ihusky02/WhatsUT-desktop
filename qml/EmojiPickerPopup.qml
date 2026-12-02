import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Controls.Material 2.15
import QtQuick.Layouts 1.15

Popup {
    id: emojiPicker
    width: 356
    height: 360
    padding: 8
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    signal emojiSelected(string emoji)

    property string headerTitle: qsTr("Wybierz emoji")
    property int currentCategory: 0

    readonly property var categories: [
        {
            "icon": "🕒",
            "name": qsTr("Popularne"),
            "items": [
                "👍", "❤️", "😂", "😊", "🙏", "😍", "🔥", "🎉",
                "😮", "😢", "😭", "😘", "😁", "😉", "😎", "🤔",
                "👏", "👌", "🙌", "💪", "✨", "💯", "🥳", "😅",
                "🤗", "😇", "😴", "🤯", "🤩", "😬", "🤷", "👀"
            ]
        },
        {
            "icon": "😀",
            "name": qsTr("Buźki"),
            "items": [
                "😀", "😃", "😄", "😁", "😆", "😅", "🤣", "😂",
                "🙂", "🙃", "😉", "😊", "😇", "🥰", "😍", "🤩",
                "😘", "😗", "😚", "😋", "😛", "😜", "🤪", "😝",
                "🤑", "🤗", "🤭", "🤫", "🤔", "🤐", "🤨", "😐",
                "😑", "😶", "😏", "😒", "🙄", "😬", "😮‍💨", "😌",
                "😔", "😪", "🤤", "😴", "😷", "🤒", "🤕", "🤢",
                "🤮", "🤧", "🥵", "🥶", "🥴", "😵", "🤯", "🤠",
                "🥳", "😎", "🤓", "🧐", "😕", "😟", "🙁", "😮",
                "😯", "😲", "😳", "🥺", "😦", "😧", "😨", "😰",
                "😥", "😢", "😭", "😱", "😖", "😣", "😞", "😓",
                "😩", "😫", "🥱", "😤", "😡", "😠", "🤬", "😈"
            ]
        },
        {
            "icon": "👍",
            "name": qsTr("Gesty"),
            "items": [
                "👋", "🤚", "🖐️", "✋", "🖖", "👌", "🤌", "🤏",
                "✌️", "🤞", "🤟", "🤘", "🤙", "👈", "👉", "👆",
                "👇", "☝️", "👍", "👎", "✊", "👊", "🤛", "🤜",
                "👏", "🙌", "👐", "🤲", "🤝", "🙏", "✍️", "💅",
                "💪", "🦾", "👀", "👁️", "🧠", "🫀", "🗣️", "👤"
            ]
        },
        {
            "icon": "❤️",
            "name": qsTr("Serca"),
            "items": [
                "❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "🤍",
                "🤎", "💔", "❣️", "💕", "💞", "💓", "💗", "💖",
                "💘", "💝", "💟", "💋", "💯", "💢", "💥", "💫",
                "💦", "💨", "💬", "💭", "💤", "🔥", "✨", "⭐"
            ]
        },
        {
            "icon": "🌿",
            "name": qsTr("Natura"),
            "items": [
                "🐶", "🐱", "🐭", "🐹", "🐰", "🦊", "🐻", "🐼",
                "🐨", "🐯", "🦁", "🐮", "🐷", "🐸", "🐵", "🐔",
                "🐧", "🐦", "🦉", "🐝", "🦋", "🐢", "🐬", "🐳",
                "🌸", "🌹", "🌺", "🌻", "🌼", "🌷", "🌱", "🌲",
                "🌳", "🍀", "🍁", "🍂", "☀️", "🌤️", "🌧️", "❄️"
            ]
        },
        {
            "icon": "🍕",
            "name": qsTr("Jedzenie"),
            "items": [
                "☕", "🍵", "🍺", "🍻", "🥂", "🍷", "🍹", "🥤",
                "🍎", "🍌", "🍓", "🍉", "🍇", "🥑", "🥦", "🥕",
                "🍕", "🍔", "🍟", "🌭", "🥪", "🌮", "🌯", "🥗",
                "🍝", "🍜", "🍣", "🍤", "🍰", "🎂", "🍩", "🍪",
                "🍫", "🍬", "🍦", "🧁"
            ]
        },
        {
            "icon": "✨",
            "name": qsTr("Symbole"),
            "items": [
                "🎉", "🎊", "🎈", "🎁", "🏆", "🥇", "⚽", "🏀",
                "🎮", "🎧", "🎵", "🎶", "🎸", "🎬", "📷", "📱",
                "💻", "⌨️", "🖥️", "📞", "📧", "📌", "📎", "📝",
                "📅", "⏰", "🔒", "🔑", "💡", "🛠️", "🚀", "✈️",
                "🚗", "🏠", "🌍", "✅", "❌", "⚠️", "❓", "❗"
            ]
        }
    ]

    background: Rectangle {
        color: "#FFFFFF"
        radius: 12
        border.color: "#D0D7DE"
        border.width: 1
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // Category icon bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 2

            Repeater {
                model: emojiPicker.categories
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 8
                    color: emojiPicker.currentCategory === index
                           ? "#E3F2EF"
                           : (catMouse.containsMouse ? "#F2F4F6" : "transparent")

                    Text {
                        anchors.centerIn: parent
                        text: modelData.icon
                        textFormat: Text.PlainText
                        renderType: Text.NativeRendering
                        font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                        font.pixelSize: 18
                    }

                    MouseArea {
                        id: catMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: emojiPicker.currentCategory = index
                    }

                    ToolTip.visible: catMouse.containsMouse
                    ToolTip.text: modelData.name
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: "#E8ECEF"
        }

        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: emojiPicker.categories[emojiPicker.currentCategory].name
            font.pixelSize: 11
            font.bold: true
            color: "#667781"
        }

        // Scrollable emoji grid
        GridView {
            id: emojiGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: Math.floor(width / 8)
            cellHeight: 40
            boundsBehavior: Flickable.StopAtBounds
            model: emojiPicker.categories[emojiPicker.currentCategory].items

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            delegate: Rectangle {
                width: emojiGrid.cellWidth
                height: emojiGrid.cellHeight
                radius: 8
                color: cellMouse.containsMouse ? "#E7F3F0" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: modelData
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: WhatsutBridge.emojiFontFamily.length > 0 ? WhatsutBridge.emojiFontFamily : "Noto Color Emoji"
                    font.pixelSize: 22
                }

                MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        emojiPicker.emojiSelected(modelData)
                        emojiPicker.close()
                    }
                }
            }
        }
    }
}
