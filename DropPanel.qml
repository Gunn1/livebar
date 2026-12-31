import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

// A panel that drops down from an icon on the bar. Whatever is put inside is stacked from top to bottom.
PanelWindow {
    id: drop
    required property var bar              // the bar's root: colors, run() and which panel is open
    property bool open: false
    property real at: 0                    // middle of the icon, from the screen's left edge
    property var barWindow: null
    default property alias content: body.data
    property bool unrolls: false           // opens by rolling down from the bar
    property real rolled: 1
    NumberAnimation { id: unroll; target: drop; property: "rolled"; from: .12; to: 1; duration: 520; easing.type: Easing.OutQuart }

    function toggle(window, x) {
        if (open) { open = false; return }
        if (bar.panel) bar.panel.open = false
        bar.panel = drop
        if (unrolls) unroll.restart()
        barWindow = window; screen = window.screen; at = x; open = true
    }

    anchors { top: true; left: true }
    margins { top: 50; left: Math.max(8, Math.min((screen?.width ?? 1920) - width - 8, at - width / 2)) }
    implicitWidth: 380; implicitHeight: body.height + 36
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "livebar-panel"
    color: "transparent"
    visible: open || card.opacity > 0
    // A click anywhere else closes it. The bar is let through so its icon can close it too.
    HyprlandFocusGrab { active: drop.open; windows: drop.barWindow ? [drop, drop.barWindow] : [drop]; onCleared: drop.open = false }

    Rectangle {
        id: card
        width: parent.width; height: parent.height * drop.rolled; radius: 19; clip: drop.rolled < 1
        color: Qt.alpha(drop.bar.bg, 1); border { width: 1; color: Qt.alpha(drop.bar.fg, .08) }
        opacity: drop.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        scale: drop.open ? 1 : .94; transformOrigin: Item.Top
        Behavior on scale { NumberAnimation { duration: 260; easing { type: Easing.OutBack; overshoot: 1.2 } } }
        transform: Translate { y: drop.open ? 0 : -8; Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
        focus: true
        Keys.onEscapePressed: drop.open = false
        Column { id: body; x: 18; y: 18; width: parent.width - 36; spacing: 12 }
    }
}
