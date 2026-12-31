import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import QtQuick

// The volume mixer that drops down from the bar's volume icon.
DropPanel {
    id: mix
    required property string jack          // what `sound-out status` says: speakers, headphones, wireless or other
    signal outputChanged                   // the bar asks sound-out again

    readonly property var nodes: Pipewire.nodes.values
    PwObjectTracker { objects: mix.nodes.filter(n => n.audio) }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property var streams: nodes.filter(n => n.isStream && n.properties["media.class"] === "Stream/Output/Audio" && !/^(output\.)?loopback-/.test(n.name))
    readonly property var apps: [...new Set(streams.map(appName))].sort((a, b) => a.localeCompare(b))
    function appName(n) {
        const a = n.properties["application.name"] || n.name
        return a === "java" || n.name === "java" ? "Minecraft" : a.charAt(0).toUpperCase() + a.slice(1)
    }
    // Both jacks are one device, so it gets two buttons. sound-out knows how to switch between them.
    readonly property var outputs: {
        const list = []
        for (const n of nodes.filter(n => n.audio && n.isSink && !n.isStream)) {
            if (/^alsa_output.*analog-stereo$/.test(n.name)) list.push({ id: "speakers", label: "Speakers", glyph: "\uDB81\uDCC3" }, { id: "headphones", label: "Wired", glyph: "\uf025" })
            else if (n.name.startsWith("bluez_output")) list.push({ id: n.name, label: n.description.replace(/ Headphones$/, ""), glyph: "\uDB80\uDCB0" })
            else list.push({ id: n.name, label: /hdmi/.test(n.name) ? "TV" : n.description, glyph: /hdmi/.test(n.name) ? "\uf26c" : "\uDB81\uDCC3" })
        }
        return list
    }
    function isUsed(id) { return id === sink?.name || id === jack }
    Process { id: switcher; onExited: mix.outputChanged() }
    function use(id) { switcher.command = [Quickshell.env("HOME") + "/.local/bin/sound-out", id]; switcher.running = true }

    component Label: Text { color: mix.bar.fg; font { family: "Fira Sans"; pixelSize: 14 } elide: Text.ElideRight; textFormat: Text.PlainText }
    component Glyph: Text { color: mix.bar.fg; font { family: "FiraCode Nerd Font Propo"; pixelSize: 17 } }
    component Heading: Label { color: Qt.alpha(mix.bar.fg, .6); font { pixelSize: 12; weight: Font.DemiBold } }

    // One line of the mixer: picture (click to mute), name, slider, percent.
    component Channel: Item {
        id: ch
        property var on: []                // the streams or device this line sets
        property string name
        property string glyph
        property string picture
        property bool big: false
        readonly property real value: Math.min(1, on[0]?.audio?.volume ?? 0)
        readonly property bool muted: on.length > 0 && on.every(n => n.audio?.muted)
        function put(v) { v = Math.max(0, Math.min(1, v)); for (const n of on) if (n.audio) { n.audio.volume = v; if (v > 0) n.audio.muted = false } }
        function mute() { const m = !muted; for (const n of on) if (n.audio) n.audio.muted = m }
        width: parent?.width ?? 0; height: big ? 52 : 44

        Rectangle {
            id: button
            width: 36; height: 36; radius: 12; anchors.verticalCenter: parent.verticalCenter
            color: ch.muted ? Qt.alpha(mix.bar.alarm, .18) : Qt.alpha(mix.bar.fg, press.containsMouse ? .14 : .07)
            Behavior on color { ColorAnimation { duration: 150 } }
            IconImage { visible: ch.picture !== "" && !ch.muted; anchors.centerIn: parent; implicitSize: 22; source: ch.picture }
            Glyph { visible: ch.picture === "" || ch.muted; anchors.centerIn: parent; text: ch.muted ? (ch.glyph === "\uf130" ? "\uf131" : "\uDB81\uDF5F") : ch.glyph; color: ch.muted ? mix.bar.alarm : mix.bar.fg }
            MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.mute() }
        }
        Label { id: title; x: 48; y: ch.big ? 4 : 2; width: parent.width - 48 - 60; text: ch.name; font.weight: ch.big ? Font.DemiBold : Font.Normal }
        Label { anchors { right: parent.right; baseline: title.baseline } text: ch.muted ? "Muted" : Math.round(ch.value * 100) + "%"; font.pixelSize: 12; color: ch.muted ? mix.bar.alarm : Qt.alpha(mix.bar.fg, .6) }
        Item {
            id: slide
            x: 48; width: parent.width - 48; height: 18; anchors.bottom: parent.bottom
            opacity: ch.muted ? .4 : 1
            readonly property real thick: ch.big ? 8 : 5
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: slide.thick; radius: height / 2; color: Qt.alpha(mix.bar.fg, .15) }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(height, parent.width * ch.value); height: slide.thick; radius: height / 2; color: mix.bar.accent }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter; x: (parent.width - width) * ch.value; width: 14; height: 14; radius: 7; color: mix.bar.accent
                scale: drag.pressed ? 1.2 : ch.big || drag.containsMouse ? 1 : 0
                Behavior on scale { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                id: drag
                anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                onPressed: m => ch.put(m.x / width); onPositionChanged: m => { if (pressed) ch.put(m.x / width) }
            }
        }
        WheelHandler { acceptedDevices: PointerDevice.AllDevices; onWheel: e => ch.put(ch.value + (e.angleDelta.y > 0 ? .05 : -.05)) }
    }
    component Link: Label {
        signal clicked
        font.pixelSize: 13; color: over.containsMouse ? mix.bar.accent : Qt.alpha(mix.bar.fg, .75)
        MouseArea { id: over; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { mix.open = false; parent.clicked() } }
    }

    // Where sound comes out
    Row {
        id: choices
        width: parent.width; spacing: 6
        Repeater {
            model: ScriptModel { values: mix.outputs; objectProp: "id" }
            Rectangle {
                id: choice
                required property var modelData
                readonly property bool used: mix.isUsed(modelData.id)
                width: (choices.width - 6 * (mix.outputs.length - 1)) / mix.outputs.length; height: 58; radius: 12
                color: used ? mix.bar.accent : Qt.alpha(mix.bar.fg, pick.containsMouse ? .14 : .07)
                Behavior on color { ColorAnimation { duration: 150 } }
                readonly property color ink: used ? Qt.alpha(mix.bar.bg, 1) : mix.bar.fg
                Glyph { anchors.horizontalCenter: parent.horizontalCenter; y: 9; text: choice.modelData.glyph; color: choice.ink }
                Label { y: 34; x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; text: choice.modelData.label; font.pixelSize: 12; color: choice.ink }
                MouseArea { id: pick; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mix.use(choice.modelData.id) }
            }
        }
    }
    Channel { big: true; name: "Everything"; glyph: "\uf028"; on: mix.sink ? [mix.sink] : [] }

    Heading { text: "Apps" }
    Label { visible: !mix.apps.length; text: "Nothing is playing"; color: Qt.alpha(mix.bar.fg, .6) }
    Flickable {
        visible: mix.apps.length > 0
        width: parent.width; height: Math.min(list.height, 312); contentHeight: list.height
        clip: true; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: list
            width: parent.width; spacing: 8
            Repeater {
                model: ScriptModel { values: mix.apps }
                Channel {
                    required property string modelData
                    name: modelData; glyph: "\uf001"
                    on: mix.streams.filter(n => mix.appName(n) === modelData)
                    picture: {
                        DesktopEntries.applications.values.length          // look again once the app list has loaded
                        const binary = on[0]?.properties["application.process.binary"] ?? ""
                        const entry = DesktopEntries.heuristicLookup(modelData === "Minecraft" ? "minecraft-launcher" : modelData) ?? DesktopEntries.heuristicLookup(binary)
                            ?? DesktopEntries.applications.values.find(e => e.name.toLowerCase().startsWith(modelData.toLowerCase()))
                        return Quickshell.iconPath(entry?.icon || modelData.toLowerCase(), true)
                    }
                }
            }
        }
    }

    Heading { text: "Microphone" }
    Channel { name: mix.mic?.description || "No microphone"; glyph: "\uf130"; on: mix.mic ? [mix.mic] : [] }

    Rectangle { width: parent.width; height: 1; color: Qt.alpha(mix.bar.fg, .1) }
    Item {
        width: parent.width; height: 18
        Link { text: "Send sound to a call"; onClicked: mix.bar.run("~/.local/bin/share") }
        Link { anchors.right: parent.right; text: "Advanced"; onClicked: mix.bar.run("~/.local/bin/mixer") }
    }
}
