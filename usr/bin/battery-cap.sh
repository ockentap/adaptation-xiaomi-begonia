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
# sticks (verified: the charger IC stays disabled, current_now ~ 0).
#
# NOT usable for a charge cap:
#   battery/input_suspend=1  -- charger_manager_set_input_suspend() only calls
#     do_charging(false) once (state CHR_ERROR); on the next charger-thread
#     loop mtk_dual_switch_chr_err() sees can_charging && temp normal, sets the
#     state back to CHR_CC and dual_swchg_turn_on_charging() re-enables the
#     charger within ~10 s. (That is why the battery kept charging to 100 %.)
#   battery/charge_control_limit (0..16) -- read-only (0444, property_is_writeable
#     only allows input_suspend) thermal mitigation level (system_temp_level);
#     it picks an input-current cap from the DTS thermal-mitigation tables
#     (1 = highest cap ... 15 = lowest; 0 = no limit), it never stops charging.
CHG=/sys/devices/platform/charger
BAT=/sys/class/power_supply/battery
USER_NAME=${CHARGE_CAP_USER:-droidian}
UID_=$(id -u "$USER_NAME" 2>/dev/null)
SCHEMA=org.droidian.begonia.power
STATE=/run/battery-cap.state
SAVED=/run/battery-cap.saved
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
}

unblock() {
  if [ "$(cat $STATE 2>/dev/null)" = blocked ]; then
    restore_saved
    echo allowed > $STATE
  fi
}

while :; do
  # legacy input_suspend from older versions: clear it, it does nothing useful
  [ "$(cat $BAT/input_suspend 2>/dev/null)" = 1 ] && echo 0 > $BAT/input_suspend

  en=$(gs charge-limit-enabled)
  lim=$(gs charge-limit)

  case "$en" in true|True|TRUE) en=1 ;; *) en=0 ;; esac
  lim=${lim:-50}
  case "$lim" in ''|*[!0-9]*) lim=50 ;; esac

  cap=$(cat $BAT/capacity 2>/dev/null)
  plugged=0
  for p in ac/online usb/online; do
    [ "$(cat /sys/class/power_supply/$p 2>/dev/null)" = 1 ] && plugged=1
  done
  res=$((lim - 5))

  if [ "$en" != 1 ]; then
    unblock
  elif [ "$plugged" = 1 ] && [ "${cap:-0}" -ge "$lim" ]; then
    block
  elif [ "${cap:-0}" -le "$res" ]; then
    unblock
  fi

  sleep 15
done
