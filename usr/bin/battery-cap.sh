#!/bin/sh
# Droidian begonia: battery charge limit for always-on use.
#
# Settings live in GSettings schema org.droidian.begonia.power:
#   charge-limit-enabled  (bool)   stop charging at the limit
#   charge-limit          (int %)  20..95, resume 5 % below the limit
# The GNOME Settings Power panel (gnome-control-center) toggles these.
#
# Mechanism: the MTK charger thermal current-limit nodes
#   /sys/devices/platform/charger/{chg1_current,chg2_current,input_current}
# are uA limits written in hex; 0xFFFFFFFF (-1) = unlimited.
# NOTE: the store handler does kstrtouint(buf, 16, &reg) and ignores the
# return value, so writing the decimal string "4294967295" overflows
# 0xFFFFFFFF (ERANGE -> reg stays 0) and BLOCKS charging. Always write hex
# "ffffffff" to unlimit.
# Writing 0 makes dual_swchg_select_charging_current_limit() compute
# charging_current_limit = 0 and dual_swchg_turn_on_charging() then sets
# chg1_enable = chg2_enable = false. The dual-switch charging algorithm
# re-reads these values on every charger-thread loop (~10 s), so the block
# sticks (verified: the charger IC stays disabled, Ibat ~ 0).
#
# Status flag: battery/input_suspend=1 is written *as well* while blocked.
# It only calls do_charging(false) once and does NOT hold charging off by
# itself (mtk_dual_switch_chr_err() recovers to CHR_CC on the next loop when
# the temperature is normal) -- but it makes the kernel send
# CHARGER_NOTIFY_ERROR so battery/status reads "Not charging" instead of
# "Charging". The thermal-limit 0 is what actually blocks.
#
# NOT usable for a charge cap:
#   battery/charge_control_limit (0..16) -- read-only (0444, property_is_writeable
#     only allows input_suspend) thermal mitigation level (system_temp_level);
#     it picks an input-current cap from the DTS thermal-mitigation tables
#     (1 = highest cap ... 15 = lowest; 0 = no limit), it never stops charging.
#
# Early boot: /var/lib/battery-cap/last stores "en lim" from the session.
# battery-cap-early.service runs this script with "early" before the user
# session (and the GSettings bus it needs) is up, so a charge that was
# capped before shutdown stays capped from the first second after boot --
# otherwise the phone charges for ~2 min until battery-cap.service starts.
CHG=/sys/devices/platform/charger
BAT=/sys/class/power_supply/battery
USER_NAME=${CHARGE_CAP_USER:-droidian}
UID_=$(id -u "$USER_NAME" 2>/dev/null)
SCHEMA=org.droidian.begonia.power
STATE=/run/battery-cap.state
SAVED=/run/battery-cap.saved
CONF_DIR=/var/lib/battery-cap
CONF=$CONF_DIR/last
NODES="chg1_current chg2_current input_current"

gs() {
  runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR=/run/user/$UID_ \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$UID_/bus \
    gsettings get $SCHEMA "$1" 2>/dev/null
}

write_all() {
  for n in $NODES; do
    [ -w "$CHG/$n" ] && echo "$1" > "$CHG/$n"
  done
}

is_plugged() {
  for p in ac/online usb/online; do
    [ "$(cat /sys/class/power_supply/$p 2>/dev/null)" = 1 ] && return 0
  done
  return 1
}

# remember the limits we replace so we can restore them (normally all -1)
save_current() {
  : > "$SAVED"
  for n in $NODES; do
    v=$(cat "$CHG/$n" 2>/dev/null)
    case "$v" in ''|*[!0-9]*) v=4294967295 ;; esac
    [ "$v" = 0 ] && v=4294967295
    echo "$n $v" >> "$SAVED"
  done
}

restore_saved() {
  if [ -s "$SAVED" ]; then
    while read -r n v; do
      [ "$v" = 0 ] && v=4294967295
      hex=$(printf '%x' "$v" 2>/dev/null)
      [ -n "$hex" ] || hex=ffffffff
      [ -w "$CHG/$n" ] && echo "$hex" > "$CHG/$n"
    done < "$SAVED"
    rm -f "$SAVED"
  else
    write_all ffffffff
  fi
}

block() {
  [ "$(cat $STATE 2>/dev/null)" = blocked ] || {
    save_current
    echo blocked > $STATE
  }
  write_all 0
  echo 1 > $BAT/input_suspend 2>/dev/null   # makes battery/status = Not charging
}

unblock() {
  if [ "$(cat $STATE 2>/dev/null)" = blocked ]; then
    restore_saved
    echo 0 > $BAT/input_suspend 2>/dev/null
    echo allowed > $STATE
  fi
}

# one-shot mode for battery-cap-early.service: no session bus yet, use the
# cached settings from the last session
if [ "$1" = early ]; then
  [ -r "$CONF" ] || { echo "early: no $CONF"; exit 0; }
  read -r en lim < "$CONF"
  case "$en" in 1|true|True|TRUE) ;; *) echo "early: disabled ($en)"; exit 0 ;; esac
  case "$lim" in ''|*[!0-9]*) echo "early: bad limit '$lim'"; exit 0 ;; esac
  # capacity may still be 0 right after the charger driver probes: retry
  i=0
  while [ "$i" -lt 8 ]; do
    cap=$(cat $BAT/capacity 2>/dev/null)
    case "$cap" in
      ''|*[!0-9]*) cap=0 ;;
    esac
    [ "$cap" -gt 0 ] && break
    i=$((i + 1))
    sleep 1
  done
  echo "early: en=$en lim=$lim cap=$cap (waited ${i}s)"
  # no plugged check here: at this point in boot the charger-type detection
  # may not have set usb/online yet; blocking while unplugged is harmless
  if [ "$cap" -ge "$lim" ]; then
    block
    echo "early: blocked (lim=$(cat $CHG/chg1_current 2>/dev/null))"
  fi
  exit 0
fi

while :; do
  # stale legacy flag left over while not blocked
  if [ "$(cat $BAT/input_suspend 2>/dev/null)" = 1 ] &&
     [ "$(cat $STATE 2>/dev/null)" != blocked ]; then
    echo 0 > $BAT/input_suspend
  fi

  en=$(gs charge-limit-enabled)
  lim=$(gs charge-limit)

  case "$en" in true|True|TRUE) en=1 ;; *) en=0 ;; esac
  lim=${lim:-50}
  case "$lim" in ''|*[!0-9]*) lim=50 ;; esac

  if [ "$(cat $CONF 2>/dev/null)" != "$en $lim" ]; then
    mkdir -p "$CONF_DIR" 2>/dev/null
    echo "$en $lim" > "$CONF" 2>/dev/null
  fi

  cap=$(cat $BAT/capacity 2>/dev/null)
  res=$((lim - 5))

  if [ "$en" != 1 ]; then
    unblock
  elif is_plugged && [ "${cap:-0}" -ge "$lim" ]; then
    block
  elif [ "${cap:-0}" -le "$res" ]; then
    unblock
  fi

  sleep 15
done
