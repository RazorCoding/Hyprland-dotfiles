#!/bin/bash
# Right-click action for the waybar bluetooth module.
# Shows a wofi menu of known devices; picking one connects/disconnects it.
set -u

TOGGLE="$HOME/.config/waybar/scripts/bluetooth_toggle.sh"

notify() {
    command -v notify-send >/dev/null 2>&1 && notify-send -a Bluetooth -i bluetooth "$1" "$2"
}

powered=$(timeout 5 bluetoothctl show 2>/dev/null | awk '/^[[:space:]]*Powered:/ {print $2; exit}')
if [ "$powered" != "yes" ]; then
    timeout 10 bluetoothctl power on >/dev/null 2>&1 || {
        notify "Bluetooth" "Could not power on the adapter"
        exit 1
    }
    sleep 1
fi

entries=()
while read -r _ mac _; do
    [ -z "${mac:-}" ] && continue
    info=$(timeout 5 bluetoothctl info "$mac" 2>/dev/null)
    name=$(printf '%s\n' "$info" | sed -n 's/^[[:space:]]*Name:[[:space:]]*//p' | head -n 1)
    [ -z "$name" ] && name="$mac"

    if printf '%s\n' "$info" | grep -q "Connected: yes"; then
        marker="●"
    else
        marker="○"
    fi
    entries+=("$marker $name  —  $mac")
done < <(timeout 5 bluetoothctl devices)

if [ "${#entries[@]}" -eq 0 ]; then
    entries+=("No known devices — pair one first")
fi
entries+=("⏻ Turn Bluetooth off")

choice=$(printf '%s\n' "${entries[@]}" | wofi --dmenu --prompt "Bluetooth device")

[ -z "$choice" ] && exit 0

if [ "$choice" = "⏻ Turn Bluetooth off" ]; then
    timeout 10 bluetoothctl power off >/dev/null 2>&1 \
        && notify "Bluetooth" "Turned off" \
        || notify "Bluetooth" "Could not turn Bluetooth off"
    exit 0
fi

mac=$(printf '%s' "$choice" | grep -oE '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' | head -n 1)
[ -z "$mac" ] && exit 0

exec "$TOGGLE" "$mac"
