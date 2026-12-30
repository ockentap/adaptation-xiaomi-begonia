#!/bin/sh
# gnome-software-reaper: only reap gnome-software when the user has closed its
# window (no org.gnome.Software toplevel left) but the --gapplication-service
# process is still running hidden in the background.  As long as its window /
# task exists (even if unfocused, or the screen is locked) leave it alone.
IDLE_LIMIT=30
POLL=5
STATE=/run/user/$(id -u)/gnome-software-reaper.idle
idle=0
while true; do
    if pgrep -x gnome-software >/dev/null 2>&1; then
        if wl-toplevels 2>/dev/null | \
             awk -F'\t' '$1=="org.gnome.Software" {f=1} END {exit !f}'; then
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
