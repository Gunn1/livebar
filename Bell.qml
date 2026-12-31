import QtQuick

// The notification bell. When something new arrives it swings, lights up and sends out a ring.
Item {
    id: bell
    property int count
    property bool quiet                    // Do Not Disturb: no swinging
    property color color
    property color accent
    signal clicked(var mouse)
    property int was: 0
    property real glow: 0                  // 1: just arrived, fades back to 0
    onCountChanged: { if (count > was && !quiet) arrive.restart(); was = count }

    implicitWidth: row.width; implicitHeight: 24
    scale: area.pressed ? .85 : area.containsMouse ? 1.15 : 1
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }

    Rectangle {
        id: wave
        property real part: 1
        x: icon.x + icon.width / 2 - width / 2; anchors.verticalCenter: parent.verticalCenter
        width: 12 + 26 * part; height: width; radius: width / 2
        color: Qt.alpha(bell.accent, .35 * (1 - part)); border { width: 2; color: Qt.alpha(bell.accent, 1 - part) }
        visible: part < 1
    }
    Row {
        id: row
        height: parent.height; spacing: 6
        Text {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            text: bell.quiet ? "\uf1f6" : "\uf0f3"
            color: area.containsMouse ? bell.accent : Qt.tint(bell.color, Qt.alpha(bell.accent, bell.glow))
            font { family: "FiraCode Nerd Font Propo"; pixelSize: 16 }
            transformOrigin: Item.Top; scale: 1 + .35 * bell.glow
        }
        Roll {
            anchors.verticalCenter: parent.verticalCenter; visible: bell.count > 0
            text: bell.count; color: icon.color; font: icon.font
        }
    }
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: wave; property: "part"; from: 0; to: 1; duration: 700; loops: 3; easing.type: Easing.OutCubic }
        SequentialAnimation {
            NumberAnimation { target: bell; property: "glow"; to: 1; duration: 150 }
            PauseAnimation { duration: 1700 }
            NumberAnimation { target: bell; property: "glow"; to: 0; duration: 700 }
        }
        SequentialAnimation {
            NumberAnimation { target: icon; property: "rotation"; to: 35; duration: 120; easing.type: Easing.OutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: -32; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: 28; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: -24; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: 19; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: -13; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: 7; duration: 220; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "rotation"; to: 0; duration: 240; easing.type: Easing.OutQuad }
        }
    }
    MouseArea { id: area; anchors { fill: parent; margins: -5 } hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => bell.clicked(m) }
}
