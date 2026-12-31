import QtQuick
import QtQuick.Shapes

// The big picture at the top of the update panel. play(): the picture drops in, lands, and sparks fly.
Item {
    id: hero
    property color color
    property string glyph
    property real sweep: 1                 // the ring drawing itself
    property real burst: 1                 // the sparks: 0 just landed, 1 gone
    function play() { show.restart() }
    width: 52; height: 52

    SequentialAnimation {
        id: show
        PropertyAction { target: hero; property: "burst"; value: 1 }
        PropertyAction { target: picture; property: "y"; value: -40 }
        PropertyAction { target: hero; property: "sweep"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: box; property: "scale"; from: .3; to: 1; duration: 450; easing { type: Easing.OutBack; overshoot: 2 } }
            NumberAnimation { target: hero; property: "sweep"; to: 1; duration: 750; easing.type: Easing.InOutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 260 }
                NumberAnimation { target: picture; property: "y"; to: (box.height - picture.height) / 2; duration: 600; easing { type: Easing.OutBounce; amplitude: 1.2 } }
            }
            SequentialAnimation {
                PauseAnimation { duration: 480 }                 // when it first touches down
                NumberAnimation { target: hero; property: "burst"; from: 0; to: 1; duration: 750; easing.type: Easing.OutCubic }
            }
        }
    }

    Repeater {
        model: 12
        Rectangle {
            required property int index
            readonly property real angle: index * Math.PI / 6
            readonly property real far: 20 + (index % 2 ? 30 : 20) * hero.burst
            visible: hero.burst < 1
            width: index % 2 ? 4 : 6; height: width; radius: width / 2; color: hero.color; opacity: 1 - hero.burst
            x: 26 + Math.cos(angle) * far - width / 2; y: 26 + Math.sin(angle) * far - height / 2
        }
    }
    Rectangle {
        id: box
        anchors.fill: parent; radius: 17; clip: true
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(hero.color, .34) }
            GradientStop { position: 1; color: Qt.alpha(hero.color, .12) }
        }
        Text { id: picture; anchors.horizontalCenter: parent.horizontalCenter; y: (box.height - height) / 2; text: hero.glyph; color: hero.color; font { family: "FiraCode Nerd Font Propo"; pixelSize: 23 } }
    }
    Shape {
        anchors.fill: parent; visible: hero.sweep < 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"; strokeColor: hero.color; strokeWidth: 3; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 26; centerY: 26; radiusX: 31; radiusY: 31; startAngle: -90 + 360 * hero.sweep; sweepAngle: 300 * Math.sin(Math.PI * hero.sweep) }
        }
    }
}
