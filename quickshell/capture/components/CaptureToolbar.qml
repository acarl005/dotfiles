pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: toolbarRoot

    required property var rootState
    required property real uiScale

    readonly property bool isRecordMode: rootState.isRecordMode

    implicitWidth: Math.max(toolbarPill.implicitWidth, optionsPopover.visible ? optionsPopover.width : 0)
    implicitHeight: toolbarPill.implicitHeight

    opacity: rootState.draggingRegion ? 0.22 : 1.0
    Behavior on opacity {
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }

    // Mode button matching waybar/dock: transparent by default with red-glow #ffe8e5 text,
    // solid @magenta (#bd5eff) fill + #000000 text (no glow) when active or hovered.
    component ModeButton: Rectangle {
        id: mbtn
        required property string modeId
        required property string iconText
        required property string labelText
        required property string keyHint

        readonly property bool isSelected: toolbarRoot.rootState.mode === modeId
        readonly property bool isFilled: isSelected || mbtnMouse.containsMouse

        implicitWidth: Math.round(62 * toolbarRoot.uiScale)
        implicitHeight: Math.round(44 * toolbarRoot.uiScale)
        radius: Math.round(10 * toolbarRoot.uiScale)
        color: isSelected
               ? toolbarRoot.rootState.colMagenta
               : (mbtnMouse.containsMouse ? "#33bd5eff" : "transparent")
        scale: mbtnMouse.pressed ? 0.94 : 1.0

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

        // Subtle keycap hint in top-right corner
        Text {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(3 * toolbarRoot.uiScale)
            anchors.rightMargin: Math.round(5 * toolbarRoot.uiScale)
            text: mbtn.keyHint
            color: mbtn.isSelected ? "#99000000" : "#66ffe8e5"
            font.family: toolbarRoot.rootState.fontFamily
            font.pixelSize: Math.round(9 * toolbarRoot.uiScale)
            font.weight: Font.Bold
        }

        Column {
            anchors.centerIn: parent
            spacing: Math.round(2 * toolbarRoot.uiScale)

            GlowText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: mbtn.iconText
                color: mbtn.isSelected ? "#000000" : toolbarRoot.rootState.colText
                glowEnabled: !mbtn.isSelected
                strong: mbtnMouse.containsMouse && !mbtn.isSelected
                font.family: toolbarRoot.rootState.fontFamily
                font.pixelSize: Math.round(16 * toolbarRoot.uiScale)
                font.weight: Font.Black
            }

            GlowText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: mbtn.labelText
                color: mbtn.isSelected ? "#000000" : toolbarRoot.rootState.colText
                glowEnabled: !mbtn.isSelected
                strong: mbtnMouse.containsMouse && !mbtn.isSelected
                font.family: toolbarRoot.rootState.fontFamily
                font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                font.weight: mbtn.isSelected ? Font.Black : Font.Bold
            }
        }

        MouseArea {
            id: mbtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                toolbarRoot.rootState.optionsOpen = false;
                toolbarRoot.rootState.selectMode(mbtn.modeId);
            }
        }
    }

    // Option chip matching waybar menu items: transparent default, @magenta + #000000 when selected/hovered
    component SegmentChip: Rectangle {
        id: chip
        required property string text
        required property bool selected
        signal clicked()

        readonly property bool isInverted: selected || chipMouse.containsMouse

        implicitWidth: chipLabel.implicitWidth + Math.round(16 * toolbarRoot.uiScale)
        implicitHeight: Math.round(26 * toolbarRoot.uiScale)
        radius: Math.round(6 * toolbarRoot.uiScale)
        color: selected
               ? toolbarRoot.rootState.colMagenta
               : (chipMouse.containsMouse ? "#33bd5eff" : "transparent")
        border.width: selected ? 0 : 1
        border.color: "#35d08fff"

        Behavior on color { ColorAnimation { duration: 100 } }

        GlowText {
            id: chipLabel
            anchors.centerIn: parent
            text: chip.text
            color: chip.selected ? "#000000" : toolbarRoot.rootState.colText
            glowEnabled: !chip.selected
            font.family: toolbarRoot.rootState.fontFamily
            font.pixelSize: Math.round(12 * toolbarRoot.uiScale)
            font.weight: chip.selected ? Font.Black : Font.Normal
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    // Toggle checkbox row matching waybar GTK menu check items
    component ToggleOptionRow: Rectangle {
        id: trow
        required property string label
        required property bool checked
        signal toggled()

        readonly property bool hovered: trowMouse.containsMouse

        Layout.fillWidth: true
        implicitHeight: Math.round(30 * toolbarRoot.uiScale)
        radius: Math.round(6 * toolbarRoot.uiScale)
        color: hovered ? toolbarRoot.rootState.colMagenta : "transparent"

        Behavior on color { ColorAnimation { duration: 100 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Math.round(8 * toolbarRoot.uiScale)
            anchors.rightMargin: Math.round(8 * toolbarRoot.uiScale)
            spacing: Math.round(8 * toolbarRoot.uiScale)

            Rectangle {
                Layout.preferredWidth: Math.round(14 * toolbarRoot.uiScale)
                Layout.preferredHeight: Math.round(14 * toolbarRoot.uiScale)
                radius: Math.round(3 * toolbarRoot.uiScale)
                color: trow.checked
                       ? (trow.hovered ? "#000000" : toolbarRoot.rootState.colMagenta)
                       : "transparent"
                border.width: 1
                border.color: trow.hovered
                              ? "#000000"
                              : (trow.checked ? toolbarRoot.rootState.colMagenta : "#80ffe8e5")

                Text {
                    anchors.centerIn: parent
                    visible: trow.checked
                    text: "✓"
                    color: trow.hovered ? toolbarRoot.rootState.colMagenta : "#000000"
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(10 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }
            }

            GlowText {
                text: trow.label
                color: trow.hovered ? "#000000" : toolbarRoot.rootState.colText
                glowEnabled: !trow.hovered
                horizontalAlignment: Text.AlignLeft
                font.family: toolbarRoot.rootState.fontFamily
                font.pixelSize: Math.round(12 * toolbarRoot.uiScale)
                Layout.fillWidth: true
            }
        }

        MouseArea {
            id: trowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: trow.toggled()
        }
    }

    // -------------------------------------------------------------------------
    // Options Popover (matches waybar/style.css GTK menu: alpha(#000, 0.9),
    // 1px solid alpha(@lavender, 0.35), radius 8, red text-shadow)
    // -------------------------------------------------------------------------
    Rectangle {
        id: optionsPopover
        visible: opacity > 0.01
        opacity: toolbarRoot.rootState.optionsOpen ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        anchors.bottom: toolbarPill.top
        anchors.bottomMargin: Math.round(10 * toolbarRoot.uiScale)
        anchors.right: toolbarPill.right
        anchors.rightMargin: Math.round(12 * toolbarRoot.uiScale)

        width: Math.round(296 * toolbarRoot.uiScale)
        height: optionsCol.implicitHeight + Math.round(24 * toolbarRoot.uiScale)
        radius: Math.round(8 * toolbarRoot.uiScale)
        color: "#e6000000"
        border.width: 1
        border.color: "#59d08fff"

        // Absorb clicks so they never pass through to the canvas
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }

        ColumnLayout {
            id: optionsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.round(12 * toolbarRoot.uiScale)
            spacing: Math.round(9 * toolbarRoot.uiScale)

            // Timer
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(5 * toolbarRoot.uiScale)

                GlowText {
                    text: "󰔛  Timer"
                    strong: true
                    horizontalAlignment: Text.AlignLeft
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                Row {
                    spacing: Math.round(6 * toolbarRoot.uiScale)
                    Repeater {
                        model: [0, 3, 5, 10]
                        delegate: SegmentChip {
                            required property int modelData
                            text: modelData === 0 ? "None" : `${modelData}s`
                            selected: toolbarRoot.rootState.delaySeconds === modelData
                            onClicked: toolbarRoot.rootState.delaySeconds = modelData
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#40d08fff"
            }

            // Recording Audio
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(5 * toolbarRoot.uiScale)

                GlowText {
                    text: "󰕾  Recording Audio"
                    strong: true
                    horizontalAlignment: Text.AlignLeft
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                Row {
                    spacing: Math.round(6 * toolbarRoot.uiScale)
                    Repeater {
                        model: [
                            { id: "none", label: "Off" },
                            { id: "system", label: "System" },
                            { id: "mic", label: "Mic" }
                        ]
                        delegate: SegmentChip {
                            required property var modelData
                            text: modelData.label
                            selected: toolbarRoot.rootState.audioMode === modelData.id
                            onClicked: toolbarRoot.rootState.audioMode = modelData.id
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#40d08fff"
            }

            // Screenshot options
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(2 * toolbarRoot.uiScale)

                GlowText {
                    text: "󰄀  Screenshot"
                    strong: true
                    horizontalAlignment: Text.AlignLeft
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                ToggleOptionRow {
                    label: "Include mouse cursor"
                    checked: toolbarRoot.rootState.includeCursor
                    onToggled: toolbarRoot.rootState.includeCursor = !toolbarRoot.rootState.includeCursor
                }

                ToggleOptionRow {
                    label: "Copy to clipboard"
                    checked: toolbarRoot.rootState.copyToClipboard
                    onToggled: toolbarRoot.rootState.copyToClipboard = !toolbarRoot.rootState.copyToClipboard
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#40d08fff"
            }

            // Paths & shortcuts
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(3 * toolbarRoot.uiScale)

                GlowText {
                    text: toolbarRoot.isRecordMode
                          ? "󰉋  ~/Videos/recordings"
                          : "󰉋  ~/Pictures/screenshots"
                    opacity: 0.78
                    horizontalAlignment: Text.AlignLeft
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                }

                Text {
                    text: "1-6 Mode · S/V Type · Enter Go · Esc Close"
                    color: "#75ffe8e5"
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(10 * toolbarRoot.uiScale)
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Main Floating Control Bar Pill (matches dock/shell.qml & waybar/style.css:
    // alpha(#000, 0.6) + lavender inset box-shadow, no border, red text-shadow)
    // -------------------------------------------------------------------------
    InsetGlowSurface {
        id: toolbarPill
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        uiScale: toolbarRoot.uiScale

        implicitWidth: barRow.implicitWidth + Math.round(28 * toolbarRoot.uiScale)
        implicitHeight: barRow.implicitHeight + Math.round(16 * toolbarRoot.uiScale)
        width: implicitWidth
        height: implicitHeight
        radius: height / 2

        // Absorb pointer events on the bar so they never reach the canvas
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }

        RowLayout {
            id: barRow
            anchors.centerIn: parent
            spacing: Math.round(10 * toolbarRoot.uiScale)

            // Close button
            Rectangle {
                id: closeBtn
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Math.round(30 * toolbarRoot.uiScale)
                implicitHeight: Math.round(30 * toolbarRoot.uiScale)
                radius: implicitWidth / 2
                color: closeMouse.containsMouse ? toolbarRoot.rootState.colMagenta : "transparent"

                Behavior on color { ColorAnimation { duration: 120 } }

                GlowText {
                    anchors.centerIn: parent
                    text: "󰅖"
                    color: closeMouse.containsMouse ? "#000000" : toolbarRoot.rootState.colText
                    glowEnabled: !closeMouse.containsMouse
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(13 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toolbarRoot.rootState.close()
                }
            }

            // Subtle divider
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 1
                implicitHeight: Math.round(38 * toolbarRoot.uiScale)
                color: "#35d08fff"
            }

            // SCREENSHOT GROUP
            Column {
                spacing: Math.round(3 * toolbarRoot.uiScale)

                GlowText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰄀  SCREENSHOT"
                    strong: !toolbarRoot.isRecordMode
                    opacity: !toolbarRoot.isRecordMode ? 1.0 : 0.62
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(10 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                Row {
                    spacing: Math.round(4 * toolbarRoot.uiScale)

                    ModeButton {
                        modeId: "screenshot-screen"
                        iconText: "󰍹"
                        labelText: "Screen"
                        keyHint: "1"
                    }
                    ModeButton {
                        modeId: "screenshot-window"
                        iconText: ""
                        labelText: "Window"
                        keyHint: "2"
                    }
                    ModeButton {
                        modeId: "screenshot-region"
                        iconText: "󰒉"
                        labelText: "Region"
                        keyHint: "3"
                    }
                }
            }

            // Subtle divider
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 1
                implicitHeight: Math.round(38 * toolbarRoot.uiScale)
                color: "#35d08fff"
            }

            // RECORD GROUP
            Column {
                spacing: Math.round(3 * toolbarRoot.uiScale)

                GlowText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰕧  RECORD"
                    strong: toolbarRoot.isRecordMode
                    opacity: toolbarRoot.isRecordMode ? 1.0 : 0.62
                    font.family: toolbarRoot.rootState.fontFamily
                    font.pixelSize: Math.round(10 * toolbarRoot.uiScale)
                    font.weight: Font.Black
                }

                Row {
                    spacing: Math.round(4 * toolbarRoot.uiScale)

                    ModeButton {
                        modeId: "record-screen"
                        iconText: "󰍹"
                        labelText: "Screen"
                        keyHint: "4"
                    }
                    ModeButton {
                        modeId: "record-window"
                        iconText: ""
                        labelText: "Window"
                        keyHint: "5"
                    }
                    ModeButton {
                        modeId: "record-region"
                        iconText: "󰒉"
                        labelText: "Region"
                        keyHint: "6"
                    }
                }
            }

            // Subtle divider
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 1
                implicitHeight: Math.round(38 * toolbarRoot.uiScale)
                color: "#35d08fff"
            }

            // Options + Primary Action
            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: Math.round(8 * toolbarRoot.uiScale)

                // Options toggle button
                Rectangle {
                    id: optionsBtn
                    readonly property bool isInverted: toolbarRoot.rootState.optionsOpen || optionsMouse.containsMouse

                    implicitWidth: optionsBtnRow.implicitWidth + Math.round(18 * toolbarRoot.uiScale)
                    implicitHeight: Math.round(38 * toolbarRoot.uiScale)
                    radius: implicitHeight / 2
                    color: toolbarRoot.rootState.optionsOpen
                           ? toolbarRoot.rootState.colMagenta
                           : (optionsMouse.containsMouse ? "#33bd5eff" : "transparent")

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        id: optionsBtnRow
                        anchors.centerIn: parent
                        spacing: Math.round(6 * toolbarRoot.uiScale)

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: ""
                            color: toolbarRoot.rootState.optionsOpen ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !toolbarRoot.rootState.optionsOpen
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(13 * toolbarRoot.uiScale)
                            font.weight: Font.Black
                        }

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Options"
                            color: toolbarRoot.rootState.optionsOpen ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !toolbarRoot.rootState.optionsOpen
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(12 * toolbarRoot.uiScale)
                            font.weight: Font.Black
                        }

                        // Compact active option indicator (timer / audio)
                        GlowText {
                            visible: toolbarRoot.rootState.delaySeconds > 0
                                     || (toolbarRoot.isRecordMode && toolbarRoot.rootState.audioMode !== "none")
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                const parts = [];
                                if (toolbarRoot.rootState.delaySeconds > 0)
                                    parts.push(`${toolbarRoot.rootState.delaySeconds}s`);
                                if (toolbarRoot.isRecordMode && toolbarRoot.rootState.audioMode === "system")
                                    parts.push("󰕾");
                                else if (toolbarRoot.isRecordMode && toolbarRoot.rootState.audioMode === "mic")
                                    parts.push("󰍬");
                                return `(${parts.join(" ")})`;
                            }
                            color: toolbarRoot.rootState.optionsOpen ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !toolbarRoot.rootState.optionsOpen
                            strong: true
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                            font.weight: Font.Bold
                        }

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: toolbarRoot.rootState.optionsOpen ? "▴" : "▾"
                            color: toolbarRoot.rootState.optionsOpen ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !toolbarRoot.rootState.optionsOpen
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(11 * toolbarRoot.uiScale)
                        }
                    }

                    MouseArea {
                        id: optionsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: toolbarRoot.rootState.optionsOpen = !toolbarRoot.rootState.optionsOpen
                    }
                }

                // Primary Capture / Record button (inset-glow pill by default, solid @magenta + #000000 on hover)
                InsetGlowSurface {
                    id: actionBtn
                    readonly property bool canExecute: toolbarRoot.rootState.canExecuteNow
                    readonly property bool isHovered: canExecute && actionMouse.containsMouse

                    uiScale: toolbarRoot.uiScale
                    implicitWidth: Math.round(104 * toolbarRoot.uiScale)
                    implicitHeight: Math.round(38 * toolbarRoot.uiScale)
                    width: implicitWidth
                    height: implicitHeight
                    radius: height / 2
                    opacity: canExecute ? 1.0 : 0.4
                    color: isHovered ? toolbarRoot.rootState.colMagenta : "#33bd5eff"
                    scale: (canExecute && actionMouse.pressed) ? 0.95 : 1.0

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }

                    Row {
                        anchors.centerIn: parent
                        spacing: Math.round(6 * toolbarRoot.uiScale)

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: toolbarRoot.isRecordMode ? "󰕧" : "󰄀"
                            color: actionBtn.isHovered ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !actionBtn.isHovered
                            strong: true
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(13 * toolbarRoot.uiScale)
                            font.weight: Font.Black
                        }

                        GlowText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: toolbarRoot.isRecordMode ? "Record" : "Capture"
                            color: actionBtn.isHovered ? "#000000" : toolbarRoot.rootState.colText
                            glowEnabled: !actionBtn.isHovered
                            strong: true
                            font.family: toolbarRoot.rootState.fontFamily
                            font.pixelSize: Math.round(13 * toolbarRoot.uiScale)
                            font.weight: Font.Black
                        }
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: actionBtn.canExecute ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: {
                            if (actionBtn.canExecute)
                                toolbarRoot.rootState.executeActiveCapture();
                        }
                    }
                }
            }
        }
    }
}
