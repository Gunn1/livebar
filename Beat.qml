import QtQuick

// Little bars that jump with the sound. levels: numbers from 0 to 100.
Row {
    id: beat
    property var levels: []
    property color color
    property real tall: 18
    spacing: 2; height: tall
    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.verticalCenter: parent.verticalCenter
            width: 3; radius: 1.5; color: beat.color
            height: 3 + (beat.tall - 3) * Math.min(100, beat.levels[index] ?? 0) / 100
        }
    }
}
