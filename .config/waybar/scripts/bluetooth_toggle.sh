#!/bin/bash
# Left-click action for the waybar bluetooth module.
# Connects/disconnects a paired device instead of toggling the adapter power.
set -u

MAC="${1:-22:99:35:E6:50:44}"
NAME=""
BATTERY=""

notify() {
    command -v notify-send >/dev/null 2>&1 && notify-send -a Bluetooth -i bluetooth "$1" "$2"
}

is_connected() {
    timeout 5 bluetoothctl info "$MAC" 2>/dev/null | grep -q "Connected: yes"
}

if ! timeout 8 bluetoothctl info "$MAC" >/dev/null 2>&1; then
    notify "Bluetooth" "Device $MAC is not known"
    exit 1
fi

powered=$(timeout 5 bluetoothctl show 2>/dev/null | awk '/^[[:space:]]*Powered:/ {print $2; exit}')

if [ "$powered" != "yes" ]; then
    if ! timeout 10 bluetoothctl power on >/dev/null 2>&1; then
        notify "Bluetooth" "Could not power on the adapter"
        exit 1
    fi
    sleep 1
fi

info=$(timeout 5 bluetoothctl info "$MAC" 2>/dev/null)
NAME=$(printf '%s\n' "$info" | sed -n 's/^[[:space:]]*Name:[[:space:]]*//p' | head -n 1)
[ -z "$NAME" ] && NAME="$MAC"

if is_connected; then
    timeout 10 bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true
    sleep 1
    if is_connected; then
        notify "$NAME" "Could not disconnect"
        exit 1
    fi
    notify "$NAME" "Disconnected"
else
    # bluetoothctl can return a failure while the device is still waking up,
    # so retry a couple of times and trust the actual Connected state.
    attempt=1
    while [ "$attempt" -le 3 ]; do
        timeout 20 bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
        sleep 1
        is_connected && break
        attempt=$((attempt + 1))
        sleep 2
    done

    if is_connected; then
        info=$(timeout 5 bluetoothctl info "$MAC" 2>/dev/null)
        BATTERY=$(printf '%s\n' "$info" | sed -n 's/.*Battery Percentage:.*(\([0-9]\{1,3\}\)).*/\1/p' | head -n 1)
        if [ -n "$BATTERY" ]; then
            notify "$NAME" "Connected — battery ${BATTERY}%"
        else
            notify "$NAME" "Connected"
        fi
    else
        notify "$NAME" "Failed to connect — turn it on and keep it nearby"
        exit 1
    fi
fi
