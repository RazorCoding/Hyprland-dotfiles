#!/bin/bash
# Right-click action for the waybar network module.
# Scans for Wi-Fi networks and provides radio/rfkill controls.
set -u

notify() {
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Wi-Fi" -i network-wireless "$1" "$2"
}

if ! command -v nmcli >/dev/null 2>&1; then
    notify "Wi-Fi" "nmcli not found"
    exit 1
fi

WIFI_DEV=$(nmcli -t -f DEVICE,TYPE device status 2>/dev/null | awk -F: '$2=="wifi" {print $1; exit}')
if [ -z "$WIFI_DEV" ]; then
    notify "Wi-Fi" "No Wi-Fi device found"
    exit 1
fi

radio_state=$(nmcli radio wifi 2>/dev/null || echo unknown)

lines=""
if [ "$radio_state" != "disabled" ]; then
    # Use the cached scan results so the menu opens instantly.
    lines=$(nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null)

    if [ -z "$lines" ]; then
        # No cache yet: do one scan so the first open isn't empty.
        lines=$(timeout 8 nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan yes 2>/dev/null)
    else
        # Refresh the cache in the background for the next open.
        timeout 15 nmcli device wifi rescan >/dev/null 2>&1 &
    fi
fi

declare -A best secs use
while IFS= read -r line; do
    [ -z "$line" ] && continue

    inuse=${line%%:*}
    rest=${line#*:}
    sec=${rest##*:}
    rest2=${rest%:*}
    signal=${rest2##*:}
    ssid=${rest2%:*}
    ssid=${ssid//\\:/:}

    [ -z "$ssid" ] && continue

    if [ -z "${best[$ssid]+x}" ]; then
        best[$ssid]=$signal
        secs[$ssid]=$sec
        use[$ssid]=$inuse
    else
        if [ "$signal" -gt "${best[$ssid]}" ]; then
            best[$ssid]=$signal
            secs[$ssid]=$sec
        fi
        [ "$inuse" = "*" ] && use[$ssid]="*"
    fi
done <<< "$lines"

entries=()
declare -A entry_ssid entry_sec entry_use

while IFS=$'\t' read -r sig ssid sec useflag; do
    [ -z "${ssid:-}" ] && continue
    sec_label="$sec"
    [ "$sec_label" = "--" ] && sec_label="open"

    if [ "$useflag" = "*" ]; then
        marker="●"
    else
        marker="○"
    fi

    label="$marker $ssid    ${sig}%    $sec_label"
    entries+=("$label")
    entry_ssid["$label"]=$ssid
    entry_sec["$label"]=$sec
    entry_use["$label"]=$useflag
done < <(
    for ssid in "${!best[@]}"; do
        printf '%s\t%s\t%s\t%s\n' "${best[$ssid]}" "$ssid" "${secs[$ssid]}" "${use[$ssid]:-}"
    done | sort -rn
)

if [ "${#entries[@]}" -eq 0 ]; then
    entries+=("No networks found")
fi

entries+=("⟳ Rescan networks")
entries+=("⏻ Turn Wi-Fi radio off")
entries+=("⏻ Turn Wi-Fi radio on")
entries+=("🔓 rfkill unblock Wi-Fi")
entries+=("🔒 rfkill block Wi-Fi")

choice=$(printf '%s\n' "${entries[@]}" | wofi --dmenu --prompt "Wi-Fi network")
[ -z "$choice" ] && exit 0

run_rfkill() {
    local action=$1
    if rfkill "$action" wifi >/dev/null 2>&1; then
        return 0
    fi
    pkexec rfkill "$action" wifi >/dev/null 2>&1
}

case "$choice" in
    "No networks found")
        exit 0
        ;;
    "⟳ Rescan networks")
        timeout 25 nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan yes >/dev/null 2>&1
        exec "$0"
        ;;
    "⏻ Turn Wi-Fi radio off")
        if timeout 10 nmcli radio wifi off >/dev/null 2>&1; then
            notify "Wi-Fi" "Radio off"
        else
            notify "Wi-Fi" "Could not turn the radio off"
        fi
        exit 0
        ;;
    "⏻ Turn Wi-Fi radio on")
        if timeout 10 nmcli radio wifi on >/dev/null 2>&1; then
            notify "Wi-Fi" "Radio on"
        else
            notify "Wi-Fi" "Could not turn the radio on (check rfkill)"
        fi
        exit 0
        ;;
    "🔓 rfkill unblock Wi-Fi")
        if run_rfkill unblock; then
            nmcli radio wifi on >/dev/null 2>&1
            notify "Wi-Fi" "rfkill: Wi-Fi unblocked"
        else
            notify "Wi-Fi" "rfkill unblock failed"
        fi
        exit 0
        ;;
    "🔒 rfkill block Wi-Fi")
        if run_rfkill block; then
            notify "Wi-Fi" "rfkill: Wi-Fi blocked"
        else
            notify "Wi-Fi" "rfkill block failed"
        fi
        exit 0
        ;;
esac

ssid=${entry_ssid[$choice]:-}
[ -z "$ssid" ] && exit 0
sec=${entry_sec[$choice]:-}
useflag=${entry_use[$choice]:-}

if [ "$useflag" = "*" ]; then
    out=$(timeout 20 nmcli device disconnect "$WIFI_DEV" 2>&1)
    if [ $? -eq 0 ]; then
        notify "$ssid" "Disconnected"
    else
        notify "$ssid" "Could not disconnect: $out"
        exit 1
    fi
    exit 0
fi

# Connecting needs the radio on.
nmcli radio wifi on >/dev/null 2>&1

# Is there an existing NetworkManager profile for this SSID?
saved="no"
while IFS=: read -r name type _; do
    [ "${type:-}" = "wifi" ] || continue
    name=${name//\\:/:}
    if [ "$name" = "$ssid" ]; then
        saved="yes"
        break
    fi
done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null)

if [ "$saved" = "yes" ]; then
    out=$(timeout 40 nmcli connection up id "$ssid" 2>&1)
    rc=$?
elif [ "$sec" = "--" ]; then
    out=$(timeout 40 nmcli device wifi connect "$ssid" 2>&1)
    rc=$?
else
    pass=$(wofi --password --prompt "Password for $ssid")
    [ -z "$pass" ] && exit 0
    out=$(timeout 40 nmcli device wifi connect "$ssid" password "$pass" 2>&1)
    rc=$?
fi

if [ "$rc" -eq 0 ]; then
    notify "$ssid" "Connected"
else
    notify "$ssid" "Failed to connect: $out"
    exit 1
fi
