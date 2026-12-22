//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QPA_PLATFORMTHEME=
//@ pragma Env __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json
//@ pragma Env VK_DRIVER_FILES=/usr/share/vulkan/icd.d/intel_icd.json

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "./components"

ShellRoot {
    id: root

    property string hostname: "zephy"
    property string osName: "LINUX"
    property string kernel: "linux"
    property int uptimeSecs: 0
    property real cpuTotal: 0
    property real cpuGhz: 0
    property real cpuTemp: 0
    property var cpuCores: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    property real memTotal: 32
    property real memUsed: 0
    property real memCache: 0
    property real memApp: 0
    property real memKern: 0
    property real memFileCache: 0
    property real memDirty: 0
    property real swapTotal: 32
    property real swapUsed: 0
    property var topProcs: []

    property int cpuFan: 0
    property int gpuFan: 0
    property real nvmeTemp: 0
    property real powerW: 0
    property int batPct: 100
    property string batStatus: "Discharging"
    property string dgpuStatus: "suspended"
    property string dgpuState: "D3cold"
    property int dgpuUtil: 0
    property int dgpuActiveSecs: 0
    property int dgpuSuspendedSecs: 0

    property real rxMbs: 0
    property real txMbs: 0
    property var rxHistory: [0,0,0,0,0,0,0,0,0,0,0,0,0]
    property var txHistory: [0,0,0,0,0,0,0,0,0,0,0,0,0]

    property real diskRoot: 0
    property real diskHome: 0
    property real diskTb: 1.0
    property real diskIo: 0
    property var ioHistory: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    property bool weatherReady: false
    property int wTemp: 0
    property int wFeels: 0
    property int wHum: 0
    property int wWindKt: 0
    property string wWindDir: "N"
    property int wCode: 0
    property int wIsDay: 1
    property int wH3: 0
    property int wH3Code: 0
    property int wH3Day: 1
    property int wH6: 0
    property int wH6Code: 0
    property int wH6Day: 1
    property int wH9: 0
    property int wH9Code: 0
    property int wH9Day: 1

    property var cavaBars: []
    property bool cavaActive: false

    property bool updatesReady: false
    property bool updatesError: false
    property int updatesTotal: 0
    property int updatesInstalled: 0
    property int updatesExplicit: 0
    property int updatesAur: 0
    property string updatesLastUpgrade: ""
    property string updatesCheckedAt: ""
    property var updatesItems: []

    property bool kernelLogReady: false
    property int kernelLogWarn: 0
    property int kernelLogErr: 0
    property string kernelBootId: ""
    property var kernelLogItems: []

    readonly property bool desktopCovered: {
        const ws = Hyprland.focusedWorkspace;
        return ws ? Boolean(ws.hasFullscreen) : false;
    }

    readonly property bool cavaPaused: desktopCovered || volumeMuted

    onDesktopCoveredChanged: {
        if (telemetryProc.running) {
            telemetryProc.write(desktopCovered ? "pause\n" : "resume\n");
        }
        if (!desktopCovered && !kernelLogProc.running) {
            kernelLogProc.running = true;
        }
    }

    onCavaPausedChanged: syncCavaProcess()

    readonly property var defaultAudioSink: Pipewire.defaultAudioSink
    onDefaultAudioSinkChanged: {
        if (defaultAudioSink && !cavaPaused && !cavaProc.running) {
            cavaRestartTimer.retryMs = 1000;
            syncCavaProcess();
        }
    }

    function syncCavaProcess() {
        if (cavaPaused) {
            cavaRestartTimer.stop();
            cavaProc.running = false;
            cavaActive = false;
            cavaBars = [];
        } else if (!cavaProc.running) {
            cavaRestartTimer.stop();
            cavaProc.running = true;
        }
    }

    Component.onCompleted: syncCavaProcess()

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }
    readonly property real volumeVal: {
        const sink = Pipewire.defaultAudioSink;
        if (!sink || !sink.audio) return 0.5;
        return sink.audio.muted ? 0.0 : Math.max(0, Math.min(1.0, sink.audio.volume));
    }
    readonly property bool volumeMuted: {
        const sink = Pipewire.defaultAudioSink;
        return sink && sink.audio ? Boolean(sink.audio.muted) : false;
    }

    function formatUptime(secs) {
        const d = Math.floor(secs / 86400);
        const h = Math.floor((secs % 86400) / 3600);
        const m = Math.floor((secs % 3600) / 60);
        return d > 0 ? (d + "d " + h + "h " + m + "m") : (h + "h " + m + "m");
    }

    function weatherIcon(code, isDay) {
        if (code === 0) return isDay ? "󰖙" : "󰖔";
        if (code <= 2) return isDay ? "󰖕" : "󰼱";
        if (code === 3) return "󰖐";
        if (code === 45 || code === 48) return "󰖑";
        if (code >= 51 && code <= 67) return "󰖗";
        if (code >= 71 && code <= 77) return "󰖘";
        if (code >= 80 && code <= 82) return "󰖖";
        if (code >= 95) return "󰖓";
        return isDay ? "󰖙" : "󰖔";
    }

    function weatherLabel(code) {
        if (code === 0) return "CLEAR SKY";
        if (code === 1) return "MAINLY CLEAR";
        if (code === 2) return "PARTLY CLOUDY";
        if (code === 3) return "OVERCAST";
        if (code === 45 || code === 48) return "FOGGY";
        if (code >= 51 && code <= 57) return "DRIZZLE";
        if (code >= 61 && code <= 67) return "RAIN";
        if (code >= 71 && code <= 77) return "SNOW";
        if (code >= 80 && code <= 82) return "SHOWERS";
        if (code >= 95) return "THUNDERSTORM";
        return "NOMINAL";
    }

    function pushRing(arr, val, maxLen) {
        const next = arr.slice(Math.max(0, arr.length - maxLen + 1));
        next.push(val);
        return next;
    }

    Process {
        id: telemetryProc
        running: true
        command: [Qt.resolvedUrl("telemetry/target/release/hud-telemetry").toString().replace("file://", ""), "--interval-ms", "2000"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const d = JSON.parse(data);
                    root.hostname = (d.hostname || "linux").toUpperCase();
                    root.osName = (d.os || "linux").toUpperCase();
                    root.kernel = d.kernel || "";
                    root.uptimeSecs = d.uptime || 0;
                    root.cpuTotal = d.cpu || 0;
                    root.cpuGhz = d.cpu_ghz || 0;
                    root.cpuTemp = d.cpu_temp || 0;
                    if (d.cores && d.cores.length > 0) root.cpuCores = d.cores;

                    root.memTotal = d.mem_total || 32;
                    root.memUsed = d.mem_used || 0;
                    root.memCache = d.mem_cache || 0;
                    root.memApp = d.mem_app || 0;
                    root.memKern = d.mem_kern || 0;
                    root.memFileCache = d.mem_file_cache || 0;
                    root.memDirty = d.mem_dirty || 0;
                    root.swapTotal = d.swap_total || 1;
                    root.swapUsed = d.swap_used || 0;
                    root.topProcs = d.procs || [];

                    root.cpuFan = d.cpu_fan || 0;
                    root.gpuFan = d.gpu_fan || 0;
                    root.nvmeTemp = d.nvme_temp || 0;
                    root.powerW = d.power_w || 0;
                    root.batPct = d.bat_pct !== undefined ? d.bat_pct : 100;
                    root.batStatus = d.bat_status || "Unknown";
                    root.dgpuStatus = d.dgpu || "suspended";
                    root.dgpuState = d.dgpu_state || (root.dgpuStatus === "active" ? "D0" : "D3cold");
                    root.dgpuUtil = d.dgpu_util || 0;
                    root.dgpuActiveSecs = d.dgpu_active_s || 0;
                    root.dgpuSuspendedSecs = d.dgpu_suspended_s || 0;

                    root.rxMbs = d.rx_mbs || 0;
                    root.txMbs = d.tx_mbs || 0;
                    root.rxHistory = root.pushRing(root.rxHistory, root.rxMbs, 13);
                    root.txHistory = root.pushRing(root.txHistory, root.txMbs, 13);

                    root.diskRoot = d.disk_root || 0;
                    root.diskHome = d.disk_home || 0;
                    root.diskTb = d.disk_tb || 1.0;
                    root.diskIo = d.disk_io || 0;
                    root.ioHistory = root.pushRing(root.ioHistory, root.diskIo, 24);
                } catch (e) {}
            }
        }
    }

    Timer {
        id: cavaRestartTimer
        property int retryMs: 1000
        interval: retryMs
        repeat: false
        onTriggered: {
            if (!root.cavaPaused && !cavaProc.running) {
                cavaProc.running = true;
            }
        }
    }

    Process {
        id: cavaProc
        running: false
        command: ["cava", "-p", Qt.resolvedUrl("cava.conf").toString().replace("file://", "")]
        stdout: SplitParser {
            onRead: line => {
                cavaRestartTimer.retryMs = 1000;
                const raw = line.trim();
                if (!raw) return;
                const parts = raw.split(";");
                const vals = [];
                let sum = 0;
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i].length === 0) continue;
                    const v = parseInt(parts[i], 10) || 0;
                    vals.push(v);
                    sum += v;
                }
                if (sum === 0) {
                    if (root.cavaActive) {
                        root.cavaActive = false;
                        root.cavaBars = [];
                    }
                } else {
                    root.cavaActive = true;
                    root.cavaBars = vals;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => {
                const msg = line.trim();
                if (msg) console.warn("hud: cava stderr:", msg);
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.cavaActive = false;
            root.cavaBars = [];
            if (!root.cavaPaused) {
                console.warn("hud: cava exited (code=" + exitCode + "), retrying in " + cavaRestartTimer.retryMs + "ms");
                cavaRestartTimer.interval = cavaRestartTimer.retryMs;
                cavaRestartTimer.retryMs = Math.min(5000, cavaRestartTimer.retryMs * 2);
                cavaRestartTimer.restart();
            }
        }
    }

    Process {
        id: weatherProc
        running: true
        command: [Qt.resolvedUrl("fetch-weather.sh").toString().replace("file://", "")]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const w = JSON.parse(line);
                    root.wTemp = w.temp;
                    root.wFeels = w.feels;
                    root.wHum = w.hum;
                    root.wWindKt = w.wind_kt;
                    root.wWindDir = w.wind_dir;
                    root.wCode = w.code;
                    root.wIsDay = w.is_day;
                    root.wH3 = w.h3; root.wH3Code = w.h3_code; root.wH3Day = w.h3_day;
                    root.wH6 = w.h6; root.wH6Code = w.h6_code; root.wH6Day = w.h6_day;
                    root.wH9 = w.h9; root.wH9Code = w.h9_code; root.wH9Day = w.h9_day;
                    root.weatherReady = true;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 20 * 60 * 1000
        running: true
        repeat: true
        onTriggered: weatherProc.running = true
    }

    Process {
        id: updatesProc
        running: true
        command: [Qt.resolvedUrl("fetch-updates.sh").toString().replace("file://", "")]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const u = JSON.parse(line);
                    root.updatesTotal = u.total || 0;
                    root.updatesInstalled = u.installed || 0;
                    root.updatesExplicit = u.explicit || 0;
                    root.updatesAur = u.aur || 0;
                    root.updatesLastUpgrade = u.last_upgrade || "";
                    root.updatesCheckedAt = u.checked_at || "";
                    root.updatesItems = u.items || [];
                    root.updatesError = Boolean(u.error);
                    root.updatesReady = true;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        onTriggered: {
            if (!updatesProc.running) updatesProc.running = true;
        }
    }

    Process {
        id: kernelLogProc
        running: true
        command: [Qt.resolvedUrl("fetch-kernel-logs.sh").toString().replace("file://", "")]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const k = JSON.parse(line);
                    root.kernelLogItems = k.items || [];
                    root.kernelLogWarn = k.warn || 0;
                    root.kernelLogErr = k.err || 0;
                    root.kernelBootId = k.boot_id || "";
                    root.kernelLogReady = true;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 5 * 1000
        running: !root.desktopCovered
        repeat: true
        onTriggered: {
            if (!kernelLogProc.running) kernelLogProc.running = true;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "orbital-seamod-hud"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            mask: Region {}

            Item {
                id: canvasRoot
                width: 2560
                height: 1600
                anchors.centerIn: parent
                scale: Math.min(parent.width / 2560, parent.height / 1600)

                StaticBackdrop {
                    anchors.fill: parent
                    muted: root.volumeMuted
                }

                CanopyLadder {
                    x: 40
                    y: 100
                    isLeft: true
                    title: " AUDIO // VOL"
                    value: root.volumeVal
                    valueText: root.volumeMuted ? "MUTED" : (Math.round(root.volumeVal * 100) + "%")
                    subText: "PIPEWIRE"
                }

                CanopyLadder {
                    x: 2330
                    y: 100
                    isLeft: false
                    title: "POWER // BAT  "
                    value: root.batPct / 100.0
                    valueText: root.batPct + "%" + (root.batStatus === "Charging" ? " 󱐋" : "")
                    subText: root.batStatus === "Charging" ? "AC · CHG" : (root.batStatus === "Full" ? "AC · FULL" : "BAT · " + root.powerW.toFixed(1) + "W")
                }

                UpdatesPanel {
                    x: 54
                    y: 804
                    ready: root.updatesReady
                    hasError: root.updatesError
                    paused: root.desktopCovered
                    totalCount: root.updatesTotal
                    installedCount: root.updatesInstalled
                    explicitCount: root.updatesExplicit
                    aurCount: root.updatesAur
                    lastUpgrade: root.updatesLastUpgrade
                    checkedAt: root.updatesCheckedAt
                    items: root.updatesItems
                }

                KernelLogPanel {
                    x: 1966
                    y: 804
                    ready: root.kernelLogReady
                    warnCount: root.kernelLogWarn
                    errCount: root.kernelLogErr
                    bootId: root.kernelBootId
                    items: root.kernelLogItems
                }

                Item {
                    id: weatherBox
                    x: 980
                    y: 874
                    width: 600
                    height: 175
                    visible: root.weatherReady

                    GlowText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        text: "SURFACE ATMOSPHERE"
                        color: "#ffffff"
                        font.pixelSize: 11
                        font.letterSpacing: 3
                    }

                    GlowText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 20
                        text: root.wTemp + "°C · " + root.weatherLabel(root.wCode)
                        color: "#ffffff"
                        font.pixelSize: 31
                        font.letterSpacing: 2
                    }

                    GlowText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 66
                        text: " FEELS " + root.wFeels + "°   ·   󰖝 " + root.wWindKt + " KT " + root.wWindDir + "   ·   󰖎 " + root.wHum + "%"
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.letterSpacing: 1.2
                    }

                    GlowText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 88
                        text: "+3H " + root.weatherIcon(root.wH3Code, root.wH3Day) + " " + root.wH3 + "°   ·   +6H " + root.weatherIcon(root.wH6Code, root.wH6Day) + " " + root.wH6 + "°   ·   +9H " + root.weatherIcon(root.wH9Code, root.wH9Day) + " " + root.wH9 + "°"
                        color: "#ffffff"
                        font.pixelSize: 12
                        font.letterSpacing: 1.6
                    }

                    GlowText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 114
                        text: root.weatherIcon(root.wCode, root.wIsDay)
                        color: "#ffffff"
                        font.pixelSize: 44
                    }
                }

                GlowText {
                    x: 72
                    y: 1136
                    text: "COMPUTE & MEMORY"
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.letterSpacing: 2.8
                }

                SeamodDial {
                    x: 205 - width / 2
                    y: 1278 - height / 2
                    title: " CPU · GPU"
                    mainValue: Math.round(root.cpuTotal) + "%"
                    subValue: "󰢮 " + root.dgpuUtil + "% · " + root.cpuGhz.toFixed(1) + "GHz"
                    rings: [
                        { r: 94, pct: root.cpuTotal / 100.0, color: "#bd5eff" },
                        { r: 80, pct: Math.min(1.0, root.dgpuUtil / 100.0), color: "#ff6e5e" }
                    ]
                }

                CoreEqualizer {
                    x: 82
                    y: 1432
                    cores: root.cpuCores
                }

                SeamodDial {
                    x: 495 - width / 2
                    y: 1278 - height / 2
                    title: " MEMORY"
                    mainValue: root.memUsed.toFixed(1) + "G"
                    subValue: Math.round((root.memUsed / Math.max(0.1, root.memTotal)) * 100) + "% OF " + Math.round(root.memTotal) + "G"
                    rings: [
                        { r: 94, pct: root.memUsed / Math.max(0.1, root.memTotal), color: "#bd5eff" },
                        { r: 80, pct: root.memCache / Math.max(0.1, root.memTotal), color: "#ff5ea0" },
                        { r: 66, pct: root.swapUsed / Math.max(0.1, root.swapTotal), color: "#ff6e5e" }
                    ]
                }

                MemoryMatrix {
                    x: 375
                    y: 1432
                    memTotal: root.memTotal
                    memApp: root.memApp
                    memKern: root.memKern
                    memFileCache: root.memFileCache
                    memDirty: root.memDirty
                }

                Item {
                    x: 658
                    y: 1176
                    width: 212
                    height: 340

                    Text {
                        x: 0; y: 0
                        text: "TOP PROCESSES"
                        color: "#ff9a8f"
                        font.family: "Inconsolata Nerd Font"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                    }
                    Rectangle {
                        x: 0; y: 20; width: 212; height: 1
                        color: "#d08fff"; opacity: 0.3
                    }

                    Repeater {
                        model: 5
                        Item {
                            id: procRow
                            required property int index
                            x: 0
                            y: 36 + index * 54
                            width: 212
                            height: 44
                            readonly property var proc: index < root.topProcs.length ? root.topProcs[index] : { name: "—", cpu: 0 }

                            Text {
                                x: 0; y: 0
                                width: 148
                                elide: Text.ElideRight
                                text: procRow.proc.name
                                color: "#ffe8e5"
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 14
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.right: parent.right
                                y: 1
                                text: (procRow.proc.cpu || 0).toFixed(1) + "%"
                                color: "#ffffff"
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                            }
                            SegmentedBar {
                                x: 0; y: 22
                                totalWidth: 212
                                value: Math.min(1.0, (procRow.proc.cpu || 0) / 100.0)
                                activeColor: "#bd5eff"
                                peakColor: "#ff6e5e"
                            }
                        }
                    }
                }

                GlowText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 1410
                    text: "󰣇  " + root.hostname
                    color: "#ffe8e5"
                    font.pixelSize: 25
                    font.letterSpacing: 4
                }

                GlowText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 1446
                    text: "󰆧 " + root.kernel + "   ·   󰥔 UP " + root.formatUptime(root.uptimeSecs) + "   ·    " + root.osName
                    color: "#ffe8e5"
                    font.pixelSize: 14
                    font.letterSpacing: 1.6
                }

                GlowText {
                    x: 2488 - implicitWidth
                    y: 1136
                    text: "IO & POWER"
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.letterSpacing: 2.8
                }

                Item {
                    x: 1690
                    y: 1176
                    width: 212
                    height: 340

                    Text {
                        x: 0; y: 0
                        text: "THERMAL & COOLING"
                        color: "#ff9a8f"
                        font.family: "Inconsolata Nerd Font"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                    }
                    Rectangle {
                        x: 0; y: 20; width: 212; height: 1
                        color: "#d08fff"; opacity: 0.3
                    }

                    Repeater {
                        model: [
                            { lbl: " CPU TEMP", val: Math.round(root.cpuTemp) + "°C", pct: Math.min(1, root.cpuTemp / 100.0), col: "#ff6e5e" },
                            { lbl: " NVME TEMP", val: Math.round(root.nvmeTemp) + "°C", pct: Math.min(1, root.nvmeTemp / 85.0), col: "#ff6e5e" },
                            { lbl: "󰈐 CPU FAN", val: root.cpuFan + " RPM", pct: Math.min(1, root.cpuFan / 5000.0), col: "#bd5eff" },
                            { lbl: "󰈐 GPU FAN", val: root.gpuFan + " RPM", pct: Math.min(1, root.gpuFan / 5000.0), col: "#bd5eff" }
                        ]
                        Item {
                            id: hwRow
                            required property var modelData
                            required property int index
                            x: 0
                            y: 36 + index * 50
                            width: 212
                            height: 40

                            Text {
                                x: 0; y: 0
                                text: hwRow.modelData.lbl
                                color: "#ffe8e5"
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.right: parent.right
                                y: 1
                                text: hwRow.modelData.val
                                color: "#ffffff"
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            SegmentedBar {
                                x: 0; y: 21
                                totalWidth: 212
                                value: hwRow.modelData.pct
                                activeColor: hwRow.modelData.col
                                peakColor: "#ff6e5e"
                            }
                        }
                    }

                    Item {
                        id: dgpuItem
                        x: 0
                        y: 250
                        width: 212
                        height: 70

                        Rectangle {
                            x: 0; y: 0; width: 212; height: 1
                            color: "#d08fff"; opacity: 0.3
                        }
                        readonly property string stateKey: root.dgpuState.toLowerCase()
                        readonly property bool isAwake: stateKey === "d0" || root.dgpuStatus === "active"
                        readonly property string stateLabel: root.dgpuState.toUpperCase()
                        readonly property color stateColor: {
                            switch (stateKey) {
                            case "d0":     return "#ff6e5e"; // Cyberdream red
                            case "d1":     return "#ffbd5e"; // Cyberdream orange
                            case "d2":     return "#f1ff5e"; // Cyberdream yellow
                            case "d3hot":  return "#ff5ea0"; // Cyberdream pink
                            case "d3cold": return "#5eff6c"; // Cyberdream green
                            default:       return "#d08fff";
                            }
                        }
                        Row {
                            x: 0; y: 12
                            Text {
                                text: "󰢮 dGPU · "
                                color: "#ffffff"
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                font.letterSpacing: 1.4
                            }
                            Text {
                                text: dgpuItem.stateLabel
                                color: dgpuItem.stateColor
                                font.family: "Inconsolata Nerd Font"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                font.letterSpacing: 1.4
                            }
                        }
                        Text {
                            x: 0; y: 34
                            text: dgpuItem.isAwake
                                  ? "AWAKE · " + root.formatUptime(root.dgpuActiveSecs)
                                  : "SUSPENDED · " + root.formatUptime(root.dgpuSuspendedSecs)
                            color: "#ffe8e5"
                            opacity: 0.68
                            font.family: "Inconsolata Nerd Font"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }
                }

                SeamodDial {
                    x: 2065 - width / 2
                    y: 1278 - height / 2
                    title: " NETWORK"
                    mainValue: root.rxMbs.toFixed(1)
                    subValue: "MB/S · RX/TX"
                    rings: [
                        { r: 94, pct: Math.min(1.0, root.rxMbs / 25.0), color: "#d08fff" },
                        { r: 80, pct: Math.min(1.0, root.txMbs / 25.0), color: "#ff5ea0" }
                    ]
                }

                NetworkWave {
                    x: 1945
                    y: 1432
                    rxHistory: root.rxHistory
                    txHistory: root.txHistory
                    rxNow: root.rxMbs
                    txNow: root.txMbs
                }

                SeamodDial {
                    x: 2355 - width / 2
                    y: 1278 - height / 2
                    title: " STORAGE"
                    mainValue: Math.round(root.diskRoot) + "%"
                    subValue: "NVME · " + root.diskTb.toFixed(1) + "T"
                    rings: [
                        { r: 94, pct: root.diskRoot / 100.0, color: "#bd5eff" },
                        { r: 80, pct: root.diskHome / 100.0, color: "#ff5ea0" },
                        { r: 66, pct: Math.min(1.0, root.diskIo / 500.0), color: "#ff6e5e" }
                    ]
                }

                DiskMatrix {
                    x: 2235
                    y: 1432
                    ioHistory: root.ioHistory
                    ioNow: root.diskIo
                }
            }
        }
    }

    // Dedicated tiny PanelWindow for Cava (624x76 = 80x fewer pixels per frame!)
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: cavaWin
            required property var modelData
            screen: modelData
            visible: root.cavaActive

            readonly property real hudScale: Math.min(screen.width / 2560, screen.height / 1600)
            readonly property real offsetY: (screen.height - 1600 * hudScale) / 2

            anchors {
                bottom: true
            }
            margins {
                bottom: Math.round(offsetY + (1600 - 1292 - 76) * hudScale)
            }
            implicitWidth: Math.round(624 * hudScale)
            implicitHeight: Math.round(76 * hudScale)

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "orbital-seamod-cava"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}

            CavaRibbon {
                anchors.centerIn: parent
                scale: cavaWin.hudScale
                bars: root.cavaBars
                active: root.cavaActive
            }
        }
    }
}
