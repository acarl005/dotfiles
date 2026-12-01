import QtQuick
import QtQuick.Effects

Item {
    id: glowText
    property alias text: fg.text
    property alias color: fg.color
    property alias font: fg.font
    property alias horizontalAlignment: fg.horizontalAlignment
    property color glowColor: "#ff6e5e"
    property bool glowEnabled: true

    implicitWidth: fg.implicitWidth
    implicitHeight: fg.implicitHeight

    Text {
        id: fg
        anchors.centerIn: parent
        color: "#ffe8e5"
        font.family: "Inconsolata Nerd Font"
        font.weight: Font.Bold

        layer.enabled: glowText.glowEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: glowText.glowColor
            shadowBlur: 0.78
            shadowOpacity: 0.95
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            shadowScale: 1.0
            autoPaddingEnabled: true
        }
    }
}
