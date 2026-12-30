#!/bin/sh
# gnome-software-reaper: kill gnome-software 30 s after its window is no longer
# the activated (in-view) Wayland toplevel.  Phosh leaves gnome-software
# (--gapplication-service) alive and busy after you go home, so reap it.
IDLE_LIMIT=30
POLL=5
STATE=/run/user/$(id -u)/gnome-software-reaper.idle
idle=0
while true; do
    if pgrep -x gnome-software >/dev/null 2>&1; then
        if wl-toplevels 2>/dev/null | \
             awk -F'\t' '$1=="org.gnome.Software" && $3 ~ /A/ {f=1} END {exit !f}'; then
            idle=0
        else
            idle=$((idle + POLL))
            if [ "$idle" -ge "$IDLE_LIMIT" ]; then
                pkill -x gnome-software
                idle=0
            fi
        fi
    else
        idle=0
    fi
    echo "$idle" > "$STATE" 2>/dev/null || true
    sleep "$POLL"
done
