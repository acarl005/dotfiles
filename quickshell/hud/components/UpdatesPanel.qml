pragma ComponentBehavior: Bound

import QtQuick

ChamferPanel {
    id: updPanel
    isLeft: true
    width: 540
    height: 282

    property bool ready: false
    property bool hasError: false
    property bool paused: false
    property int totalCount: 0
    property string checkedAt: ""
    property var items: []

    readonly property int maxRows: 7
    property int pageIndex: 0
    readonly property int pageCount: Math.max(1, Math.ceil(items.length / maxRows))
    readonly property int safePage: pageIndex % pageCount
    readonly property int pageStart: safePage * maxRows
    readonly property int visibleRows: (ready && !hasError && items.length > 0)
                                       ? Math.min(maxRows, Math.max(0, items.length - pageStart))
                                       : 0

    onItemsChanged: {
        if (pageIndex >= pageCount) {
            pageIndex = 0;
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: !updPanel.paused && updPanel.ready && !updPanel.hasError && updPanel.pageCount > 1
        onTriggered: updPanel.pageIndex = (updPanel.pageIndex + 1) % updPanel.pageCount
    }

    // Header
    GlowText {
        x: 16
        y: 12
        text: "󰏗  PACKAGES // UPDATES"
        color: "#ffffff"
        font.pixelSize: 12
        font.letterSpacing: 2.2
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 22
        y: 13
        text: !updPanel.ready
              ? "CHECKING..."
              : (updPanel.hasError
                 ? "OFFLINE"
                 : (updPanel.totalCount === 0 ? "NOMINAL" : (updPanel.totalCount + " PENDING")))
        color: !updPanel.ready
               ? "#d08fff"
               : (updPanel.hasError
                  ? "#ffbd5e"
                  : (updPanel.totalCount === 0 ? "#5eff6c" : "#ffffff"))
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 1.6
    }

    Rectangle {
        x: 16
        y: 34
        width: parent.width - 34
        height: 1
        color: "#d08fff"
        opacity: 0.35
    }

    // Zero / loading / error state
    Item {
        x: 16
        y: 44
        width: parent.width - 34
        height: 194
        visible: !updPanel.ready || updPanel.hasError || updPanel.totalCount === 0

        Text {
            anchors.centerIn: parent
            text: !updPanel.ready
                  ? "QUERYING REPOSITORIES..."
                  : (updPanel.hasError
                     ? "󰀪  CHECKUPDATES UNAVAILABLE"
                     : "󰄬  SYSTEM UP TO DATE  ·  0 PENDING")
            color: !updPanel.ready ? "#d08fff" : (updPanel.hasError ? "#ffbd5e" : "#5eff6c")
            opacity: 0.88
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.6
        }
    }

    // Current page of alphabetical updates (6 per page)
    Repeater {
        model: updPanel.visibleRows

        Item {
            id: pkgRow
            required property int index
            x: 16
            y: 45 + index * 26
            width: updPanel.width - 34
            height: 22

            readonly property int itemIdx: updPanel.pageStart + index
            readonly property var entry: itemIdx < updPanel.items.length ? updPanel.items[itemIdx] : { name: "", ver: "", bump: "patch" }
            readonly property string bump: entry.bump || "patch"
            readonly property color verColor: {
                switch (bump) {
                case "major": return "#ff6e5e"; // Cyberdream coral
                case "minor": return "#ffbd5e"; // Cyberdream amber
                case "patch": return "#d08fff"; // Lavender
                default:      return "#d08fff"; // pkgrel rebuild (dimmed)
                }
            }
            readonly property real rowOpacity: bump === "rel" ? 0.62 : 1.0

            Text {
                x: 0
                y: 2
                width: 268
                elide: Text.ElideRight
                text: pkgRow.entry.name || ""
                color: (pkgRow.bump === "major" || pkgRow.bump === "minor") ? "#ffffff" : "#ffe8e5"
                opacity: pkgRow.rowOpacity
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 14
                font.weight: Font.Bold
                font.letterSpacing: 0.4
            }

            Text {
                anchors.right: parent.right
                y: 3
                width: 230
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                text: pkgRow.entry.ver || ""
                color: pkgRow.verColor
                opacity: pkgRow.bump === "rel" ? 0.58 : 0.95
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 0.3
            }
        }
    }

    // Footer divider & page position indicator
    Rectangle {
        x: 16
        y: parent.height - 36
        width: parent.width - 34
        height: 1
        color: "#d08fff"
        opacity: 0.22
    }

    // Sliding page window bar
    Item {
        x: 16
        y: parent.height - 24
        width: 180
        height: 4.5
        visible: updPanel.totalCount > 0 && updPanel.pageCount > 1

        Rectangle {
            anchors.fill: parent
            radius: 1.5
            color: "#d08fff"
            opacity: 0.20
        }

        Rectangle {
            readonly property real segW: Math.max(10, parent.width / updPanel.pageCount)
            x: (parent.width - segW) * (updPanel.safePage / Math.max(1, updPanel.pageCount - 1))
            y: 0
            width: segW
            height: parent.height
            radius: 1.5
            color: "#bd5eff"

            Behavior on x {
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }
        }
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 18
        y: parent.height - 28
        text: {
            if (!updPanel.ready) return "PACMAN · CHECKUPDATES";
            if (updPanel.totalCount === 0) return updPanel.checkedAt ? ("CHECKED " + updPanel.checkedAt) : "PACMAN · SYNC";
            const parts = [];
            if (updPanel.pageCount > 1) parts.push("PAGE " + (updPanel.safePage + 1) + "/" + updPanel.pageCount);
            if (updPanel.checkedAt) parts.push(updPanel.checkedAt);
            return parts.join("  ·  ");
        }
        color: "#ffe8e5"
        opacity: 0.72
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 1.2
    }
}
