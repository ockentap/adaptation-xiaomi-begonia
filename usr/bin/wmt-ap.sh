#!/bin/sh
# MediaTek gen4m (MT6631) wifi: the AP interface (ap0) does not exist until the
# chip is switched to AP mode by writing "AP" to /dev/wmtWifi. Without ap0 the
# hotspot cannot start (NetworkManager: "device is not available").
for i in $(seq 1 90); do
    [ -e /dev/wmtWifi ] && break
    sleep 1
done
[ -e /dev/wmtWifi ] || exit 0
echo AP > /dev/wmtWifi
