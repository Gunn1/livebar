//@ pragma UseQApplication
// ^ the app icons' right-click menus need it
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick

Scope {
    id: root
    // Colors come from the wallpaper, like the rest of the desktop.
    property var pal: ({})
    function col(n, fallback) { const c = pal[n] ?? pal.colors?.[n]; return typeof c === "string" ? c : c?.default?.hex ?? c?.default ?? c?.dark ?? fallback }
    readonly property color bg: Qt.alpha(col("background", "#111318"), .96)
    readonly property color fg: col("on_surface", "#e1e2e9")
    readonly property color dim: Qt.alpha(fg, .22)
    readonly property color accent: col("primary", "#a4c9fe")
    readonly property color alarm: col("error", "#ffb4ab")

    property int cpu; property int gpu; property int mem; property int cpuT; property int gpuT; property string net: "none"
    property bool demo: false            // opens the middle without the mouse
    readonly property var sink: Pipewire.defaultAudioSink

    FileView {
        path: Quickshell.env("HOME") + "/.config/ml4w/colors/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.pal = JSON.parse(text()) } catch (e) { console.warn("colors:", e) } }
    }
    Process {
        running: true
        command: [Quickshell.shellPath("stats.sh")]
        stdout: SplitParser { onRead: line => { const v = line.split(" "); root.cpu = +v[0]; root.gpu = +v[1]; root.mem = +v[2]; root.cpuT = +v[3]; root.gpuT = +v[4]; root.net = v[5] } }
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    PwObjectTracker { objects: [root.sink] }
    IpcHandler { target: "bar"; function demo(on: bool): void { root.demo = on }
        // For testing without a mouse: what the app icons offer, and opening one's menu on the focused screen
        function tray(): string { return SystemTray.items.values.map(i => [i.id, i.title, "menu " + i.hasMenu, "only menu " + i.onlyMenu].join(" | ")).join("\n") }
        function menu(id: string): void { root.openMenu(id) }
        function checkUpdates(): void { updates.again() }
        function updates(): void { root.openUpdates() }
        function mixer(): void { root.openMixer() } }       // opens or closes the volume mixer on the focused screen
    // Things the old bar showed. Each one runs a command now and then and keeps its answer.
    component Poll: Scope {
        id: poll
        property string cmd
        property int every: 60
        property string out
        property date when                 // when it last answered
        readonly property alias busy: proc.running
        function again() { proc.running = true }
        Process { id: proc; running: true; command: ["bash", "-c", poll.cmd]; stdout: StdioCollector { onStreamFinished: { poll.when = new Date(); poll.out = text.trim() } } }
        Timer { interval: poll.every * 1000; running: true; repeat: true; onTriggered: poll.again() }
        property Timer soon: Timer { interval: 1500; onTriggered: poll.again() }
    }
    function json(t) { try { return JSON.parse(t) } catch (e) { return {} } }
    Poll { id: updates; every: 1800; cmd: Quickshell.shellPath("updates.sh") }
    // Look up what changed in the code ahead of time, so the update screen has it at once. Only when the list changes.
    Connections { target: updates; function onOutChanged() { if (root.json(updates.out).list?.length) Quickshell.execDetached(["bash", "-c", 'printf %s "$1" | "$2" > /dev/null 2>&1', "_", updates.out, Quickshell.shellPath("changes.py")]) } }
    Poll { id: idle; cmd: "~/.config/hypr/scripts/hypridle.sh status" }
    Poll { id: soundOut; every: 5; cmd: "~/.local/bin/sound-out status" }
    Poll { id: power; cmd: "powerprofilesctl get" }
    property var bell: ({})
    Process { running: true; command: ["swaync-client", "-swb"]; stdout: SplitParser { onRead: l => root.bell = root.json(l) } }

    readonly property var song: Mpris.players.values.find(p => /spotify/i.test(p.identity + p.dbusName)) ?? null
    // Spotify doesn't announce the position as it moves, so ask every second while it plays.
    Timer { interval: 1000; repeat: true; running: root.song?.isPlaying ?? false; onTriggered: root.song.positionChanged() }
    // How loud five parts of the sound are, low to high. Only measured while Spotify plays.
    property var beats: []
    Process { running: root.song?.isPlaying ?? false; command: [Quickshell.shellPath("beats.py")]; onRunningChanged: if (!running) root.beats = []
        stdout: SplitParser { onRead: l => root.beats = l.trim().split(" ").map(Number) } }
    function mmss(t) { t = Math.max(0, Math.floor(t)); return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0") }

    // Apps being sent into calls (see ~/.local/bin/share)
    property var shared: []
    FileView { id: shareState; path: Quickshell.env("XDG_RUNTIME_DIR") + "/share.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: root.shared = root.json(text()).apps ?? [] }
    Timer { interval: 2000; running: true; repeat: true; onTriggered: shareState.reload() }

    // Discord pings. Vesktop announces its unread number to the desktop when it changes, and never repeats it,
    // so it's kept across bar reloads. A full bar restart shows nothing until the next change.
    PersistentProperties { id: discord; reloadableId: "discord"; property int count: 0 }
    readonly property var discordTray: SystemTray.items.values.find(i => /vesktop/i.test(i.id)) ?? null
    Process {
        id: pings
        property bool ours: false
        property bool counting: false
        running: true
        command: ["stdbuf", "-oL", "dbus-monitor", "--session", "type='signal',interface='com.canonical.Unity.LauncherEntry',member='Update'"]
        stdout: SplitParser {
            onRead: l => {
                const app = l.match(/"application:\/\/(.*)"/), n = l.match(/int64 (\d+)/)
                if (app) pings.ours = /vesktop|discord/i.test(app[1])
                else if (l.includes("string \"")) pings.counting = l.includes("\"count\"")
                else if (n && pings.ours && pings.counting) discord.count = +n[1]
            }
        }
    }
    function openDiscord() {
        const w = Hyprland.toplevels.values.find(t => t.wayland?.appId === "vesktop")
        if (w) w.wayland.activate(); else discordTray?.activate()
    }

    signal openMenu(string id)
    signal openMixer
    signal openUpdates
    property var panel: null               // the dropdown that was opened last (see DropPanel.qml)
    UpdatePanel { id: updatePanel; bar: root; found: root.json(updates.out); checking: updates.busy; checked: updates.when; onCheck: updates.again() }
    Mixer { id: mixer; bar: root; jack: soundOut.out; onOutputChanged: soundOut.again() }
    function run(cmd) { Quickshell.execDetached(["bash", "-c", cmd]) }

    component Pill: Rectangle { color: root.bg; radius: 19; height: 38; border { width: 1; color: Qt.alpha(root.fg, .08) } }
    component Icon: Text {
        id: icon
        signal clicked(var mouse)
        signal scrolled(int steps)
        color: area.containsMouse ? root.accent : root.fg
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: area.pressed ? .85 : area.containsMouse ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
        font { family: "FiraCode Nerd Font Propo"; pixelSize: 16 }
        anchors.verticalCenter: parent?.verticalCenter
        MouseArea { id: area; anchors { fill: parent; margins: -5 } hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => icon.clicked(m); onWheel: w => icon.scrolled(w.angleDelta.y > 0 ? 1 : -1) }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: 200                       // room for the middle to open into
            exclusiveZone: 46
            color: "transparent"
            mask: Region { item: left; Region { item: apps } Region { item: mid } Region { item: ping } Region { item: music } Region { item: right } }   // clicks elsewhere go to the windows below
            readonly property var mon: Hyprland.monitorFor(modelData)
            // The bar drops in from the top when it starts
            NumberAnimation { target: win.contentItem; property: "y"; running: true; from: -50; to: 0; duration: 650; easing { type: Easing.OutBack; overshoot: 1 } }

            // Workspaces
            Pill {
                id: left
                x: 12; y: 8; width: leftRow.width + 28
                Row {
                    id: leftRow
                    x: 14; height: parent.height; spacing: 14
                    Icon { text: "\uf303"; color: root.accent; onClicked: m => root.run(m.button === Qt.RightButton ? "~/.config/hypr/scripts/keybindings.sh" : "~/.config/hypr/scripts/launcher.sh") }
                    Item {
                        id: dots
                        readonly property int step: 24
                        // This screen's three desktops, as set in ~/.config/hypr/custom.lua, plus any others that are on it now
                        readonly property int first: ({"DP-3": 1, "DP-1": 4, "HDMI-A-1": 7})[win.modelData.name] ?? 0
                        readonly property var ids: [...new Set([...(first ? [first, first + 1, first + 2] : []), ...Hyprland.workspaces.values.filter(w => w.id > 0 && w.monitor === win.mon).map(w => w.id)])].sort((a, b) => a - b)
                        readonly property int count: ids.length
                        readonly property int active: Math.max(0, ids.indexOf(win.mon?.activeWorkspace?.id ?? 0))
                        width: count * step; height: parent.height
                        // The marker's front edge moves faster than its back edge, so it stretches as it slides.
                        Rectangle {
                            id: mark
                            property real head: 0
                            property real tail: 0
                            property int was: 0
                            function go() {
                                const spot = dots.active * dots.step + 1, fwd = dots.active > was
                                moveTail.duration = fwd ? 420 : 180; moveHead.duration = fwd ? 180 : 420
                                was = dots.active; tail = spot; head = spot + dots.step - 2
                            }
                            Component.onCompleted: go()
                            Connections { target: dots; function onActiveChanged() { mark.go() } }
                            Behavior on tail { NumberAnimation { id: moveTail; easing.type: Easing.OutCubic } }
                            Behavior on head { NumberAnimation { id: moveHead; easing.type: Easing.OutCubic } }
                            x: tail; width: head - tail; height: 22; radius: 11
                            anchors.verticalCenter: parent.verticalCenter
                            color: Hyprland.focusedMonitor === win.mon ? root.accent : Qt.alpha(root.accent, .45)
                        }
                        Repeater {
                            model: dots.count
                            Item {
                                required property int index
                                readonly property int num: dots.ids[index] ?? 0
                                readonly property bool used: (Hyprland.workspaces.values.find(w => w.id === num)?.toplevels.values.length ?? 0) > 0
                                readonly property bool on: dots.active === index
                                x: index * dots.step; width: dots.step; height: dots.height
                                // Bright: has windows. Faint: empty.
                                Text {
                                    anchors.centerIn: parent; text: parent.num
                                    color: parent.on ? root.col("on_primary", "#00315c") : parent.used || spot.containsMouse ? root.fg : Qt.alpha(root.fg, .4)
                                    font { family: "Fira Sans"; pixelSize: 13; weight: parent.on || parent.used ? Font.Bold : Font.Normal }
                                }
                                MouseArea { id: spot; anchors.fill: parent; hoverEnabled: true; onClicked: Hyprland.dispatch(`hl.dsp.focus({workspace = '${parent.num}'})`) }
                            }
                        }
                    }
                }
            }

            // Open windows on this screen. Hover shows the name, click jumps there, middle click closes it.
            Pill {
                id: apps
                readonly property var list: Hyprland.toplevels.values.filter(t => t.workspace?.monitor === win.mon && t.workspace.name !== "special:music").sort((a, b) => a.workspace.id - b.workspace.id)
                anchors { left: left.right; leftMargin: 8 }
                y: 8; visible: list.length > 0; width: visible ? appRow.width + 20 : 0; clip: true
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Row {
                    id: appRow
                    x: 10; height: parent.height; spacing: 4
                    Repeater {
                        model: ScriptModel { values: apps.list }
                        Rectangle {
                            id: app
                            required property var modelData
                            readonly property string cls: modelData.wayland?.appId ?? modelData.lastIpcObject?.class ?? ""
                            readonly property bool here: modelData.workspace?.active ?? false
                            anchors.verticalCenter: parent?.verticalCenter
                            height: 28; radius: 14
                            width: 28 + (over.containsMouse ? name.width + 8 : 0)
                            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            readonly property bool focused: modelData.wayland?.activated ?? false
                            color: focused ? Qt.alpha(root.accent, .28) : over.containsMouse ? Qt.alpha(root.fg, .12) : "transparent"
                            clip: true
                            // New windows pop in
                            NumberAnimation on scale { from: 0; to: 1; duration: 380; easing { type: Easing.OutBack; overshoot: 2 } }
                            IconImage {
                                x: 5; anchors.verticalCenter: parent.verticalCenter; implicitSize: 18
                                opacity: app.here ? 1 : .5          // faded when it's on a workspace you can't see
                                // Reading the count makes this look again once the app list has loaded.
                                source: Quickshell.iconPath((DesktopEntries.applications.values.length, DesktopEntries.heuristicLookup(app.cls)?.icon) || app.cls.toLowerCase(), "application-x-executable")
                            }
                            Text {
                                id: name
                                x: 29; anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 220); elide: Text.ElideRight
                                text: app.modelData.title; color: root.fg; textFormat: Text.PlainText
                                font { family: "Fira Sans"; pixelSize: 13 }
                            }
                            MouseArea {
                                id: over
                                anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: m => m.button === Qt.MiddleButton ? app.modelData.wayland?.close() : app.modelData.wayland?.activate()
                            }
                        }
                    }
                }
            }

            // Clock: opens up when you hover it
            Pill {
                id: mid
                readonly property bool open: hover.hovered || root.demo
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8; clip: true
                width: open ? 340 : small.width + 36
                height: open ? 168 : 38
                radius: open ? 26 : 19
                Behavior on width { NumberAnimation { duration: 380; easing { type: Easing.OutBack; overshoot: 1.1 } } }
                Behavior on height { NumberAnimation { duration: 380; easing { type: Easing.OutBack; overshoot: 1.1 } } }
                Behavior on radius { NumberAnimation { duration: 300 } }
                HoverHandler { id: hover }
                TapHandler { onTapped: root.run("qs ipc call calendar toggle") }
                Column {
                    id: small
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 4 }
                    spacing: -2
                    opacity: mid.open ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    // Qt only counts in 12 hours when AP is in the format, so ask for it and cut it off
                    Row {
                        id: digits
                        readonly property string time: Qt.formatDateTime(clock.date, "h:mm AP").split(" ")[0]
                        anchors.horizontalCenter: parent.horizontalCenter
                        // One piece per digit, so only the ones that change roll
                        Repeater { model: digits.time.length; Roll { required property int index; text: digits.time[index] ?? ""; color: root.fg; font { family: "Fira Sans"; pixelSize: 15; weight: Font.DemiBold } } }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "ddd, MMM d"); color: Qt.alpha(root.fg, .7); font { family: "Fira Sans"; pixelSize: 10; weight: Font.DemiBold } }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 12; spacing: 2
                    opacity: mid.open ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 260 } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "h:mm AP"); color: root.accent; font { family: "Fira Sans"; pixelSize: 38; weight: Font.Bold } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "dddd, MMMM d"); color: root.fg; font { family: "Fira Sans"; pixelSize: 14 } }
                    Item { width: 1; height: 8 }
                    Row {
                        spacing: 22
                        Repeater {
                            model: [["CPU", root.cpu, root.cpuT + "°C"], ["GPU", root.gpu, root.gpuT + "°C"], ["Memory", root.mem, ""]]
                            Row {
                                required property var modelData
                                spacing: 8
                                Ring { size: 36; value: parent.modelData[1]; label: parent.modelData[1]; color: root.accent; alarm: root.alarm; track: root.dim; textColor: root.fg }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { text: parent.parent.modelData[0]; color: root.fg; font { family: "Fira Sans"; pixelSize: 12; weight: Font.DemiBold } }
                                    Text { visible: text; text: parent.parent.modelData[2]; color: Qt.alpha(root.fg, .7); font { family: "Fira Sans"; pixelSize: 11 } }
                                }
                            }
                        }
                    }
                }
            }

            // Discord: pops in when someone pings you. Click to open it.
            Pill {
                id: ping
                readonly property bool shown: discord.count > 0 && root.discordTray !== null
                anchors { left: mid.right; leftMargin: 8 }
                y: 8; clip: true
                width: shown ? pingRow.width + 26 : 0
                opacity: shown ? 1 : 0; visible: width > 1
                Behavior on width { NumberAnimation { duration: 380; easing { type: Easing.OutBack; overshoot: 1.1 } } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Row {
                    id: pingRow
                    x: 13; height: 38; spacing: 9
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "\uf1ff"; color: root.accent; font { family: "FiraCode Nerd Font Propo"; pixelSize: 16 } }
                    // Keeps the last number while it shrinks away, so you don't see it flash to 0
                    Text { property int last: 1; readonly property int now: discord.count; onNowChanged: if (now > 0) last = now
                        Component.onCompleted: if (now > 0) last = now
                        anchors.verticalCenter: parent.verticalCenter; text: last > 99 ? "99+" : last; color: root.fg; font { family: "Fira Sans"; pixelSize: 15; weight: Font.DemiBold } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openDiscord() }
            }

            // Spotify: the song and play/pause. Hover for the cover, skip buttons and progress.
            Pill {
                id: music
                readonly property var p: root.song
                readonly property bool open: over2.hovered || root.demo
                visible: p !== null && p.trackTitle !== ""
                anchors { right: mid.left; rightMargin: 8 }
                y: 8; clip: true
                width: !visible ? 0 : open ? 350 : brief.width + 26
                height: open ? 116 : 38; radius: open ? 24 : 19
                Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                HoverHandler { id: over2 }

                Row {
                    id: brief
                    x: 13; height: 38; spacing: 9
                    opacity: music.open ? 0 : 1; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    Icon { text: music.p?.isPlaying ? "\uf04c" : "\uf04b"; color: root.accent; font.pixelSize: 13; onClicked: music.p.togglePlaying() }
                    Beat { anchors.verticalCenter: parent.verticalCenter; visible: music.p?.isPlaying ?? false; levels: visible ? root.beats : []; color: root.accent }
                    Roll { anchors.verticalCenter: parent.verticalCenter; widest: 190; text: music.p?.trackTitle ?? ""; color: root.fg; font { family: "Fira Sans"; pixelSize: 14 } }
                }
                Item {
                    anchors { fill: parent; margins: 14 }
                    opacity: music.open ? 1 : 0; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 240 } }
                    // Click the cover to slide Spotify in or out of its hidden space (see custom.lua)
                    ClippingRectangle {
                        id: cover
                        width: 88; height: 88; radius: 12; color: root.dim
                        Image { anchors.fill: parent; source: music.p?.trackArtUrl ?? ""; sourceSize { width: 176; height: 176 } fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Hyprland.dispatch('hl.dsp.workspace.toggle_special("music")') }
                    }
                    Column {
                        x: 102; width: parent.width - 102; spacing: 1
                        Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: music.p?.trackTitle ?? ""; color: root.fg; font { family: "Fira Sans"; pixelSize: 15; weight: Font.DemiBold } }
                        Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: music.p?.trackArtist ?? ""; color: Qt.alpha(root.fg, .7); font { family: "Fira Sans"; pixelSize: 13 } }
                        Row {
                            height: 32; spacing: 26; anchors.horizontalCenter: parent.horizontalCenter
                            Icon { text: "\uf048"; onClicked: music.p.previous() }
                            Icon { text: music.p?.isPlaying ? "\uf04c" : "\uf04b"; color: root.accent; font.pixelSize: 20; onClicked: music.p.togglePlaying() }
                            Icon { text: "\uf051"; onClicked: music.p.next() }
                        }
                        // Click the line to jump there
                        Item {
                            width: parent.width; height: 14
                            readonly property real part: music.p?.length > 0 ? Math.min(1, music.p.position / music.p.length) : 0
                            Text { id: t1; text: root.mmss(music.p?.position ?? 0); color: Qt.alpha(root.fg, .6); font { family: "Fira Sans"; pixelSize: 11 } }
                            Text { id: t2; anchors.right: parent.right; text: root.mmss(music.p?.length ?? 0); color: Qt.alpha(root.fg, .6); font { family: "Fira Sans"; pixelSize: 11 } }
                            Rectangle {
                                id: line
                                x: 34; width: parent.width - 68; height: 4; radius: 2; y: 5; color: root.dim
                                Rectangle { height: 4; radius: 2; color: root.accent; width: parent.width * parent.parent.part }
                                MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: m => { if (music.p.canSeek) music.p.position = music.p.length * Math.max(0, Math.min(1, (m.x - 6) / line.width)) } }
                            }
                        }
                    }
                }
            }

            // Status
            Pill {
                id: right
                anchors { right: parent.right; rightMargin: 12 }
                y: 8; width: rightRow.width + 28
                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Row {
                    id: rightRow
                    anchors { right: parent.right; rightMargin: 14 }
                    height: parent.height; spacing: 13
                    Repeater {
                        model: SystemTray.items
                        IconImage {
                            id: tray
                            required property var modelData
                            anchors.verticalCenter: parent?.verticalCenter
                            implicitSize: 17; source: modelData.icon
                            function menu() { const p = tray.mapToItem(null, 0, 34); tray.modelData.display(win, p.x, p.y) }
                            Connections { target: root; function onOpenMenu(id) { if (id === tray.modelData.id && Hyprland.focusedMonitor === win.mon) tray.menu() } }
                            MouseArea {
                                anchors { fill: parent; margins: -6 } acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: m => { if (m.button === Qt.LeftButton && !tray.modelData.onlyMenu) tray.modelData.activate(); else if (tray.modelData.hasMenu) tray.menu() }
                            }
                        }
                    }
                    Row {
                        spacing: 7; anchors.verticalCenter: parent.verticalCenter
                        Ring { value: root.cpu; label: "C"; color: root.accent; alarm: root.alarm; track: root.dim; textColor: root.fg }
                        Ring { value: root.gpu; label: "G"; color: root.accent; alarm: root.alarm; track: root.dim; textColor: root.fg }
                        Ring { value: root.mem; label: "M"; color: root.accent; alarm: root.alarm; track: root.dim; textColor: root.fg }
                    }
                    // Where sound comes out. Click: speakers or headphones. Right click: a list of every device.
                    Icon {
                        text: ({speakers: "\uDB81\uDCC3", headphones: "\uf025", wireless: "\uDB80\uDCB0"})[soundOut.out] ?? "\uDB81\uDCC3"
                        font.pixelSize: 18
                        onClicked: m => { root.run("~/.local/bin/sound-out" + (m.button === Qt.RightButton ? " menu" : "")); soundOut.soon.restart() }
                        Connections { target: Pipewire; function onDefaultAudioSinkChanged() { soundOut.again() } }
                    }
                    // Volume. Click: the mixer. Right click: mute. Scroll: louder or quieter.
                    Icon {
                        id: volume
                        function openHere() { mixer.toggle(win, volume.mapToItem(null, volume.width / 2, 0).x) }
                        Connections { target: root; function onOpenMixer() { if (Hyprland.focusedMonitor === win.mon) volume.openHere() } }
                        text: (root.sink?.audio?.muted ? "\uf026" : "\uf028") + " " + Math.round(100 * (root.sink?.audio?.volume ?? 0)) + "%"
                        opacity: root.sink?.audio?.muted ? .5 : 1
                        onClicked: m => { if (m.button !== Qt.RightButton) openHere(); else if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted }
                        onScrolled: s => { if (root.sink?.audio) root.sink.audio.volume = Math.max(0, Math.min(1, root.sink.audio.volume + .05 * s)) }
                    }
                    // Audio window. Lights up and names the app while a call can hear it.
                    Icon {
                        text: "\uf130" + (root.shared.length ? " " + root.shared.join(", ") : "")
                        color: root.shared.length ? root.accent : root.fg
                        onClicked: m => root.run(m.button === Qt.RightButton ? "~/.local/bin/share off" : "~/.local/bin/share")
                    }
                    Icon { text: root.net.startsWith("w") ? "\uf1eb" : root.net === "none" ? "\uf127" : "\uDB80\uDE00"; onClicked: root.run("~/.config/ml4w/settings/networkmanager.sh") }
                    Icon {
                        readonly property bool linked: Bluetooth.devices.values.some(d => d.connected)
                        text: "\uf294"; opacity: Bluetooth.defaultAdapter?.enabled ? 1 : .4
                        color: linked ? root.accent : root.fg
                        onClicked: root.run("~/.config/ml4w/settings/bluetooth.sh")
                    }
                    // Updates. Click: the list. Right click: the software menu.
                    Icon {
                        id: updateIcon
                        readonly property int n: root.json(updates.out).list?.length ?? 0
                        function openHere() { updatePanel.toggle(win, updateIcon.mapToItem(null, updateIcon.width / 2, 0).x) }
                        Connections { target: root; function onOpenUpdates() { if (Hyprland.focusedMonitor === win.mon) updateIcon.openHere() } }
                        visible: n > 0; text: "\uf019 " + n
                        onClicked: m => { if (m.button === Qt.RightButton) root.run("~/.config/ml4w/settings/software.sh"); else openHere() }
                    }
                    // Tools: click the arrow to slide them out
                    Row {
                        id: tools
                        property bool clicked: false
                        readonly property bool open: clicked || root.demo
                        height: parent.height
                        Icon { text: "\uf053"; rotation: tools.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 250 } } onClicked: tools.clicked = !tools.clicked }
                        Item {
                            clip: true; height: parent.height
                            width: tools.open ? toolRow.width + 14 : 0
                            Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            Row {
                                id: toolRow
                                x: 14; height: parent.height; spacing: 14
                                Icon { text: "\uf0ea"; onClicked: m => root.run("~/.config/ml4w/scripts/ml4w-cliphist" + (m.button === Qt.RightButton ? " d" : "")) }
                                Icon { readonly property bool on: root.json(idle.out).class === "active"; text: on ? "\uf023" : "\uf09c"; opacity: on ? 1 : .5; onClicked: { root.run("~/.config/hypr/scripts/hypridle.sh toggle"); idle.soon.restart() } }
                                Icon { text: "\uf186"; onClicked: root.run("~/.config/ml4w/scripts/ml4w-toggle-hyprsunset") }
                                Icon {
                                    text: power.out === "performance" ? "\uf0e7" : power.out === "power-saver" ? "\uf06c" : "\uf24e"
                                    onClicked: { root.run("powerprofilesctl set " + ({performance: "power-saver", "power-saver": "balanced"}[power.out] ?? "performance")); power.soon.restart() }
                                }
                                Icon { text: "\uf0c9"; onClicked: m => root.run("qs ipc call " + (m.button === Qt.RightButton ? "welcome" : "sidebar") + " toggle") }
                            }
                        }
                    }
                    // Notifications. Click: the list. Right click: Do Not Disturb.
                    Bell {
                        anchors.verticalCenter: parent.verticalCenter
                        quiet: (root.bell.class ?? "").toString().includes("dnd"); count: +(root.bell.text ?? 0) || 0
                        color: root.fg; accent: root.accent
                        onClicked: m => root.run("swaync-client " + (m.button === Qt.RightButton ? "-d" : "-t") + " -sw")
                    }
                    Icon { text: "\uf011"; onClicked: root.run("qs ipc call power toggle") }
                }
            }
        }
    }
}
