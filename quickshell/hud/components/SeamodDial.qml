import QtQuick

Item {
    id: dial
    width: 244
    height: 244

    property string title: ""
    property string mainValue: "0%"
    property string subValue: ""
    // Array of { r: 94, pct: 0.5, color: "#bd5eff" | "gradient" }
    property var rings: []

    onRingsChanged: dialCanvas.requestPaint()

    Canvas {
        id: dialCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const cx = width / 2;
            const cy = height / 2;
            const startDeg = 135;
            const sweepDeg = 270;
            const outerR = (dial.rings.length > 0 ? dial.rings[0].r : 94) + 14;

            const halo = ctx.createRadialGradient(cx, cy, 8, cx, cy, outerR + 12);
            halo.addColorStop(0.0, "rgba(189, 94, 255, 0.11)");
            halo.addColorStop(0.65, "rgba(22, 15, 26, 0.22)");
            halo.addColorStop(1.0, "rgba(22, 15, 26, 0.0)");
            ctx.fillStyle = halo;
            ctx.beginPath();
            ctx.arc(cx, cy, outerR + 12, 0, Math.PI * 2);
            ctx.fill();

            const numTicks = 36;
            for (let i = 0; i <= numTicks; i++) {
                const rad = (startDeg + sweepDeg * i / numTicks) * Math.PI / 180;
                const major = (i % 6 === 0);
                const r1 = outerR - 4;
                const r2 = outerR + (major ? 5 : 0);
                ctx.beginPath();
                ctx.moveTo(cx + r1 * Math.cos(rad), cy + r1 * Math.sin(rad));
                ctx.lineTo(cx + r2 * Math.cos(rad), cy + r2 * Math.sin(rad));
                ctx.strokeStyle = "#ffffff";
                ctx.lineWidth = major ? 1.8 : 1.0;
                ctx.globalAlpha = major ? 0.7 : 0.5;
                ctx.stroke();
            }
            ctx.globalAlpha = 1.0;

            const accentGrad = ctx.createLinearGradient(cx - outerR, cy - outerR, cx + outerR, cy + outerR);
            accentGrad.addColorStop(0.0, "#bd5eff");
            accentGrad.addColorStop(0.65, "#d08fff");
            accentGrad.addColorStop(1.0, "#ff6e5e");

            for (let idx = 0; idx < dial.rings.length; idx++) {
                const ring = dial.rings[idx];
                const r = ring.r;
                const pct = Math.max(0.015, Math.min(1.0, ring.pct || 0));
                const sw = 7.0;
                const sRad = startDeg * Math.PI / 180;
                const fullEnd = (startDeg + sweepDeg) * Math.PI / 180;
                const valEnd = (startDeg + sweepDeg * pct) * Math.PI / 180;
                const strokeStyle = ring.color === "gradient" ? accentGrad : ring.color;

                ctx.save();
                ctx.beginPath();
                ctx.arc(cx, cy, r, sRad, fullEnd, false);
                ctx.strokeStyle = "rgba(208, 143, 255, 0.13)";
                ctx.lineWidth = sw;
                ctx.lineCap = "round";
                ctx.stroke();

                ctx.beginPath();
                ctx.arc(cx, cy, r, sRad, valEnd, false);
                ctx.strokeStyle = strokeStyle;
                ctx.lineWidth = sw + 5;
                ctx.globalAlpha = 0.22;
                ctx.lineCap = "round";
                ctx.stroke();

                ctx.beginPath();
                ctx.arc(cx, cy, r, sRad, valEnd, false);
                ctx.strokeStyle = strokeStyle;
                ctx.lineWidth = sw;
                ctx.globalAlpha = 1.0;
                ctx.lineCap = "round";
                ctx.stroke();

                const tx = cx + r * Math.cos(valEnd);
                const ty = cy + r * Math.sin(valEnd);
                ctx.beginPath();
                ctx.arc(tx, ty, sw * 0.40, 0, Math.PI * 2);
                ctx.fillStyle = "#ffe8e5";
                ctx.fill();
                ctx.restore();
            }
        }
    }

    GlowText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 - 24
        text: dial.mainValue
        color: "#ffe8e5"
        font.pixelSize: 30
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + 10
        text: dial.subValue
        color: "#d08fff"
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 1.2
    }

    GlowText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 24
        text: dial.title
        color: "#ffe8e5"
        font.pixelSize: 14
        font.letterSpacing: 2.6
    }
}
