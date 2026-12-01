# Build a patched `cosmic-comp` (CapsLock/NumLock fix)

> Commands below assume you are at the repository root unless noted. Set
> `REPO` to your checkout once:
>
> ```bash
> REPO=/path/to/EL10-COSMIC
> ```

This is the build companion to
[`COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./COSMIC-CAPSLOCK-KEYMAP-PATCH.md).
It explains how to apply the patch to the real distro source and produce a
test binary or an RPM.

Tested with **cosmic-comp 1.12.0** on:

- AlmaLinux 10.3 / EL10 (SRPM `cosmic-comp-1.12.0-1.el10.src.rpm`)
- Fedora 45 (SRPM `cosmic-comp-1.12.0-2.fc45.src.rpm`)

The same bug exists in 1.11.0; the patch may apply with small context changes.

> **Source of truth:** the patch is
> [`patches/cosmic-comp-capslock-keymap.patch`](../patches/cosmic-comp-capslock-keymap.patch). It changes two files:
> `src/input/mod.rs` and `src/wayland/handlers/virtual_keyboard.rs`.

## 1. Get a source tree

### EL10.3 (Alma/Rocky/RHEL)

```bash
sudo dnf copr enable -y ligenix/enterprise-cosmic "rhel+epel-10-$(uname -m)"
mkdir -p ~/cosmic-patch-src
cd ~/cosmic-patch-src

sudo dnf download --source \
  --repo="copr:copr.fedorainfracloud.org:ligenix:enterprise-cosmic" \
  --destdir "$PWD" cosmic-comp

rpm -i cosmic-comp-*.src.rpm
sudo dnf builddep -y ~/rpmbuild/SPECS/cosmic-comp.spec
cd ~/rpmbuild && rpmbuild -bp SPECS/cosmic-comp.spec
```

### Fedora 45

```bash
sudo dnf install -y dnf-plugins-core rpm-build
sudo dnf config-manager setopt fedora-source.enabled=1 updates-source.enabled=1
mkdir -p ~/cosmic-patch-src
cd ~/cosmic-patch-src

dnf download --source cosmic-comp
rpm -i cosmic-comp-*.src.rpm
sudo dnf builddep -y ~/rpmbuild/SPECS/cosmic-comp.spec
cd ~/rpmbuild && rpmbuild -bp SPECS/cosmic-comp.spec
```

Both distros extract into a directory like
`~/rpmbuild/BUILD/cosmic-comp-epoch-1.12.0/` (Fedora may nest it under
`cosmic-comp-1.12.0-build/`). Find it with:

```bash
SRC=$(find ~/rpmbuild/BUILD -maxdepth 3 -type f -name Cargo.toml \
      -path '*cosmic-comp*' -printf '%h\n' | head -1)
cd "$SRC"
pwd
```

`dnf builddep` installs the Rust toolchain and system headers from the spec.
For a binary-only build, make sure `cargo`, `rust`, `gcc-c++`, and
`pkgconf-pkg-config` are installed:

```bash
sudo dnf install -y cargo rust gcc-c++ pkgconf-pkg-config
```

## 2. Apply the patch

```bash
# you are inside ~/rpmbuild/BUILD/... here
PATCH="$REPO/patches/cosmic-comp-capslock-keymap.patch"
patch -p1 --dry-run < "$PATCH" && patch -p1 < "$PATCH"
```

Check:

```bash
grep -n "restore_locked_modifiers" src/wayland/handlers/virtual_keyboard.rs
grep -n "event.key_code()" src/input/mod.rs
```

Both should print matches. If a hunk fails, the source moved; apply the two
changes manually:

1. In `src/input/mod.rs`, pass `event.key_code()` to
   `update_virtual_keyboard_keymap()`.
2. In `src/wayland/handlers/virtual_keyboard.rs`:
   - add the `keycode` parameter,
   - return early for CapsLock (58+8) and NumLock (69+8),
   - save `keyboard.modifier_state()` before `set_keymap_from_string` /
     `set_xkb_config`, then restore the locked masks with
     `context.set_modifier_mask(...)`.

The exact code is in the patch file and in the analysis document.

## 3. Option A — test binary (fast)

Run the helper (it extracts the SRPM, applies the patch, and builds):

```bash
"$REPO/scripts/build-cosmic-comp-patched.sh" ~/cosmic-patch-src/cosmic-comp-*.src.rpm
```

Or do it by hand:

```bash
# Fedora: vendor dir is present; EL10: use the same command first
cargo build --release --offline
```

If the vendor bundle is incomplete (more common on EL10), build online:

```bash
mv .cargo/config.toml .cargo/config.toml.vendor
CARGO_BUILD_JOBS=$(nproc) CARGO_PROFILE_RELEASE_DEBUG=0 cargo build --release
```

The binary is `target/release/cosmic-comp`.

Install and reboot:

```bash
sudo cp -a /usr/bin/cosmic-comp /usr/bin/cosmic-comp.orig   # once
sudo install -Dm755 target/release/cosmic-comp /usr/bin/cosmic-comp
sudo restorecon -v /usr/bin/cosmic-comp
sudo reboot
```

Revert:

```bash
sudo install -Dm755 /usr/bin/cosmic-comp.orig /usr/bin/cosmic-comp
sudo restorecon -v /usr/bin/cosmic-comp
sudo reboot
```

## 4. Option B — patched RPM (for distribution)

Keep the patched source tree, but let `%prep` apply the patch to a clean tree:

1. Copy the patch into `~/rpmbuild/SOURCES/`:

   ```bash
   cp "$REPO/patches/cosmic-comp-capslock-keymap.patch" ~/rpmbuild/SOURCES/
   ```

2. Edit `~/rpmbuild/SPECS/cosmic-comp.spec`:

   ```spec
   Patch1000: cosmic-comp-capslock-keymap.patch
   ```

   In `%prep`:

   - if the spec uses `%autosetup -p1`, the patch is applied automatically;
   - otherwise add after `%autosetup` / `%setup`:

     ```spec
     %patch1000 -p1
     ```

3. Bump the release so the patched RPM wins over the stock one. For example:

   ```spec
   Release: 2%{?dist}
   ```

   or use `rpmdev-bumpspec -r 'capslock/numlock keymap fix' cosmic-comp.spec`.
   If the spec uses `%autorelease`, a rebuild already produces a higher
   release.

4. Build:

   ```bash
   rpmbuild -ba --define "debug_package %{nil}" \
     ~/rpmbuild/SPECS/cosmic-comp.spec
   ```

5. Install and reboot:

   ```bash
   sudo dnf install ~/rpmbuild/RPMS/*/cosmic-comp-1.12.0-2*.rpm
   sudo reboot
   ```

The resulting RPM replaces only `cosmic-comp`; the rest of the COSMIC stack is
unchanged.

To revert, reinstall the stock RPM from your repo (or downgrade if the repo
keeps the stock NEVRA):

```bash
sudo dnf downgrade cosmic-comp
# or: sudo dnf install cosmic-comp-<stock-version>
sudo reboot
```

## 5. Verify the fix

### Automated probe

Build the probe (protocol XML is in `tools/`, MIT licensed):

```bash
cd "$REPO"
wayland-scanner client-header tools/virtual-keyboard-unstable-v1.xml \
  virtual-keyboard-unstable-v1-client-protocol.h
wayland-scanner private-code tools/virtual-keyboard-unstable-v1.xml \
  virtual-keyboard-unstable-v1-client-protocol.c

gcc -O2 -D_GNU_SOURCE -I. tools/cosmic-capslock-probe.c \
  virtual-keyboard-unstable-v1-client-protocol.c \
  -lwayland-client -lxkbcommon -o caps_probe
```

Run it inside the COSMIC Wayland session:

```bash
XDG_RUNTIME_DIR=/run/user/$(id -u) \
WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" ./caps_probe
```

Expected after the patch:

```text
led_initial=0
led_after_caps=1
led_after_keymap_switch=1
led_after_second_caps=0
led_after_off_switch=0
RESULT: PATCH_OK (CapsLock survives keymap switch in both directions)
```

If CapsLock was already on, the probe first prints `led_initial=1` and then
`led_normalized=0`. A `wl_display#... Unknown id` line from the temporary
virtual keyboard is harmless.

For NumLock (no physical numpad needed), build and run `cosmic-numlock-probe.c`
the same way:

```bash
cd "$REPO"
gcc -O2 -D_GNU_SOURCE -I. tools/cosmic-numlock-probe.c \
  virtual-keyboard-unstable-v1-client-protocol.c \
  -lwayland-client -lxkbcommon -o numlock_probe
XDG_RUNTIME_DIR=/run/user/$(id -u) \
WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" ./numlock_probe
```

Expected:

```text
led_initial=0
led_after_numlock=1
led_after_keymap_switch=1
led_after_second_numlock=0
led_after_off_switch=0
RESULT: PATCH_OK (NumLock survives keymap switch in both directions)
```

The probe needs write access to `/dev/uinput`. It creates a temporary virtual
keyboard (it does not grab the physical keyboard) and sends a Shift tap, so run
it in a scratch window. On systems without a `uinput` module rule:

```bash
sudo modprobe uinput
sudo chmod 666 /dev/uinput      # temporary; restore afterwards
```

`/dev/uinput` allows injecting arbitrary keyboard input — only run the probe on
a machine you control. The probe also requires the compositor to advertise
`zwp_virtual_keyboard_manager_v1` (COSMIC does).

### Manual test

With fcitx5 + Bamboo/NgoSen or VNSnowKey (install fcitx5 from your distro or
build it separately; this repo does not package it):

```text
Tiếng Việt
TIẾNG VIỆT
Tiếng Việt
```

Test both directions: CapsLock ON must work, CapsLock OFF must return to
lowercase. NumLock uses the same locked-mask path.

## 6. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `cargo build` cannot find crates | The spec's vendor dir is missing/incomplete. Build online after moving `.cargo/config.toml`, or regenerate `cargo vendor`. |
| Patch hunk fails | Upstream moved the code. Apply the two changes manually; the logic is small. |
| RPM installs but behavior is unchanged | The stock RPM has the same/higher NEVRA, or the patch was not applied in `%prep`. Check `rpm -q cosmic-comp`, bump `Release`, and verify the build log. |
| CapsLock works ON but not OFF | Only part 1 of the patch is present. The CapsLock/NumLock key events must skip the keymap switch. |
| Probe reports `led_after_keymap_switch=0` | The running compositor is still the old binary. Reboot (replacing `/usr/bin/cosmic-comp` is not enough). |
| `capslock LED ... not found` | `/dev/uinput` missing or not writable; the compositor did not expose an LED for the temporary device. Check `modprobe uinput`, permissions, and that COSMIC is running. |

## 7. Maintenance / newer COSMIC

- The bug is in `update_virtual_keyboard_keymap()`; check whether upstream
  already restores locked modifiers and skips lock keys. If yes, drop the patch.
- For a new release, rebase the two hunks against the new source. The patch is
  intentionally small; do not carry unrelated changes.
- Keep the source SRPM, patch, and test log together so the build is
  reproducible.
- Record the inputs/outputs:
  ```bash
  sha256sum "$REPO/patches/cosmic-comp-capslock-keymap.patch" target/release/cosmic-comp
  rpm -q --qf '%{NEVRA}\n' cosmic-comp
  ```
- If you publish a repo, sign the RPM/metadata as in
  `BUILD-COSMIC-1.12-EL10.md` section 9.
- Upstream reports: `pop-os/cosmic-comp#3013`,
  `pop-os/cosmic-epoch#3966` (open at the time of writing). `#4041` (numpad in
  libcosmic apps) is a separate client-side issue.

## 8. Licensing

- `cosmic-comp` is GPL-3.0-only; this patch is a derivative and carries the
  same license.
- The probe (`cosmic-capslock-probe.c`) is provided under MIT.
- `virtual-keyboard-unstable-v1.xml` is the Wayland protocol file, MIT
  licensed (copyright header preserved).

This is a community fix, not an official COSMIC/AlmaLinux/Fedora/System76
change.
