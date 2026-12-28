#!/bin/sh
# begonia-mobile-net: keep the cellular (modem) stack in sync with
# NetworkManager's WWAN radio switch:
#   GNOME Settings -> Mobile Broadband -> "Enable Mobile Network"
#   which is the same as `nmcli radio wwan on|off`.
#
# Enabled  -> bring up rild in the Android container (init service, only
#             startable via ctl.start since mtkrild.rc marks it disabled),
#             then ofono and ModemManager (ofono2mm).
# Disabled -> stop ModemManager, ofono and rild. rild often stays in
#             "stopping" and keeps spinning CPU, so it gets a SIGKILL
#             fallback.
#
# Do not start rild at boot: the mtkrild.rc overlay disables it, this script
# is the only thing that starts/stops it.
RIL=vendor.ril-daemon-mtk
LXC="lxc-attach -n android"

log() { echo "begonia-mobile-net: $*"; }

while :; do
  want=$(nmcli -t radio wwan 2>/dev/null)
  st=$($LXC -- /system/bin/getprop init.svc.$RIL 2>/dev/null)

  if [ "$want" = "enabled" ]; then
    if [ "$st" = "stopping" ]; then
      # stuck shutdown: clear it before starting again
      pkill -9 -x mtkfusionrild 2>/dev/null
      sleep 1
      st=$($LXC -- /system/bin/getprop init.svc.$RIL 2>/dev/null)
    fi
    if [ "$st" != "running" ]; then
      log "starting $RIL"
      $LXC -- /system/bin/setprop ctl.start $RIL
    fi
    systemctl is-active --quiet ofono || { log "starting ofono"; systemctl start ofono; }
    systemctl is-active --quiet ModemManager || { log "starting ModemManager"; systemctl start ModemManager; }
  else
    if systemctl is-active --quiet ModemManager; then log "stopping ModemManager"; systemctl stop ModemManager; fi
    if systemctl is-active --quiet ofono; then log "stopping ofono"; systemctl stop ofono; fi
    if [ "$st" != "stopped" ] && [ -n "$st" ]; then
      log "stopping $RIL"
      $LXC -- /system/bin/setprop ctl.stop $RIL
      sleep 2
      [ "$($LXC -- /system/bin/getprop init.svc.$RIL 2>/dev/null)" = "stopped" ] || pkill -9 -x mtkfusionrild 2>/dev/null
    fi
  fi

  sleep 5
done
