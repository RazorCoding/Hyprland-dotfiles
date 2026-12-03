#!/bin/bash
# Left-click action for the waybar bluetooth module: turn the adapter on.
# Then right-click to pick a device to connect.
set -u

notify() {
    command -v notify-send >/dev/null 2>&1 && notify-send -a Bluetooth -i bluetooth "$1" "$2"
}

powered=$(timeout 5 bluetoothctl show 2>/dev/null | awk '/^[[:space:]]*Powered:/ {print $2; exit}')

if [ "$powered" = "yes" ]; then
    exit 0
fi

if timeout 10 bluetoothctl power on >/dev/null 2>&1; then
    notify "Bluetooth" "Bluetooth on — right-click to connect a device"
else
    notify "Bluetooth" "Could not turn Bluetooth on (check rfkill)"
    exit 1
fi
