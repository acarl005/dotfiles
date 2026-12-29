pragma ComponentBehavior: Bound

import QtQuick

// Translucent black surface with true CSS-equivalent
// `box-shadow: 0px 0px 6px 3px alpha(#d08fff, 0.25) inset` (matching dock/shell.qml & waybar/style.css)
Rectangle {
    id: surface

    property real uiScale: 1.0
    property real shadowSpread: 3.0
    property real shadowBlur: 9.0
    property string shadowColor: "rgba(208, 143, 255, 0.25)"

    color: "#99000000"
    radius: height / 2

    Canvas {
        id: insetShadow
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        Connections {
            target: surface
            function onRadiusChanged() { insetShadow.requestPaint(); }
            function onUiScaleChanged() { insetShadow.requestPaint(); }
        }

        function traceRoundedRect(ctx, x, y, w, h, r, ccw) {
            const rad = Math.max(0, Math.min(r, w / 2, h / 2));
            if (!ccw) {
                ctx.moveTo(x + rad, y);
                ctx.lineTo(x + w - rad, y);
                ctx.arcTo(x + w, y, x + w, y + rad, rad);
                ctx.lineTo(x + w, y + h - rad);
                ctx.arcTo(x + w, y + h, x + w - rad, y + h, rad);
                ctx.lineTo(x + rad, y + h);
                ctx.arcTo(x, y + h, x, y + h - rad, rad);
                ctx.lineTo(x, y + rad);
                ctx.arcTo(x, y, x + rad, y, rad);
            } else {
                ctx.moveTo(x + rad, y);
                ctx.arcTo(x, y, x, y + rad, rad);
                ctx.lineTo(x, y + h - rad);
                ctx.arcTo(x, y + h, x + rad, y + h, rad);
                ctx.lineTo(x + w - rad, y + h);
                ctx.arcTo(x + w, y + h, x + w, y + h - rad, rad);
                ctx.lineTo(x + w, y + rad);
                ctx.arcTo(x + w, y, x + w - rad, y, rad);
            }
            ctx.closePath();
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (width <= 0 || height <= 0)
                return;

            const r = Math.min(surface.radius, width / 2, height / 2);
            const spread = surface.shadowSpread * surface.uiScale;
            const offset = 2000;

            ctx.save();
            ctx.beginPath();
            traceRoundedRect(ctx, 0, 0, width, height, r, false);
            ctx.clip();

            ctx.shadowColor = surface.shadowColor;
            ctx.shadowBlur = surface.shadowBlur * surface.uiScale;
            ctx.shadowOffsetX = offset;
            ctx.shadowOffsetY = 0;
            ctx.fillStyle = "#d08fff";

            ctx.beginPath();
            ctx.moveTo(-offset - 40, -40);
            ctx.lineTo(-offset + width + 40, -40);
            ctx.lineTo(-offset + width + 40, height + 40);
            ctx.lineTo(-offset - 40, height + 40);
            ctx.closePath();
            traceRoundedRect(
                ctx,
                -offset + spread,
                spread,
                Math.max(1, width - spread * 2),
                Math.max(1, height - spread * 2),
                Math.max(0, r - spread),
                true
            );
            ctx.fill();

            ctx.restore();
        }
    }
}
