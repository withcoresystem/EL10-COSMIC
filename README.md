# COSMIC 1.12 on EL10.3 — unofficial install guide

[English](./README.md) | [Tiếng Việt](./README.vi.md)

Community installation guide for **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux
10.3** (x86_64).

> **Status: personal experiment — unofficial.** This repository is a personal
> test of COSMIC on EL10. It is **not** affiliated with, endorsed by, or
> supported by Rocky Linux, AlmaLinux, Red Hat, System76, or the COSMIC project,
> and nothing here is an official build or package source. Everything is
> provided as-is, with no warranty; use at your own risk. COSMIC is developed by
> System76 and is not an official AlmaLinux, Rocky Linux, or Red Hat desktop.

This guide installs a prebuilt **test** RPM repository. If you prefer to build
everything yourself, see [`BUILD.md`](./BUILD.md).

The `cosmic-comp` in the test RPM repository is upstream **1.12.0 plus a
two-hunk patch** that fixes CapsLock/NumLock being cleared when an IME (fcitx5,
VNSnowKey) switches the virtual-keyboard keymap. The rest of the stack follows
upstream 1.12.0. Details: [`docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md).

![COSMIC 1.12 on Rocky Linux 10.3](docs/images/el10-cosmic.webp)

*Screenshot from a real laptop: ASUS VivoBook X421IAY (Ryzen 5 4500U, Radeon
Vega, 1920×1080) running Rocky Linux 10.3. COSMIC, fcitx5 + Ngó Sen and the
panel applet work; no issues found so far. This is still a test build.*

## Choose your situation

| Situation | What to install |
|---|---|
| Machine already has GNOME/KDE and you only want to add COSMIC | `sudo dnf group install cosmic-desktop` |
| EL10 server/base install, no desktop at all | `sudo dnf group install cosmic-desktop-environment` |
| Only fcitx5 (no Vietnamese engine) | `sudo dnf install fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool` |
| Vietnamese input: fcitx5 + Ngó Sen + panel applet | `sudo dnf install ngosen-cosmic` |

All four use the same test repository; set it up once below.

The repository is x86_64 only. It contains the COSMIC 1.12 stack (with the
patched `cosmic-comp`), the fcitx5 stack, Ngó Sen packages, and a number of
extra build/dependency RPMs; dnf installs only what is needed for your chosen
scenario.

## 1. Add the test repository

### AlmaLinux / Rocky Linux 10.3

```bash
sudo dnf install -y epel-release dnf-plugins-core
sudo dnf config-manager --set-enabled crb
```

### RHEL 10.3

```bash
sudo subscription-manager repos \
  --enable "codeready-builder-for-rhel-10-$(uname -m)-rpms"
sudo dnf install -y dnf-plugins-core \
  https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm
```

### Repository and signing key

```bash
BASE=https://repo.coresystem.vn/el10/cosmic
sudo curl -fsSL -o /etc/yum.repos.d/el10-cosmic.repo "$BASE/el10-cosmic.repo"
sudo curl -fsSL -o /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic \
  "$BASE/RPM-GPG-KEY-el10-cosmic"
sudo rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic

# metadata changed: clear both root and user caches
sudo dnf clean all && dnf clean all
```

Check the key fingerprint before trusting it:

```bash
gpg --show-keys --with-fingerprint /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic
```

```text
632D A6D2 5AE7 4622 5EA8  A4C8 9C11 A04D DF31 5CA7
EL10 COSMIC community build (unofficial test) <support@coresystem.vn>
```

The repository is signed with a test key kept on a Pico 2 OpenPGP card. There
is **no backup** of that key, the repository may be rebuilt or removed at any
time, and it is **not** an official AlmaLinux/Rocky/RHEL/COSMIC package source.

Notes:

- On the first `dnf` run a non-root user is asked to import the key. In
  scripts or CI use `dnf -y`, otherwise dnf treats the prompt as "no" and
  reports `Signing key not found`.
- `repo_gpgcheck=1` is enabled: `dnf makecache` verifies `repomd.xml.asc`.
- If `dnf group list` does not show the groups, run `sudo dnf clean all` **and**
  `dnf clean all` again (root and user caches are separate).

## 2. Machine already has a desktop

Use this when GDM/SDDM/GNOME/KDE is already installed and you only want to add
a COSMIC session.

```bash
sudo dnf group install cosmic-desktop

# optional: a few apps the group does not pull
sudo dnf install cosmic-term cosmic-files cosmic-edit
```

`cosmic-session` requires `cosmic-greeter`, so greeter/greetd packages are
installed too. If the package preset switches the system display manager to
`cosmic-greeter` and you want to keep GDM/SDDM:

```bash
systemctl status display-manager --no-pager
sudo systemctl enable gdm      # or: sudo systemctl enable sddm
sudo systemctl set-default graphical.target
```

Log out and pick **COSMIC** at the login screen. Verify inside the session:

```bash
loginctl show-session "$XDG_SESSION_ID" -p Type -p Desktop -p Active
pgrep -a cosmic-comp
```

## 3. Server base — no desktop at all

Use this on a minimal EL10 install (no GNOME/KDE).

```bash
sudo dnf group install cosmic-desktop-environment
```

The group includes:

- `cosmic-epoch` (session, compositor, panel, applets, term/files/edit, store,
  settings, portal);
- Mesa DRI/Vulkan drivers, `xorg-x11-server-Xwayland`;
- `xdg-desktop-portal` + GTK portal, Noto Sans;
- weak dependencies such as Firefox, `gnome-keyring`, `xrdb`.

For a minimal install without weak dependencies add
`--setopt=install_weak_deps=False`.

### Start it

**A. Greeter (recommended on a machine with a display/console):**

```bash
sudo systemctl set-default graphical.target
sudo systemctl enable --now cosmic-greeter cosmic-greeter-daemon
sudo reboot
```

**B. From a TTY, no display manager:**

```bash
start-cosmic
```

This keeps `multi-user.target`; exiting the session returns to the console.
Useful for a quick test.

**C. GDM/SDDM if you prefer a familiar login manager:**

```bash
sudo dnf install gdm                 # or: sudo dnf install sddm (EPEL)
sudo systemctl enable gdm
sudo systemctl set-default graphical.target
```

### Hardware notes

- A VM needs virtio-gpu (or a real GPU) + Mesa; without GPU acceleration
  llvmpipe works but is slow, and EGL/Zink warnings in the journal are normal.
- BMC consoles (ast/mgag200) work but are slow.
- SELinux Enforcing is tested; check `ausearch -m avc -ts boot` if something
  unusual happens.
- The test repository's `cosmic-ext-storage` is `-2.el10`, which fixes the
  upstream systemd unit name in `%post`.

### Roll back to console

```bash
sudo systemctl disable cosmic-greeter cosmic-greeter-daemon
sudo rm -f /etc/systemd/system/display-manager.service
sudo systemctl set-default multi-user.target
sudo reboot
```

## 4. fcitx5 only (no Vietnamese engine)

```bash
sudo dnf install fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool
```

- `fcitx5-qt`: Qt5/Qt6 input module.
- `fcitx5-gtk`: GTK3/GTK4 input module (Firefox, GNOME apps).
- `fcitx5-configtool`: Qt6 configuration GUI (pulls KF6 from EPEL).

Other engines: `sudo dnf install fcitx5-bamboo`, or the engine you need.

fcitx5 ships an XDG autostart file, so COSMIC starts it at login. For apps
using IM modules (especially X11/GTK), export the environment:

```bash
mkdir -p ~/.config/environment.d
cat > ~/.config/environment.d/50-fcitx5.conf <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
QT_IM_MODULES=wayland;fcitx
XMODIFIERS=@im=fcitx
EOF
```

Log out/in (or restart the app), then:

```bash
fcitx5-configtool     # add keyboard/engine, set the switch key
fcitx5-remote -n      # current engine
```

## 5. Vietnamese input — fcitx5 + Ngó Sen + applet

```bash
sudo dnf install ngosen-cosmic
```

The `ngosen-cosmic` meta package pulls:

```text
fcitx5, fcitx5-ngosen (engine with checkable tray menu),
fcitx5-configtool, fcitx5-qt, fcitx5-gtk, cosmic-applet-ngosen
weak deps: cutecosmic-qt6, python3-pyqt6, qt6-qtsvg
```

After installation:

1. Apply the fcitx5 environment from section 4 and log out/in.
2. Open `fcitx5-configtool` and add **Ngó Sen** (or Bamboo).
3. In COSMIC Settings → Desktop → Panel → Applets, add **NgoSen** to the panel.

The applet toggles Vietnamese input through fcitx5's D-Bus controller; it does
not need the tray icon. The tray menu entries are checkable for COSMIC.

## 6. Verify the repository

```bash
# metadata + repomd signature
sudo dnf makecache

# groups must be visible
dnf group list --hidden | grep -i cosmic
dnf group info cosmic-desktop-environment

# download a package and check the RPM signature
dnf download --destdir /tmp/el10-check cosmic-comp
rpm -Kv /tmp/el10-check/*.rpm
```

Expected RPM signature: `key ID df315ca7: OK`.

Troubleshooting:

| Symptom | Fix |
|---|---|
| `Signing key not found` | re-run the key import from section 1; in scripts use `dnf -y` |
| Groups missing | `sudo dnf clean all` and `dnf clean all`, then retry |
| `display-manager` points to `cosmic-greeter` but you want GDM | `sudo systemctl enable gdm` |
| `cosmic-comp` crash/EGL errors on a VM | use virtio-gpu with acceleration, or a real GPU; see `docs/KNOWN-ISSUES.md` |
| CapsLock/NumLock reset when switching IME | the repo's `cosmic-comp` already carries the fix; see section 7 |

## 7. What is different from upstream 1.12.0

`cosmic-comp-1.12.0-2.el10` in the test repository is **upstream 1.12.0 + the
two-hunk CapsLock/NumLock patch**. When an IME switches the virtual-keyboard
keymap, COSMIC 1.11/1.12 clears the locked modifier state, so CapsLock/NumLock
turn off (Vietnamese typing is the common trigger). The patch:

- skips lock keys during virtual-keyboard keymap updates;
- saves and restores the locked modifier masks around `set_keymap_from_string`
  / `set_xkb_config`.

The rest of the core COSMIC stack follows 1.12.0. The `fcitx5-ngosen` engine
carries a separate small patch (checkable tray menu, see section 5). If you
build from source, apply the CapsLock patch yourself — see [`BUILD.md`](./BUILD.md).

## 8. Build from source

If you need reproducibility or want to rebuild the RPMs:

- Overview and quick start: [`BUILD.md`](./BUILD.md)
- Full step-by-step guide: [`docs/BUILD-COSMIC-1.12-EL10.md`](./docs/BUILD-COSMIC-1.12-EL10.md)
- Patched `cosmic-comp` build: [`docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md)
- Patch: [`patches/cosmic-comp-capslock-keymap.patch`](./patches/cosmic-comp-capslock-keymap.patch)

## 9. Repository layout

```text
README.md                                  this install guide (English)
README.vi.md                               hướng dẫn cài đặt (tiếng Việt)
BUILD.md                                   build-from-source overview
docs/
  BUILD-COSMIC-1.12-EL10.md                detailed build guide
  BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md      patched cosmic-comp (binary or RPM)
  COSMIC-CAPSLOCK-KEYMAP-PATCH.md          analysis, probe, patch rationale
  KNOWN-ISSUES.md                          runtime/build caveats
  deps-el10.txt                            package/toolchain checklist
  images/el10-cosmic.webp                  screenshot (Rocky 10.3 laptop)
patches/
  cosmic-comp-capslock-keymap.patch        the two-hunk fix (GPL-3.0-only)
scripts/
  build-cosmic-el10.sh                     build the 1.12 RPM set
  build-cosmic-comp-patched.sh             build a patched cosmic-comp binary
  verify-provenance.sh                     compare SRPM sources with upstream
tools/
  cosmic-capslock-probe.c                  automated CapsLock regression probe
  cosmic-numlock-probe.c                   automated NumLock regression probe
  virtual-keyboard-unstable-v1.xml         Wayland protocol XML (MIT)
LICENSE
SHA256SUMS
```

## 10. Known issues

See [`docs/KNOWN-ISSUES.md`](./docs/KNOWN-ISSUES.md). Common ones on VMs:

- EGL/Zink/Mesa warnings and slow rendering without GPU acceleration;
- `cosmic-files` may log a layer-surface error while starting; the app works;
- the screen reader is not installed by the group (`dnf install orca` if
  needed);
- `cosmic-greeter` may log `Failed to create watcher for
  com.system76.CosmicTheme.*`; harmless in the greeter session.

## Licensing / redistribution

- This repository (docs, scripts, probes) is **MIT**; see [`LICENSE`](./LICENSE).
- The CapsLock patch is a derivative of `cosmic-comp` and is provided under
  **GPL-3.0-only** (the component's license). The Wayland protocol XML is
  **MIT** with its original copyright header.
- COSMIC source is open source; keep license files and SRPMs.
- Do not redistribute proprietary fonts, wallpapers, or printer drivers.
- Do not imply endorsement by AlmaLinux, Rocky Linux, Red Hat, or System76.
- If you publish RPMs, you are responsible for licensing, CVEs, and support.
