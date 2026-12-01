pragma ComponentBehavior: Bound

import QtQuick

Row {
    id: segBar
    spacing: 2.8

    property real value: 0.0
    property int segments: 16
    property real totalWidth: 212
    property real barHeight: 8
    property color activeColor: "#bd5eff"
    property color peakColor: "#ff6e5e"

    readonly property real segW: (totalWidth - spacing * (segments - 1)) / segments
    readonly property int filledCount: Math.round(Math.max(0, Math.min(1, value)) * segments)

    Repeater {
        model: segBar.segments
        Rectangle {
            required property int index
            width: segBar.segW
            height: segBar.barHeight
            radius: 1.2
            readonly property bool isOn: index < segBar.filledCount
            color: isOn ? (index >= Math.floor(segBar.segments * 0.72) ? segBar.peakColor : segBar.activeColor) : "#d08fff"
            opacity: isOn ? 0.95 : 0.12
        }
    }
}
