pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

ChamferPanel {
    id: logPanel
    isLeft: false
    width: 540
    height: 282

    property bool ready: false
    property int warnCount: 0
    property int errCount: 0
    property string bootId: ""
    property var items: []

    readonly property int maxRows: 7

    // Header
    Text {
        x: 22
        y: 13
        text: "JOURNALD · NOTICE+"
        color: "#ffffff"
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 1.6
    }

    GlowText {
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: 12
        text: "SYSTEM // LOGS 󱞁 "
        color: "#ffffff"
        font.pixelSize: 12
        font.letterSpacing: 2.2
    }

    Rectangle {
        x: 18
        y: 34
        width: parent.width - 34
        height: 1
        color: "#d08fff"
        opacity: 0.35
    }

    // Empty / loading state
    Item {
        x: 18
        y: 44
        width: parent.width - 34
        height: 194
        visible: !logPanel.ready || logPanel.items.length === 0

        Text {
            anchors.centerIn: parent
            text: !logPanel.ready ? "READING JOURNAL..." : "󰄬  NO RECENT EVENTS"
            color: !logPanel.ready ? "#d08fff" : "#5eff6c"
            opacity: 0.85
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.6
        }
    }

    // Kernel log rows (newest first, gentle opacity fade)
    Repeater {
        model: logPanel.ready ? Math.min(logPanel.maxRows, logPanel.items.length) : 0

        Item {
            id: logRow
            required property int index
            x: 18
            y: 45 + index * 26
            width: logPanel.width - 34
            height: 22

            readonly property var entry: logPanel.items[index]
            readonly property string lvl: entry.lvl || "info"
            readonly property int repeatCount: entry.count || 1
            readonly property real rowAlpha: Math.max(0.45, 1.0 - index * 0.09)
            readonly property bool hasGlow: lvl === "emerg" || lvl === "crit"
            readonly property color lvlColor: {
                switch (lvl) {
                case "emerg": return "#5ef1ff"; // Cyberdream cyan (P0 + glow)
                case "crit":  return "#ff6e5e"; // Cyberdream coral (P1-P2 + glow)
                case "err":   return "#ff6e5e"; // Cyberdream coral (P3)
                case "warn":  return "#ffbd5e"; // Cyberdream amber (P4)
                default:      return "#d08fff"; // Lavender (P5+)
                }
            }

            Text {
                x: 0
                y: 3
                text: logRow.entry.ts || "--:--"
                color: "#ffe8e5"
                opacity: logRow.rowAlpha * 0.52
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 12
                font.weight: Font.Normal
                font.letterSpacing: 0.2
            }

            Text {
                x: 42
                y: 2
                width: 96
                elide: Text.ElideRight
                text: logRow.entry.unit || "kernel"
                color: logRow.lvlColor
                opacity: logRow.rowAlpha
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Bold

                layer.enabled: logRow.hasGlow
                layer.smooth: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: logRow.lvlColor
                    shadowBlur: 0.78
                    shadowOpacity: 0.95
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                    shadowScale: 1.0
                    autoPaddingEnabled: true
                }
            }

            Text {
                x: 142
                y: 2
                width: logRow.repeatCount > 1 ? (parent.width - 178) : (parent.width - 144)
                elide: Text.ElideRight
                text: logRow.entry.msg || ""
                color: "#ffe8e5"
                opacity: logRow.rowAlpha * 0.92
                font.family: "Inconsolata Nerd Font"
                font.pixelSize: 13
                font.weight: Font.Normal
            }

            Rectangle {
                visible: logRow.repeatCount > 1
                anchors.right: parent.right
                y: 3
                width: Math.max(26, repeatTxt.implicitWidth + 8)
                height: 14
                radius: 2
                color: Qt.alpha(logRow.lvlColor, 0.16)
                border.color: Qt.alpha(logRow.lvlColor, 0.45)
                border.width: 0.8

                Text {
                    id: repeatTxt
                    anchors.centerIn: parent
                    text: "×" + logRow.repeatCount
                    color: logRow.lvlColor
                    font.family: "Inconsolata Nerd Font"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }
        }
    }

    // Footer divider & counts
    Rectangle {
        x: 18
        y: parent.height - 36
        width: parent.width - 34
        height: 1
        color: "#d08fff"
        opacity: 0.22
    }

    Row {
        x: 18
        y: parent.height - 28
        spacing: 12

        Text {
            text: "󰀪 WARN: " + logPanel.warnCount
            color: logPanel.warnCount > 0 ? "#ffbd5e" : "#5eff6c"
            opacity: 0.88
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 11
            font.weight: Font.Bold
            font.letterSpacing: 1.2
        }
        Text {
            text: "·"
            color: "#d08fff"
            opacity: 0.45
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 11
            font.weight: Font.Bold
        }
        Text {
            text: "󰅚 ERR: " + logPanel.errCount
            color: logPanel.errCount > 0 ? "#ff6e5e" : "#5eff6c"
            opacity: 0.88
            font.family: "Inconsolata Nerd Font"
            font.pixelSize: 11
            font.weight: Font.Bold
            font.letterSpacing: 1.2
        }
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: parent.height - 28
        text: logPanel.bootId ? "󰐥 BOOT: " + logPanel.bootId : ""
        color: "#ffe8e5"
        opacity: 0.72
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 0.8
    }
}
