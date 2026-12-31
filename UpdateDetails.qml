import Quickshell
import Quickshell.Io
import QtQuick

// What you see when you click an update: info.py looks it up.
Column {
    id: det
    required property var bar
    required property var update           // {name, from, ...} from updates.sh
    signal leaving                         // a link was opened
    property var info: null
    spacing: 8
    Process {
        running: true
        command: [Quickshell.shellPath("info.py"), det.update.name, det.update.from]
        stdout: StdioCollector { onStreamFinished: { try { det.info = JSON.parse(text) } catch (e) { det.info = { about: "Couldn't look this up.", facts: [] } } } }
    }

    component Words: Text { color: det.bar.fg; font { family: "Fira Sans"; pixelSize: 13 } wrapMode: Text.Wrap; textFormat: Text.PlainText }
    component Chip: Rectangle {
        id: chip
        property string label
        property string glyph
        property string url
        visible: url !== ""
        width: inside.width + 24; height: 30; radius: 15
        color: Qt.alpha(det.bar.accent, hit.containsMouse ? .28 : .15)
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: hit.pressed ? .95 : 1
        Behavior on scale { NumberAnimation { duration: 140 } }
        Row {
            id: inside
            anchors.centerIn: parent; spacing: 7
            Words { anchors.verticalCenter: parent.verticalCenter; text: chip.glyph; color: det.bar.accent; font.family: "FiraCode Nerd Font Propo" }
            Words { anchors.verticalCenter: parent.verticalCenter; text: chip.label; color: det.bar.accent; font.weight: Font.DemiBold }
        }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["xdg-open", chip.url]); det.leaving() } }
    }

    Words { width: parent.width; text: det.info?.about ?? "Looking it up..."; color: Qt.alpha(det.bar.fg, det.info ? .9 : .6) }
    Repeater {
        model: det.info?.facts ?? []
        Item {
            required property var modelData
            width: det.width; height: value.height
            Words { text: modelData[0]; color: Qt.alpha(det.bar.fg, .6); font.pixelSize: 12 }
            Words { id: value; x: 104; width: parent.width - x; text: modelData[1]; font.pixelSize: 12 }
        }
    }
    Row {
        spacing: 8; visible: det.info !== null
        Chip { label: "What changed"; glyph: "\uf1da"; url: det.info?.changes ?? "" }
        Chip { label: "Website"; glyph: "\uf0ac"; url: det.info?.site ?? "" }
    }
}
