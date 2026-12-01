# Build COSMIC Epoch 1.12 from source on EL10.3

Community build guide for **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux 10.3**.

> **Status: personal experiment — unofficial.** This repository is a personal
> test of COSMIC on EL10. It is **not** affiliated with, endorsed by, or supported
> by Rocky Linux, AlmaLinux, Red Hat, System76, or the COSMIC project, and nothing
> here is an official build or package source. Everything is provided as-is, with
> no warranty; use at your own risk. COSMIC is developed by System76 and is not an
> official AlmaLinux, Rocky Linux, or Red Hat desktop. This guide shows how to
> build RPMs locally from source; it does not redistribute COSMIC binaries.

## Scope

- **Full RPM set:** EL10.3 only, using the COPR SRPMs described below.
- **No binaries are published here.** Build locally or use your distro's
  packages.
- **fcitx5 is not packaged here.** Use your distro's package or build it
  separately.
- Optional **CapsLock/NumLock patch** for IME users; see the section near the
  end.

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

Result:

```text
~/rpmbuild/RPMS/x86_64/
~/rpmbuild/RPMS/noarch/
~/build-cosmic-logs/summary.txt
```

## Files

| File | Purpose |
|---|---|
| `BUILD-COSMIC-1.12-EL10.md` | Step-by-step build guide |
| `build-cosmic-el10.sh` | Automated SRPM build script |
| `verify-provenance.sh` | Check SRPM source tarballs against upstream archives |
| `deps-el10.txt` | Package/toolchain checklist |
| `KNOWN-ISSUES.md` | COSMIC 1.12 runtime/build caveats |
| `LICENSE` | MIT; the patch is GPL-3.0-only, the XML is MIT |
| **Optional IME fix** | |
| `COSMIC-CAPSLOCK-KEYMAP-PATCH.md` | CapsLock/NumLock lost on IME keymap switches: analysis, probe, patch |
| `BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md` | Apply the patch and build a test binary or patched `cosmic-comp` RPM |
| `cosmic-comp-capslock-keymap.patch` | The two-hunk patch |
| `build-cosmic-comp-patched.sh` | Helper: SRPM → patched `cosmic-comp` binary |
| `cosmic-capslock-probe.c` | Automated CapsLock regression probe |
| `cosmic-numlock-probe.c` | Automated NumLock regression probe |
| `virtual-keyboard-unstable-v1.xml` | Wayland protocol XML for the probe (MIT) |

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

## Expected time

Measured on a 6 vCPU / 6 thread / 15 GB RHEL 10.3 VM:

- 32 RPMs, sequential: **~9 hours** including two OOM retries
- 6 vCPU / 48 GB, no swap: expect **~7–7.5 hours**
- 12 vCPU / 48 GB: expect **~3.5–4.5 hours**
- Bare-metal 6C/12T / 64 GB source build (not RPM): ~1.5 hours

Build is CPU-bound; adding RAM removes OOM but does not replace missing CPU threads.

## CapsLock / NumLock + fcitx5 fix (optional)

This only affects users whose IME uses a virtual keyboard (fcitx5, VNSnowKey).
The default COSMIC keyboard path is unaffected. On COSMIC 1.11/1.12, an IME
keymap switch clears CapsLock/NumLock; a two-hunk `cosmic-comp` patch fixes it.

- Analysis and reproduction: [`COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./COSMIC-CAPSLOCK-KEYMAP-PATCH.md)
- Build steps (EL10 + Fedora 45, binary or RPM): [`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md)
- Patch: [`cosmic-comp-capslock-keymap.patch`](./cosmic-comp-capslock-keymap.patch)
- Probes: [`cosmic-capslock-probe.c`](./cosmic-capslock-probe.c), [`cosmic-numlock-probe.c`](./cosmic-numlock-probe.c)
- Protocol XML: [`virtual-keyboard-unstable-v1.xml`](./virtual-keyboard-unstable-v1.xml)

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

## Licensing / redistribution

- This repository (docs, scripts, probes) is **MIT**; see `LICENSE`.
- The CapsLock patch is a derivative of `cosmic-comp` and is provided under
  **GPL-3.0-only** (the component's license). The Wayland protocol XML is
  **MIT** with its original copyright header.
- COSMIC source is open source; keep license files and SRPMs.
- Do not redistribute proprietary fonts, wallpapers, or printer drivers.
- Do not imply endorsement by AlmaLinux, Rocky Linux, Red Hat, or System76.
- If you publish RPMs, you are responsible for licensing, CVEs, and support.
