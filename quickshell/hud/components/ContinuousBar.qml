import QtQuick

Rectangle {
    id: bar
    implicitWidth: 132
    implicitHeight: 12
    radius: height / 2
    color: "#73160f1a"
    border.color: "#8cffffff"
    border.width: 1

    property real value: 0.0
    property color startColor: "#bd5eff"
    property color endColor: "#ff6e5e"

    readonly property real pad: 2.5
    readonly property real innerH: Math.max(3, height - pad * 2)
    readonly property real innerMaxW: Math.max(0, width - pad * 2)

    Rectangle {
        x: bar.pad
        y: bar.pad
        height: bar.innerH
        width: bar.value <= 0.005 ? 0 : Math.max(bar.innerH, bar.innerMaxW * Math.min(1.0, bar.value))
        radius: height / 2
        opacity: 0.94

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: bar.startColor }
            GradientStop { position: 1.0; color: bar.endColor }
        }
    }
}
