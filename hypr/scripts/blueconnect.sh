#!/bin/bash

devices=$(bluetoothctl devices 2>/dev/null | grep '^Device')

if [[ -z "$devices" ]]; then
    echo "No paired devices found."
    exit 1
fi

connected_macs=$(bluetoothctl devices Connected 2>/dev/null | awk '/^Device/ {print $2}')

icon_connected="󰂰"
icon_disconnected="󰂲"

menu=$(while IFS= read -r line; do
    read -r _ mac name <<< "$line"
    if grep -Fxq "$mac" <<< "$connected_macs"; then
        printf '%s  %s (%s)\n' "$icon_connected" "$name" "$mac"
    else
        printf '%s  %s (%s)\n' "$icon_disconnected" "$name" "$mac"
    fi
done <<< "$devices")

# Present interactive selector
selection=$(printf '%s\n' "$menu" | wofi --show dmenu --normal-window --prompt "Toggle Bluetooth device")

if [[ -z "$selection" ]]; then
    echo "No selection made."
    exit 1
fi

# Extract MAC address and device name
mac=$(grep -oE '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' <<< "$selection" | tail -n 1)
name=$(sed -E "s/^(${icon_connected}|${icon_disconnected})  //; s/ \\(([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\\)\$//" <<< "$selection")

if bluetoothctl info "$mac" 2>/dev/null | grep -q 'Connected: yes'; then
    echo "Disconnecting from $name ($mac)..."
    bluetoothctl disconnect "$mac"
else
    echo "Connecting to $name ($mac)..."
    bluetoothctl connect "$mac"
fi

