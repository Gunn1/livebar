import Quickshell
import QtQuick

// The update panel that drops down from the bar's update icon. updates.sh finds them, update.sh installs them.
DropPanel {
    id: up
    required property var found            // what updates.sh printed
    required property bool checking
    required property date checked
    signal check
    readonly property var list: found.list ?? []
    readonly property var restart: list.filter(p => p.restart).map(p => p.name)
    readonly property bool failed: found.error ?? false
    readonly property color mood: failed ? bar.alarm : bar.accent
    implicitWidth: 400
    unrolls: true
    // The first time, rows are made just after the panel opens. This tells them they still have to fly in.
    property alias opening: justOpened.running
    Timer { id: justOpened; interval: 400 }
    property string chosen                 // the update that's opened up

    // The number counts up each time the panel opens.
    property real counted: list.length
    NumberAnimation { id: countUp; target: up; property: "counted"; from: 0; to: up.list.length; duration: 1000; easing.type: Easing.OutCubic }
    onListChanged: { countUp.stop(); counted = list.length }
    onOpenChanged: if (open) { justOpened.restart(); chosen = ""; countUp.restart(); hero.play(); rise.restart(); rows.positionViewAtBeginning() }

    function glyph(n) {
        const kinds = [[/^linux|firmware|ucode/, "\uf17c"], [/^python/, "\ue73c"], [/vim/, "\ue62b"], [/font|^ttf|^otf/, "\uf031"], [/^(lib32-)?(mesa|vulkan|nvidia)/, "\uf108"],
            [/pipewire|wireplumber|pulse|alsa|codec|a52|flac|opus/, "\uf001"], [/dvd|video|ffmpeg|gst|mpv/, "\uf008"], [/firefox|brave|chrom/, "\uf0ac"], [/^(systemd|glibc|lib32-glibc|hyprland)/, "\uf013"]]
        return kinds.find(k => k[0].test(n))?.[1] ?? "\uf1b2"
    }

    component Label: Text { color: up.bar.fg; font { family: "Fira Sans"; pixelSize: 14 } elide: Text.ElideRight; textFormat: Text.PlainText }
    component Faint: Label { color: Qt.alpha(up.bar.fg, .6); font.pixelSize: 12 }
    component Glyph: Text { color: up.bar.fg; font { family: "FiraCode Nerd Font Propo"; pixelSize: 16 } }

    Item {
        width: parent.width; height: 52
        Hero { id: hero; color: up.mood; glyph: up.failed ? "\uf127" : up.list.length ? "\uf019" : "\uf00c" }
        Row {
            x: 66; y: 2; spacing: 7
            Label { id: big; visible: !up.failed && up.list.length > 0; text: Math.round(up.counted); font { pixelSize: 26; weight: Font.Bold } }
            Label { anchors.baseline: big.visible ? big.baseline : undefined; font { pixelSize: big.visible ? 16 : 18; weight: Font.DemiBold }
                text: up.failed ? "Couldn't check" : !up.list.length ? "Everything is up to date" : up.list.length === 1 ? "update ready" : "updates ready" }
        }
        Faint { x: 66; y: 34; text: up.checking ? "Checking..." : up.failed ? "Are you online?" : "Checked at " + Qt.formatTime(up.checked, "h:mm AP") }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 36; height: 36; radius: 18
            color: Qt.alpha(up.bar.fg, again.containsMouse ? .14 : .07)
            Behavior on color { ColorAnimation { duration: 150 } }
            scale: again.pressed ? .88 : 1
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
            Glyph {
                anchors.centerIn: parent; text: "\uf021"
                RotationAnimation on rotation { running: up.checking; loops: Animation.Infinite; from: 0; to: 360; duration: 900; alwaysRunToEnd: true }
            }
            MouseArea { id: again; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: up.check() }
        }
    }

    // A light runs along this line while it checks.
    Rectangle {
        id: line
        width: parent.width; height: 3; radius: 1.5; clip: true; color: Qt.alpha(up.bar.fg, .08)
        Rectangle {
            width: line.width * .35; height: 3; radius: 1.5; color: up.bar.accent; opacity: up.checking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
            NumberAnimation on x { running: up.open && up.checking; loops: Animation.Infinite; from: -line.width * .35; to: line.width; duration: 1000; easing.type: Easing.InOutSine }
        }
    }

    Item {
        visible: up.list.length > 0
        width: parent.width; height: 58 * Math.min(up.list.length, 6) - 6 + (up.chosen ? 150 : 0)      // taller while one is opened up
        ListView {
            id: rows
            anchors.fill: parent; spacing: 6
            clip: true; boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: up.list; objectProp: "name" }
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                property real shown: 1
                readonly property bool chosen: up.chosen === modelData.name
                width: rows.width; height: chosen ? 62 + (more.item?.height ?? 0) : 52; radius: 14; clip: true
                Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                onHeightChanged: if (chosen) rows.positionViewAtIndex(index, ListView.Contain)       // keep it in view as it grows
                color: Qt.alpha(up.bar.fg, over.hovered || chosen ? .1 : .05)
                Behavior on color { ColorAnimation { duration: 150 } }
                opacity: Math.min(1, shown)
                transform: Translate { x: (1 - row.shown) * 110 }
                // Rows fly in from the right, one after another.
                SequentialAnimation {
                    id: arrive
                    PropertyAction { target: row; property: "shown"; value: 0 }
                    PauseAnimation { duration: 220 + Math.min(row.index, 7) * 75 }
                    NumberAnimation { target: row; property: "shown"; to: 1; duration: 480; easing { type: Easing.OutBack; overshoot: 1.3 } }
                }
                Component.onCompleted: if (up.opening) arrive.restart()
                Connections { target: up; function onOpenChanged() { if (up.open) arrive.restart() } }
                HoverHandler { id: over }
                MouseArea { width: parent.width; height: 52; cursorShape: Qt.PointingHandCursor; onClicked: up.chosen = row.chosen ? "" : row.modelData.name }
                Loader {
                    id: more
                    x: 54; y: 52; width: parent.width - 66
                    active: row.chosen || row.height > 53           // stays until it has folded away
                    opacity: row.chosen ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    sourceComponent: UpdateDetails { bar: up.bar; update: row.modelData; width: more.width; onLeaving: up.open = false }
                }

                Rectangle {
                    x: 9; y: 9; width: 34; height: 34; radius: 11
                    color: Qt.alpha(row.modelData.restart ? up.bar.alarm : up.bar.accent, .15)
                    scale: over.hovered ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                    Glyph { anchors.centerIn: parent; text: up.glyph(row.modelData.name); color: row.modelData.restart ? up.bar.alarm : up.bar.accent }
                }
                Label { x: 54; y: 8; width: parent.width - x - 26 - (tag.visible ? tag.width + 8 : 0); text: row.modelData.name; font.weight: Font.Medium }
                Row {
                    x: 54; y: 28; spacing: 6
                    readonly property real room: row.width - x - 12 - 24
                    Faint { width: Math.min(implicitWidth, parent.room / 2); text: row.modelData.old; elide: Text.ElideMiddle }
                    Faint { text: "\u2192" }
                    Faint { width: Math.min(implicitWidth, parent.room / 2); text: row.modelData.new; elide: Text.ElideMiddle; color: up.bar.accent }
                }
                Glyph { anchors { right: parent.right; rightMargin: 12 } y: 9; text: "\uf078"; font.pixelSize: 11; color: Qt.alpha(up.bar.fg, .5); rotation: row.chosen ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 260 } } }
                Rectangle {
                    id: tag
                    visible: row.modelData.from === "aur" || row.modelData.restart
                    anchors { right: parent.right; rightMargin: 30 } y: 8; width: tagText.implicitWidth + 14; height: 18; radius: 9
                    readonly property color ink: row.modelData.restart ? up.bar.alarm : up.bar.accent
                    color: Qt.alpha(ink, .15)
                    Faint { id: tagText; anchors.centerIn: parent; text: row.modelData.restart ? "restart" : "AUR"; font { pixelSize: 11; weight: Font.DemiBold } color: tag.ink }
                }
            }
        }
        // The list fades out at the bottom while there's more to scroll to.
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 44
            opacity: rows.atYEnd || up.chosen ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(up.bar.bg, 0) }
                GradientStop { position: 1; color: Qt.alpha(up.bar.bg, 1) }
            }
        }
    }

    Row {
        visible: up.restart.length > 0
        width: parent.width; spacing: 8
        Glyph { id: warn; text: "\uf011"; font.pixelSize: 13; color: up.bar.alarm; anchors.verticalCenter: parent.verticalCenter }
        Label { width: parent.width - warn.width - 8; wrapMode: Text.Wrap; font.pixelSize: 13; color: up.bar.alarm; text: "Restart your computer after this one" }
    }
    Rectangle {
        id: button
        visible: up.list.length > 0
        width: parent.width; height: 46; radius: 15; color: go.containsMouse ? Qt.lighter(up.bar.accent, 1.12) : up.bar.accent
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: go.pressed ? .97 : 1
        // It comes up last, after the list.
        property real risen: 1
        opacity: Math.min(1, risen)
        transform: Translate { y: (1 - button.risen) * 60 }
        SequentialAnimation {
            id: rise
            PropertyAction { target: button; property: "risen"; value: 0 }
            PauseAnimation { duration: 620 }
            NumberAnimation { target: button; property: "risen"; to: 1; duration: 480; easing { type: Easing.OutBack; overshoot: 1.6 } }
        }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        // A shine passes over the button now and then.
        Rectangle {
            id: shine
            property real at: -.3
            anchors.fill: parent; radius: parent.radius
            function stop(v) { return Math.max(0, Math.min(1, v)) }
            visible: at > -.2 && at < 1.2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: shine.stop(shine.at - .2); color: "transparent" }
                GradientStop { position: shine.stop(shine.at); color: Qt.rgba(1, 1, 1, shine.at > 0 && shine.at < 1 ? .4 : 0) }
                GradientStop { position: shine.stop(shine.at + .2); color: "transparent" }
            }
            SequentialAnimation on at {
                running: up.open; loops: Animation.Infinite
                PropertyAction { value: -.3 }
                PauseAnimation { duration: 1300 }
                NumberAnimation { to: 1.3; duration: 1100; easing.type: Easing.InOutSine }
                PauseAnimation { duration: 3000 }
            }
        }
        Row {
            anchors.centerIn: parent; spacing: 10
            Glyph { anchors.verticalCenter: parent.verticalCenter; text: "\uf019"; color: Qt.alpha(up.bar.bg, 1)
                transform: Translate { y: go.containsMouse ? 2 : 0; Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutBack } } } }
            Label { anchors.verticalCenter: parent.verticalCenter; text: up.list.length === 1 ? "Update now" : "Update all"; font { pixelSize: 15; weight: Font.DemiBold } color: Qt.alpha(up.bar.bg, 1) }
        }
        MouseArea { id: go; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { up.open = false; up.bar.run("kitty --class dotfiles-floating -e " + Quickshell.shellPath("update.sh")) } }
    }
}
