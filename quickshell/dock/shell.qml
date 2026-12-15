//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QPA_PLATFORMTHEME=

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

ShellRoot {
    id: root

    // Cyberdream palette (matching waybar/style.css and cheatsheet/shell.qml)
    readonly property color colSurface: "#99000000"
    readonly property color colTooltipBg: "#cc000000"
    readonly property color colMagenta: "#bd5eff"
    readonly property color colLavenderGlow: "#40d08fff"
    readonly property color colRed: "#ff6e5e"
    readonly property color colBrightRed: "#ff9a8f"
    readonly property color colText: "#ffe8e5"
    readonly property string fontFamily: "Inconsolata Nerd Font"

    readonly property int iconSize: 26
    readonly property int buttonPad: 3
    readonly property int buttonSize: iconSize + buttonPad * 2
    readonly property int buttonSpacing: 4
    readonly property int pillPadX: 10
    readonly property int pillPadY: 4
    readonly property int bottomMargin: 8
    readonly property int hotspotHeight: 6
    readonly property int tooltipAreaHeight: 36

    readonly property var ignoredClasses: ({
        "wofi": true,
        "org.quickshell": true,
        "quickshell": true,
    })
    readonly property var ignoredTitles: ({
        "quickshell-alt-tab": true,
        "quickshell-cheatsheet": true,
    })

    // Pinned app desktop IDs loaded from pinned.json
    property var pinnedIds: [
        "com.mitchellh.ghostty",
        "google-chrome",
        "firefox",
        "thunar",
        "nvim",
        "spotify-launcher",
        "com.onepassword.OnePassword",
        "hypr-cheatsheet",
    ]

    // Live Hyprland state per monitor
    property var emptyByMonitor: ({})
    property var workspaceByMonitor: ({})
    property string focusedMonitorName: ""

    // Manual override per monitor: 0 = auto, 1 = forced shown, -1 = forced hidden
    property var manualStateByMonitor: ({})

    // Raw cached responses from hyprctl
    property var rawMonitors: []
    property var rawClients: []

    FileView {
        id: pinnedFile
        path: Qt.resolvedUrl("pinned.json").toString().replace(/^file:\/\//, "")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (Array.isArray(parsed))
                    root.pinnedIds = parsed;
            } catch (e) {
                console.warn("dock: failed to parse pinned.json:", e);
            }
        }
    }

    function isIgnoredWindow(win) {
        if (!win || !win.mapped || win.hidden)
            return true;
        if (win.class && root.ignoredClasses[win.class])
            return true;
        if (win.title && root.ignoredTitles[win.title])
            return true;
        return false;
    }

    function recomputeEmptyState() {
        const occupiedWorkspaces = {};
        for (let i = 0; i < rawClients.length; i++) {
            const win = rawClients[i];
            if (isIgnoredWindow(win))
                continue;
            const wsId = win.workspace && win.workspace.id;
            if (wsId !== undefined && wsId !== null)
                occupiedWorkspaces[wsId] = true;
        }

        const nextEmpty = {};
        const nextWs = {};
        const nextManual = Object.assign({}, manualStateByMonitor);
        let manualChanged = false;
        let nextFocused = focusedMonitorName;

        for (let i = 0; i < rawMonitors.length; i++) {
            const mon = rawMonitors[i];
            if (!mon || !mon.name)
                continue;
            if (mon.focused)
                nextFocused = mon.name;

            const activeWsId = mon.activeWorkspace ? mon.activeWorkspace.id : null;
            const specialWsId = (mon.specialWorkspace && mon.specialWorkspace.id !== 0)
                ? mon.specialWorkspace.id
                : null;

            const activeOccupied = activeWsId !== null && !!occupiedWorkspaces[activeWsId];
            const specialOccupied = specialWsId !== null && !!occupiedWorkspaces[specialWsId];
            nextEmpty[mon.name] = !activeOccupied && !specialOccupied;

            const wsKey = `${activeWsId}:${specialWsId}`;
            if (workspaceByMonitor[mon.name] !== undefined && workspaceByMonitor[mon.name] !== wsKey) {
                if (nextManual[mon.name]) {
                    nextManual[mon.name] = 0;
                    manualChanged = true;
                }
            }
            nextWs[mon.name] = wsKey;
        }

        emptyByMonitor = nextEmpty;
        workspaceByMonitor = nextWs;
        focusedMonitorName = nextFocused;
        if (manualChanged)
            manualStateByMonitor = nextManual;
    }

    function setManualState(monitorName, state) {
        if (!monitorName)
            return;
        const next = Object.assign({}, manualStateByMonitor);
        next[monitorName] = state;
        manualStateByMonitor = next;
    }

    function targetMonitorName() {
        if (focusedMonitorName)
            return focusedMonitorName;
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            return Hyprland.focusedMonitor.name;
        return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }

    function isMonitorShown(monitorName) {
        const manual = manualStateByMonitor[monitorName] || 0;
        const empty = !!emptyByMonitor[monitorName];
        return manual === 1 || (empty && manual !== -1);
    }

    function resolveDesktopEntry(appId) {
        // Touch applications.values so QML re-evaluates when desktop entries finish loading
        DesktopEntries.applications.values;
        return DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId);
    }

    function resolveIconSource(entry) {
        const raw = `${entry?.icon ?? ""}`.trim();
        if (!raw)
            return Quickshell.iconPath("application-x-executable");
        if (raw.startsWith("/"))
            return "file://" + raw;
        const cleaned = raw.replace(/^image:\/\/icon\//, "").split("?")[0].trim();
        return cleaned.length > 0
            ? Quickshell.iconPath(cleaned, "application-x-executable")
            : Quickshell.iconPath("application-x-executable");
    }

    // Fetch Hyprland monitors + clients on relevant IPC events
    Process {
        id: monitorsProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (Array.isArray(parsed)) {
                        root.rawMonitors = parsed;
                        root.recomputeEmptyState();
                    }
                } catch (e) {}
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
                    if (Array.isArray(parsed)) {
                        root.rawClients = parsed;
                        root.recomputeEmptyState();
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: 25
        repeat: false
        onTriggered: {
            if (!monitorsProc.running)
                monitorsProc.running = true;
            if (!clientsProc.running)
                clientsProc.running = true;
        }
    }

    function scheduleRefresh() {
        refreshTimer.restart();
    }

    Component.onCompleted: scheduleRefresh()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = `${event?.name ?? ""}`;
            if (
                name === "workspace"
                || name === "workspacev2"
                || name === "activespecial"
                || name === "activespecialv2"
                || name === "openwindow"
                || name === "closewindow"
                || name === "movewindow"
                || name === "movewindowv2"
                || name === "focusedmon"
                || name === "focusedmonv2"
                || name === "monitoradded"
                || name === "monitoraddedv2"
                || name === "monitorremoved"
                || name === "monitorremovedv2"
                || name === "configreloaded"
            ) {
                root.scheduleRefresh();
            }
        }
    }

    IpcHandler {
        target: "dock"

        function toggle() {
            const mon = root.targetMonitorName();
            if (!mon)
                return;
            root.setManualState(mon, root.isMonitorShown(mon) ? -1 : 1);
        }

        function show() {
            const mon = root.targetMonitorName();
            if (mon)
                root.setManualState(mon, 1);
        }

        function hide() {
            const mon = root.targetMonitorName();
            if (mon)
                root.setManualState(mon, -1);
        }
    }

    // One dock overlay per connected monitor — automatically reconciles on hotplug / clamshell
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData

            readonly property string monitorName: modelData ? modelData.name : ""
            readonly property bool emptyWorkspace: !!root.emptyByMonitor[monitorName]
            readonly property int manualState: root.manualStateByMonitor[monitorName] || 0

            property bool hovered: false
            property string tooltipText: ""
            property real tooltipCenterX: 0

            readonly property bool dockShown:
                hovered || manualState === 1 || (emptyWorkspace && manualState !== -1)

            // Match the HUD's canvas scaling (2560x1600 fitted to screen, normalized to eDP-1's 0.625)
            readonly property real uiScale: {
                const sw = screen ? screen.width : 1600;
                const sh = screen ? screen.height : 1000;
                const hudScale = Math.min(sw / 2560, sh / 1600);
                return Math.max(0.75, hudScale / 0.625);
            }

            readonly property int iconSize: Math.round(root.iconSize * uiScale)
            readonly property int buttonPad: Math.round(root.buttonPad * uiScale)
            readonly property int buttonSize: iconSize + buttonPad * 2
            readonly property int buttonSpacing: Math.round(root.buttonSpacing * uiScale)
            readonly property int pillPadX: Math.round(root.pillPadX * uiScale)
            readonly property int pillPadY: Math.round(root.pillPadY * uiScale)
            readonly property int bottomMargin: Math.round(root.bottomMargin * uiScale)
            readonly property int tooltipAreaHeight: Math.round(root.tooltipAreaHeight * uiScale)
            readonly property int tooltipFontSize: Math.round(12 * uiScale)

            // Extra width padding so tooltips on edge icons aren't clipped
            readonly property int sidePadding: Math.round(80 * uiScale)
            readonly property int pillHeight: buttonSize + pillPadY * 2

            anchors {
                bottom: true
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-dock"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            implicitWidth: dockPill.width + sidePadding * 2
            implicitHeight: tooltipAreaHeight + pillHeight + bottomMargin

            // Only the active hitbox receives pointer events; everything else (including tooltip space) is click-through
            mask: Region {
                item: panel.dockShown ? dockHitbox : hotspotHitbox
            }

            Timer {
                id: hideTimer
                interval: 350
                repeat: false
                onTriggered: {
                    panel.hovered = false;
                    panel.tooltipText = "";
                }
            }

            function dismissAfterLaunch() {
                hideTimer.stop();
                panel.hovered = false;
                panel.tooltipText = "";
                if (panel.manualState === 1)
                    root.setManualState(panel.monitorName, 0);
            }

            // Single ancestor HoverHandler: because PanelWindow.mask restricts pointer input
            // to hotspotHitbox (hidden) or dockHitbox (shown), this stays continuously hovered
            // across all child MouseAreas and only drops when the pointer leaves the dock mask.
            Item {
                id: rootContainer
                anchors.fill: parent

                HoverHandler {
                    onHoveredChanged: {
                        if (hovered) {
                            hideTimer.stop();
                            panel.hovered = true;
                            if (panel.manualState === -1)
                                root.setManualState(panel.monitorName, 0);
                        } else {
                            hideTimer.restart();
                        }
                    }
                }

                // Thin invisible hotspot at the bottom edge when hidden
            Item {
                id: hotspotHitbox
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: dockPill.width
                height: root.hotspotHeight
            }

            // Full dock + bottom-gap hitbox when shown (so moving from edge to dock never loses hover)
            Item {
                id: dockHitbox
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: dockPill.width
                height: panel.pillHeight + panel.bottomMargin
            }

            // Tooltip floating above the hovered icon
            Rectangle {
                id: tooltipBox
                visible: opacity > 0.01
                opacity: (panel.dockShown && panel.tooltipText.length > 0) ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                }

                x: Math.max(4, Math.min(panel.width - width - 4, panel.tooltipCenterX - width / 2))
                y: dockPill.y - height - 6
                width: tooltipLabel.implicitWidth + 16
                height: tooltipLabel.implicitHeight + 8
                radius: 8
                color: root.colTooltipBg

                // Subtle neon glow text matching CSS text-shadow
                Text {
                    anchors.centerIn: parent
                    text: panel.tooltipText
                    font.family: root.fontFamily
                    font.pixelSize: panel.tooltipFontSize
                    font.weight: Font.Black
                    color: root.colRed
                    opacity: 0.75
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.7
                        blurMax: 16
                    }
                }

                Text {
                    id: tooltipLabel
                    anchors.centerIn: parent
                    text: panel.tooltipText
                    font.family: root.fontFamily
                    font.pixelSize: panel.tooltipFontSize
                    font.weight: Font.Black
                    color: root.colText
                }
            }

            // Main pill container
            Rectangle {
                id: dockPill
                anchors.horizontalCenter: parent.horizontalCenter
                y: panel.dockShown
                    ? (panel.height - height - panel.bottomMargin)
                    : (panel.height + 4)
                opacity: panel.dockShown ? 1.0 : 0.0

                Behavior on y {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                width: iconRow.implicitWidth + panel.pillPadX * 2
                height: panel.pillHeight
                radius: height / 2
                color: root.colSurface

                // True CSS-equivalent `box-shadow: 0px 0px 6px 3px alpha(#d08fff, 0.25) inset`
                Canvas {
                    id: insetShadow
                    anchors.fill: parent
                    antialiasing: true
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    function tracePill(ctx, x, y, w, h, r, ccw) {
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

                        const r = dockPill.radius;
                        const spread = 3 * panel.uiScale;
                        const offset = 2000;

                        ctx.save();
                        ctx.beginPath();
                        tracePill(ctx, 0, 0, width, height, r, false);
                        ctx.clip();

                        // Cast only the blurred shadow from an offscreen inverted-pill shape
                        ctx.shadowColor = "rgba(208, 143, 255, 0.25)";
                        ctx.shadowBlur = 9 * panel.uiScale;
                        ctx.shadowOffsetX = offset;
                        ctx.shadowOffsetY = 0;
                        ctx.fillStyle = "#d08fff";

                        ctx.beginPath();
                        // Outer bounding box (clockwise)
                        ctx.moveTo(-offset - 40, -40);
                        ctx.lineTo(-offset + width + 40, -40);
                        ctx.lineTo(-offset + width + 40, height + 40);
                        ctx.lineTo(-offset - 40, height + 40);
                        ctx.closePath();
                        // Inner cutout inset by spread (counter-clockwise)
                        tracePill(ctx, -offset + spread, spread, width - spread * 2, height - spread * 2, r - spread, true);
                        ctx.fill();

                        ctx.restore();
                    }
                }

                Row {
                    id: iconRow
                    anchors.centerIn: parent
                    spacing: panel.buttonSpacing

                    Repeater {
                        model: root.pinnedIds

                        delegate: Rectangle {
                            id: appBtn
                            required property string modelData
                            readonly property var entry: root.resolveDesktopEntry(modelData)
                            readonly property string displayName: entry ? entry.name : modelData
                            readonly property string iconSource: root.resolveIconSource(entry)

                            width: panel.buttonSize
                            height: panel.buttonSize
                            radius: Math.round(8 * panel.uiScale)
                            color: btnMouse.containsMouse ? root.colMagenta : "transparent"
                            scale: btnMouse.pressed ? 0.92 : (btnMouse.containsMouse ? 1.06 : 1.0)

                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                            }

                            Image {
                                anchors.centerIn: parent
                                width: panel.iconSize
                                height: panel.iconSize
                                sourceSize: Qt.size(panel.iconSize * 2, panel.iconSize * 2)
                                source: appBtn.iconSource
                                smooth: true
                                mipmap: true
                            }

                            MouseArea {
                                id: btnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onEntered: {
                                    panel.tooltipText = appBtn.displayName;
                                    panel.tooltipCenterX = appBtn.mapToItem(panel.contentItem, appBtn.width / 2, 0).x;
                                }
                                onExited: {
                                    if (panel.tooltipText === appBtn.displayName)
                                        panel.tooltipText = "";
                                }
                                onClicked: {
                                    if (appBtn.entry)
                                        appBtn.entry.execute();
                                    panel.dismissAfterLaunch();
                                }
                            }
                        }
                    }

                    // App launcher button (wofi)
                    Rectangle {
                        id: launcherBtn
                        width: panel.buttonSize
                        height: panel.buttonSize
                        radius: Math.round(8 * panel.uiScale)
                        color: launcherMouse.containsMouse ? root.colMagenta : "transparent"
                        scale: launcherMouse.pressed ? 0.92 : (launcherMouse.containsMouse ? 1.06 : 1.0)

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                        }

                        Image {
                            anchors.centerIn: parent
                            width: panel.iconSize
                            height: panel.iconSize
                            sourceSize: Qt.size(panel.iconSize * 2, panel.iconSize * 2)
                            source: "file:///usr/share/icons/Adwaita/symbolic/actions/view-app-grid-symbolic.svg"
                            smooth: true
                            mipmap: true

                            layer.enabled: true
                            layer.effect: MultiEffect {
                                brightness: 1.0
                                colorization: 1.0
                                colorizationColor: "#ffffff"
                            }
                        }

                        MouseArea {
                            id: launcherMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor

                            onEntered: {
                                panel.tooltipText = "Applications";
                                panel.tooltipCenterX = launcherBtn.mapToItem(panel.contentItem, launcherBtn.width / 2, 0).x;
                            }
                            onExited: {
                                if (panel.tooltipText === "Applications")
                                    panel.tooltipText = "";
                            }
                            onClicked: {
                                Quickshell.execDetached([
                                    "wofi",
                                    "--allow-images",
                                    "--normal-window",
                                    "--no-actions",
                                    "--show",
                                    "drun",
                                ]);
                                panel.dismissAfterLaunch();
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
