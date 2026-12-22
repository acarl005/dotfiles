pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: cava
    width: 624
    height: 76
    visible: active

    property var bars: []
    property bool active: false

    readonly property int barCount: 32
    readonly property real gap: 3.5
    readonly property real bw: (width - gap * (barCount - 1)) / barCount
    readonly property real maxH: height - 8

    Repeater {
        model: cava.barCount
        Item {
            id: barItem
            required property int index
            x: index * (cava.bw + cava.gap)
            y: 0
            width: cava.bw
            height: cava.height

            readonly property int val: index < cava.bars.length ? Math.max(0, Math.min(100, cava.bars[index] || 0)) : 0
            readonly property real bh: val <= 0 ? 0 : Math.max(3, (val / 100.0) * cava.maxH)

            Rectangle {
                visible: barItem.bh > 0
                width: barItem.width
                height: cava.maxH
                y: barItem.height - cava.maxH
                radius: 1.5
                transform: Scale {
                    origin.y: cava.maxH
                    yScale: barItem.bh / cava.maxH
                }

                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#ff6e5e" }
                    GradientStop { position: 0.35; color: "#d08fff" }
                    GradientStop { position: 1.0; color: "#bd5eff" }
                }
            }

            Rectangle {
                visible: parent.bh > 0
                width: parent.width
                height: 2
                y: Math.max(0, parent.height - parent.bh - 4.5)
                radius: 1
                color: "#ffe8e5"
                opacity: 0.9
            }
        }
    }
}
