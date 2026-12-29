# xiaomi-begonia Adaptation Files for Droidian:

## What's works

### Camera: 

With droidian-camera & gst backend it's working

### Sensors:

* Brightness control: ✔

* Rotation: ✔

* Fingerprint: ✔

* Auto brightness: ❌

* Proximity: ✔

* Vibration ✔

### Cellular:

* Calls: ✔

* Data: ✔

* SMS: ✔

* Carrier info: ✔

* Dual SIM: ✔

* MMS: ✔

### Sound:

* Speaker: ✔

* Microphone: ✔

* Headphones: ✔

* Volume control: ✔

* Bluetooth Headphones: ✔

* Call audio: ✔

### Network:

* WiFi: ✔

* Bluetooth: ✔

* Hotspot: ✔ (AP interface ap0 via `echo AP > /dev/wmtWifi`, `wmt-ap.service`; manual start only — start it before turning the GNOME hotspot on, `echo STA > /dev/wmtWifi` returns to wifi-client. Don't enable at boot: AP mode kills wlan0 station mode, and the phone booted into AP mode + the autoconnecting Phosh Hotspot profile with no LAN access.)

* NFC: ✔

### Misc:

* SDcard: ✔

* Waydroid: ✔

* GPS: ✔(partialy)

* Encryption: ❌

* MTP: ✔

## Thanks to:

* Rúben Carneiro (https://github.com/rubencarneiro)

* Sohrab Behdani (https://github.com/behdanisohrab)

* NotKit (https://github.com/NotKit)

* https://github.com/droidian-mt6765/adaptation-droidian-garden

* https://github.com/dyingwillow/droidian-rosemary

* https://gitlab.com/ubports/porting/community-ports/android10/xiaomi-redmi-note-8-pro/xiaomi-begonia/

* https://github.com/rubencarneiro/adaptation-xiaomi-begonia

## Links:
Support Group: https://t.me/begonia_linux/

Kernel: https://github.com/begonia-linux/linux-android-begonia

Organization link: https://github.com/begonia-linux

## Contributors: 
* Halhadus (https://github.com/Halhadus) (Main porter)

* rifux (https://github.com/rifux) (Second main porter)

## Notes

* Screen blank: default `idle-delay` is 30 s (`usr/share/glib-2.0/schemas/90_begonia-idle-delay.gschema.override`).
* Helium: `usr/local/bin/helium` runs Chromium on the x11 ozone platform (Xwayland) with ANGLE `gl-egl` (Mali GPU via libhybris EGL); it is the default browser (`etc/xdg/mimeapps.list`).
* Colours (red/blue swap): Xwayland runs with GLX disabled (`usr/local/bin/xwayland-noglx` + `etc/environment.d/20-xwayland-noglx.conf`, `WLR_XWAYLAND`) so Chromium uses the standard ARGB visual instead of an RGBA-order one whose presentation Xwayland gets wrong.
* libhybris: the EGL fixes this relies on (`eglGetConfigAttrib` using the real display, plus the ported x11 EGL platform and `--enable-x11`) live in **https://github.com/ockentap/libhybris**, branch **`begonia/x11-egl`** (based on `droidian/libhybris` `feature/next/lindroid-drm`). Rebuild and ship that branch together with this package for a coherent image. Also on that branch: the Wayland EGL `finishSwap()` no longer blocks on the previous `wl_surface.frame` callback — combined with GTK4's own frame-callback throttling it cost 2–3 vsyncs per frame (Software scrolled at ~20 fps). NOTE: measured result was NOT 60 fps — see the scroll benchmark notes at the end of this README. Rebuild the 0.0.5.53 distro packages from that branch (keeps the distro version, so apt stays consistent).
* gnome-control-center charge-limit: **https://github.com/ockentap/gnome-control-center**, branch `charge-limit` (upstream PR droidian/gnome-control-center#17).
* Battery charge limit: `usr/bin/battery-cap.sh` (systemd `battery-cap.service`, GSettings `org.droidian.begonia.power` `charge-limit-enabled` / `charge-limit`). It stops charging by writing `0` to `/sys/devices/platform/charger/{chg1_current,chg2_current,input_current}` (mtk_charger thermal current limits, hex µA, `ffffffff` = unlimited) — the dual-switch algorithm then sets `chg1_enable = chg2_enable = false` and keeps it off. `battery/input_suspend=1` does NOT hold: `mtk_dual_switch_chr_err()` recovers to `CHR_CC` on the next charger-thread loop when temperature is normal, re-enabling charging within ~10 s (that is why the battery kept charging to 100 %). `battery/charge_control_limit` (0..16) is read-only and only selects a thermal input-current cap (0 = unlimited, 1..15 = DTS table step), it never stops charging. The node store parses with `kstrtouint(buf, 16, &reg)` and keeps `reg` on error, so write hex `ffffffff` (not decimal `4294967295`, which overflows to 0 and blocks). Verified on the phone: charger plugged at 87 % / limit 50 → `chg1_current` 0, dmesg `chg1's aicr is set to 0mA, turn off` every loop, Ibat ≈ 0 (was ~450 mA), capacity stayed 87 %; raising the limit or disabling restores `ffffffff` and charging resumes (Ibat ~450 mA, Vbat rising). While blocked the script also writes `battery/input_suspend=1`: that is what makes the kernel report `status = Discharging/Not charging` instead of `Charging` (it triggers `CHARGER_NOTIFY_ERROR`; the thermal limit 0 is what actually blocks). `battery-cap-early.service` (oneshot, `After=local-fs.target`, `Before=multi-user.target`) runs `battery-cap.sh early` at ~20 s after boot with the cached `en lim` from `/var/lib/battery-cap/last`, so a capped phone stays capped from early boot — the normal service needs the user session bus for GSettings and only starts at ~115 s, and without the early unit the battery charges during that window.
* libepoxy: `epoxy_internal_gl_version()` gets an empty/garbled `GL_VERSION` string on this GLES stack and used to call `abort()`, which made GTK4/GSK fall back to the slow cairo renderer (choppy GNOME Software). Patch (fall back to ES 3.2 instead of aborting, no abort on unparsable version): `patches/libepoxy-1.5.10-gles-version-fallback.patch`; apply with `DEB_BUILD_PROFILES=nocheck debian/rules`-style build of Debian libepoxy 1.5.10 source (`dpkg-buildpackage -b -uc -us` with `DEB_BUILD_OPTIONS=nocheck`) and install the resulting `libepoxy0`.


## GNOME Software scroll benchmark (in progress)

Goal: 60 fps scroll in GNOME Software (GTK 4.24 + libadwaita, GskGLRenderer). Status: **not achieved**.
Best verified so far: Installed-list alternating swipe scroll, GL renderer, big cores: ~14.5 fps
(unpinned ~10 fps); GSK_RENDERER=cairo ~18 fps (unpinned, noisy).

Harness (usually run from a host over ssh):
* `bench/vtap.c` -> `/tmp/vtap <x> <y>`: uinput touch tap. Software's bottom tabs: Installed at (540, 2230).
* `bench/vswipe.c` -> `/tmp/vswipe3 <sec> <y0> <y1>`: uinput touch swipe, works in both directions (start y0, end y1, 8 ms per 8 px ~ 125 Hz), x = 540.
  NOTE: the Explore page currently never finishes loading ("Only 0 apps for curated list, hiding") and stays a skeleton; use the Installed tab, which lists installed apps.
* measure: launch `GDK_DEBUG=frames GSK_RENDERER=gl gnome-software --mode overview > /tmp/m1.log`, wait ~25 s,
  tap Installed (540,2230), wait ~10 s, then loop down/up swipes and count `frame_end` lines vs elapsed time.
* perf 7.3.4 + `libgtk-4-1-dbgsym` (from the Droidian snapshot) resolves GTK symbols in `perf report`.

Profile of a real Installed-list scroll (GL renderer): libGLES_mali 35 %, libgtk-4 25 %, kernel 15 %,
libc 6.5 %, glib 5 %, gobject 4.8 %, libhybris 2.4 %; hot names: gtk_css_selector_tree_match,
gtk_css_core_values_compute_changes_and_affects, gtk_css_node_invalidate_timestamp,
gtk_progress_tracker_advance_frame, gsk_render_replay_filter_node, gtk_widget_do_pick,
g_type_check_instance_is_a, kernel kbase_ioctl/fput/__fget_light.
Call graph: touch/gesture event -> _gtk_gesture_set_recognized -> signal -> libadwaita ->
gtk_widget_do_pick -> gtk_css_boxes_init -> gtk_css_node_get_style -> gtk_css_node_real_update_style ->
gtk_css_static_style_new_compute -> gtk_style_cascade_lookup -> gtk_css_style_provider_lookup ->
gtk_css_selector_tree_match (CSS style is recomputed during the gesture/pick path instead of being cached).
CPU pinned to the 2 big cores (taskset -c 6,7) gives ~+40 % (10 -> 14.5 fps). No thermal throttling (27-33 C).
Cairo renderer's CPU is 86 % in pixman r8g8b8a8_to_b8g8r8a8_premultiplied (format conversion).
Next: stop the per-event CSS style recomputation in GTK's pick/gesture path (patch GTK, rebuild, re-measure).

* GNOME Software pinned to big cores: `usr/lib/systemd/user/gnome-software.service.d/10-bigcores.conf` (`CPUAffinity=6 7`) — +40% scroll fps measured (10 -> 14.5 fps on the Installed list).
* GTK animations off: `usr/share/glib-2.0/schemas/10_disable-animations.gschema.override` (`enable-animations = false`) — measured Installed-list scroll 14.5 -> 18 fps (GL renderer, big cores pinned).
* `GDK_DISABLE=throttling` in etc/environment.d/10-begonia.conf — GTK ignores the compositor throttling hint (scroll ~17-19 fps with pin+anim-off, vs 15-16 without; within noise but harmless).

### GTK 4.24.2 performance patches (begonia) -- `patches/gtk-4.24.2-begonia-perf.patch`

Applied on top of gtk-4.24.2 (+ meson release build, `ninja -C build -j8`), run with
`LD_LIBRARY_PATH=/home/droidian/gtk-4.24.2/build/gtk`:
* `gtk/gtkwidget.c`, `gtk/gtkwidgetprivate.h`, `gtk/gtkeventcontroller.c`: cache the widget's
  event limit widget (`priv->limit_widget`) instead of walking the parent chain in
  `get_event_limit()` for every event (invalidated whenever `parent` changes).
* `gsk/gskrendernodeprivate.h` + 35 `gsk/*node.c`: `gsk_render_node_parent_class()` caches
  `GskRenderNode`'s class (g_once + g_type_class_ref) instead of
  `g_type_class_peek (g_type_parent (GSK_TYPE_...))` in every node finalizer
  (was ~14 % of samples in `g_type_parent@plt`).

Scroll median after the GSK cache: ~19.5-20.7 ms in 2 of 3 runs (frame_end work 9-18 ms)
vs 31-33 ms before.

See also: `docs/gnome-software-scroll-2026-12-29.md` — full investigation report (GTK patches, measurements, dead ends, open leads).
