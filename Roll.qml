import QtQuick

// Text that rolls upwards to its new value when it changes.
Item {
    id: roll
    property string text
    property color color
    property font font
    property real widest: 10000
    property string shown
    property string last
    property real part: 1                  // 0: the old text, 1: the new one
    implicitWidth: Math.min(now.implicitWidth, widest); implicitHeight: now.implicitHeight
    clip: part < 1
    Component.onCompleted: shown = text
    onTextChanged: { if (text === shown) return; last = shown; shown = text; if (last) turn.restart() }
    NumberAnimation { id: turn; target: roll; property: "part"; from: 0; to: 1; duration: 450; easing.type: Easing.OutCubic }
    Text { visible: roll.part < 1; width: roll.width; y: -roll.part * roll.height; opacity: 1 - roll.part; text: roll.last; color: roll.color; font: roll.font; elide: Text.ElideRight; textFormat: Text.PlainText }
    Text { id: now; width: roll.width; y: (1 - roll.part) * roll.height; opacity: roll.part; text: roll.shown; color: roll.color; font: roll.font; elide: Text.ElideRight; textFormat: Text.PlainText }
}
