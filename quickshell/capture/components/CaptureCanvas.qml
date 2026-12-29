pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: canvas

    // Theme & state injected from shell.qml
    required property var rootState
    required property string monitorName
    required property var monitorData
    required property var visibleWindows
    required property real uiScale

    readonly property bool isActiveMonitor: rootState.activeMonitorName === monitorName
    readonly property string targetKind: rootState.targetKind
    readonly property bool isRecordMode: rootState.isRecordMode
    readonly property color frameColor: rootState.colMagenta

    // Region active on THIS monitor
    readonly property bool hasLocalRegion: rootState.hasRegion && rootState.regionMonitorName === monitorName
    readonly property real rx: rootState.regionX
    readonly property real ry: rootState.regionY
    readonly property real rw: rootState.regionW
    readonly property real rh: rootState.regionH

    // Highlighted window on THIS monitor (hovered takes priority; fallback to keyboard-selected window)
    readonly property var highlightedWindow: {
        if (targetKind !== "window")
            return null;
        const wins = visibleWindows || [];
        const hovered = rootState.hoveredWindowAddress;
        if (hovered && hovered.length > 0) {
            for (let i = 0; i < wins.length; ++i) {
                if (wins[i].address === hovered)
                    return wins[i];
            }
            return null;
        }
        const selected = rootState.selectedWindowAddress;
        if (selected && selected.length > 0) {
            for (let i = 0; i < wins.length; ++i) {
                if (wins[i].address === selected)
                    return wins[i];
            }
        }
        return null;
    }

    // Active cutout rectangle (used for 4-rect scrim)
    readonly property bool hasCutout: {
        if (targetKind === "screen")
            return isActiveMonitor;
        if (targetKind === "window")
            return highlightedWindow !== null;
        if (targetKind === "region")
            return hasLocalRegion && rw > 1 && rh > 1;
        return false;
    }

    readonly property real cutX: {
        if (targetKind === "screen")
            return 0;
        if (targetKind === "window" && highlightedWindow)
            return highlightedWindow.x;
        if (targetKind === "region" && hasLocalRegion)
            return rx;
        return 0;
    }
    readonly property real cutY: {
        if (targetKind === "screen")
            return 0;
        if (targetKind === "window" && highlightedWindow)
            return highlightedWindow.y;
        if (targetKind === "region" && hasLocalRegion)
            return ry;
        return 0;
    }
    readonly property real cutW: {
        if (targetKind === "screen")
            return width;
        if (targetKind === "window" && highlightedWindow)
            return highlightedWindow.w;
        if (targetKind === "region" && hasLocalRegion)
            return rw;
        return 0;
    }
    readonly property real cutH: {
        if (targetKind === "screen")
            return height;
        if (targetKind === "window" && highlightedWindow)
            return highlightedWindow.h;
        if (targetKind === "region" && hasLocalRegion)
            return rh;
        return 0;
    }

    readonly property color scrimColor: targetKind === "screen" ? "#72000000" : "#7a000000"

    // -------------------------------------------------------------------------
    // Scrim (uniform when no cutout, crisp 4-rect surround when cutout active)
    // -------------------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: canvas.scrimColor
        visible: !canvas.hasCutout
    }

    Rectangle {
        visible: canvas.hasCutout && canvas.cutY > 0
        x: 0
        y: 0
        width: canvas.width
        height: Math.max(0, canvas.cutY)
        color: canvas.scrimColor
    }
    Rectangle {
        visible: canvas.hasCutout && (canvas.cutY + canvas.cutH) < canvas.height
        x: 0
        y: canvas.cutY + canvas.cutH
        width: canvas.width
        height: Math.max(0, canvas.height - (canvas.cutY + canvas.cutH))
        color: canvas.scrimColor
    }
    Rectangle {
        visible: canvas.hasCutout && canvas.cutX > 0
        x: 0
        y: canvas.cutY
        width: Math.max(0, canvas.cutX)
        height: Math.max(0, canvas.cutH)
        color: canvas.scrimColor
    }
    Rectangle {
        visible: canvas.hasCutout && (canvas.cutX + canvas.cutW) < canvas.width
        x: canvas.cutX + canvas.cutW
        y: canvas.cutY
        width: Math.max(0, canvas.width - (canvas.cutX + canvas.cutW))
        height: Math.max(0, canvas.cutH)
        color: canvas.scrimColor
    }

    // -------------------------------------------------------------------------
    // Full-screen mode frame & badge
    // -------------------------------------------------------------------------
    Rectangle {
        visible: canvas.targetKind === "screen" && canvas.isActiveMonitor
        anchors.fill: parent
        color: "transparent"
        border.width: Math.max(1, Math.round(2 * canvas.uiScale))
        border.color: canvas.frameColor
    }

    InsetGlowSurface {
        visible: canvas.targetKind === "screen"
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(44 * canvas.uiScale)
        uiScale: canvas.uiScale
        width: screenBadgeRow.implicitWidth + Math.round(32 * canvas.uiScale)
        height: screenBadgeRow.implicitHeight + Math.round(16 * canvas.uiScale)
        radius: height / 2
        color: canvas.isActiveMonitor ? "#b3000000" : "#80000000"

        Column {
            id: screenBadgeRow
            anchors.centerIn: parent
            spacing: Math.round(2 * canvas.uiScale)

            GlowText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    const m = canvas.monitorData;
                    const res = m ? `${m.width}×${m.height}` : `${Math.round(canvas.width)}×${Math.round(canvas.height)}`;
                    return `󰍹  ${canvas.monitorName}  ·  ${res}`;
                }
                strong: canvas.isActiveMonitor
                font.family: canvas.rootState.fontFamily
                font.pixelSize: Math.round(14 * canvas.uiScale)
                font.weight: Font.Black
            }

            GlowText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: canvas.isActiveMonitor
                text: canvas.isRecordMode
                      ? "Click anywhere to record screen  ·  Enter"
                      : "Click anywhere to capture screen  ·  Enter"
                opacity: 0.8
                font.family: canvas.rootState.fontFamily
                font.pixelSize: Math.round(11 * canvas.uiScale)
            }
        }
    }

    // -------------------------------------------------------------------------
    // Window mode highlight frame & title pill
    // -------------------------------------------------------------------------
    Item {
        id: windowHighlight
        visible: canvas.targetKind === "window" && canvas.highlightedWindow !== null
        x: canvas.highlightedWindow ? canvas.highlightedWindow.x : 0
        y: canvas.highlightedWindow ? canvas.highlightedWindow.y : 0
        width: canvas.highlightedWindow ? canvas.highlightedWindow.w : 0
        height: canvas.highlightedWindow ? canvas.highlightedWindow.h : 0

        // Clean border matching Hyprland active window framing (no tinted fill)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 2
            border.color: canvas.frameColor
            radius: 4
        }

        // Window title & dimension pill
        InsetGlowSurface {
            id: windowPill
            uiScale: canvas.uiScale
            color: "#cc000000"
            readonly property real padX: Math.round(16 * canvas.uiScale)
            readonly property real padY: Math.round(7 * canvas.uiScale)
            width: Math.min(Math.max(160, parent.width - 16), windowPillCol.implicitWidth + padX * 2)
            height: windowPillCol.implicitHeight + padY * 2
            radius: height / 2

            x: Math.max(-windowHighlight.x + 8, Math.min(canvas.width - windowHighlight.x - width - 8, (parent.width - width) / 2))
            y: {
                const aboveY = -height - 10;
                if (windowHighlight.y + aboveY >= 12)
                    return aboveY;
                return Math.min(parent.height - height - 10, 12);
            }

            Column {
                id: windowPillCol
                anchors.centerIn: parent
                width: Math.min(implicitWidth, windowPill.width - windowPill.padX * 2)
                spacing: 2

                GlowText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    strong: true
                    text: {
                        const w = canvas.highlightedWindow;
                        if (!w)
                            return "";
                        const label = (w.title && w.title.length > 0) ? w.title : (w.windowClass || "Window");
                        return `${label}  ·  ${Math.round(w.globalW)}×${Math.round(w.globalH)}`;
                    }
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(13 * canvas.uiScale)
                    font.weight: Font.Black
                }

                GlowText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    opacity: 0.8
                    text: canvas.isRecordMode
                          ? "Click window to record  ·  Enter"
                          : "Click window to capture  ·  Enter"
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(11 * canvas.uiScale)
                }
            }
        }
    }

    // Window mode empty hint
    InsetGlowSurface {
        visible: canvas.targetKind === "window"
                 && canvas.isActiveMonitor
                 && canvas.highlightedWindow === null
                 && (!canvas.rootState.hoveredWindowAddress || canvas.rootState.hoveredWindowAddress.length === 0)
        anchors.centerIn: parent
        uiScale: canvas.uiScale
        color: "#b3000000"
        width: winEmptyLabel.implicitWidth + Math.round(30 * canvas.uiScale)
        height: winEmptyLabel.implicitHeight + Math.round(16 * canvas.uiScale)
        radius: height / 2

        GlowText {
            id: winEmptyLabel
            anchors.centerIn: parent
            strong: true
            text: (canvas.visibleWindows && canvas.visibleWindows.length > 0)
                  ? "  Hover and click a window to " + (canvas.isRecordMode ? "record" : "capture")
                  : "  No visible windows on this display"
            font.family: canvas.rootState.fontFamily
            font.pixelSize: Math.round(14 * canvas.uiScale)
            font.weight: Font.Black
        }
    }

    // -------------------------------------------------------------------------
    // Region mode selection frame, guides, handles & dimension badge
    // -------------------------------------------------------------------------
    Item {
        id: regionBox
        visible: canvas.targetKind === "region" && canvas.hasLocalRegion && canvas.rw > 1 && canvas.rh > 1
        x: canvas.rx
        y: canvas.ry
        width: canvas.rw
        height: canvas.rh

        // Rule-of-thirds faint guide lines while dragging/resizing
        Item {
            anchors.fill: parent
            visible: canvas.rootState.draggingRegion && regionBox.width > 60 && regionBox.height > 60
            opacity: 0.28

            Rectangle {
                x: Math.round(parent.width / 3)
                y: 0
                width: 1
                height: parent.height
                color: canvas.rootState.colText
            }
            Rectangle {
                x: Math.round(parent.width * 2 / 3)
                y: 0
                width: 1
                height: parent.height
                color: canvas.rootState.colText
            }
            Rectangle {
                x: 0
                y: Math.round(parent.height / 3)
                width: parent.width
                height: 1
                color: canvas.rootState.colText
            }
            Rectangle {
                x: 0
                y: Math.round(parent.height * 2 / 3)
                width: parent.width
                height: 1
                color: canvas.rootState.colText
            }
        }

        // Crisp border
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1.5
            border.color: canvas.frameColor
        }

        // Outer subtle contrast hairline
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            color: "transparent"
            border.width: 1
            border.color: "#55000000"
        }

        readonly property real knobSize: Math.round(9 * canvas.uiScale)
        readonly property real edgeBarLong: Math.round(20 * canvas.uiScale)
        readonly property real edgeBarThick: Math.round(3.5 * canvas.uiScale)

        // 4 corner handles
        Rectangle {
            x: -width / 2; y: -height / 2
            width: regionBox.knobSize; height: regionBox.knobSize; radius: width / 2
            color: canvas.rootState.colText; border.width: 1.5; border.color: canvas.frameColor
        }
        Rectangle {
            x: parent.width - width / 2; y: -height / 2
            width: regionBox.knobSize; height: regionBox.knobSize; radius: width / 2
            color: canvas.rootState.colText; border.width: 1.5; border.color: canvas.frameColor
        }
        Rectangle {
            x: -width / 2; y: parent.height - height / 2
            width: regionBox.knobSize; height: regionBox.knobSize; radius: width / 2
            color: canvas.rootState.colText; border.width: 1.5; border.color: canvas.frameColor
        }
        Rectangle {
            x: parent.width - width / 2; y: parent.height - height / 2
            width: regionBox.knobSize; height: regionBox.knobSize; radius: width / 2
            color: canvas.rootState.colText; border.width: 1.5; border.color: canvas.frameColor
        }

        // 4 edge midpoint handles
        Rectangle {
            visible: regionBox.width > 56
            anchors.horizontalCenter: parent.horizontalCenter; y: -height / 2
            width: regionBox.edgeBarLong; height: regionBox.edgeBarThick; radius: height / 2
            color: canvas.rootState.colText; border.width: 1; border.color: canvas.frameColor
        }
        Rectangle {
            visible: regionBox.width > 56
            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - height / 2
            width: regionBox.edgeBarLong; height: regionBox.edgeBarThick; radius: height / 2
            color: canvas.rootState.colText; border.width: 1; border.color: canvas.frameColor
        }
        Rectangle {
            visible: regionBox.height > 56
            x: -width / 2; anchors.verticalCenter: parent.verticalCenter
            width: regionBox.edgeBarThick; height: regionBox.edgeBarLong; radius: width / 2
            color: canvas.rootState.colText; border.width: 1; border.color: canvas.frameColor
        }
        Rectangle {
            visible: regionBox.height > 56
            x: parent.width - width / 2; anchors.verticalCenter: parent.verticalCenter
            width: regionBox.edgeBarThick; height: regionBox.edgeBarLong; radius: width / 2
            color: canvas.rootState.colText; border.width: 1; border.color: canvas.frameColor
        }

        // Live dimensions & quick hint pill
        InsetGlowSurface {
            id: dimBadge
            uiScale: canvas.uiScale
            color: "#cc000000"
            width: dimRow.implicitWidth + Math.round(20 * canvas.uiScale)
            height: dimRow.implicitHeight + Math.round(10 * canvas.uiScale)
            radius: height / 2

            x: Math.max(-regionBox.x + 8, Math.min(canvas.width - regionBox.x - width - 8, 0))
            y: {
                const above = -height - 8;
                if (regionBox.y + above >= 8)
                    return above;
                return 8;
            }

            Row {
                id: dimRow
                anchors.centerIn: parent
                spacing: Math.round(8 * canvas.uiScale)

                GlowText {
                    text: `${Math.round(regionBox.width)} × ${Math.round(regionBox.height)}`
                    strong: true
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(12 * canvas.uiScale)
                    font.weight: Font.Black
                }

                GlowText {
                    visible: !canvas.rootState.draggingRegion
                    opacity: 0.78
                    text: canvas.isRecordMode ? "·  Enter / 2×Click to record" : "·  Enter / 2×Click to capture"
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(11 * canvas.uiScale)
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Unified Pointer Interaction Surface
    // -------------------------------------------------------------------------
    MouseArea {
        id: interactionArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property string dragMode: ""
        property real anchorX: 0
        property real anchorY: 0
        property real initX: 0
        property real initY: 0
        property real initW: 0
        property real initH: 0
        property string hoverZone: "draw"

        function detectRegionZone(mx, my) {
            if (!canvas.hasLocalRegion || canvas.rw < 4 || canvas.rh < 4)
                return "draw";

            const x1 = canvas.rx;
            const y1 = canvas.ry;
            const x2 = canvas.rx + canvas.rw;
            const y2 = canvas.ry + canvas.rh;
            const edgeTol = Math.round(10 * canvas.uiScale);
            const cornerTol = Math.round(14 * canvas.uiScale);

            const nearL = Math.abs(mx - x1) <= cornerTol;
            const nearR = Math.abs(mx - x2) <= cornerTol;
            const nearT = Math.abs(my - y1) <= cornerTol;
            const nearB = Math.abs(my - y2) <= cornerTol;

            if (nearL && nearT) return "nw";
            if (nearR && nearT) return "ne";
            if (nearL && nearB) return "sw";
            if (nearR && nearB) return "se";

            const inX = mx >= x1 - edgeTol && mx <= x2 + edgeTol;
            const inY = my >= y1 - edgeTol && my <= y2 + edgeTol;

            if (inX && Math.abs(my - y1) <= edgeTol) return "n";
            if (inX && Math.abs(my - y2) <= edgeTol) return "s";
            if (inY && Math.abs(mx - x1) <= edgeTol) return "w";
            if (inY && Math.abs(mx - x2) <= edgeTol) return "e";

            if (mx > x1 && mx < x2 && my > y1 && my < y2)
                return "move";

            return "draw";
        }

        function updateHoveredWindow(mx, my) {
            const wins = canvas.visibleWindows || [];
            let hit = "";
            for (let i = 0; i < wins.length; ++i) {
                const w = wins[i];
                if (mx >= w.x && mx <= w.x + w.w && my >= w.y && my <= w.y + w.h) {
                    hit = w.address;
                    break;
                }
            }
            if (canvas.rootState.hoveredWindowAddress !== hit)
                canvas.rootState.hoveredWindowAddress = hit;
            if (hit.length > 0 && canvas.rootState.selectedWindowAddress !== hit)
                canvas.rootState.selectedWindowAddress = hit;
        }

        cursorShape: {
            if (canvas.targetKind === "screen" || canvas.targetKind === "window")
                return Qt.PointingHandCursor;
            const z = dragMode.length > 0 ? dragMode : hoverZone;
            switch (z) {
            case "nw":
            case "se":
                return Qt.SizeFDiagCursor;
            case "ne":
            case "sw":
                return Qt.SizeBDiagCursor;
            case "n":
            case "s":
                return Qt.SizeVerCursor;
            case "w":
            case "e":
                return Qt.SizeHorCursor;
            case "move":
                return Qt.SizeAllCursor;
            default:
                return Qt.CrossCursor;
            }
        }

        onPositionChanged: mouse => {
            if (canvas.rootState.activeMonitorName !== canvas.monitorName)
                canvas.rootState.activeMonitorName = canvas.monitorName;

            if (canvas.targetKind === "window") {
                updateHoveredWindow(mouse.x, mouse.y);
                return;
            }

            if (canvas.targetKind !== "region")
                return;

            if (dragMode.length === 0) {
                hoverZone = detectRegionZone(mouse.x, mouse.y);
                return;
            }

            const cx = Math.max(0, Math.min(canvas.width, mouse.x));
            const cy = Math.max(0, Math.min(canvas.height, mouse.y));

            if (dragMode === "draw") {
                const nx = Math.min(anchorX, cx);
                const ny = Math.min(anchorY, cy);
                const nw = Math.abs(cx - anchorX);
                const nh = Math.abs(cy - anchorY);
                canvas.rootState.setRegion(canvas.monitorName, nx, ny, nw, nh);
            } else if (dragMode === "move") {
                const dx = cx - anchorX;
                const dy = cy - anchorY;
                const nx = Math.max(0, Math.min(canvas.width - initW, initX + dx));
                const ny = Math.max(0, Math.min(canvas.height - initH, initY + dy));
                canvas.rootState.setRegion(canvas.monitorName, nx, ny, initW, initH);
            } else {
                let x1 = initX;
                let y1 = initY;
                let x2 = initX + initW;
                let y2 = initY + initH;

                if (dragMode.includes("w")) x1 = cx;
                if (dragMode.includes("e")) x2 = cx;
                if (dragMode.includes("n")) y1 = cy;
                if (dragMode.includes("s")) y2 = cy;

                const nx = Math.max(0, Math.min(x1, x2));
                const ny = Math.max(0, Math.min(y1, y2));
                const nw = Math.min(canvas.width - nx, Math.abs(x2 - x1));
                const nh = Math.min(canvas.height - ny, Math.abs(y2 - y1));
                canvas.rootState.setRegion(canvas.monitorName, nx, ny, nw, nh);
            }
        }

        onPressed: mouse => {
            canvas.rootState.optionsOpen = false;
            canvas.rootState.activeMonitorName = canvas.monitorName;

            if (mouse.button === Qt.RightButton) {
                if (canvas.targetKind === "region" && canvas.rootState.hasRegion) {
                    canvas.rootState.clearRegion();
                } else {
                    canvas.rootState.close();
                }
                return;
            }

            if (canvas.targetKind === "screen") {
                canvas.rootState.captureScreen(canvas.monitorName);
                return;
            }

            if (canvas.targetKind === "window") {
                updateHoveredWindow(mouse.x, mouse.y);
                const addr = canvas.rootState.hoveredWindowAddress;
                if (addr && addr.length > 0) {
                    canvas.rootState.captureWindow(addr);
                }
                return;
            }

            if (canvas.targetKind === "region") {
                const zone = detectRegionZone(mouse.x, mouse.y);
                dragMode = zone;
                anchorX = Math.max(0, Math.min(canvas.width, mouse.x));
                anchorY = Math.max(0, Math.min(canvas.height, mouse.y));
                initX = canvas.rx;
                initY = canvas.ry;
                initW = canvas.rw;
                initH = canvas.rh;
                canvas.rootState.draggingRegion = true;

                if (zone === "draw") {
                    canvas.rootState.setRegion(canvas.monitorName, anchorX, anchorY, 0, 0);
                }
            }
        }

        onReleased: mouse => {
            if (dragMode.length === 0)
                return;
            const finishedMode = dragMode;
            dragMode = "";
            canvas.rootState.draggingRegion = false;

            if (finishedMode === "draw" && (canvas.rw < 8 || canvas.rh < 8)) {
                canvas.rootState.clearRegion();
            }
            hoverZone = detectRegionZone(mouse.x, mouse.y);
        }

        onDoubleClicked: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            if (canvas.targetKind === "region" && canvas.hasLocalRegion && canvas.rw >= 8 && canvas.rh >= 8) {
                const zone = detectRegionZone(mouse.x, mouse.y);
                if (zone === "move") {
                    canvas.rootState.executeActiveCapture();
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Region mode initial hint & "Restore last region" pill (above MouseArea)
    // -------------------------------------------------------------------------
    Column {
        visible: canvas.targetKind === "region" && !canvas.rootState.hasRegion && canvas.isActiveMonitor
        anchors.centerIn: parent
        spacing: Math.round(10 * canvas.uiScale)

        InsetGlowSurface {
            anchors.horizontalCenter: parent.horizontalCenter
            uiScale: canvas.uiScale
            color: "#b3000000"
            width: dragHintText.implicitWidth + Math.round(30 * canvas.uiScale)
            height: dragHintText.implicitHeight + Math.round(16 * canvas.uiScale)
            radius: height / 2

            GlowText {
                id: dragHintText
                anchors.centerIn: parent
                strong: true
                text: canvas.isRecordMode
                      ? "󰒉  Drag anywhere to select recording region"
                      : "󰒉  Drag anywhere to select screenshot region"
                font.family: canvas.rootState.fontFamily
                font.pixelSize: Math.round(14 * canvas.uiScale)
                font.weight: Font.Black
            }
        }

        InsetGlowSurface {
            visible: canvas.rootState.hasLastRegion && canvas.rootState.lastRegionMonitorName === canvas.monitorName
            anchors.horizontalCenter: parent.horizontalCenter
            uiScale: canvas.uiScale
            width: restoreRow.implicitWidth + Math.round(24 * canvas.uiScale)
            height: restoreRow.implicitHeight + Math.round(12 * canvas.uiScale)
            radius: height / 2
            color: restoreMouse.containsMouse ? canvas.rootState.colMagenta : "#b3000000"

            Behavior on color {
                ColorAnimation { duration: 110 }
            }

            Row {
                id: restoreRow
                anchors.centerIn: parent
                spacing: Math.round(6 * canvas.uiScale)

                GlowText {
                    text: `↺  Restore last (${Math.round(canvas.rootState.lastRegionW)}×${Math.round(canvas.rootState.lastRegionH)})`
                    color: restoreMouse.containsMouse ? "#000000" : canvas.rootState.colText
                    glowEnabled: !restoreMouse.containsMouse
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(12 * canvas.uiScale)
                    font.weight: restoreMouse.containsMouse ? Font.Black : Font.Bold
                }

                GlowText {
                    text: "[R]"
                    color: restoreMouse.containsMouse ? "#99000000" : "#80ffe8e5"
                    glowEnabled: !restoreMouse.containsMouse
                    font.family: canvas.rootState.fontFamily
                    font.pixelSize: Math.round(11 * canvas.uiScale)
                }
            }

            MouseArea {
                id: restoreMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: canvas.rootState.restoreLastRegion()
            }
        }
    }
}
