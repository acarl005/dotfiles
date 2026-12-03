import QtQuick

Item {
    id: wave
    width: 240
    height: 86

    property var rxHistory: []
    property var txHistory: []
    property real rxNow: 0.0
    property real txNow: 0.0

    onRxHistoryChanged: waveCanvas.requestPaint()
    onTxHistoryChanged: waveCanvas.requestPaint()

    Text {
        x: 0
        y: 0
        text: " " + wave.rxNow.toFixed(1) + " MB/s"
        color: "#d08fff"
        opacity: 0.88
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 12
        font.weight: Font.Bold
    }

    Text {
        anchors.right: parent.right
        y: 0
        text: " " + wave.txNow.toFixed(1) + " MB/s"
        color: "#ff5ea0"
        opacity: 0.92
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 12
        font.weight: Font.Bold
    }

    Canvas {
        id: waveCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        function drawSmooth(ctx, pts, strokeCol, fillTop, lw) {
            if (pts.length < 2) return;
            ctx.save();
            ctx.beginPath();
            ctx.moveTo(pts[0][0], pts[0][1]);
            for (let i = 0; i < pts.length - 1; i++) {
                const p0 = pts[Math.max(0, i - 1)];
                const p1 = pts[i];
                const p2 = pts[i + 1];
                const p3 = pts[Math.min(pts.length - 1, i + 2)];
                const c1x = p1[0] + (p2[0] - p0[0]) / 6;
                const c1y = p1[1] + (p2[1] - p0[1]) / 6;
                const c2x = p2[0] - (p3[0] - p1[0]) / 6;
                const c2y = p2[1] - (p3[1] - p1[1]) / 6;
                ctx.bezierCurveTo(c1x, c1y, c2x, c2y, p2[0], p2[1]);
            }
            ctx.strokeStyle = strokeCol;
            ctx.lineWidth = lw;
            ctx.stroke();

            ctx.lineTo(pts[pts.length - 1][0], height);
            ctx.lineTo(pts[0][0], height);
            ctx.closePath();
            const grad = ctx.createLinearGradient(0, 18, 0, height);
            grad.addColorStop(0.0, fillTop);
            grad.addColorStop(1.0, "rgba(0,0,0,0)");
            ctx.fillStyle = grad;
            ctx.fill();
            ctx.restore();
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            ctx.strokeStyle = "rgba(208, 143, 255, 0.30)";
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, height - 0.5);
            ctx.lineTo(width, height - 0.5);
            ctx.stroke();

            const rx = wave.rxHistory;
            const tx = wave.txHistory;
            let peak = 1.0;
            for (let i = 0; i < rx.length; i++) peak = Math.max(peak, rx[i]);
            for (let i = 0; i < tx.length; i++) peak = Math.max(peak, tx[i]);

            const topPad = 20;
            const usableH = height - topPad - 2;

            function toPts(arr) {
                const n = arr.length;
                if (n < 2) return [];
                const out = [];
                for (let i = 0; i < n; i++) {
                    const x = (width * i) / (n - 1);
                    const norm = Math.max(0.02, Math.min(1.0, (arr[i] || 0) / peak));
                    const y = height - 2 - norm * usableH;
                    out.push([x, y]);
                }
                return out;
            }

            drawSmooth(ctx, toPts(rx), "#d08fff", "rgba(189, 94, 255, 0.26)", 2.0);
            drawSmooth(ctx, toPts(tx), "#ff5ea0", "rgba(255, 94, 160, 0.22)", 1.7);
        }
    }
}
