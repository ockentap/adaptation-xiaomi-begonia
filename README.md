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

* Hotspot: ✔ (AP interface ap0 via /dev/wmtWifi, wmt-ap.service)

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
* libhybris: the EGL fixes this relies on (`eglGetConfigAttrib` using the real display, plus the ported x11 EGL platform and `--enable-x11`) live in **https://github.com/ockentap/libhybris**, branch **`begonia/x11-egl`** (based on `droidian/libhybris` `feature/next/lindroid-drm`). Rebuild and ship that branch together with this package for a coherent image. Also on that branch: the Wayland EGL `finishSwap()` no longer blocks on the previous `wl_surface.frame` callback — combined with GTK4's own frame-callback throttling it cost 2–3 vsyncs per frame (Software scrolled at ~20 fps); with the fix it hits 60 fps. Rebuild the 0.0.5.53 distro packages from that branch (keeps the distro version, so apt stays consistent).
* gnome-control-center charge-limit: **https://github.com/ockentap/gnome-control-center**, branch `charge-limit` (upstream PR droidian/gnome-control-center#17).
* libepoxy: `epoxy_internal_gl_version()` gets an empty/garbled `GL_VERSION` string on this GLES stack and used to call `abort()`, which made GTK4/GSK fall back to the slow cairo renderer (choppy GNOME Software). Patch (fall back to ES 3.2 instead of aborting, no abort on unparsable version): `patches/libepoxy-1.5.10-gles-version-fallback.patch`; apply with `DEB_BUILD_PROFILES=nocheck debian/rules`-style build of Debian libepoxy 1.5.10 source (`dpkg-buildpackage -b -uc -us` with `DEB_BUILD_OPTIONS=nocheck`) and install the resulting `libepoxy0`.
