#!/bin/bash

if bluetoothctl show | grep -q "Powered: yes"; then
    bluetoothctl power off
else
    bluetoothctl power on
    sleep 1
    bluetoothctl connect 22:99:35:E6:50:44
fi
