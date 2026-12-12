import QtQuick
import QtQuick.Shapes

Shape {
    id: frame
    required property color accent
    required property color secondary
    property real radius: 8
    property real stroke: 2
    property real depth: 5
    property bool attached: false
    property bool bottomEdge: false
    readonly property real edge: Math.max(0, Math.min(stroke, width / 5, height / 5))
    readonly property real heel: edge > 0 ? Math.max(edge, Math.min(depth, width / 5, height / 5)) : 0
    preferredRendererType: Shape.CurveRenderer

    function outline(x, y, w, h, rounding) {
        const r = Math.max(0, Math.min(rounding, w / 2, h / 2));
        const top = attached && !bottomEdge ? 0 : r;
        const low = attached && bottomEdge ? 0 : r;
        return `M ${x + top} ${y} H ${x + w - top} q ${top} 0 ${top} ${top}
            V ${y + h - low} q 0 ${low} ${-low} ${low}
            H ${x + low} q ${-low} 0 ${-low} ${-low}
            V ${y + top} q 0 ${-top} ${top} ${-top} Z`;
    }

    readonly property real topInset: attached && !bottomEdge ? 0 : edge
    readonly property real bottomInset: attached && bottomEdge ? 0 : heel

    ShapePath {
        fillColor: "#11131d"
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        PathSvg {
            path: frame.edge > 0
                ? frame.outline(0, 0, frame.width, frame.height, frame.radius)
                    + frame.outline(frame.edge, frame.topInset,
                        frame.width - frame.edge - frame.heel,
                        frame.height - frame.topInset - frame.bottomInset, frame.radius - frame.edge)
                : ""
        }
    }

    ShapePath {
        fillColor: Qt.tint("#11131d", Qt.alpha(frame.accent, 0.24))
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        PathSvg {
            path: {
                const edge = frame.edge;
                if (!edge) return "";
                const right = Math.max(edge, frame.heel - edge);
                const low = frame.attached && frame.bottomEdge ? 0 : right;
                return frame.outline(0, 0, frame.width - right, frame.height - low, frame.radius)
                    + frame.outline(edge, frame.topInset, frame.width - right - 2 * edge,
                        frame.height - low - frame.topInset - (frame.attached && frame.bottomEdge ? 0 : edge),
                        frame.radius - edge);
            }
        }
    }
}
