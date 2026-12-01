import QtQuick

Item {
    id: ladder
    width: 190
    height: 670

    property bool isLeft: true
    property string title: ""
    property real value: 0.5
    property string valueText: "50%"
    property string subText: ""

    readonly property real yTop: 40
    readonly property real yBot: 650
    readonly property real barH: yBot - yTop
    readonly property real clamped: Math.max(0.0, Math.min(1.0, value))
    readonly property real valY: yBot - barH * clamped

    onValueChanged: ladderCanvas.requestPaint()

    Canvas {
        id: ladderCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const isL = ladder.isLeft;
            const railX = isL ? 18 : (width - 18);
            const yTop = ladder.yTop;
            const yBot = ladder.yBot;
            const h = ladder.barH;
            const pct = ladder.clamped;
            const valY = ladder.valY;

            const dx = isL ? 16 : -16;
            ctx.save();
            ctx.strokeStyle = "rgba(208, 143, 255, 0.32)";
            ctx.lineWidth = 1.3;
            ctx.beginPath();
            ctx.moveTo(railX + dx, yTop - 16);
            ctx.lineTo(railX, yTop - 4);
            ctx.lineTo(railX, yBot + 4);
            ctx.lineTo(railX + dx, yBot + 16);
            ctx.stroke();

            const grad = ctx.createLinearGradient(0, yBot, 0, yTop);
            grad.addColorStop(0.0, "#bd5eff");
            grad.addColorStop(0.6, "#d08fff");
            grad.addColorStop(0.92, "#ff6e5e");
            grad.addColorStop(1.0, "#ffe8e5");
            const barX = isL ? (railX + 4) : (railX - 8);
            ctx.fillStyle = grad;
            ctx.shadowColor = "rgba(255, 110, 94, 0.55)";
            ctx.shadowBlur = 6;
            ctx.beginPath();
            ctx.roundedRect(barX, valY, 4, Math.max(2, yBot - valY), 2, 2);
            ctx.fill();
            ctx.shadowBlur = 0;

            const numTicks = 40;
            for (let t = 0; t <= numTicks; t++) {
                const ty = yBot - h * (t / numTicks);
                const major = (t % 8 === 0);
                const mid = (t % 4 === 0) && !major;
                const tickLen = major ? 16 : (mid ? 10 : 5);
                const x1 = railX + (isL ? 10 : -10);
                const x2 = x1 + (isL ? tickLen : -tickLen);
                const active = (t / numTicks) <= pct + 0.001;
                ctx.strokeStyle = (major && active) ? "#ff6e5e" : "#d08fff";
                ctx.globalAlpha = (major && active) ? 0.85 : (major ? 0.48 : (active ? 0.42 : 0.18));
                ctx.lineWidth = major ? 1.6 : 1.0;
                ctx.beginPath();
                ctx.moveTo(x1, ty);
                ctx.lineTo(x2, ty);
                ctx.stroke();

                if (major) {
                    ctx.fillStyle = "#d08fff";
                    ctx.globalAlpha = active ? 0.65 : 0.32;
                    ctx.font = "bold 10px 'Inconsolata Nerd Font'";
                    ctx.textAlign = isL ? "left" : "right";
                    ctx.textBaseline = "middle";
                    ctx.fillText(String(Math.round(t * 2.5)), x2 + (isL ? 6 : -6), ty);
                }
            }

            const px = railX + (isL ? 32 : -32);
            ctx.globalAlpha = 1.0;
            ctx.fillStyle = "#ff6e5e";
            ctx.shadowColor = "rgba(255, 110, 94, 0.8)";
            ctx.shadowBlur = 6;
            ctx.beginPath();
            ctx.moveTo(px, valY);
            ctx.lineTo(px + (isL ? 8 : -8), valY - 5.5);
            ctx.lineTo(px + (isL ? 8 : -8), valY + 5.5);
            ctx.closePath();
            ctx.fill();
            ctx.restore();
        }
    }

    Text {
        x: ladder.isLeft ? 28 : (ladder.width - implicitWidth - 28)
        y: 6
        text: ladder.title
        color: "#d08fff"
        opacity: 0.82
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 2.2
    }

    GlowText {
        x: ladder.isLeft ? 64 : (ladder.width - implicitWidth - 64)
        y: ladder.valY - 10
        text: ladder.valueText
        color: "#ffe8e5"
        font.pixelSize: 16
    }

    Text {
        x: ladder.isLeft ? 64 : (ladder.width - implicitWidth - 64)
        y: ladder.valY + 10
        text: ladder.subText
        color: "#ff9a8f"
        opacity: 0.85
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 1.4
    }
}
