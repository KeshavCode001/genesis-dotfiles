import QtQuick
import QtQuick.Shapes

Shape {
    id: frame
    required property real cornerRadius
    readonly property real thin: Math.min(Theme.panelStroke, width / 4, height / 4)
    readonly property real thick: thin > 0
        ? Math.min(Math.max(thin * 2, Theme.presetShadow), width / 4, height / 4)
        : 0
    visible: Theme.themeType === "sekai" && thin > 0

    function roundedRect(x, y, w, h, radius) {
        const r = Math.max(0, Math.min(radius, w / 2, h / 2));
        if (r === 0) return `M ${x} ${y} h ${w} v ${h} h ${-w} Z`;
        return `M ${x + r} ${y} h ${w - 2 * r} q ${r} 0 ${r} ${r}
            v ${h - 2 * r} q 0 ${r} ${-r} ${r} h ${2 * r - w}
            q ${-r} 0 ${-r} ${-r} v ${2 * r - h} q 0 ${-r} ${r} ${-r} Z`;
    }

    ShapePath {
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillGradient: LinearGradient {
            x2: frame.width
            y2: frame.height
            GradientStop { position: 0.25; color: Theme.accent }
            GradientStop { position: 0.85; color: Theme.accent2 }
        }
        PathSvg {
            path: frame.visible ? frame.roundedRect(0, 0, frame.width, frame.height, frame.cornerRadius)
                + frame.roundedRect(frame.thin, frame.thin, frame.width - frame.thin - frame.thick,
                    frame.height - frame.thin - frame.thick, frame.cornerRadius - frame.thick) : ""
        }
    }
}
