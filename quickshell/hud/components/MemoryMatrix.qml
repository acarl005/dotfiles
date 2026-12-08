pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: matrix
    width: 240
    height: 86

    property real memTotal: 32.0
    property real memApp: 0.0
    property real memKern: 0.0
    property real memFileCache: 0.0
    property real memDirty: 0.0

    onMemTotalChanged: matCanvas.requestPaint()
    onMemAppChanged: matCanvas.requestPaint()
    onMemKernChanged: matCanvas.requestPaint()
    onMemFileCacheChanged: matCanvas.requestPaint()
    onMemDirtyChanged: matCanvas.requestPaint()

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        spacing: 13

        Repeater {
            model: [
                { lbl: "APP",   col: "#bd5eff", dotOp: 0.95, txtCol: "#ffe8e5", txtOp: 0.88 },
                { lbl: "KERN",  col: "#ff8833", dotOp: 0.95, txtCol: "#ffe8e5", txtOp: 0.88 },
                { lbl: "CACHE", col: "#ff5ea0", dotOp: 0.90, txtCol: "#ffe8e5", txtOp: 0.88 },
                { lbl: "DIRTY", col: "#5ef1ff", dotOp: 1.00, txtCol: "#ffe8e5", txtOp: 0.88 },
                { lbl: "FREE",  col: "#d08fff", dotOp: 0.30, txtCol: "#d08fff", txtOp: 0.55 }
            ]
            Row {
                id: legItem
                required property var modelData
                spacing: 4

                Rectangle {
                    width: 5
                    height: 5
                    radius: 2.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: legItem.modelData.col
                    opacity: legItem.modelData.dotOp
                }
                Text {
                    text: legItem.modelData.lbl
                    color: legItem.modelData.txtCol
                    opacity: legItem.modelData.txtOp
                    font.family: "Inconsolata Nerd Font"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.5
                }
            }
        }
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
            const totalDots = cols * rows;
            const total = Math.max(0.1, matrix.memTotal);

            let appDots = Math.round(Math.max(0, matrix.memApp) / total * totalDots);
            let kernDots = Math.round(Math.max(0, matrix.memKern) / total * totalDots);
            let cacheDots = Math.round(Math.max(0, matrix.memFileCache) / total * totalDots);
            let dirtyDots = Math.round(Math.max(0, matrix.memDirty) / total * totalDots);

            if (matrix.memApp >= 0.05 && appDots === 0) appDots = 1;
            if (matrix.memKern >= 0.05 && kernDots === 0) kernDots = 1;
            if (matrix.memFileCache >= 0.05 && cacheDots === 0) cacheDots = 1;
            if (matrix.memDirty >= 0.002 && dirtyDots === 0) dirtyDots = 1;

            let sum = appDots + kernDots + cacheDots + dirtyDots;
            if (sum > totalDots) {
                let over = sum - totalDots;
                const takeCache = Math.min(over, Math.max(0, cacheDots - (matrix.memFileCache >= 0.05 ? 1 : 0)));
                cacheDots -= takeCache; over -= takeCache;
                const takeKern = Math.min(over, Math.max(0, kernDots - (matrix.memKern >= 0.05 ? 1 : 0)));
                kernDots -= takeKern; over -= takeKern;
                const takeApp = Math.min(over, Math.max(0, appDots - (matrix.memApp >= 0.05 ? 1 : 0)));
                appDots -= takeApp; over -= takeApp;
                const takeDirty = Math.min(over, dirtyDots);
                dirtyDots -= takeDirty;
            }

            const appEnd = appDots;
            const kernEnd = appEnd + kernDots;
            const cacheEnd = kernEnd + cacheDots;
            const dirtyEnd = cacheEnd + dirtyDots;

            const topY = height - 9 - (rows - 1) * 10.5;

            for (let r = 0; r < rows; r++) {
                const dy = topY + r * 10.5;
                for (let c = 0; c < cols; c++) {
                    const idx = r * cols + c;
                    const dx = 6 + c * 9.9;

                    if (idx < appEnd) {
                        ctx.fillStyle = "#bd5eff";
                        ctx.globalAlpha = 0.95;
                    } else if (idx < kernEnd) {
                        ctx.fillStyle = "#ff8833";
                        ctx.globalAlpha = 0.95;
                    } else if (idx < cacheEnd) {
                        ctx.fillStyle = "#ff5ea0";
                        ctx.globalAlpha = 0.90;
                    } else if (idx < dirtyEnd) {
                        // Subtle cyan glow halo behind active dirty writeback dots
                        ctx.beginPath();
                        ctx.arc(dx, dy, 4.0, 0, Math.PI * 2);
                        ctx.fillStyle = "#5ef1ff";
                        ctx.globalAlpha = 0.25;
                        ctx.fill();

                        ctx.fillStyle = "#5ef1ff";
                        ctx.globalAlpha = 1.0;
                    } else {
                        ctx.fillStyle = "#d08fff";
                        ctx.globalAlpha = 0.13;
                    }

                    ctx.beginPath();
                    ctx.arc(dx, dy, 2.3, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
            ctx.globalAlpha = 1.0;
        }
    }
}
