# Build COSMIC Epoch 1.12 from source on EL10.3

Community build guide for **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux 10.3**.

> **Status:** community/unsupported. COSMIC is developed by System76 and is not an
> official AlmaLinux, Rocky Linux, or Red Hat desktop. This guide shows how to build
> RPMs locally from source; it does not redistribute COSMIC binaries.

## CapsLock / NumLock + fcitx5 fix

COSMIC 1.11/1.12 clears **CapsLock/NumLock** when an IME (fcitx5, VNSnowKey)
switches the virtual-keyboard keymap. Only the first character is uppercase, and
CapsLock may not turn off. The fix is a two-hunk `cosmic-comp` patch:

| File | Purpose |
|---|---|
| [`COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./COSMIC-CAPSLOCK-KEYMAP-PATCH.md) | Root cause, reproduction, probe, patch, test matrix |
| [`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md) | Apply the patch, build a test binary or patched RPM (EL10 + Fedora) |
| [`cosmic-comp-capslock-keymap.patch`](./cosmic-comp-capslock-keymap.patch) | The patch itself (`-p1` from the source root) |
| [`cosmic-capslock-probe.c`](./cosmic-capslock-probe.c) | Automated CapsLock probe (uinput + virtual keyboard) |
| [`cosmic-numlock-probe.c`](./cosmic-numlock-probe.c) | Automated NumLock probe (no numpad needed) |
| [`virtual-keyboard-unstable-v1.xml`](./virtual-keyboard-unstable-v1.xml) | Protocol XML so the probe builds standalone |

`SHA256SUMS` covers the published files; regenerate it after edits.

Upstream reports (open at the time of writing):
`pop-os/cosmic-comp#3013`, `pop-os/cosmic-epoch#3966`.

## Scope

- **Full RPM set:** EL10.3 only, using the COPR SRPMs described below.
- **CapsLock/NumLock patch:** applies to any distro's `cosmic-comp` 1.12;
  build steps are included for EL10 and Fedora 45.
- **No binaries are published here.** Build locally or use your distro's
  packages.
- **fcitx5 is not packaged here.** Use your distro's package or build it
  separately; the patch is independent of the IME.

Fast path (test binary, after you have the `cosmic-comp` source SRPM):

```bash
./build-cosmic-comp-patched.sh ~/cosmic-patch-src/cosmic-comp-*.src.rpm
sudo cp -a /usr/bin/cosmic-comp /usr/bin/cosmic-comp.orig
sudo install -Dm755 <printed-binary> /usr/bin/cosmic-comp
sudo restorecon -v /usr/bin/cosmic-comp
sudo reboot
```

For a distributable RPM, follow section 4 of
`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`.

## What this gives you

- `cosmic-comp`, `cosmic-session`, panel/applets/files/settings/store/edit/term,
  portal, greeter, icon theme, wallpapers, and related core components
- RPMs built on your own EL10.3 host, using the distro Rust toolchain (Rust 1.97.x)
- Optional local nginx repo and GPG signing notes

## Requirements

- RHEL/Alma/Rocky **10.3**, x86_64 (aarch64 should work; expect slower builds)
- Registered RHEL subscription, or Alma/Rocky repos
- EPEL 10 + CRB enabled
- Disk: 30 GB free minimum; 50+ GB recommended
- RAM: 16 GB minimum, 32–64 GB recommended; add swap if below 32 GB
- CPU: 6+ vCPU; full build is CPU-bound

## Files

| File | Purpose |
|---|---|
| `BUILD-COSMIC-1.12-EL10.md` | Step-by-step build guide |
| `build-cosmic-el10.sh` | Automated SRPM build script |
| `verify-provenance.sh` | Check SRPM source tarballs against upstream archives |
| `deps-el10.txt` | Package/toolchain checklist |
| `KNOWN-ISSUES.md` | COSMIC 1.12 runtime/build caveats |
| `COSMIC-CAPSLOCK-KEYMAP-PATCH.md` | CapsLock/NumLock lost on IME keymap switches: analysis, probe, patch |
| `BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md` | Apply the patch and build a test binary or patched `cosmic-comp` RPM |
| `cosmic-comp-capslock-keymap.patch` | The two-hunk patch |
| `cosmic-capslock-probe.c` | Automated CapsLock regression probe |
| `cosmic-numlock-probe.c` | Automated NumLock regression probe |
| `virtual-keyboard-unstable-v1.xml` | Wayland protocol XML for the probe (MIT) |
| `LICENSE` | MIT; the patch is GPL-3.0-only, the XML is MIT |
| `build-cosmic-comp-patched.sh` | Helper: SRPM → patched `cosmic-comp` binary |

## Quick start

```bash
# review the script first
less build-cosmic-el10.sh
chmod +x build-cosmic-el10.sh
./build-cosmic-el10.sh
```

The script downloads SRPMs from the third-party COPR
`ligenix/enterprise-cosmic`, disables the COPR repo before building, installs
build dependencies from EL10/EPEL/CRB, and builds RPMs with `rpmbuild`.

## Source and maintenance

The guide starts from COPR SRPMs because they already contain the EL10 packaging
(specs, vendor bundles, systemd/PAM/greetd integration, patches). Building only
from GitHub source would mean recreating that packaging for 32 components. The
source itself was verified: 28/32 tarballs match upstream SHA256, 2 add only a
`.git` directory, 1 comes from Pagure, and 1 is a meta package.

COPR is a bootstrap, not a vendor. It has no SLA: releases or CVE fixes may lag,
specs/patches can drift from upstream, and SRPMs are not immutable. For long-term
use, snapshot the SRPMs, verify each release with `verify-provenance.sh`, and plan
to fork the specs with `Source0` pinned to upstream commit SHA. See sections
**4.1** and **11** in `BUILD-COSMIC-1.12-EL10.md`.

Result:

```text
~/rpmbuild/RPMS/x86_64/
~/rpmbuild/RPMS/noarch/
~/build-cosmic-logs/summary.txt
```

## Expected time

Measured on a 6 vCPU / 6 thread / 15 GB RHEL 10.3 VM:

- 32 RPMs, sequential: **~9 hours** including two OOM retries
- 6 vCPU / 48 GB, no swap: expect **~7–7.5 hours**
- 12 vCPU / 48 GB: expect **~3.5–4.5 hours**
- Bare-metal 6C/12T / 64 GB source build (not RPM): ~1.5 hours

Build is CPU-bound; adding RAM removes OOM but does not replace missing CPU threads.

## Licensing / redistribution

- This repository (docs, scripts, probes) is **MIT**; see `LICENSE`.
- The CapsLock patch is a derivative of `cosmic-comp` and is provided under
  **GPL-3.0-only** (the component's license). The Wayland protocol XML is
  **MIT** with its original copyright header.
- COSMIC source is open source; keep license files and SRPMs.
- Do not redistribute proprietary fonts, wallpapers, or printer drivers.
- Do not imply endorsement by AlmaLinux, Rocky Linux, Red Hat, or System76.
- If you publish RPMs, you are responsible for licensing, CVEs, and support.
