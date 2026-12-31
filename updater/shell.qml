//@ pragma AppId livebar-updater
import Quickshell
import Quickshell.Io
import QtQuick

// The update screen. It only watches: update.sh runs pacman, and this reads what pacman wrote in UPDATE_LOG.
// Closing it never stops an update. UPDATE_LIST is what updates.sh found.
FloatingWindow {
    id: win
    title: "System update"
    implicitWidth: 1180; implicitHeight: 740; color: "#0b0e13"
    onVisibleChanged: if (!visible) Qt.quit()
    property var pal: ({})
    readonly property color accent: pal.primary ?? "#84d2e6"
    readonly property color fg: pal.on_surface ?? "#e1e2e9"
    readonly property color hot: pal.error ?? "#ffb4ab"
    readonly property color plus: "#7ee2a8"
    FileView { path: Quickshell.env("HOME") + "/.config/ml4w/colors/colors.json"; onLoaded: win.pal = JSON.parse(text()) }

    // What changed in each project (changes.py). It comes in bit by bit; the update never waits for it.
    property var list: []
    property var about: ({})                 // package name -> what changed
    property string letters: ""              // real characters from the new code: this is what the particles are made of
    readonly property string listFile: Quickshell.env("UPDATE_LIST")
    property var old: ({})                   // package name -> what updates.sh said about it
    FileView { path: win.listFile; onLoaded: { try { for (const p of JSON.parse(text()).list) win.old[p.name] = p } catch (e) {} } }
    Process { running: true; command: ["bash", "-c", 'exec python3 "$1" < "$2"', "_", Quickshell.shellPath("../changes.py"), win.listFile]
        stdout: SplitParser { onRead: l => { const c = JSON.parse(l); for (const n of c.names) win.about[n] = c; for (const p of c.pieces) for (const x of p.lines) if (x[0] === "+" && win.letters.length < 20000) win.letters += x[1].replace(/\s/g, "").slice(0, 60) } } }

    // What pacman has done so far
    property int loads: 0
    property var puts: []
    property string hook: ""
    property int code: -1                    // how it ended: -1 not yet, 0 fine
    FileView { id: log; path: Quickshell.env("UPDATE_LOG"); onLoaded: win.read(text()) }
    Timer { interval: 200; repeat: true; running: win.code < 0; onTriggered: log.reload() }
    function all(text, what) { const out = []; let m; while ((m = what.exec(text))) out.push(m[1]); return out }
    function read(text) {
        const ended = text.match(/^@@exit (\d+)$/m), found = text.match(/^Packages \(\d+\) (.*)$/m)
        if (found) {
            const rest = text.slice(found.index + found[0].length)
            if (!list.length) list = found[1].trim().split(/\s+/).map(w => { const m = w.match(/^(.+)-([^-]+-[^-]+)$/); return Object.assign({ name: m?.[1] ?? w, old: "", new: m?.[2] ?? "", restart: false }, old[m?.[1]] ?? {}) })
            loads = (rest.match(/^ \S+ downloading\.\.\.$/gm) ?? []).length
            const now = all(rest, /^(?:upgrading|installing|reinstalling|downgrading) (\S+?)\.\.\.$/gm)
            // pacman picks the order, so line the list up the same way
            for (let i = puts.length; i < now.length; i++) { const j = list.findIndex((p, k) => k >= i && p.name === now[i]); if (j > i) list.splice(i, 0, list.splice(j, 1)[0]) }
            puts = now; hook = all(rest, /^\( *\d+\/\d+\) (.+?)\.*$/gm).pop() ?? ""
        }
        if (ended) code = +ended[1]
    }

    property real t: 0
    property real slow: 0
    property bool calm: false                // nothing is flying: draw less often
    IpcHandler { target: "updater"; function pick(n: string): void { win.show(win.about[n]); win.picked = true } function at(): string { return [win.t.toFixed(1), win.started.length + "/" + win.n, "code " + win.code, win.finished].join(" ") } }
    FrameAnimation { running: true; onTriggered: { win.t += Math.min(.1, frameTime); win.slow += frameTime; if (win.slow < (win.calm ? .032 : .015)) return; win.advance(win.slow); win.slow = 0; win.tick(); pic.requestPaint() } }

    // Real installs can be over in a blink, so the picture follows a little behind: at least three a second, faster when it's far behind.
    readonly property int n: list.length
    property var started: []                 // when each package began to fly
    property real owed: 0
    function advance(dt) {
        const behind = puts.length - started.length; if (behind <= 0) { owed = Math.min(owed, 1); return }
        owed += dt * Math.max(3, behind / 1.5)
        let more = Math.min(behind, Math.floor(owed)); if (!more) return
        owed -= more; const now = started.slice(); while (more--) now.push(t); started = now
    }
    function clamp(v) { return Math.max(0, Math.min(1, v)) }
    function ease(v) { v = clamp(v); return v * v * (3 - 2 * v) }
    function put(i) { return i < started.length ? clamp((t - started[i]) / 1.3) : 0 }
    readonly property int current: started.length - 1
    readonly property bool failed: code > 0
    readonly property bool nothing: code === 0 && n === 0
    readonly property bool finished: code === 0 && started.length >= n && (n === 0 || put(n - 1) >= 1)
    property real end: 0
    onFinishedChanged: if (finished) end = t
    property real progress: finished ? 1 : n ? .15 * clamp(loads / n + (puts.length ? 1 : 0)) + .82 * started.length / n : .01
    Behavior on progress { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // Colors for code. Everything is escaped first, so code from the internet can't sneak in formatting.
    readonly property var words: /^(if|else|for|while|return|switch|case|break|continue|static|const|void|int|char|bool|struct|enum|unsigned|long|def|class|import|from|self|fn|let|mut|pub|use|impl|match|func|package|type|var|function|new|public|private|template|typename|namespace|auto|local|end|then|not|and|or|in|try|except|raise|async|await|None|True|False|NULL|nullptr|true|false)$/
    function paint(code) {
        const safe = x => x.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/ /g, "&nbsp;"), tint = (c, x) => `<font color="${c}">${safe(x)}</font>`
        if (/^\s*(\/\/|\/?\*|#(?!include|define|if|endif|else))/.test(code)) return tint("#7a8496", code)
        return code.replace(/("[^"]*"?|'[^']*'?|\/\/.*|\/\*.*|[A-Za-z_]\w*|\d[\w.]*|\s+|.)/g, x => /^["']/.test(x) ? tint("#e5c07b", x) : /^\/[\/*]/.test(x) ? tint("#7a8496", x) : words.test(x) ? tint("#c792ea", x) : /^\d/.test(x) ? tint("#f7a66b", x) : safe(x))
    }

    // The code on show: picked from what was just installed, and kept long enough to read.
    property var feature: null
    property real since: 0
    property int piece: 0
    property var seen: ({})
    property var totals: [0, 0, 0]
    property bool atLeast: false            // some were too big to count fully
    property bool picked: false             // you clicked one, so stop switching
    property int counted: 0
    function show(c) { if (!c) return; feature = c; since = t; piece = 0; seen[c.base] = true }
    function tick() {
        for (let i = 0; i <= current; i++) { const c = about[list[i].name]; if (c && c.count && !c.added) { c.added = true; totals = [totals[0] + c.count, totals[1] + c.add, totals[2] + c.del]; if (c.partial) atLeast = true } }
        if (picked || failed || (feature && t - since < 4.5)) return
        let best = null, score = -1
        for (let i = 0; i < n && (finished || current < 0 || i <= current + 1); i++) { const c = about[list[i].name]; if (!c || !c.pieces.length || seen[c.base]) continue; const s = i / n + (c.restart ? 2 : 0) + Math.min(1, c.count / 60); if (s > score) { best = c; score = s } }
        if (best) show(best); else if (feature && piece + 1 < feature.pieces.length) { piece++; since = t } else if (finished) seen = ({})      // seen them all: start over
    }
    // Everything is laid out for 1180 x 740 and shrinks to fit a smaller window.
    Item {
        id: stage
        width: 1180; height: 740; anchors.centerIn: parent
        scale: Math.min(1, win.width / width, win.height / height)

    component Words: Text { color: win.fg; font.family: "Fira Sans"; textFormat: Text.PlainText; elide: Text.ElideRight }
    component Code: Text { font { family: "FiraCode Nerd Font"; pixelSize: 13 } textFormat: Text.PlainText }

    // Left: what's happening
    Column {
        x: 40; width: 460; y: 520; spacing: 4
        Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; font { pixelSize: 30; weight: Font.DemiBold }
            color: win.failed ? win.hot : win.fg
            text: win.failed ? "The update stopped" : win.finished ? "Everything is up to date" : !win.n ? "Looking for updates" : win.current < 0 ? "Downloading" : win.current + 1 >= win.n && win.hook ? "Finishing up" : win.list[win.current]?.name ?? "" }
        Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 14; opacity: .6; text: win.failed ? "The terminal window shows what went wrong" : win.finished ? (win.list.some(p => p.restart) ? "Restart your computer when you can: " + win.list.filter(p => p.restart).map(p => p.name).join(", ") + " changed" : win.n + " packages updated")
                : !win.n ? "Asking the Arch servers" : win.current < 0 ? win.loads + " of " + win.n + " packages" : win.current + 1 >= win.n && win.hook ? win.hook : win.started.length + " of " + win.n + " packages" }
        Item { width: 1; height: 10 }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; spacing: 28; opacity: win.totals[0] ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 400 } }
            Repeater {
                model: [["changes", win.fg, ""], ["lines added", win.plus, "+"], ["lines removed", win.hot, "\u2212"]]
                Column {
                    required property var modelData
                    required property int index
                    property real count: win.totals[index]
                    Behavior on count { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData[2] + Math.round(parent.count).toLocaleString(Qt.locale(), "f", 0) + (win.atLeast && index ? "+" : ""); color: parent.modelData[1]; font { pixelSize: 22; weight: Font.Bold } }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData[0]; font.pixelSize: 12; opacity: .55 }
                }
            }
        }
    }
    Rectangle { x: 40; y: 690; width: 1100; height: 4; radius: 2; color: Qt.alpha(win.fg, .08); Rectangle { height: 4; radius: 2; width: parent.width * win.progress; color: win.accent } }

    // Right: the code that changed
    Item {
        id: side
        x: 540; y: 30; width: 600; height: 640
        visible: win.feature !== null
        readonly property var part: win.feature?.pieces[win.piece] ?? null
        readonly property real age: win.t - win.since
        Words { id: head; width: parent.width - 130; text: win.feature?.names.join(" + ") ?? ""; font { pixelSize: 24; weight: Font.DemiBold } }
        Words { anchors.top: head.bottom; width: parent.width; text: (win.feature?.old ?? "") + "  \u2192  " + (win.feature?.new ?? "") + "     " + (win.feature?.count ?? 0) + " changes in " + (win.feature?.files ?? 0) + (win.feature?.partial ? "+" : "") + " files"; font.pixelSize: 13; opacity: .6 }
        Rectangle {
            anchors.right: parent.right; width: 116; height: 32; radius: 16; visible: !!win.feature?.url; color: Qt.alpha(win.accent, ma.containsMouse ? .3 : .15)
            Words { anchors.centerIn: parent; text: "Read it all"; color: win.accent; font { pixelSize: 13; weight: Font.DemiBold } }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["xdg-open", win.feature.url]) }
        }
        Rectangle {
            id: card
            y: 64; width: parent.width; height: 316; radius: 16; color: "#11151c"; border { width: 1; color: Qt.alpha(win.fg, .08) } clip: true
            Row { x: 16; y: 14; spacing: 7; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 10; height: 10; radius: 5; color: modelData } } }
            Code { x: 76; y: 10; width: parent.width - 92; elide: Text.ElideLeft; text: side.part?.file ?? "No code to show"; color: Qt.alpha(win.fg, .6); font.pixelSize: 12 }
            Column {
                y: 38; width: parent.width
                Repeater {
                    model: side.part?.lines ?? []
                    Rectangle {
                        id: line
                        required property var modelData
                        required property int index
                        readonly property string sign: modelData[0]
                        readonly property real own: side.age - .15 - index * .09
                        width: card.width; height: 21
                        color: sign === "+" ? Qt.alpha(win.plus, .10 * win.clamp(own * 4)) : sign === "-" ? Qt.alpha(win.hot, .12 * win.clamp(own * 4)) : "transparent"
                        opacity: win.clamp(own * 5)
                        Code { x: 14; anchors.verticalCenter: parent.verticalCenter; text: line.sign; color: line.sign === "+" ? win.plus : win.hot }
                        Code {
                            x: 34; anchors.verticalCenter: parent.verticalCenter; width: card.width - 44; elide: Text.ElideRight
                            textFormat: Text.StyledText; text: line.sign === "-" ? win.paint(line.modelData[1]).replace(/<\/?font[^>]*>/g, "") : win.paint(line.sign === "+" ? line.modelData[1].slice(0, Math.max(0, Math.round(line.own * 110))) : line.modelData[1])
                            color: line.sign === "+" ? "#d5f5e3" : line.sign === "-" ? Qt.alpha(win.hot, .75) : win.fg; opacity: line.sign === " " ? .55 : 1
                            Rectangle { visible: line.sign === "-"; anchors.verticalCenter: parent.verticalCenter; height: 1; color: win.hot; width: parent.contentWidth * win.clamp((line.own - .3) * 3) }
                        }
                    }
                }
            }
        }
        Words { x: 2; y: 396; text: win.finished ? "Everything that changed (click one)" : "What changed"; font { pixelSize: 13; weight: Font.DemiBold } opacity: .6 }
        Column {
            y: 420; width: parent.width; spacing: 7; visible: !win.finished
            Repeater {
                model: (win.feature?.titles ?? []).slice(0, 8)
                Row {
                    required property string modelData
                    required property int index
                    readonly property real own: win.clamp((side.age - .3 - index * .12) * 4)
                    opacity: win.piece ? 1 : own; spacing: 10; x: win.piece ? 0 : (1 - own) * 24
                    Rectangle { width: 7; height: 7; radius: 4; color: win.accent; anchors.verticalCenter: parent.verticalCenter }
                    Words { width: side.width - 20; text: parent.modelData; font.pixelSize: 14 }
                }
            }
        }
        ListView {
            id: everything
            onCountChanged: Qt.callLater(() => everything.contentY = everything.originY)       // start at the top
            highlightFollowsCurrentItem: false; currentIndex: -1
            y: 420; width: parent.width; height: 216; clip: true; visible: win.finished; spacing: 4; boundsBehavior: Flickable.StopAtBounds
            model: win.finished ? [...new Set(win.list.map(p => win.about[p.name]).filter(c => c && c.count))].sort((a, b) => b.count - a.count) : []
            delegate: Rectangle {
                required property var modelData
                width: side.width; height: 30; radius: 9; color: win.feature === modelData ? Qt.alpha(win.accent, .18) : Qt.alpha(win.fg, hov.containsMouse ? .1 : .04)
                Words { x: 12; width: 190; anchors.verticalCenter: parent.verticalCenter; text: modelData.names.join(" + "); font { pixelSize: 13; weight: Font.Medium } }
                Words { x: 210; width: parent.width - 330; anchors.verticalCenter: parent.verticalCenter; text: modelData.titles[0] ?? ""; font.pixelSize: 12; opacity: .55 }
                Words { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: modelData.count + " changes"; font.pixelSize: 12; color: win.accent }
                MouseArea { id: hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.show(modelData); win.picked = true } }
            }
        }
    }

    // The particles, on top of everything: code that leaves the card and becomes the logo
    Canvas {
        id: pic
        property var dots: null
        anchors.fill: parent
        function sample(c, w, h) {
            c.fillStyle = "#ffffff"; c.font = "350px 'FiraCode Nerd Font Propo'"; c.textAlign = "center"; c.textBaseline = "middle"; c.fillText("\uf303", 270, 275)
            const q = Screen.devicePixelRatio, W = Math.round(540 * q), d = c.getImageData(0, 0, W, Math.round(520 * q)).data, found = []      // read in real pixels, which are smaller on a scaled screen; c.clearRect(0, 0, w, h)
            for (let y = 0; y < 520; y += 6) for (let x = 0; x < 424; x += 6) if (d[(Math.round(y * q) * W + Math.round(x * q)) * 4 + 3] > 128) found.push({ x: x, y: y })
            found.sort((a, b) => b.y - a.y)
            found.forEach((p, i) => { p.share = i / found.length; p.a = Math.random() * 6.2832; p.r = 170 + Math.random() * 110; p.s = .1 + Math.random() * .3; p.late = Math.random() * .4
                p.card = Math.random() < .6; p.cx = 575 + Math.random() * 420; p.cy = 140 + Math.random() * 240 })
            dots = found
        }
        onPaint: {
            const c = getContext("2d"); c.reset(); if (!dots) sample(c, width, height)
            const t = win.t, mouse = pointer.hovered ? pointer.point.position : null, gone = win.finished ? t - win.end : -1, cx = 270, cy = 275, shine = win.finished ? gone * 600 - 100 : -999, L = win.letters || "01", live = win.feature !== null
            const g = c.createRadialGradient(cx, cy, 0, cx, cy, 270); g.addColorStop(0, win.rgba(win.accent, .04 + .16 * win.progress)); g.addColorStop(1, win.rgba(win.accent, 0)); c.fillStyle = g; c.fillRect(0, 0, 540, 545)
            c.font = "bold 13px 'FiraCode Nerd Font'"; c.textAlign = "center"; c.textBaseline = "middle"
            let flying = false
            for (let i = 0; i < dots.length; i++) {
                const p = dots[i]; p.of = Math.min(win.n - 1, Math.floor(p.share * win.n)); const raw = win.nothing ? win.clamp(gone / 1.3) : win.n ? win.put(p.of) : 0, k = win.ease((raw - p.late) / .6), a = p.a + t * p.s
                let sx = cx + Math.cos(a) * p.r * 1.05, sy = cy + Math.sin(a) * p.r * .9
                if (p.card && live && raw > 0) { const j = win.ease(raw * 6); sx = p.cx; sy = p.cy; if (k <= 0) { c.fillStyle = win.rgba(win.plus, j * .9); c.fillText(L[(i * 7) % L.length], sx, sy); continue } }
                const bend = Math.sin(k * 3.1416) * (p.card && live ? 90 : 40); let x = sx + (p.x - sx) * k + Math.sin(p.a) * bend * .5, y = sy + (p.y - sy) * k + Math.cos(p.a) * bend
                if (raw > 0 && raw < 1) flying = true
                if (k > 0 && k < 1) { c.fillStyle = win.rgba(Qt.tint(win.plus, win.rgba(win.accent, k)), .95); c.fillText(L[(i * 7) % L.length], x, y); continue }
                if (gone >= 0 && gone < 1.6) { const dx = p.x - cx, dy = p.y - cy, far = Math.hypot(dx, dy) || 1, wave = Math.exp(-Math.pow((far - gone * 260) / 26, 2)) * 16 * (1 - gone / 1.6); x += dx / far * wave; y += dy / far * wave }      // a ripple when it's done
                if (mouse) { const dx = x - mouse.x, dy = y - mouse.y, far = Math.hypot(dx, dy); if (far < 70 && far > 0) { const push = Math.pow(1 - far / 70, 2) * 34; x += dx / far * push; y += dy / far * push } }
                const near = Math.max(0, 1 - Math.abs(p.x + p.y * .5 - shine) / 60), z = k >= 1 ? 4.4 + near * 2.5 : 1.6 + (i % 5) * .5
                c.fillStyle = near > 0 ? win.rgba(Qt.tint(win.accent, Qt.rgba(1, 1, 1, near)), 1) : win.rgba(win.list[p.of]?.restart && k >= 1 ? win.hot : win.accent, win.failed ? .25 : k >= 1 ? .9 : .22 + .22 * Math.sin(t * 1.5 + i) ** 2)
                c.fillRect(x - z / 2, y - z / 2, z, z)
            }
            win.calm = !flying && gone > 2 || !win.puts.length || win.failed
        }
    }
    HoverHandler { id: pointer }
    }
}
