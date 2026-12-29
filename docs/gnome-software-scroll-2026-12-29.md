# GNOME Software scroll performance — investigation report (2026-12-29)

Status at end of day: **not solved to 60 fps.** Best verified: ~18–19 ms median frame
interval right after a fresh launch (~50 fps, 16.7 ms on 30–45 of 120 frames), degrading
to 31–50 ms on the same instance over time. Same config, same day. Continue from here.

## What is installed / landed

Repo (`adaptation-xiaomi-begonia`, branch `droidian`):

- `patches/gtk-4.24.2-begonia-perf.patch` — GTK 4.24.2 patches (commit `6e627b1`):
  - `gtk/gtkwidget.c`, `gtk/gtkwidgetprivate.h`, `gtk/gtkeventcontroller.c`:
    cache the widget's event-limit widget in `GtkWidgetPrivate.limit_widget`
    (invalidated whenever `parent` changes) instead of walking the parent chain in
    `get_event_limit()` per event.
  - `gsk/gskrendernodeprivate.h` + 35 `gsk/*node.c`: `gsk_render_node_parent_class()`
    caches `GskRenderNode`'s class (g_once + g_type_class_ref) instead of
    `g_type_class_peek (g_type_parent (GSK_TYPE_...))` in every node finalizer —
    this was `g_type_parent@plt` **13.9 %** of samples.
- `patches/libepoxy-1.5.10-gles-version-fallback.patch` — libepoxy no longer aborts when
  the GL_VERSION string is not parseable (`OpenGL ES 3.2 ...` from libhybris/Mali);
  this is what makes `GSK_RENDERER=gl` work at all (previously `abort()`).
- Earlier (from previous days): `usr/lib/systemd/user/gnome-software.service.d/10-bigcores.conf`
  (`CPUAffinity=6 7`), `usr/share/glib-2.0/schemas/10_disable-animations.gschema.override`
  (`enable-animations=false`), `etc/environment.d/10-begonia.conf` now with
  `GDK_DISABLE=throttling`. Commits `d100f1f`, `454b3a6`, `6e85cf2`.
- libhybris fork (`ockentap/libhybris`, branch `begonia/x11-egl`, `9641109`):
  wayland_window.cpp finishSwap no longer blocks on frame callback; X11 EGL platform.

On the phone (NOT installed system-wide, only built + used via LD_LIBRARY_PATH):

- `/home/droidian/gtk-4.24.2/` — patched GTK 4.24.2 source + `build/` (meson, **release**
  build, i.e. `-O3`; the debugoptimized build is slower ~2× and must not be used for
  measurements). `/home/droidian/gtk424.tar.xz` — pristine source tarball.
  Run the app against it with
  `LD_LIBRARY_PATH=/home/droidian/gtk-4.24.2/build/gtk`.
- `~/bin/vtap`, `~/bin/vswipe3` — bench binaries (built from `bench/vtap.c`,
  `bench/vswipe.c`), rebuilt after each reboot since `/tmp` is wiped.
- `libgtk-4-1-dbgsym`, `libc6-dbg` installed for perf symbol names.
- `perf 7.3.4`, `gdb`.

## How to measure (the recipe that works)

```bash
export XDG_RUNTIME_DIR=/run/user/32011 WAYLAND_DISPLAY=wayland-0 \
       DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/32011/bus

# unlock (the only thing that works for the passcode screen)
sudo loginctl unlock-session c1        # then LockedHint=no

# launch (this exact invocation is what has been measured all day)
LD_LIBRARY_PATH=/home/droidian/gtk-4.24.2/build/gtk \
GDK_DEBUG=frames GSK_RENDERER=gl taskset -c 6,7 \
  setsid nohup gnome-software --mode overview > /tmp/run.log 2>&1 < /dev/null &
# wait ~20 s, then switch to the Installed tab (Explore never loads: "0 apps for curated list")
sudo ~/bin/vtap 540 2230 ; sleep 4
# alternating swipe (down then up), repeat
sudo ~/bin/vswipe3 1 1500 600 ; sudo ~/bin/vswipe3 1 600 1500
# numbers: parse `interval=` from /tmp/run.log (ms), count == 16.7
grep -oE 'interval=[0-9.]+' /tmp/run.log | tail -120 | cut -d= -f2
```

**Screen burn-in safety (standing rule):** turn the panel off between test rounds and during
breaks — `sudo sh -c 'echo 0 > /sys/class/leds/lcd-backlight/brightness'`; wake only for the next
measurement. Do not leave the AMOLED lit with static UI while analysing.

Note: `LD_LIBRARY_PATH=... GDK_DEBUG=frames ... gnome-software` started over ssh does
**not** have `/etc/environment.d/*` (`__EGL_VENDOR_LIBRARY_FILENAMES`,
`HYBRIS_LD_LIBRARY_PATH`, `GDK_DISABLE=throttling`). Exporting them made no difference
in the one A/B that was run (48/46 ms that time — the app was in the slow regime anyway).

## Numbers measured (same build/config unless noted)

| When / what | median interval | 16.7 ms frames |
|---|---|---|
| baseline before any patch (release, GL) | ~31–33 ms | few |
| + GtkRenderNode/event-limit patch (fresh) | 19.5–20.6 ms | 49–58 / 120–250 |
| same build, 30 min later | 31–33 ms | 18–20 % |
| patched, fresh after reboot (21:41) | **18.9 / 18.2** | 35 / 43 of 120 |
| +2 min on same instance | 31.2 / 19.2 | 18 / 31 |
| +25 min on same instance | 49.9 / 50.0 | 27 / 28 of ~100 |
| relaunch with full env (22:40) | 48.1 / 46.6 | 23 / 31 |
| `GSK_RENDERER=cairo` | 70.3 ms | — |
| GTK 4.25.2 build | ~13 fps | — |
| Bazaar (flatpak, same GTK/libhybris stack) | 14.7 fps | — |
| with `WLR_HWC_IDLE_TIME=12` drop-in | 18.8 / 18.5 fresh, then 35.x | no gain vs baseline 32.0/31.9 |
| GTK debugoptimized build | 31 ms | — |

CPython-side metrics: CPU 32 % of one core during scroll, GPU 27–71 % at 345–370 MHz —
**neither unit is saturated**; frames fall to 33.3 ms when the per-frame work misses the
16.7 ms vblank budget (work ~15–25 ms). gdb stacks during scroll: main thread often in
libhybris `WaylandNativeWindow::queueBuffer → sync_wait(fence)` (waiting for the Mali
render to finish) and in `_int_malloc(4128)`.

Profiles (debug build, flat, during scroll): `cfree` 21.5 %, `glUseProgram` 2.35%;
release-build profile: `__aarch64_swp4_rel` 15.6 % (refcount atomics), kernel
`_raw_spin_unlock_irqrestore` 10.7 %, `gsk_gpu_render_pass_in_clip_fast` 2.3 %,
`jd_submit_atom`/`kbase_do_syncset` (Mali ioctl) ~2.6 %, malloc family ~2.7 %.
Pre-patch hot spots that were fixed: `g_type_parent@plt` 13.9 %,
`g_type_test_flags` 14.6 %.

## Dead ends (do not re-try blind)

- `GSK_RENDERER=cairo` (70 ms), `vulkan` (not compiled in GTK build), `ngl` (renamed to gl).
- `GDK_DEBUG=no-vsync` (free-runs, 31991 frames/16 s — not a metric), `GDK_DEBUG=throttling`
  toggle (throttling off was kept and helped slightly).
- `GLIBC_TUNABLES` malloc tcache 64/4096 — no effect (interleaved A/B: 26.2 vs 22.9 ms mean,
  noise). 
- `LD_PRELOAD` shim to stop Mali reading `/proc/self/task/.../comm` every few ms — verified
  with strace (0 opens) but no measurable frame-time effect.
- phoc scale 2 (`/usr/share/phosh/phoc.ini` `[output:HWCOMPOSER-1] scale = 2`) — phoc goes
  into restart loop: `Timeout (3000ms) expired with 1 configures pending` → reboot
  (per note10lite docs lock+unlock may also recover). Reverted to scale 3.
- `WLR_HWC_IDLE_TIME=12` drop-in (from note10lite docs) — no gain here, removed.
- `systemctl restart phosh` — phoc never comes back (restart loop, "Deactivated
  successfully" every 5 s) → **reboot instead**.
- gsettings `org.gnome.desktop.screensaver lock-enabled false` / `idle-delay 0` — do NOT
  remove the lock screen; the passcode screen still appears. Only `loginctl unlock-session c1`
  (sudo) unlocks (plus a swipe right after boot when no failed attempts happened).
- `GTK 4.25.2` build (13 fps) — no.
- Bazaar flatpak store, emporio (no touch scroll / no wgpu surface) — no.

## Post-reboot recovery checklist (phone)

1. After reboot, wlan0 attaches to the **Phosh Hotspot** profile instead of home wifi:
   `sudo nmcli con down 'Phosh Hotspot'; sudo nmcli radio wifi off; sleep 2; sudo nmcli
   radio wifi on; sleep 3; sudo nmcli con up 'Starlink 5G'`. Profile `Starlink 5G` has been
   set to **static** `192.168.0.11/24` (was DHCP .20). USB ssh: `10.15.19.82`.
   (Without the radio off/on, scans come back empty.)
2. Unlock: `sudo loginctl unlock-session c1` → `LockedHint=no`; screenshot then works
   (phone_shot via the shim `/usr/lib/begonia-shotsaver.so` — screen must have repainted;
   a dim screen (backlight 80) or lock screen yields "no shot captured").
3. `~/bin/vtap`, `~/bin/vswipe3` survive reboot (in `~/bin`, not `/tmp`).
4. Do not `systemctl restart phosh`; reboot only.
5. Screen backlight might be 0/dim after boot — touch/swipe wakes it.

## Open leads for next time

1. **Mesa/LLVM is mapped inside gnome-software**: `libLLVM.so.22.1` 44.8 MB +
   `libgallium-26.2.6` + `libEGL_mesa.so.0.0.0` are loaded alongside
   `libGLES_mali`/`libEGL_libhybris`; `/usr/share/glvnd/egl_vendor.d/` has both
   `10_libhybris.json` and `50_mesa.json`. Find who loads Mesa (gtk GL probe? gsk
   renderer candidates? software fallback?) and whether any GL work actually passes through
   llvmpipe. Remove/disable Mesa ICD for the gnome-software env and re-measure.
2. **Time degradation**: RSS 269 → 280 → 289 MB across swipes (~20 min), medians 18.9 →
   31 → 50 ms on the same process. Heap 94 MB, anon 69 MB; flatpak xmlb caches 22+22 MB,
   appstream 8 MB. Find what grows (GL textures? glyph cache? GtkListView item churn?) and
   whether it correlates with the frame-time steps.
3. **Per-frame allocation/free (cfree 21.5 % in debug profile)** — find the callers
   (gdb breakpoints on `_int_malloc(4128)` did not hit during scroll; maybe look at free
   side or GSK node churn: render tree rebuilt every frame).
4. **GSK offscreen passes**: `GSK_DEBUG=fallback` shows "Unsupported node
   'GskContainerNode'" / "Offscreening node" → `gsk_gpu_get_node_as_image_via_offscreen`
   used; `GSK_GPU_OPTIMIZE_DUAL_BLEND` off (no `GL_EXT_blend_func_extended` /
   `GSK_GPU_OPTIMIZE_BASE_INSTANCE` off: no `GL_EXT_base_instance`). Patch GSK to avoid the
   offscreen path / check if the features genuinely missing.
5. **wlroots hwcomposer backend has no presentation feedback** (FIXME upstream; from
   note10lite docs) → clients can't pace to vsync. Proper fix: emit presentation feedback
   in the hwcomposer backend; also the note says `phoc` layout transaction blocks on
   non-acknowledging client (same source of the scale-change freeze we hit).
6. **Cheap wins from note10lite docs not yet tried**: remove `gnome-software-plugin-flatpak`
   (their gs-plugin-flatpak thread burned 1728 ticks with zero flatpaks installed);
   GNOME Software caches desktop-res screenshots (1872×1053) in `~/.cache/gnome-software`
   (105 MB); consider flat/simple rows, local 48/64 px icons.
7. Eventually the note10lite conclusion: fps tracks widget complexity (image cards,
   shadows, rounded corners) not widget count → a lightweight store UI (GtkListView,
   flat rows) may be more achievable than getting GNOME Software to 60 fps.

## Reproduction pointers

- Session/search anchors: this was done in Iskra profile `reorganize-phone-and-check-i`,
  session `20261228_063521_50f69c43` (2026-12-29).
- Repo `patches/` has the two patch files; `bench/` has vtap.c / vswipe.c;
  `bench/vswipe3` build: `gcc -O2 -o ~/bin/vswipe3 vswipe.c`.
- GTK source tarball `~/gtk424.tar.xz` on the phone; gtk-4.24.2 tree left in
  `/home/droidian/gtk-4.24.2` (patched, release build).
