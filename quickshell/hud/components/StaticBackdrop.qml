import QtQuick

Canvas {
    id: backdrop
    width: 2560
    height: 1600
    antialiasing: true
    renderTarget: Canvas.Image
    renderStrategy: Canvas.Threaded

    readonly property string colLavender: "#d08fff"
    readonly property string colCoral: "#ff6e5e"
    readonly property string colText: "#ffe8e5"
    readonly property string colSurface: "#160f1a"

    function strokePath(ctx, pts, style, lw, alpha) {
        ctx.save();
        ctx.strokeStyle = style;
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

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);

        // Reticle brackets & horizon ticks
        ctx.save();
        ctx.shadowColor = "rgba(208, 143, 255, 0.6)";
        ctx.shadowBlur = 5;
        strokePath(ctx, [[960,395],[855,395],[835,415],[835,500]], colLavender, 1.5, 0.46);
        strokePath(ctx, [[835,670],[835,755],[855,775],[960,775]], colLavender, 1.5, 0.46);
        strokePath(ctx, [[1600,395],[1705,395],[1725,415],[1725,500]], colLavender, 1.5, 0.46);
        strokePath(ctx, [[1725,670],[1725,755],[1705,775],[1600,775]], colLavender, 1.5, 0.46);
        strokePath(ctx, [[870,407],[847,407],[847,430]], colCoral, 1.9, 0.65);
        strokePath(ctx, [[1690,407],[1713,407],[1713,430]], colCoral, 1.9, 0.65);
        strokePath(ctx, [[870,763],[847,763],[847,740]], colCoral, 1.9, 0.65);
        strokePath(ctx, [[1690,763],[1713,763],[1713,740]], colCoral, 1.9, 0.65);
        strokePath(ctx, [[785,585],[830,585]], colCoral, 1.5, 0.52);
        strokePath(ctx, [[1730,585],[1775,585]], colCoral, 1.5, 0.52);
        ctx.restore();

        ctx.save();
        ctx.strokeStyle = "#ffffff";
        ctx.lineWidth = 1.1;
        ctx.globalAlpha = 0.8;
        ctx.setLineDash([4, 10]);
        ctx.beginPath();
        ctx.arc(1280, 585, 255, 215 * Math.PI / 180, 325 * Math.PI / 180, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(1280, 585, 255, 35 * Math.PI / 180, 145 * Math.PI / 180, false);
        ctx.stroke();
        ctx.restore();

        strokePath(ctx, [[1280, 840], [1280, 866]], "#ffffff", 1.1, 0.8);
        strokePath(ctx, [[1280, 330], [1280, 304]], "#ffffff", 1.1, 0.8);

        // Leader lines & wing deck rails
        const railLeft = ctx.createLinearGradient(48, 0, 855, 0);
        railLeft.addColorStop(0.0, "rgba(208, 143, 255, 0.08)");
        railLeft.addColorStop(0.35, "rgba(208, 143, 255, 0.45)");
        railLeft.addColorStop(1.0, "rgba(255, 110, 94, 0.65)");

        const railRight = ctx.createLinearGradient(1705, 0, 2512, 0);
        railRight.addColorStop(0.0, "rgba(255, 110, 94, 0.65)");
        railRight.addColorStop(0.65, "rgba(208, 143, 255, 0.45)");
        railRight.addColorStop(1.0, "rgba(208, 143, 255, 0.08)");

        ctx.save();
        ctx.shadowColor = "rgba(208, 143, 255, 0.55)";
        ctx.shadowBlur = 4;
        strokePath(ctx, [[855,775],[650,980],[650,1125],[70,1125],[48,1147]], railLeft, 1.6, 1.0);
        strokePath(ctx, [[835,730],[610,955],[430,955],[385,1000],[385,1125]], colLavender, 1.0, 0.25);
        strokePath(ctx, [[1705,775],[1910,980],[1910,1125],[2490,1125],[2512,1147]], railRight, 1.6, 1.0);
        strokePath(ctx, [[1725,730],[1950,955],[2130,955],[2175,1000],[2175,1125]], colLavender, 1.0, 0.25);
        strokePath(ctx, [[48,1532],[70,1554],[875,1554],[910,1519]], railLeft, 1.4, 0.70);
        strokePath(ctx, [[2512,1532],[2490,1554],[1685,1554],[1650,1519]], railRight, 1.4, 0.70);
        strokePath(ctx, [[960,775],[1030,845],[1140,845]], colLavender, 1.0, 0.22);
        strokePath(ctx, [[1600,775],[1530,845],[1420,845]], colLavender, 1.0, 0.22);
        strokePath(ctx, [[1065,916],[1105,916]], colLavender, 1.2, 0.38);
        strokePath(ctx, [[1455,916],[1495,916]], colLavender, 1.2, 0.38);
        ctx.restore();

        const nodes = [[855,775],[1705,775],[650,980],[1910,980],[650,1125],[1910,1125]];
        for (let i = 0; i < nodes.length; i++) {
            const nx = nodes[i][0], ny = nodes[i][1];
            ctx.save();
            ctx.beginPath();
            ctx.arc(nx, ny, 4.2, 0, Math.PI * 2);
            ctx.fillStyle = colSurface;
            ctx.fill();
            ctx.strokeStyle = colCoral;
            ctx.lineWidth = 1.7;
            ctx.globalAlpha = 0.9;
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(nx, ny, 1.7, 0, Math.PI * 2);
            ctx.fillStyle = colText;
            ctx.globalAlpha = 0.95;
            ctx.fill();
            ctx.restore();
        }
        // Center tick ruler & chevrons
        const baseY = 1368;
        const rulerY = 1384;
        strokePath(ctx, [[955, baseY + 2], [1605, baseY + 2]], colLavender, 1.2, 0.32);

        for (let ci = 0; ci < 3; ci++) {
            const oxL = 930 + ci * 11;
            strokePath(ctx, [[oxL, rulerY - 9], [oxL + 7, rulerY], [oxL, rulerY + 9]], colCoral, 2.0, 0.38 + ci * 0.25);
            const oxR = 1630 - ci * 11;
            strokePath(ctx, [[oxR, rulerY - 9], [oxR - 7, rulerY], [oxR, rulerY + 9]], colCoral, 2.0, 0.38 + ci * 0.25);
        }
        const rx1 = 985, rx2 = 1575, ticks = 40;
        for (let t = 0; t <= ticks; t++) {
            const tx = rx1 + (rx2 - rx1) * t / ticks;
            const major = (t % 8 === 0);
            const mid = (t % 4 === 0) && !major;
            const th = major ? 13 : (mid ? 8 : 4.5);
            strokePath(
                ctx,
                [[tx, rulerY - th / 2], [tx, rulerY + th / 2]],
                major ? colCoral : colLavender,
                major ? 1.6 : 1.0,
                major ? 0.85 : (mid ? 0.50 : 0.26)
            );
        }

        // Dock cradle
        ctx.save();
        ctx.shadowColor = "rgba(208, 143, 255, 0.55)";
        ctx.shadowBlur = 4;
        strokePath(ctx, [[920,1519],[948,1488],[1612,1488],[1640,1519]], colLavender, 1.6, 0.52);
        strokePath(ctx, [[1200,1488],[1360,1488]], colCoral, 2.5, 0.95);
        strokePath(ctx, [[936,1576],[920,1560],[920,1519]], colLavender, 1.3, 0.32);
        strokePath(ctx, [[1624,1576],[1640,1560],[1640,1519]], colLavender, 1.3, 0.32);
        ctx.restore();
    }
}
