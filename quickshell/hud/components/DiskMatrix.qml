import QtQuick

Item {
    id: matrix
    width: 240
    height: 86

    property var ioHistory: []
    property real ioNow: 0.0

    onIoHistoryChanged: matCanvas.requestPaint()

    Text {
        x: 0
        y: 0
        text: "NVME I/O · " + matrix.ioNow.toFixed(0) + " MB/s"
        color: "#d08fff"
        opacity: 0.85
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 11
        font.weight: Font.Bold
    }

    Canvas {
        id: matCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            ctx.strokeStyle = "rgba(208, 143, 255, 0.30)";
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, height - 0.5);
            ctx.lineTo(width, height - 0.5);
            ctx.stroke();

            const cols = 24;
            const rows = 6;
            const hist = matrix.ioHistory;
            let peak = 20.0;
            for (let i = 0; i < hist.length; i++) peak = Math.max(peak, hist[i]);

            for (let c = 0; c < cols; c++) {
                const sample = c < hist.length ? (hist[c] || 0) : 0;
                const activeRows = sample > 0.2 ? Math.max(1, Math.round(Math.min(1, sample / peak) * rows)) : 0;
                const dx = 6 + c * 9.9;
                for (let r = 0; r < rows; r++) {
                    const dy = height - 9 - r * 10.5;
                    const isOn = r < activeRows;
                    ctx.beginPath();
                    ctx.arc(dx, dy, 2.3, 0, Math.PI * 2);
                    ctx.fillStyle = isOn ? (r >= rows - 2 ? "#ff6e5e" : "#bd5eff") : "#d08fff";
                    ctx.globalAlpha = isOn ? 0.95 : 0.13;
                    ctx.fill();
                }
            }
            ctx.globalAlpha = 1.0;
        }
    }
}
