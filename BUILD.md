# Build COSMIC Epoch 1.12 from source on EL10.3

Build guide for **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux 10.3** (x86_64).

> **Status: personal experiment — unofficial.** Not affiliated with, endorsed
> by, or supported by Rocky Linux, AlmaLinux, Red Hat, System76, or the COSMIC
> project. Provided as-is, no warranty.

Most users should install the prebuilt test repository instead of building:
see the [installation guide](./README.md). Build from source if you need
reproducibility, a different package set, or you do not want to trust the test
signing key.

## What this builds

The COSMIC 1.12.0 core RPM set:

```text
cosmic-comp, cosmic-session, cosmic-panel, cosmic-files, cosmic-applets,
cosmic-settings, cosmic-store, cosmic-edit, cosmic-term, cosmic-launcher,
cosmic-app-library, cosmic-bg, cosmic-notifications, cosmic-osd, cosmic-osk,
cosmic-workspaces, cosmic-greeter, cosmic-initial-setup, cosmic-randr,
cosmic-screenshot, cosmic-settings-daemon, xdg-desktop-portal-cosmic,
pop-launcher, cosmic-player, cosmic-monitor, cosmic-idle, cosmic-viewer,
cosmic-icon-theme, cosmic-wallpapers, cosmic-epoch, cosmic-config-fedora,
greetd
```

Not included: `cosmic-ext-*`, `cosmic-reader`, fcitx5. The test repository
contains additional packages; build those separately if needed.

## Host requirements

- EL10.3, registered RHEL or Alma/Rocky repos
- EPEL 10 + CRB enabled
- 8+ GB free for SRPMs; 30 GB+ free total (50+ GB recommended)
- 16 GB RAM minimum; 32–64 GB recommended
- 6+ vCPU; the build is CPU-bound
- Add swap if RAM < 32 GB:

  ```bash
  sudo fallocate -l 8G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  ```

## Quick start

Run as a normal user with `sudo` access (not root), from the repository root:

```bash
# review the script first
less scripts/build-cosmic-el10.sh
chmod +x scripts/build-cosmic-el10.sh
./scripts/build-cosmic-el10.sh
```

The script:

1. enables EPEL/CRB (or RHEL CodeReady Builder);
2. installs `rpm-build`, `rpmdevtools`, `dnf-plugins-core`;
3. enables the third-party COPR `ligenix/enterprise-cosmic` and downloads the
   source SRPMs;
4. **disables** the COPR before building, so the build uses the EL10/EPEL
   toolchain;
5. installs build dependencies and runs `rpmbuild -ba` for each SRPM.

Result:

```text
~/rpmbuild/RPMS/x86_64/
~/rpmbuild/RPMS/noarch/
~/build-cosmic-logs/summary.txt
```

The detailed, step-by-step version (manual SRPM download, provenance checks,
OOM tuning, local repo, signing, maintenance strategy) is in
[`docs/BUILD-COSMIC-1.12-EL10.md`](./docs/BUILD-COSMIC-1.12-EL10.md).

## Expected build time

Measured on a 6 vCPU / 6 thread / 15 GB RHEL 10.3 VM:

- 32 RPMs, sequential: **~9 hours**, including two OOM retries
- 6 vCPU / 48 GB, no swap: expect **~7–7.5 hours**
- 12 vCPU / 48 GB: expect **~3.5–4.5 hours**
- Bare-metal 6C/12T / 64 GB source build (not RPM): ~1.5 hours

The build is CPU-bound; more RAM removes OOM but does not replace CPU threads.

## Source provenance and COPR

The build starts from COPR SRPMs because they already contain the EL10
packaging (specs, vendor bundles, systemd/PAM/greetd integration, patches).
Building from raw GitHub would mean recreating that packaging for 32
components.

The source was checked against upstream archives:

- 28/32 source tarballs match upstream SHA256;
- 2 add only a `.git` directory;
- 1 comes from Pagure (same commit);
- 1 is a meta package.

Run the checker before trusting a package set:

```bash
chmod +x scripts/verify-provenance.sh
./scripts/verify-provenance.sh ~/cosmic-srpms
```

COPR is a bootstrap, not a vendor. It has no SLA: releases or CVE fixes may
lag, specs/patches can drift from upstream, and SRPMs are not immutable. For
long-term use, snapshot the SRPMs, keep the provenance report, and plan to fork
the specs with `Source0` pinned to upstream commit SHAs. See sections **4.1**,
**4.2**, and **11** in the detailed guide.

## Optional CapsLock/NumLock fix

Only needed if an IME uses a virtual keyboard (fcitx5, VNSnowKey). Upstream
COSMIC 1.11/1.12 clears CapsLock/NumLock when the IME switches the
virtual-keyboard keymap; a two-hunk `cosmic-comp` patch fixes it.

- Analysis and reproduction:
  [`docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md)
- Build steps (EL10 + Fedora, binary or RPM):
  [`docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md)
- Patch: [`patches/cosmic-comp-capslock-keymap.patch`](./patches/cosmic-comp-capslock-keymap.patch)

Fast path (test binary, after you have the `cosmic-comp` source SRPM):

```bash
./scripts/build-cosmic-comp-patched.sh ~/cosmic-patch-src/cosmic-comp-*.src.rpm
sudo cp -a /usr/bin/cosmic-comp /usr/bin/cosmic-comp.orig
sudo install -Dm755 <printed-binary> /usr/bin/cosmic-comp
sudo restorecon -v /usr/bin/cosmic-comp
sudo reboot
```

For a distributable RPM, follow section 4 of the patch build guide.

## Local repo and signing

The detailed guide shows how to turn `~/rpmbuild/RPMS` into a local nginx
repository (section 8) and how to sign RPMs/`repomd.xml` (section 9). For a
signed repo:

- sign only after testing;
- keep the private key off the build worker;
- use `gpgcheck=1` and `repo_gpgcheck=1` on clients;
- sign `repomd.xml` with the **primary** key (a signing subkey can make dnf
  report `Signing key not found`).

## Repository layout

```text
BUILD.md                                   this file
README.md                                  install guide
docs/
  BUILD-COSMIC-1.12-EL10.md                detailed build guide
  BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md      patched cosmic-comp build
  COSMIC-CAPSLOCK-KEYMAP-PATCH.md          analysis and probes
  KNOWN-ISSUES.md                          runtime/build caveats
  deps-el10.txt                            package/toolchain checklist
patches/
  cosmic-comp-capslock-keymap.patch
scripts/
  build-cosmic-el10.sh
  build-cosmic-comp-patched.sh
  verify-provenance.sh
tools/
  cosmic-capslock-probe.c
  cosmic-numlock-probe.c
  virtual-keyboard-unstable-v1.xml
```

## Notes

- If a Rust package is killed with `SIGKILL`, reduce jobs and debug info:

  ```bash
  export CARGO_BUILD_JOBS=2
  export CARGO_PROFILE_RELEASE_DEBUG=0
  export CARGO_PROFILE_RELEASE_LTO=false
  rpmbuild -ba --define "debug_package %{nil}" \
    --define "_smp_mflags -j2" ~/rpmbuild/SPECS/<package>.spec
  ```

  See section 7 of the detailed guide.

- On Alma 10.3 do **not** install `rust-toolset` together with EPEL
  `cargo-rpm-macros`; they conflict. Use `rust` + `cargo` + `cargo-rpm-macros`.

## Licensing

- This repository (docs, scripts, probes) is **MIT**; see `LICENSE`.
- The CapsLock patch is a derivative of `cosmic-comp` and is provided under
  **GPL-3.0-only** (the component's license). The Wayland protocol XML is
  **MIT** with its original copyright header.
- COSMIC source is open source; keep license files and SRPMs.
- Do not imply endorsement by AlmaLinux, Rocky Linux, Red Hat, or System76.
- If you publish RPMs, you are responsible for licensing, CVEs, and support.
