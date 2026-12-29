//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QPA_PLATFORMTHEME=

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "./components"

ShellRoot {
    id: root

    // Cyberdream palette (matching dock/shell.qml, cheatsheet/shell.qml, waybar/style.css)
    readonly property color colSurface: "#cc000000"
    readonly property color colMagenta: "#bd5eff"
    readonly property color colLavender: "#d08fff"
    readonly property color colRed: "#ff6e5e"
    readonly property color colBrightRed: "#ff9a8f"
    readonly property color colText: "#ffe8e5"
    readonly property color colSubtext: "#a89fb5"
    readonly property string fontFamily: "Inconsolata Nerd Font"

    readonly property string captureScriptPath: Qt.resolvedUrl("capture.sh").toString().replace(/^file:\/\//, "")

    readonly property var allModes: [
        "screenshot-screen",
        "screenshot-window",
        "screenshot-region",
        "record-screen",
        "record-window",
        "record-region"
    ]

    // Overlay & countdown visibility
    property bool isOpen: false
    property int countdownValue: 0
    property string countdownLabel: ""

    // Active mode (persists across invocations like macOS Cmd+Shift+5)
    property string mode: "screenshot-region"
    readonly property bool isRecordMode: mode.startsWith("record-")
    readonly property string targetKind: {
        if (mode.endsWith("-screen"))
            return "screen";
        if (mode.endsWith("-window"))
            return "window";
        return "region";
    }
    readonly property color accentColor: isRecordMode ? colRed : colMagenta
    readonly property color accentGlowColor: isRecordMode ? colBrightRed : colLavender

    // Options (persisted in memory across invocations)
    property int delaySeconds: 0
    property string audioMode: "none" // "none" | "system" | "mic"
    property bool includeCursor: false
    property bool copyToClipboard: true
    property bool optionsOpen: false

    // Monitor & window snapshots from hyprctl
    property var rawMonitors: []
    property var rawClients: []
    property var monitorsByName: ({})
    property var visibleWindowsByMonitor: ({})

    // Focus / hover tracking
    property string toolbarMonitorName: ""
    property string activeMonitorName: ""
    property string hoveredWindowAddress: ""
    property string selectedWindowAddress: ""

    // Region selection (in local logical pixels of regionMonitorName)
    property bool hasRegion: false
    property string regionMonitorName: ""
    property real regionX: 0
    property real regionY: 0
    property real regionW: 0
    property real regionH: 0
    property bool draggingRegion: false

    // Last used region (restorable with R or click)
    property bool hasLastRegion: false
    property string lastRegionMonitorName: ""
    property real lastRegionX: 0
    property real lastRegionY: 0
    property real lastRegionW: 0
    property real lastRegionH: 0

    // Pending capture execution payload
    property var pendingCapture: null
    property bool openPendingFetch: false
    property bool monitorsLoaded: false
    property bool clientsLoaded: false

    readonly property bool canExecuteNow: {
        if (targetKind === "screen")
            return activeMonitorName.length > 0;
        if (targetKind === "window") {
            const addr = (hoveredWindowAddress && hoveredWindowAddress.length > 0)
                         ? hoveredWindowAddress
                         : selectedWindowAddress;
            return addr && addr.length > 0;
        }
        return hasRegion && regionW >= 8 && regionH >= 8 && regionMonitorName.length > 0;
    }

    readonly property var ignoredWindowClasses: ({
        "wofi": true,
        "org.quickshell": true,
        "quickshell": true
    })

    function computeUiScale(screenObj) {
        const sw = screenObj ? screenObj.width : 1600;
        const sh = screenObj ? screenObj.height : 1000;
        const hudScale = Math.min(sw / 2560, sh / 1600);
        return Math.max(0.75, hudScale / 0.625);
    }

    function monitorLogicalSize(mon) {
        if (!mon || !mon.width || !mon.height)
            return { w: 1920, h: 1080 };
        const scale = (mon.scale && mon.scale > 0) ? mon.scale : 1.0;
        const rotated = mon.transform !== undefined && (mon.transform % 2 === 1);
        const w = (rotated ? mon.height : mon.width) / scale;
        const h = (rotated ? mon.width : mon.height) / scale;
        return { w: w, h: h };
    }

    function rebuildMonitorData() {
        const byName = {};
        const byId = {};
        let focusedName = "";

        for (let i = 0; i < rawMonitors.length; ++i) {
            const m = rawMonitors[i];
            if (!m || !m.name)
                continue;
            byName[m.name] = m;
            byId[m.id] = m;
            if (m.focused)
                focusedName = m.name;
        }

        if (!focusedName && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            focusedName = Hyprland.focusedMonitor.name;
        if (!focusedName && Quickshell.screens.length > 0)
            focusedName = Quickshell.screens[0].name;

        const winsByMon = {};
        for (const name in byName)
            winsByMon[name] = [];

        for (let i = 0; i < rawClients.length; ++i) {
            const w = rawClients[i];
            if (!w || !w.address || !w.mapped || w.hidden)
                continue;
            if (w.class && ignoredWindowClasses[w.class])
                continue;
            if (!w.at || !w.size || w.size[0] <= 0 || w.size[1] <= 0)
                continue;

            const mon = byId[w.monitor];
            if (!mon || !mon.name)
                continue;

            const wsId = w.workspace ? w.workspace.id : null;
            const activeWsId = mon.activeWorkspace ? mon.activeWorkspace.id : null;
            const specialWsId = (mon.specialWorkspace && mon.specialWorkspace.id !== 0)
                                ? mon.specialWorkspace.id
                                : null;

            const onSpecial = specialWsId !== null && wsId === specialWsId;
            const onActive = activeWsId !== null && wsId === activeWsId;
            if (!onSpecial && !onActive)
                continue;

            const monSize = monitorLogicalSize(mon);
            const monX = mon.x || 0;
            const monY = mon.y || 0;

            const gx1 = Math.max(monX, Math.round(w.at[0]));
            const gy1 = Math.max(monY, Math.round(w.at[1]));
            const gx2 = Math.min(monX + Math.floor(monSize.w), Math.round(w.at[0] + w.size[0]));
            const gy2 = Math.min(monY + Math.floor(monSize.h), Math.round(w.at[1] + w.size[1]));
            const gw = gx2 - gx1;
            const gh = gy2 - gy1;
            if (gw < 4 || gh < 4)
                continue;

            winsByMon[mon.name].push({
                address: w.address,
                title: w.title || "",
                windowClass: w.class || "",
                monitorName: mon.name,
                onSpecial: onSpecial,
                pinned: !!w.pinned,
                floating: !!w.floating,
                focusHistoryID: Number.isFinite(w.focusHistoryID) ? w.focusHistoryID : 999999,
                x: gx1 - monX,
                y: gy1 - monY,
                w: gw,
                h: gh,
                globalX: gx1,
                globalY: gy1,
                globalW: gw,
                globalH: gh
            });
        }

        // Sort each monitor's windows in front-to-back z-order for accurate hit-testing
        for (const name in winsByMon) {
            winsByMon[name].sort((a, b) => {
                if (a.onSpecial !== b.onSpecial)
                    return a.onSpecial ? -1 : 1;
                if (a.pinned !== b.pinned)
                    return a.pinned ? -1 : 1;
                if (a.floating !== b.floating)
                    return a.floating ? -1 : 1;
                return a.focusHistoryID - b.focusHistoryID;
            });
        }

        monitorsByName = byName;
        visibleWindowsByMonitor = winsByMon;

        if (!toolbarMonitorName || !byName[toolbarMonitorName])
            toolbarMonitorName = focusedName;
        if (!activeMonitorName || !byName[activeMonitorName])
            activeMonitorName = focusedName;

        // Pick default selected window on the focused monitor (most recently focused)
        const activeWins = winsByMon[focusedName] || [];
        if (activeWins.length > 0) {
            let best = activeWins[0];
            for (let i = 1; i < activeWins.length; ++i) {
                if (activeWins[i].focusHistoryID < best.focusHistoryID)
                    best = activeWins[i];
            }
            selectedWindowAddress = best.address;
        } else {
            selectedWindowAddress = "";
        }
    }

    function selectMode(newMode) {
        if (allModes.indexOf(newMode) < 0)
            return;
        mode = newMode;
        hoveredWindowAddress = "";
    }

    function cycleMode(delta) {
        const idx = allModes.indexOf(mode);
        const nextIdx = ((idx < 0 ? 0 : idx) + delta + allModes.length) % allModes.length;
        selectMode(allModes[nextIdx]);
    }

    function switchActionType(toRecord) {
        const prefix = toRecord ? "record-" : "screenshot-";
        selectMode(prefix + targetKind);
    }

    function setRegion(monName, x, y, w, h) {
        regionMonitorName = monName;
        regionX = x;
        regionY = y;
        regionW = w;
        regionH = h;
        hasRegion = true;
    }

    function clearRegion() {
        hasRegion = false;
        regionX = 0;
        regionY = 0;
        regionW = 0;
        regionH = 0;
    }

    function restoreLastRegion() {
        if (!hasLastRegion)
            return;
        setRegion(lastRegionMonitorName, lastRegionX, lastRegionY, lastRegionW, lastRegionH);
    }

    function nudgeRegion(dx, dy) {
        if (targetKind !== "region" || !hasRegion)
            return;
        const mon = monitorsByName[regionMonitorName];
        if (!mon)
            return;
        const monSize = monitorLogicalSize(mon);
        regionX = Math.max(0, Math.min(Math.floor(monSize.w) - regionW, regionX + dx));
        regionY = Math.max(0, Math.min(Math.floor(monSize.h) - regionH, regionY + dy));
    }

    function findWindowByAddress(addr) {
        if (!addr)
            return null;
        for (const monName in visibleWindowsByMonitor) {
            const list = visibleWindowsByMonitor[monName] || [];
            for (let i = 0; i < list.length; ++i) {
                if (list[i].address === addr)
                    return list[i];
            }
        }
        return null;
    }

    function buildClampedRegionGeometry() {
        const mon = monitorsByName[regionMonitorName];
        if (!mon)
            return "";
        const monSize = monitorLogicalSize(mon);
        const monX = mon.x || 0;
        const monY = mon.y || 0;
        const maxW = Math.floor(monSize.w);
        const maxH = Math.floor(monSize.h);

        const lx1 = Math.max(0, Math.min(maxW - 2, Math.round(regionX)));
        const ly1 = Math.max(0, Math.min(maxH - 2, Math.round(regionY)));
        const lx2 = Math.max(lx1 + 2, Math.min(maxW, Math.round(regionX + regionW)));
        const ly2 = Math.max(ly1 + 2, Math.min(maxH, Math.round(regionY + regionH)));

        const gx = monX + lx1;
        const gy = monY + ly1;
        const gw = lx2 - lx1;
        const gh = ly2 - ly1;
        return `${gx},${gy} ${gw}x${gh}`;
    }

    function scheduleCapturePayload(payload) {
        pendingCapture = payload;
        optionsOpen = false;
        draggingRegion = false;
        isOpen = false;

        if (payload.focusWindowAddress) {
            const addr = payload.focusWindowAddress;
            if (Hyprland.usingLua)
                Hyprland.dispatch(`hl.dsp.focus({ window = 'address:${addr}' })`);
            else
                Hyprland.dispatch(`focuswindow address:${addr}`);
        }

        if (delaySeconds > 0) {
            countdownValue = delaySeconds;
            countdownLabel = payload.action === "record" ? "Recording in" : "Capturing in";
            countdownTimer.restart();
        } else {
            executeTimer.restart();
        }
    }

    function captureScreen(monName) {
        const target = monName || activeMonitorName || toolbarMonitorName;
        if (!target)
            return;
        scheduleCapturePayload({
            action: isRecordMode ? "record" : "screenshot",
            output: target,
            geometry: "",
            focusWindowAddress: ""
        });
    }

    function captureWindow(addr) {
        const win = findWindowByAddress(addr);
        if (!win)
            return;
        const geom = `${win.globalX},${win.globalY} ${win.globalW}x${win.globalH}`;
        scheduleCapturePayload({
            action: isRecordMode ? "record" : "screenshot",
            output: "",
            geometry: geom,
            focusWindowAddress: win.address
        });
    }

    function captureRegion() {
        if (!hasRegion || regionW < 8 || regionH < 8)
            return;
        // Persist last region for quick restore next time
        hasLastRegion = true;
        lastRegionMonitorName = regionMonitorName;
        lastRegionX = regionX;
        lastRegionY = regionY;
        lastRegionW = regionW;
        lastRegionH = regionH;

        const geom = buildClampedRegionGeometry();
        if (!geom)
            return;
        scheduleCapturePayload({
            action: isRecordMode ? "record" : "screenshot",
            output: "",
            geometry: geom,
            focusWindowAddress: ""
        });
    }

    function executeActiveCapture() {
        if (targetKind === "screen") {
            captureScreen(activeMonitorName);
        } else if (targetKind === "window") {
            const addr = (hoveredWindowAddress && hoveredWindowAddress.length > 0)
                         ? hoveredWindowAddress
                         : selectedWindowAddress;
            if (addr)
                captureWindow(addr);
        } else if (targetKind === "region") {
            captureRegion();
        }
    }

    function runPendingCapture() {
        const payload = pendingCapture;
        pendingCapture = null;
        if (!payload)
            return;

        const cmd = [captureScriptPath, payload.action];
        if (payload.geometry && payload.geometry.length > 0) {
            cmd.push("--geometry", payload.geometry);
        } else if (payload.output && payload.output.length > 0) {
            cmd.push("--output", payload.output);
        }

        if (payload.action === "screenshot") {
            if (includeCursor)
                cmd.push("--cursor");
            if (!copyToClipboard)
                cmd.push("--no-copy");
        } else if (payload.action === "record") {
            cmd.push("--audio", audioMode);
        }

        Quickshell.execDetached(cmd);
    }

    function open() {
        if (countdownValue > 0) {
            cancelCountdown();
            return;
        }
        optionsOpen = false;
        draggingRegion = false;
        hoveredWindowAddress = "";
        clearRegion();
        toolbarMonitorName = "";
        activeMonitorName = "";
        openPendingFetch = true;
        monitorsLoaded = false;
        clientsLoaded = false;
        if (!monitorsProc.running)
            monitorsProc.running = true;
        if (!clientsProc.running)
            clientsProc.running = true;
    }

    function finishOpenIfReady() {
        if (!openPendingFetch || !monitorsLoaded || !clientsLoaded)
            return;
        openPendingFetch = false;
        rebuildMonitorData();
        isOpen = true;
    }

    function close() {
        openPendingFetch = false;
        optionsOpen = false;
        draggingRegion = false;
        hoveredWindowAddress = "";
        isOpen = false;
    }

    function cancelCountdown() {
        countdownTimer.stop();
        executeTimer.stop();
        countdownValue = 0;
        pendingCapture = null;
    }

    function toggle() {
        if (countdownValue > 0) {
            cancelCountdown();
            return;
        }
        if (isOpen) {
            close();
            return;
        }
        // Check if wf-recorder is currently recording: if so, stop it cleanly!
        if (!checkRecordingProc.running)
            checkRecordingProc.running = true;
    }

    function handleKeyPress(event) {
        if (event.key === Qt.Key_Escape) {
            if (optionsOpen)
                optionsOpen = false;
            else
                close();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (canExecuteNow)
                executeActiveCapture();
            event.accepted = true;
            return;
        }

        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
            optionsOpen = false;
            selectMode(allModes[event.key - Qt.Key_1]);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_S) {
            switchActionType(false);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_V) {
            switchActionType(true);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_O) {
            optionsOpen = !optionsOpen;
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_R && targetKind === "region" && hasLastRegion) {
            restoreLastRegion();
            event.accepted = true;
            return;
        }

        if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) && targetKind === "region") {
            clearRegion();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Tab) {
            cycleMode((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Backtab) {
            cycleMode(-1);
            event.accepted = true;
            return;
        }

        // Arrow keys nudge an active selection box, or switch modes otherwise
        const step = (event.modifiers & Qt.ShiftModifier) ? 10 : 1;
        if (targetKind === "region" && hasRegion) {
            if (event.key === Qt.Key_Left) {
                nudgeRegion(-step, 0);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right) {
                nudgeRegion(step, 0);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Up) {
                nudgeRegion(0, -step);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Down) {
                nudgeRegion(0, step);
                event.accepted = true;
                return;
            }
        } else {
            if (event.key === Qt.Key_Left) {
                cycleMode(-1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right) {
                cycleMode(1);
                event.accepted = true;
                return;
            }
        }
    }

    Connections {
        target: Quickshell
        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup();
        }
    }

    // Check if wf-recorder is running before opening overlay
    Process {
        id: checkRecordingProc
        command: ["pidof", "wf-recorder"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                Quickshell.execDetached([root.captureScriptPath, "stop"]);
            } else {
                root.open();
            }
        }
    }

    Process {
        id: monitorsProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (Array.isArray(parsed))
                        root.rawMonitors = parsed;
                } catch (e) {
                    console.warn("capture: failed to parse monitors:", e);
                }
                root.monitorsLoaded = true;
                root.finishOpenIfReady();
            }
        }
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (Array.isArray(parsed))
                        root.rawClients = parsed;
                } catch (e) {
                    console.warn("capture: failed to parse clients:", e);
                }
                root.clientsLoaded = true;
                root.finishOpenIfReady();
            }
        }
    }

    // Brief settle delay after overlay hides so zero overlay pixels enter grim / wf-recorder
    Timer {
        id: executeTimer
        interval: 180
        repeat: false
        onTriggered: root.runPendingCapture()
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.countdownValue > 1) {
                root.countdownValue -= 1;
            } else {
                countdownTimer.stop();
                root.countdownValue = 0;
                executeTimer.restart();
            }
        }
    }

    IpcHandler {
        target: "capture"

        function toggle() {
            root.toggle();
        }

        function open() {
            root.open();
        }

        function close() {
            root.close();
        }

        function stop() {
            Quickshell.execDetached([root.captureScriptPath, "stop"]);
        }

        function setMode(modeName: string) {
            root.selectMode(modeName);
        }
    }

    // -------------------------------------------------------------------------
    // Fullscreen Overlay Across Every Connected Monitor (only mounted when open)
    // -------------------------------------------------------------------------
    Variants {
        id: overlayVariants
        model: root.isOpen ? Quickshell.screens : []

        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData

            readonly property string monitorName: modelData ? modelData.name : ""
            readonly property var monitorData: root.monitorsByName[monitorName] || null
            readonly property var visibleWindows: root.visibleWindowsByMonitor[monitorName] || []
            readonly property bool isToolbarMonitor: monitorName === root.toolbarMonitorName
            readonly property real uiScale: root.computeUiScale(screen)

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture"
            WlrLayershell.keyboardFocus: isToolbarMonitor ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Item {
                id: keyCatcher
                anchors.fill: parent
                focus: panel.isToolbarMonitor
                Component.onCompleted: {
                    if (panel.isToolbarMonitor)
                        forceActiveFocus();
                }
                Keys.onPressed: event => root.handleKeyPress(event)

                // Interactive Screen / Window / Region overlay canvas
                CaptureCanvas {
                    anchors.fill: parent
                    rootState: root
                    monitorName: panel.monitorName
                    monitorData: panel.monitorData
                    visibleWindows: panel.visibleWindows
                    uiScale: panel.uiScale
                }

                // macOS Cmd+Shift+5 floating control bar (anchored on the invoking monitor)
                CaptureToolbar {
                    visible: panel.isToolbarMonitor
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(28 * panel.uiScale)
                    anchors.horizontalCenter: parent.horizontalCenter
                    rootState: root
                    uiScale: panel.uiScale
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Sleek Countdown Pill (only mounted during timer countdown)
    // -------------------------------------------------------------------------
    LazyLoader {
        id: countdownLoader
        active: root.countdownValue > 0

        PanelWindow {
            id: countdownPanel
            screen: {
                for (let i = 0; i < Quickshell.screens.length; ++i) {
                    if (Quickshell.screens[i].name === root.toolbarMonitorName)
                        return Quickshell.screens[i];
                }
                return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
            }
            readonly property real uiScale: root.computeUiScale(screen)

            anchors {
                bottom: true
            }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture-countdown"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            implicitWidth: countdownPill.implicitWidth + Math.round(24 * uiScale)
            implicitHeight: countdownPill.implicitHeight + Math.round(40 * uiScale)

            Item {
                anchors.fill: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onEscapePressed: root.cancelCountdown()

                InsetGlowSurface {
                    id: countdownPill
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(28 * countdownPanel.uiScale)
                    uiScale: countdownPanel.uiScale

                    implicitWidth: countdownRow.implicitWidth + Math.round(34 * countdownPanel.uiScale)
                    implicitHeight: countdownRow.implicitHeight + Math.round(18 * countdownPanel.uiScale)
                    width: implicitWidth
                    height: implicitHeight
                    radius: height / 2

                    Row {
                        id: countdownRow
                        anchors.centerIn: parent
                        spacing: Math.round(12 * countdownPanel.uiScale)

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.countdownLabel
                            strong: true
                            font.family: root.fontFamily
                            font.pixelSize: Math.round(14 * countdownPanel.uiScale)
                            font.weight: Font.Bold
                        }

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: `${root.countdownValue}`
                            strong: true
                            font.family: root.fontFamily
                            font.pixelSize: Math.round(22 * countdownPanel.uiScale)
                            font.weight: Font.Black
                        }

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "·  Esc to cancel"
                            opacity: 0.75
                            font.family: root.fontFamily
                            font.pixelSize: Math.round(12 * countdownPanel.uiScale)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cancelCountdown()
                    }
                }
            }
        }
    }
}
