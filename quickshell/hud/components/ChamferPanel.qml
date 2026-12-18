pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: panel
    width: 540
    height: 282

    property bool isLeft: true
    property real chamfer: 18

    Canvas {
        id: frameCanvas
        anchors.fill: parent
        antialiasing: true
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Threaded

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const w = width;
            const h = height;
            const c = panel.chamfer;
            const isL = panel.isLeft;

            // 45-degree chamfered polygon (mirrored for left vs right)
            ctx.beginPath();
            if (isL) {
                ctx.moveTo(0, 0);
                ctx.lineTo(w - c, 0);
                ctx.lineTo(w, c);
                ctx.lineTo(w, h);
                ctx.lineTo(c, h);
                ctx.lineTo(0, h - c);
            } else {
                ctx.moveTo(c, 0);
                ctx.lineTo(w, 0);
                ctx.lineTo(w, h - c);
                ctx.lineTo(w - c, h);
                ctx.lineTo(0, h);
                ctx.lineTo(0, c);
            }
            ctx.closePath();

            ctx.fillStyle = "rgba(0, 0, 0, 0.38)";
            ctx.fill();

            ctx.strokeStyle = "rgba(208, 143, 255, 0.22)";
            ctx.lineWidth = 1.0;
            ctx.stroke();

            function strokePts(pts, color, lw, alpha) {
                ctx.save();
                ctx.strokeStyle = color;
                ctx.lineWidth = lw;
                ctx.globalAlpha = alpha;
                ctx.beginPath();
                ctx.moveTo(pts[0][0], pts[0][1]);
                for (let i = 1; i < pts.length; i++) {
                    ctx.lineTo(pts[i][0], pts[i][1]);
                }
                ctx.stroke();
                ctx.restore();
            }

            if (isL) {
                // Coral outer top-left bracket
                strokePts([[24, 0.9], [0.9, 0.9], [0.9, 24]], "#ff6e5e", 1.8, 0.82);
                // Lavender chamfered inner top-right accent
                strokePts([[w - c - 14, 0.9], [w - c, 0.9], [w - 0.9, c], [w - 0.9, c + 14]], "#d08fff", 1.4, 0.55);
                // Lavender chamfered outer bottom-left accent
                strokePts([[0.9, h - c - 10], [0.9, h - c], [c, h - 0.9], [c + 14, h - 0.9]], "#d08fff", 1.3, 0.45);
            } else {
                // Coral outer top-right bracket
                strokePts([[w - 24, 0.9], [w - 0.9, 0.9], [w - 0.9, 24]], "#ff6e5e", 1.8, 0.82);
                // Lavender chamfered inner top-left accent
                strokePts([[c + 14, 0.9], [c, 0.9], [0.9, c], [0.9, c + 14]], "#d08fff", 1.4, 0.55);
                // Lavender chamfered outer bottom-right accent
                strokePts([[w - 0.9, h - c - 10], [w - 0.9, h - c], [w - c, h - 0.9], [w - c - 14, h - 0.9]], "#d08fff", 1.3, 0.45);
            }
        }
    }
}
