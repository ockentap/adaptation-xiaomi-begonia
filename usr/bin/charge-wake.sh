#!/bin/sh
# Android-style screen-on-when-charging for Droidian/Phosh on xiaomi-begonia:
# when a charger is connected, wake the screen for ~15 s; if the user did not
# interact during that time, blank (and lock) again via phosh's screensaver API.
uid=32011

asuser() {
    runuser -u droidian -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" "$@"
}

# wake: unblank through org.gnome.ScreenSaver so phosh's state stays consistent
asuser gdbus call --session --dest org.gnome.ScreenSaver --object-path /org/gnome/ScreenSaver --method org.gnome.ScreenSaver.SetActive false >/dev/null 2>&1 || exit 0

# arm a user-activity watch
asuser gdbus call --session --dest org.gnome.Mutter.IdleMonitor --object-path /org/gnome/Mutter/IdleMonitor/Core --method org.gnome.Mutter.IdleMonitor.AddUserActiveWatch >/dev/null 2>&1

# keep the screen on if the user interacts within 15 s; blank again otherwise
if asuser timeout 15 gdbus monitor --session --dest org.gnome.Mutter.IdleMonitor --object-path /org/gnome/Mutter/IdleMonitor/Core 2>/dev/null | grep -q WatchFired; then
    exit 0
fi

asuser gdbus call --session --dest org.gnome.ScreenSaver --object-path /org/gnome/ScreenSaver --method org.gnome.ScreenSaver.SetActive true >/dev/null 2>&1
