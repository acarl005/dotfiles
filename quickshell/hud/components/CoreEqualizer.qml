pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: eq
    width: 246
    height: 86

    property var cores: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    readonly property int count: Math.max(1, cores.length)
    readonly property real gap: 4.5
    readonly property real bw: (width - gap * (count - 1)) / count
    readonly property real maxBarH: 62

    Text {
        x: 0
        y: 0
        text: eq.count + " CORES · C00–C" + (eq.count - 1 < 10 ? "0" : "") + (eq.count - 1)
        color: "#d08fff"
        opacity: 0.8
        font.family: "Inconsolata Nerd Font"
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 1.5
    }

    Rectangle {
        x: 0
        y: eq.height - 1
        width: eq.width
        height: 1
        color: "#d08fff"
        opacity: 0.3
    }

    Repeater {
        model: eq.count
        Item {
            required property int index
            x: index * (eq.bw + eq.gap)
            y: eq.height - eq.maxBarH
            width: eq.bw
            height: eq.maxBarH

            readonly property real pct: Math.max(0, Math.min(1, (eq.cores[index] || 0) / 100.0))
            readonly property real barH: Math.max(3, pct * eq.maxBarH)

            Rectangle {
                anchors.fill: parent
                radius: 1.5
                color: "#d08fff"
                opacity: 0.09
            }

            Rectangle {
                id: fillRect
                width: parent.width
                height: parent.barH
                y: parent.height - height
                radius: 1.5

                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#ff6e5e" }
                    GradientStop { position: 0.35; color: "#d08fff" }
                    GradientStop { position: 1.0; color: "#bd5eff" }
                }
            }

            Rectangle {
                width: parent.width
                height: 2
                y: fillRect.y - 3
                radius: 1
                color: "#ffe8e5"
                opacity: 0.85
            }
        }
    }
}
