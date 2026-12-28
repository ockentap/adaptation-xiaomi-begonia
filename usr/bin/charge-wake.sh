#!/bin/sh
# Wake the screen when a charger is connected (Droidian/Phosh on xiaomi-begonia).
# Phoc exposes wlr-output-power-management; wlr-randr --on unblanks the panel.
uid=32011
for f in /run/user/$uid/wayland-*; do
    [ -S "$f" ] || continue
    case "$f" in *.lock) continue;; esac
    WD="${f##*/}"
done
[ -n "$WD" ] || WD=wayland-0
OUT=$(runuser -u droidian -- env XDG_RUNTIME_DIR=/run/user/$uid WAYLAND_DISPLAY=$WD wlr-randr 2>/dev/null | awk '/^[A-Za-z0-9]/ {print $1; exit}')
[ -n "$OUT" ] || OUT=HWCOMPOSER-1
exec runuser -u droidian -- env XDG_RUNTIME_DIR=/run/user/$uid WAYLAND_DISPLAY=$WD wlr-randr --output "$OUT" --on
