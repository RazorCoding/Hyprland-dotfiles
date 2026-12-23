#!/bin/bash

if bluetoothctl show | grep -q "Powered: yes"; then
    if bluetoothctl info 22:99:35:E6:50:44 | grep -q "Connected: yes"; then
        echo '{"text":"\uf294","class":"connected"}'
    else
        echo '{"text":"\uf293","class":"on"}'
    fi
else
    echo '{"text":"\uf293","class":"off"}'
fi
