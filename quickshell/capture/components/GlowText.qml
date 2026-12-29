pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

Item {
    id: glowText

    property alias text: fg.text
    property alias color: fg.color
    property alias font: fg.font
    property alias elide: fg.elide
    property alias horizontalAlignment: fg.horizontalAlignment
    property alias verticalAlignment: fg.verticalAlignment
    property alias maximumLineCount: fg.maximumLineCount
    property bool glowEnabled: true
    property bool strong: false
    property color glowColor: "#ff6e5e"
    property color outerGlowColor: "#ff9a8f"

    implicitWidth: fg.implicitWidth
    implicitHeight: fg.implicitHeight

    // Outer bright-red bloom (for strong headings/badges matching 0px 0px 8px @brightRed)
    Text {
        visible: glowText.glowEnabled && glowText.strong && fg.text.length > 0
        anchors.fill: parent
        text: fg.text
        font: fg.font
        elide: fg.elide
        horizontalAlignment: fg.horizontalAlignment
        verticalAlignment: fg.verticalAlignment
        maximumLineCount: fg.maximumLineCount
        color: glowText.outerGlowColor
        opacity: 0.45

        layer.enabled: visible
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.9
            blurMax: 24
            autoPaddingEnabled: true
        }
    }

    // Inner red glow (matching 0px 0px 2px @red or 0px 0px 4px @red)
    Text {
        visible: glowText.glowEnabled && fg.text.length > 0
        anchors.fill: parent
        text: fg.text
        font: fg.font
        elide: fg.elide
        horizontalAlignment: fg.horizontalAlignment
        verticalAlignment: fg.verticalAlignment
        maximumLineCount: fg.maximumLineCount
        color: glowText.glowColor
        opacity: glowText.strong ? 0.78 : 0.65

        layer.enabled: visible
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: glowText.strong ? 0.7 : 0.45
            blurMax: glowText.strong ? 16 : 8
            autoPaddingEnabled: true
        }
    }

    Text {
        id: fg
        anchors.fill: parent
        color: "#ffe8e5"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
