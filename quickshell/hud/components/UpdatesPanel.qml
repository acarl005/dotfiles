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
    property int installedCount: 0
    property int explicitCount: 0
    property int aurCount: 0
    property string lastUpgrade: ""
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
        text: "󰏗 PACKAGES // UPDATES"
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
                 : (updPanel.totalCount === 0 ? "󰄬 UP-TO-DATE" : (updPanel.totalCount + " PENDING")))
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

    // Loading / error state
    Item {
        x: 16
        y: 44
        width: parent.width - 34
        height: 194
        visible: !updPanel.ready || updPanel.hasError

        Text {
            anchors.centerIn: parent
            text: !updPanel.ready
                  ? "QUERYING REPOSITORIES..."
                  : "󰀪  CHECKUPDATES UNAVAILABLE"
            color: !updPanel.ready ? "#d08fff" : "#ffbd5e"
            opacity: 0.88
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.6
        }
    }

    // Up-to-date state: Orbital Seal + Arch Package Inventory
    Item {
        id: nominalView
        x: 0
        y: 35
        width: parent.width
        height: parent.height - 71
        visible: updPanel.ready && !updPanel.hasError && updPanel.totalCount === 0

        function formatCount(n) {
            return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
        }

        Canvas {
            id: sealCanvas
            x: 24
            y: Math.round((parent.height - height) / 2)
            width: 176
            height: 176
            antialiasing: true
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Threaded

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2;
                const cy = height / 2;

                // Soft green radial halo
                const halo = ctx.createRadialGradient(cx, cy, 4, cx, cy, 66);
                halo.addColorStop(0.0, "rgba(94, 255, 108, 0.16)");
                halo.addColorStop(0.65, "rgba(94, 255, 108, 0.04)");
                halo.addColorStop(1.0, "rgba(94, 255, 108, 0.0)");
                ctx.fillStyle = halo;
                ctx.beginPath();
                ctx.arc(cx, cy, 66, 0, Math.PI * 2);
                ctx.fill();

                // 36 outer tick marks (major ticks in green)
                for (let i = 0; i < 36; i++) {
                    const rad = (i * 10) * Math.PI / 180;
                    const major = (i % 6 === 0);
                    const r1 = 56;
                    const r2 = major ? 62 : 59;
                    ctx.beginPath();
                    ctx.moveTo(cx + r1 * Math.cos(rad), cy + r1 * Math.sin(rad));
                    ctx.lineTo(cx + r2 * Math.cos(rad), cy + r2 * Math.sin(rad));
                    ctx.strokeStyle = major ? "#5eff6c" : "#d08fff";
                    ctx.lineWidth = major ? 1.5 : 0.9;
                    ctx.globalAlpha = major ? 0.78 : 0.30;
                    ctx.stroke();
                }

                // Dashed inner orbital arcs
                ctx.save();
                ctx.setLineDash([5, 5]);
                ctx.strokeStyle = "#5eff6c";
                ctx.lineWidth = 1.6;
                ctx.globalAlpha = 0.75;
                ctx.beginPath();
                ctx.arc(cx, cy, 44, -60 * Math.PI / 180, 120 * Math.PI / 180, false);
                ctx.stroke();

                ctx.setLineDash([3, 6]);
                ctx.strokeStyle = "#d08fff";
                ctx.lineWidth = 1.2;
                ctx.globalAlpha = 0.45;
                ctx.beginPath();
                ctx.arc(cx, cy, 44, 140 * Math.PI / 180, 280 * Math.PI / 180, false);
                ctx.stroke();
                ctx.restore();

                // Thin green inner circular border
                ctx.save();
                ctx.strokeStyle = "#5eff6c";
                ctx.lineWidth = 1.1;
                ctx.globalAlpha = 0.40;
                ctx.beginPath();
                ctx.arc(cx, cy, 32, 0, Math.PI * 2);
                ctx.stroke();
                ctx.restore();
            }
        }

        // White Arch logo with green glow
        GlowText {
            x: sealCanvas.x + (sealCanvas.width - implicitWidth) / 2
            y: sealCanvas.y + (sealCanvas.height - implicitHeight) / 2
            text: "󰣇"
            color: "#ffffff"
            glowColor: "#5eff6c"
            font.pixelSize: 34
        }

        // Vertical hairline divider
        Rectangle {
            x: 198
            y: 36
            width: 1
            height: parent.height - 72
            color: "#d08fff"
            opacity: 0.22
        }

        // 3-row Arch package inventory readout (vertically centered, no bottom bar)
        Item {
            x: 222
            y: Math.round((parent.height - 116) / 2)
            width: parent.width - 244
            height: 116

            // Row 1: Installed
            Text {
                x: 0; y: 2
                text: "INSTALLED"
                color: "#ffe8e5"
                opacity: 0.58
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.8
            }
            Text {
                anchors.right: parent.right
                y: 0
                text: nominalView.formatCount(updPanel.installedCount) + " PKGS"
                color: "#ffe8e5"
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 1.0
            }
            Rectangle {
                x: 0; y: 28; width: parent.width; height: 1
                color: "#d08fff"; opacity: 0.14
            }

            // Row 2: Explicit / AUR
            Text {
                x: 0; y: 46
                text: "EXPLICIT  ·  AUR"
                color: "#ffe8e5"
                opacity: 0.58
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.8
            }
            Text {
                anchors.right: parent.right
                y: 44
                text: updPanel.explicitCount + "  ·  " + updPanel.aurCount
                color: "#d08fff"
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 1.0
            }
            Rectangle {
                x: 0; y: 72; width: parent.width; height: 1
                color: "#d08fff"; opacity: 0.14
            }

            // Row 3: Last Upgrade
            Text {
                x: 0; y: 90
                text: "LAST UPGRADE"
                color: "#ffe8e5"
                opacity: 0.58
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.8
            }
            Text {
                anchors.right: parent.right
                y: 88
                text: updPanel.lastUpgrade || "—"
                color: "#ffffff"
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 1.0
            }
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
