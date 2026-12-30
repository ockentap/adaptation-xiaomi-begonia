# Compositor slow/frozen states on begonia (2026-12-30)

## Symptom
Binary, persists until reboot:
- ~2 fps (drawer swipe drag 6-8 frames / 2.3 s, phoc swaps ~2.2/s), phoc CPU busy in
  libGLES_mali.so offset 0xD84E50 (same address via base 0x7fa4e4d000 + 0xD84E50);
- or 0 fps: phoc main thread idle in ppoll, no swaps at all.

## Trigger (reproducible)
`wlr-randr --output HWCOMPOSER-1 --off; sleep 2; wlr-randr --output HWCOMPOSER-1 --on`
-> first swipe 28 / 13 swaps, then 0 swaps forever (2/2 reproductions).

Also a swipe on the phosh lock screen ("Slide up to unlock") -> ~2 fps state until reboot.

## Evidence (journal at the toggle)
    phosh: g_object_bind_property_full: assertion 'G_IS_OBJECT (source)' failed
    phoc:  Timeout (3000ms) expired with 2 configures pending
    phoc:  phoc_layout_transaction_notify_layer_configured: assertion
           'self->pending_layer_configures > 0' failed
    phosh: gtk_toggle_button_set_active: assertion 'GTK_IS_TOGGLE_BUTTON' failed (spam)

## Mechanism (source: droidian/wlroots hwcomposer backend + phoc)
- On output state change (ENABLED|MODE|SCALE|TRANSFORM) phoc (src/output.c) calls
  phoc_layer_shell_arrange() -> new configure serials to all layer surfaces, starts a
  PhocLayoutTransaction and raises the "modeset shield" overlay.
- Transaction finishes only when every layer surface acks its configure serial
  (src/layer-surface.c: current.configure_serial >= pending_serial).
- After the off/on toggle phosh is left in a broken state (GTK assertions above), its
  layer surfaces do not ack -> 3 s timeout abort -> late acks hit pending == 0
  (second assertion) -> phoc's layer/layout state is out of sync, no new frame requests,
  compositor idles in ppoll forever.

## Measurements reference
- Clean boot + `loginctl unlock-session c1` (no touch) + swipe: 95-96 phoc swap events
  (~38/s) = fast.
- After `wlr-randr --off/--on`: 28/13 swaps first swipe, 0 after.
- Watch out: after boot phosh shows "Slide up to unlock" even with LockedHint=no -
  do NOT swipe it; unlock with `loginctl unlock-session c1` only.
- Idle blank: org.gnome.desktop.session idle-delay was 600 s; set to 0 during testing so
  the display does not blank (blank/wake path is what breaks the compositor).

## Not yet done
- Why the off/on leaves phosh broken (phosh output-change handling; the
  g_object_bind_property_full assertion).
- Whether the natural idle blank (not wlr-randr --off) hits the same path.
