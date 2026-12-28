#!/bin/sh
# Droidian begonia: battery charge limit for always-on use.
#
# Settings live in GSettings schema org.droidian.begonia.power:
#   charge-limit-enabled  (bool)   stop charging at the limit
#   charge-limit          (int %)  20..95, resume 5 % below the limit
# The GNOME Settings Power panel (gnome-control-center) toggles these.
#
# Uses the MTK charger input_suspend switch:
#   input_suspend = 1 -> charger input cut off, 0 -> charging allowed
BAT=/sys/class/power_supply/battery
USER_NAME=${CHARGE_CAP_USER:-droidian}
UID_=$(id -u "$USER_NAME" 2>/dev/null)
SCHEMA=org.droidian.begonia.power

gs() {
  runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR=/run/user/$UID_ \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$UID_/bus \
    gsettings get $SCHEMA "$1" 2>/dev/null
}

while :; do
  en=$(gs charge-limit-enabled)
  lim=$(gs charge-limit)

  case "$en" in true|True|TRUE) en=1;; *) en=0;; esac
  lim=${lim:-50}
  case "$lim" in ''|*[!0-9]*) lim=50;; esac

  sus=$(cat $BAT/input_suspend 2>/dev/null)
  if [ "$en" != 1 ]; then
    [ "$sus" = 1 ] && echo 0 > $BAT/input_suspend
    sleep 15
    continue
  fi

  cap=$(cat $BAT/capacity 2>/dev/null)
  ac=$(cat /sys/class/power_supply/ac/online 2>/dev/null)
  up=$(cat /sys/class/power_supply/usb/present 2>/dev/null)
  res=$((lim - 5))

  if [ "$ac" != "1" ] && [ "$up" != "1" ]; then
    # on battery: make sure charging is not blocked
    [ "$sus" = "1" ] && echo 0 > $BAT/input_suspend
  elif [ "$cap" -ge "$lim" ] && [ "$sus" = "0" ]; then
    echo 1 > $BAT/input_suspend
  elif [ "$cap" -le "$res" ] && [ "$sus" = "1" ]; then
    echo 0 > $BAT/input_suspend
  fi

  sleep 15
done
