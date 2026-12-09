pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../common"

Singleton {
    id: root
    property var windowList: []
    property var windowByAddress: ({})
    property var ignoredWindowAddresses: ({})
    property string lastActiveWindowAddress: ""
    property int clientsFetchGeneration: 0
    property int activeClientsFetchGeneration: 0

    function normalizeAddress(address) {
        const cleaned = `${address ?? ""}`.trim();
        if (!cleaned)
            return "";
        return cleaned.startsWith("0x") ? cleaned : `0x${cleaned}`;
    }

    function isIgnoredIdentity(windowClass, windowTitle) {
        return windowTitle === "quickshell-alt-tab"
            || windowClass === "org.quickshell"
            || windowClass === "quickshell";
    }

    function isIgnoredAddress(address) {
        const normalized = normalizeAddress(address);
        if (!normalized)
            return false;
        if (root.ignoredWindowAddresses[normalized])
            return true;
        const win = root.windowByAddress[normalized];
        return win ? isIgnoredWindow(win) : false;
    }

    function isIgnoredWindow(w) {
        return !w
            || !w.address
            || !(w.mapped ?? true)
            || (w.hidden ?? false)
            || isIgnoredIdentity(w.class, w.title)
            || isIgnoredIdentity(w.class, w.initialTitle);
    }

    function applyWindowList(list) {
        root.windowList = list;
        const tempWinByAddress = {};
        for (let i = 0; i < list.length; ++i) {
            const win = list[i];
            if (win?.address) {
                tempWinByAddress[win.address] = win;
                if (isIgnoredIdentity(win.class, win.title) || isIgnoredIdentity(win.class, win.initialTitle))
                    root.ignoredWindowAddresses[normalizeAddress(win.address)] = true;
            }
        }
        root.windowByAddress = tempWinByAddress;
    }

    function promoteWindowToFront(address) {
        const normalized = normalizeAddress(address);
        if (!normalized)
            return;
        const target = root.windowByAddress[normalized];
        if (!target || isIgnoredWindow(target))
            return;

        root.lastActiveWindowAddress = normalized;
        root.clientsFetchGeneration += 1;

        const currentId = Number.isFinite(target.focusHistoryID) ? target.focusHistoryID : 999999;
        let minRealFocusId = Infinity;
        const list = root.windowList ?? [];
        for (let i = 0; i < list.length; ++i) {
            const w = list[i];
            if (isIgnoredWindow(w))
                continue;
            const fid = Number.isFinite(w.focusHistoryID) ? w.focusHistoryID : 999999;
            if (fid < minRealFocusId)
                minRealFocusId = fid;
        }
        if (currentId <= minRealFocusId)
            return;

        const nextList = list.map(w => {
            if (!w || !w.address)
                return w;
            if (w.address === normalized)
                return Object.assign({}, w, { focusHistoryID: 0 });
            const fid = Number.isFinite(w.focusHistoryID) ? w.focusHistoryID : 999999;
            if (fid < currentId)
                return Object.assign({}, w, { focusHistoryID: fid + 1 });
            return w;
        });

        applyWindowList(nextList);
    }

    readonly property var sortedWindowList: {
        const list = (root.windowList ?? []).filter(w => !isIgnoredWindow(w));
        return list.slice().sort((a, b) => {
            const focusA = Number.isFinite(a.focusHistoryID) ? a.focusHistoryID : 999999;
            const focusB = Number.isFinite(b.focusHistoryID) ? b.focusHistoryID : 999999;
            if (focusA !== focusB)
                return focusA - focusB;
            return `${a.address ?? ""}`.localeCompare(`${b.address ?? ""}`);
        });
    }
    property var monitors: []
    property bool pendingWindowsUpdate: false
    property bool pendingMonitorsUpdate: false

    function scheduleUpdates(windows, monitors) {
        if (windows) {
            pendingWindowsUpdate = true;
            clientsFetchGeneration += 1;
        }
        pendingMonitorsUpdate = pendingMonitorsUpdate || !!monitors;

        const debounceMs = Math.max(0, Config.options.hacks.hyprlandEventDebounceMs);
        if (debounceMs === 0) {
            flushPendingUpdates();
        } else {
            eventDebounceTimer.interval = debounceMs;
            eventDebounceTimer.restart();
        }
    }

    function flushPendingUpdates() {
        if (pendingWindowsUpdate && !getClients.running) {
            pendingWindowsUpdate = false;
            activeClientsFetchGeneration = clientsFetchGeneration;
            getClients.running = true;
        }
        if (pendingMonitorsUpdate && !getMonitors.running) {
            pendingMonitorsUpdate = false;
            getMonitors.running = true;
        }
    }

    Component.onCompleted: {
        scheduleUpdates(true, true);
        flushPendingUpdates();
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            const eventName = `${event?.name ?? event?.event ?? event?.type ?? ""}`;
            if (["openlayer", "closelayer", "screencast", "custom"].includes(eventName))
                return;

            if (eventName === "openwindow") {
                const parts = event.parse(4);
                const addr = root.normalizeAddress(parts[0]);
                if (root.isIgnoredIdentity(parts[2], parts[3])) {
                    if (addr)
                        root.ignoredWindowAddresses[addr] = true;
                    return;
                }
            } else if (eventName === "closewindow") {
                const addr = root.normalizeAddress(event.data);
                if (addr && root.ignoredWindowAddresses[addr]) {
                    delete root.ignoredWindowAddresses[addr];
                    return;
                }
            } else if (eventName === "activewindow") {
                const parts = event.parse(2);
                if (root.isIgnoredIdentity(parts[0], parts[1]))
                    return;
            } else if (eventName === "activewindowv2") {
                const addr = root.normalizeAddress(event.data);
                if (addr && root.isIgnoredAddress(addr))
                    return;
                if (addr)
                    root.promoteWindowToFront(addr);
            } else if (eventName === "windowtitle") {
                const addr = root.normalizeAddress(event.data);
                if (addr && root.isIgnoredAddress(addr))
                    return;
            } else if (eventName === "windowtitlev2") {
                const parts = event.parse(2);
                const addr = root.normalizeAddress(parts[0]);
                if (root.isIgnoredIdentity("", parts[1]) || (addr && root.isIgnoredAddress(addr))) {
                    if (addr)
                        root.ignoredWindowAddresses[addr] = true;
                    return;
                }
            }

            if (eventName.startsWith("monitor") || eventName === "configreloaded") {
                scheduleUpdates(true, true);
                return;
            }

            scheduleUpdates(true, false);
        }
    }

    Timer {
        id: eventDebounceTimer
        interval: Math.max(0, Config.options.hacks.hyprlandEventDebounceMs)
        repeat: false
        onTriggered: root.flushPendingUpdates()
    }

    Process {
        id: getClients
        command: ["hyprctl", "clients", "-j"]
        onRunningChanged: {
            if (!running && root.pendingWindowsUpdate && !eventDebounceTimer.running)
                root.flushPendingUpdates();
        }
        stdout: StdioCollector {
            id: clientsCollector
            onStreamFinished: {
                let parsed;
                try {
                    parsed = JSON.parse(clientsCollector.text);
                } catch (error) {
                    console.warn("alt-tab: failed to parse hyprctl clients output", error);
                    return;
                }
                const staleSnapshot = root.clientsFetchGeneration !== root.activeClientsFetchGeneration;
                root.applyWindowList(parsed);
                if (staleSnapshot && root.lastActiveWindowAddress)
                    root.promoteWindowToFront(root.lastActiveWindowAddress);
            }
        }
    }

    Process {
        id: getMonitors
        command: ["hyprctl", "monitors", "-j"]
        onRunningChanged: {
            if (!running && root.pendingMonitorsUpdate && !eventDebounceTimer.running)
                root.flushPendingUpdates();
        }
        stdout: StdioCollector {
            id: monitorsCollector
            onStreamFinished: {
                try {
                    root.monitors = JSON.parse(monitorsCollector.text);
                } catch (error) {
                    console.warn("alt-tab: failed to parse hyprctl monitors output", error);
                }
            }
        }
    }
}
