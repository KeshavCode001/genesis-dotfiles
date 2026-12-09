import QtQuick

Canvas {
    property real progress: 0
    property color ink
    property real stroke: 7
    onProgressChanged: requestPaint()
    onInkChanged: requestPaint()
    onStrokeChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        const r = (Math.min(width, height) - stroke) / 2;
        if (r <= 0) return;
        ctx.lineWidth = stroke;
        ctx.lineCap = "round";
        ctx.strokeStyle = Qt.alpha(ink, 0.22);
        ctx.beginPath();
        ctx.arc(width / 2, height / 2, r, 0, 2 * Math.PI);
        ctx.stroke();
        if (progress > 0) {
            ctx.strokeStyle = ink;
            ctx.beginPath();
            ctx.arc(width / 2, height / 2, r, -Math.PI / 2,
                    -Math.PI / 2 + 2 * Math.PI * Math.min(1, progress));
            ctx.stroke();
        }
    }
}

