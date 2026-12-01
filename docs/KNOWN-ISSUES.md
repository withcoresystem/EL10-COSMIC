# Known issues — COSMIC 1.12.0 on EL10.3

## 1. COSMIC is not official

COSMIC is not supported by AlmaLinux, Rocky Linux, or Red Hat. Expect breakage on
kernel/Mesa updates. Test on the target hardware before deployment.

## 2. cosmic-comp blur/EGL crash on virtual GPUs

Symptoms:

```text
cosmic-comp: thread 'main' panicked at 'Custom Shaders not initialized':
src/backend/render/wayland/blur_effect.rs:113
```

Then clients (cosmic-edit, cosmic-app-library, cosmic-applets, files applet,
workspaces, Firefox…) crash with `SIGSEGV`/`SIGABRT` in `libwayland-client`.

Reproduced on:

- virtio-vga without virgl
- QXL

Workarounds:

- Disable Frosted/Blur in COSMIC Settings (Panel/Windows/Applets/System interface).
- Use GNOME for QXL/virtio VMs.
- Test COSMIC on a real GPU (Intel/AMD/NVIDIA with working EGL/GBM).
- After a compositor crash, log out/in or reboot to restore DRM master.

Upstream 1.12.0 is the latest tag at the time of testing; no fixed 1.12.x was
available in the COPR.

## 3. OOM during Rust builds

`cosmic-settings`/`cosmic-viewer` can be killed with `SIGKILL` on 15–16 GB hosts.

Mitigation:

```bash
CARGO_BUILD_JOBS=2 \
CARGO_PROFILE_RELEASE_DEBUG=0 \
CARGO_PROFILE_RELEASE_LTO=false \
rpmbuild -ba --define "debug_package %{nil}" \
  --define "_smp_mflags -j2" ~/rpmbuild/SPECS/<pkg>.spec
```

Add swap, or use 32+ GB RAM.

## 4. fcitx5 / IME

- **CapsLock/NumLock regression (COSMIC 1.11/1.12):** with fcitx5 or another
  IME that uses the virtual keyboard, CapsLock only affects the first character
  and may not turn off. This is a `cosmic-comp` keymap-switch bug, not an IME
  bug. Root cause, probe, patch, and build steps:
  [`COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./COSMIC-CAPSLOCK-KEYMAP-PATCH.md),
  [`BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md).
  The test RPM repository's `cosmic-comp-1.12.0-2.el10` already includes the
  patch; a source build must apply it.
- The build guide does not package fcitx5; the test RPM repository does.
- COSMIC native iced apps may not handle IME. `cosmic-term` does not accept
  Vietnamese input; use a GTK/Qt app (Firefox, editor) to test fcitx5.
- fcitx5 works with COSMIC text-input-v3/input-method-v2 once configured.

## 5. Greeter / display-manager

The `cosmic-greeter` RPM installs a unit with `Alias=display-manager.service`
(patch applied in the COPR spec). If you also keep GDM, do **not** enable
`cosmic-greeter.service` blindly: enabling it can take over the
`display-manager.service` alias. Either use one display manager, or
disable/stop the other and verify the alias.

## 6. Source/SRPM caveats

- This guide uses SRPMs from the third-party COPR; review specs and licenses.
- COPR is a bootstrap, not a vendor: updates/CVE fixes can lag, specs and patches
  can drift from upstream, and SRPMs are not immutable. Snapshot what you build
  and plan to fork the specs with commit-pinned `Source0`; see sections 4.1 and 11
  of `BUILD-COSMIC-1.12-EL10.md`.
- All 32 SRPMs were checked: 28 source tarballs match upstream SHA256, 2 add only
  a `.git` directory (HEAD matches the spec commit), 1 is from Pagure
  (`cosmic-config-fedora`), 1 is a meta package (`cosmic-epoch`). Five packages
  carry six patches (packaging, sound theme, system libheif, pop-launcher env var);
  see the provenance section in the build guide.
- Run `scripts/verify-provenance.sh ~/cosmic-srpms` to reproduce the check.
- Vendor bundles are generally complete, but if a build reports a missing crate,
  regenerate with `cargo vendor` from the upstream source; also clean stale
  `~/rpmbuild/BUILD` state first.
- Pin 1.12.0 and keep SRPMs; COPR packaging may change between rebuilds.
- `cosmic-greeter` built from a plain tarball may need:
  ```bash
  export VERGEN_GIT_COMMIT_DATE=...
  export VERGEN_GIT_SHA=...
  ```
  The RPM spec normally sets these.
- `%autorelease`/`%autochangelog` are supported by EL10 rpm; if not, patch the spec.

## 7. Licensing

- COSMIC is open source; preserve license files and SRPMs.
- Do not redistribute proprietary fonts, wallpapers, or printer drivers.
- Do not imply endorsement by AlmaLinux, Rocky Linux, Red Hat, or System76.
