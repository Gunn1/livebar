import QtQuick
import QtQuick.Shapes

// A ring that fills up with value (0-100) and turns to the alarm color when it's nearly full.
Item {
    id: ring
    property real value: 0
    property string label
    property color color
    property color alarm
    property color track
    property color textColor
    property real size: 24
    property real shown: value
    Behavior on shown { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    readonly property color ink: value >= 85 ? alarm : color
    implicitWidth: size; implicitHeight: size

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"; strokeColor: ring.track; strokeWidth: ring.size / 9
            PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size * .43; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            fillColor: "transparent"; strokeColor: ring.ink; strokeWidth: ring.size / 9; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size * .43; radiusY: radiusX; startAngle: -90; sweepAngle: 3.6 * Math.max(1, ring.shown) }
        }
    }
    Text { anchors.centerIn: parent; text: ring.label; color: ring.textColor; font { family: "Fira Sans"; pixelSize: ring.size * .4; weight: Font.DemiBold } }
}
