# CapsLock/NumLock is cleared when COSMIC switches keyboard keymaps

**Component:** `cosmic-comp`
**Affected versions:** tested on COSMIC 1.11.0 and 1.12.0 (Fedora 45 and AlmaLinux 10.3)
**Severity:** functional regression for any input method that uses a virtual keyboard
**Status:** root cause identified; patch tested on 1.12.0 (EL10 + Fedora 45,
fcitx5 + VNSnowKey); not merged upstream.

> **Build instructions:** see
> [`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md).
> The patch file is
> [`cosmic-comp-capslock-keymap.patch`](../patches/cosmic-comp-capslock-keymap.patch).

## Summary

On COSMIC, when an input method (IME) uses a virtual keyboard, toggling
**CapsLock** only affects the **first character** typed afterwards. From the
second character on, everything is lowercase (or the case alternates). The same
happens to **NumLock**.

The bug is in `cosmic-comp`, not in the IME. It reproduces with:

- VNSnowKey (COSMIC virtual-keyboard backend)
- fcitx5 (input-method-v2 / virtual keyboard path)

It does **not** reproduce:

- on GNOME with the same IME
- on COSMIC with no IME (plain XKB layout)

## Root cause

`cosmic-comp` switches the seat keyboard keymap on nearly every key event:

- `src/input/mod.rs` calls
  `wayland::handlers::virtual_keyboard::update_virtual_keyboard_keymap()`
  for every `InputEvent::Keyboard`.
- `src/wayland/handlers/virtual_keyboard.rs` then alternates between the
  **system keymap** and the **IME virtual-keyboard keymap**:

```rust
match (virtual_keyboard_keymap, &*active_virtual_keyboard_keymap) {
    (None, None) => {}
    (Some(keymap), Some(active)) if Arc::ptr_eq(&keymap, active) => {}
    (Some(keymap), _) => {
        keyboard.set_keymap_from_string(state, keymap.to_string());
        *active_virtual_keyboard_keymap = Some(keymap);
    }
    (None, _) => {
        keyboard.set_xkb_config(state, xkb_config_to_wl(&conf));
        *active_virtual_keyboard_keymap = None;
    }
}
```

Every switch goes through `set_keymap_from_string` / `set_xkb_config`, which
call Smithay's `KeyboardHandle::update_xkb_state`:

```rust
let mut state = xkb::State::new(&keymap);
for key in &internal.pressed_keys {
    state.update_key(*key, xkb::KeyDirection::Down);
}
```

A **fresh XKB state** is created and only currently held keys are replayed.
Locked modifiers (CapsLock, NumLock) are not held keys, so they are dropped.
Result: the first character after enabling CapsLock triggers the keymap switch
that clears it.

## Reproduction

### Manual

1. Use COSMIC with an IME that has a virtual keyboard (VNSnowKey or fcitx5).
2. Open a text editor.
3. Press CapsLock once.
4. Type `Tieengs Vieetj`.

Observed:

```text
Tieengs vietj
```

Expected:

```text
TIẾNG VIỆT
```

### Automated (no typing, no IME required)

The probe:

1. creates a `uinput` keyboard and presses CapsLock;
2. reads the device's `capslock` LED (written by the compositor through libinput);
3. uploads a keymap through `zwp_virtual_keyboard_manager_v1` and sends a key,
   forcing a keymap switch;
4. reads the LED again;
5. presses CapsLock once more to prove the LED is still live.

Unpatched `cosmic-comp` (COSMIC 1.11, Fedora 45), compositor state via the
virtual-keyboard client:

```text
BEFORE  compositor_caps_lock = true
after one keymap switch + key -> false     # bug
```

Patched `cosmic-comp` (COSMIC 1.12, AlmaLinux 10.3 and Fedora 45):

```text
led_initial=0
led_after_caps=1
led_after_keymap_switch=1     # CapsLock survives the switch
led_after_second_caps=0       # OFF works
led_after_off_switch=0        # OFF survives the switch too
RESULT: PATCH_OK (CapsLock survives keymap switch in both directions)
```

Realistic flow (tap CapsLock, then a key triggers the keymap switch), reading
the real keyboard LED:

```text
initial                 = 0
round 1 caps tap       = 1
round 1 keymap switch  = 1
round 2 caps tap       = 0
round 2 keymap switch  = 0
round 3 caps tap       = 1
round 3 keymap switch  = 1
```

NumLock (same patch, Fedora 45, no physical numpad; uinput + real LED):

```text
initial                  real=0 probe=0
after numlock tap        real=1 probe=1
after keymap switch      real=1 probe=1
after second tap         real=0 probe=0
after second switch      real=0 probe=0
```

An exclusive layer-shell client confirms the compositor delivers the correct
keysyms: `KP_1`/`KP_2`/`KP_3` with NumLock on, `KP_End`/`KP_Down`/`KP_Next`
with NumLock off.

A standalone probe source is provided alongside this document
(`cosmic-capslock-probe.c`).

## Proposed patch

Two parts:

1. Do not switch keymaps for CapsLock/NumLock key events. Otherwise a switch
   while one of those keys is held replays it as a fresh press and the lock
   state sticks (ON can be turned on but not off).
2. For every other switch, capture the modifier state before the switch and
   restore the locked modifiers afterwards. Do **not** synthesize CapsLock key
   presses (that would forward extra key events to the focused client); set the
   raw XKB masks directly, the same way the virtual-keyboard protocol does.

```diff
 // src/input/mod.rs
                     crate::wayland::handlers::virtual_keyboard::update_virtual_keyboard_keymap::<B>(
                         self,
                         &seat,
                         &event.device(),
+                        event.key_code(),
                     );
```

```diff
 // src/wayland/handlers/virtual_keyboard.rs
 pub fn update_virtual_keyboard_keymap<B: InputBackend>(
     state: &mut State,
     seat: &Seat<State>,
     device: &B::Device,
+    keycode: Keycode,
 ) where
     <B as InputBackend>::Device: 'static,
 {
+    // Do not switch keymaps on lock keys: update_xkb_state() replays held
+    // keys as fresh presses, which toggles CapsLock/NumLock a second time.
+    const CAPSLOCK: u32 = 58 + 8; // evdev keycode + 8
+    const NUMLOCK: u32 = 69 + 8;
+    if keycode == Keycode::new(CAPSLOCK) || keycode == Keycode::new(NUMLOCK) {
+        return;
+    }
+
     let Some(keyboard) = seat.get_keyboard() else {
         return;
     };
```

```diff
         (Some(keymap), _) => {
+            let old_modifiers = keyboard.modifier_state();
             if let Err(err) = keyboard.set_keymap_from_string(state, keymap.to_string()) {
                 error!(?err, "Failed to apply virtual keyboard keymap");
             }
             *active_virtual_keyboard_keymap = Some(keymap);
+            restore_locked_modifiers(state, &keyboard, old_modifiers);
         }
         (None, _) => {
             let conf = state.common.config.xkb_config();
+            let old_modifiers = keyboard.modifier_state();
             if let Err(err) = keyboard.set_xkb_config(state, xkb_config_to_wl(&conf)) {
                 error!(?err, "Failed to load provided xkb config");
             }
             *active_virtual_keyboard_keymap = None;
+            restore_locked_modifiers(state, &keyboard, old_modifiers);
         }
     }
 }
 
+/// Switching keymaps builds a brand-new XKB state and only replays currently
+/// pressed keys, so locked modifiers (CapsLock/NumLock) are silently cleared.
+fn restore_locked_modifiers(
+    state: &mut State,
+    keyboard: &smithay::input::keyboard::KeyboardHandle<State>,
+    old: smithay::input::keyboard::ModifiersState,
+) {
+    let new = keyboard.modifier_state();
+    if old.caps_lock == new.caps_lock && old.num_lock == new.num_lock {
+        return;
+    }
+
+    let old_masks = old.serialized;
+    keyboard.with_xkb_state(state, |mut context| {
+        context.set_modifier_mask(
+            old_masks.depressed,
+            old_masks.latched,
+            old_masks.locked,
+            old_masks.layout_effective,
+        );
+    });
+}
```

Notes:

- Part 1 is required for the "turn CapsLock off" direction. Without it, a
  keymap switch during the lock-key event replays the held key and the release
  is absorbed, leaving the lock stuck ON.
- `change_modifier_state()` (used by `config_changed`) also works but sends
  synthetic CapsLock press/release events to the focused client on every
  keymap switch. `set_modifier_mask` avoids that side effect.
- The same fix could live in Smithay's `update_xkb_state` (preserve the locked
  mask for all keymap changes and don't replay lock keys). Patching
  `cosmic-comp` is the smaller change.

## Test results

| Environment | cosmic-comp | Result |
|---|---|---|
| AlmaLinux 10.3 | 1.12.0 + patch | probe PASS |
| Fedora 45 | 1.12.0 + patch | probe PASS |
| Fedora 45 | 1.12.0 + patch | VNSnowKey: CapsLock on/off correct |
| Fedora 45 | 1.11.0 unpatched | probe shows CapsLock cleared |
| AlmaLinux 10.3 | 1.12.0 + patch | fcitx5 + Bamboo: CapsLock on/off correct |
| Fedora 45 | 1.12.0 + patch | NumLock survives keymap switch; compositor delivers `KP_1` with NumLock on |

Expected typing result after the patch (fcitx5 + Bamboo on AlmaLinux 10.3):

```text
Tiếng Việt
TIẾNG VIỆT
Tiếng Việt
```

## Why other workarounds do not help

| Attempt | Result | Why |
|---|---|---|
| CapsLock debounce in `process_keyboard_filter` | no fix | the event was not duplicated; the lock state is dropped later |
| Re-applying the XKB layout | no fix | toggling layouts is not the same as switching to an IME keymap |
| Switching IME (VNSnowKey ↔ fcitx5) | no fix | both use the virtual-keyboard path |

## Existing upstream reports

Checked 2026-11-29:

| Report | Match |
|---|---|
| [pop-os/cosmic-epoch#3966](https://github.com/pop-os/cosmic-epoch/issues/3966) | **Same bug**: NumLock/CapsLock reset with fcitx5; still open on 1.12. |
| [pop-os/cosmic-comp#3013](https://github.com/pop-os/cosmic-comp/issues/3013) | **Same bug, technical tracker**: CapsLock stale with fcitx5; regression 1.10 → 1.11; includes the "first char only" and "cannot turn off" symptoms. |
| [pop-os/cosmic-epoch#4041](https://github.com/pop-os/cosmic-epoch/issues/4041) | **Separate, client-side**: numpad KP keys in libcosmic apps. Verified with an exclusive layer-shell client: the compositor delivers `KP_1`/`KP_2`/`KP_3` when NumLock is on and `KP_End`/`KP_Down`/`KP_Next` when off. Likely libcosmic/iced key handling. |

Prefer commenting on `cosmic-comp#3013` (implementation tracker) and
cross-referencing `cosmic-epoch#3966`, instead of filing a new issue.

## Checklist before filing upstream

- [x] Search `cosmic-comp` / `cosmic-epoch` issues: found #3013, #3966.
- [x] Verified NumLock at the compositor level; #4041 is a separate
      libcosmic/iced issue, not this patch.
- [ ] Check whether newer `cosmic-comp` (`main`, post-1.12) already preserves
      locked modifiers on keymap switches.
- [ ] Comment on #3013 (and cross-link #3966) with this document, the probe, and
      the patch; link to the exact `update_virtual_keyboard_keymap` code.
- [ ] If the maintainers prefer a PR, submit the two-hunk patch against `main`.

## Appendix: automated probe

A build-and-test walkthrough is in
[`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md).
Quick build from the repository root (needs `wayland-devel`,
`libxkbcommon-devel`, `linux/uinput.h`; the protocol XML is in `tools/`):

```bash
wayland-scanner client-header tools/virtual-keyboard-unstable-v1.xml \
  virtual-keyboard-unstable-v1-client-protocol.h
wayland-scanner private-code tools/virtual-keyboard-unstable-v1.xml \
  virtual-keyboard-unstable-v1-client-protocol.c
gcc -O2 -D_GNU_SOURCE -I. tools/cosmic-capslock-probe.c \
  virtual-keyboard-unstable-v1-client-protocol.c \
  -lwayland-client -lxkbcommon -o caps_probe
```

Run inside the Wayland session:

```bash
XDG_RUNTIME_DIR=/run/user/$(id -u) \
WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" ./caps_probe
```

The probe creates a temporary `uinput` keyboard, so it does not grab the
physical keyboard. It does send a Shift tap; run it in a scratch window.
A NumLock variant is in [`cosmic-numlock-probe.c`](../tools/cosmic-numlock-probe.c).

## Limitations

- The patch is written against **1.12.0**; newer/older releases may need a
  rebase (the two changes are small).
- It fixes locked modifiers across keymap switches. It does **not** fix
  `cosmic-epoch#4041` (KP keys in libcosmic apps, client-side) or unrelated
  keymap issues reported in the same upstream threads.
- It requires replacing/restarting the compositor; a logout/reboot is needed.
- Not merged upstream. If a future `cosmic-comp` fixes this properly, drop the
  patch and rebuild from the stock source.

## License

- This patch is a derivative of `cosmic-comp` and is provided under
  **GPL-3.0-only**, the same license as the component.
- `cosmic-capslock-probe.c` is provided under **MIT**.
- `virtual-keyboard-unstable-v1.xml` is the Wayland protocol file, **MIT**
  licensed (copyright header preserved).

Community fix; not an official COSMIC, AlmaLinux, Fedora, or System76 change.

## References

- `cosmic-comp`: `src/input/mod.rs`, `src/wayland/handlers/virtual_keyboard.rs`
- Smithay: `KeyboardHandle::update_xkb_state`, `XkbContext::set_modifier_mask`
- Protocol: `zwp_virtual_keyboard_manager_v1`
