# Build COSMIC Epoch 1.12 from source on EL10.3

Tested target: **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux 10.3**, x86_64.
This is a community guide; COSMIC is not an official EL10 desktop.

> Commands below assume you are at the repository root unless noted.

## 1. Scope

Builds the COSMIC 1.12.0 core RPM set:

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

Not included: `cosmic-ext-*`, `cosmic-reader`, fcitx5. Build those separately if needed.

## 2. Host requirements

- EL10.3, registered RHEL or Alma/Rocky repos
- 8+ GB free for SRPMs; 30 GB+ free total
- 16 GB RAM minimum; 32–64 GB recommended
- Add swap if RAM < 32 GB:
  ```bash
  sudo fallocate -l 8G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  ```

## 3. Enable repos

### RHEL

```bash
sudo subscription-manager repos \
  --enable "codeready-builder-for-rhel-10-$(uname -m)-rpms"
sudo dnf install -y \
  https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm
```

### AlmaLinux / Rocky Linux

```bash
sudo dnf install -y epel-release
sudo dnf config-manager --set-enabled crb
```

Verify:

```bash
dnf repolist
```

## 4. Fetch source SRPMs

The practical source is the third-party COPR `ligenix/enterprise-cosmic`
(same packaging used by AlmaLinux's atomic-desktop COSMIC image). It is not an
official Alma/Red Hat repository; review the spec files and licenses.

```bash
sudo dnf copr enable -y ligenix/enterprise-cosmic \
  "rhel+epel-10-$(uname -m)"

mkdir -p ~/cosmic-srpms
PKGS="cosmic-comp cosmic-session cosmic-panel cosmic-files cosmic-applets \
cosmic-settings cosmic-store cosmic-edit cosmic-term cosmic-launcher \
cosmic-app-library cosmic-bg cosmic-notifications cosmic-osd cosmic-osk \
cosmic-workspaces cosmic-greeter cosmic-initial-setup cosmic-randr \
cosmic-screenshot cosmic-settings-daemon xdg-desktop-portal-cosmic \
pop-launcher cosmic-player cosmic-monitor cosmic-idle cosmic-viewer \
cosmic-icon-theme cosmic-wallpapers cosmic-epoch cosmic-config-fedora greetd"

sudo dnf download --source \
  --repo="copr:copr.fedorainfracloud.org:ligenix:enterprise-cosmic" \
  --destdir "$HOME/cosmic-srpms" $PKGS
```

Pin the version: the SRPMs should be `1.12.0`. If the COPR moves to a newer
version, review the changes before building.

Disable COPR before building so DNF uses the EL10/EPEL toolchain:

```bash
sudo dnf config-manager --set-disabled \
  "copr:copr.fedorainfracloud.org:ligenix:enterprise-cosmic"
```

### 4.1. Why COPR SRPMs, not a raw GitHub build?

COSMIC's source lives on GitHub, but a desktop needs more than source. A usable
RPM set also needs:

- a spec per component (file lists, dependencies, licenses, dist tag);
- vendored Rust crates for offline builds (`cosmic-comp` alone has 674 crates);
- systemd units, PAM and greetd configuration, display-manager integration;
- desktop/AppStream metadata, icons, wallpapers;
- distro patches and build flags (`--offline --frozen`, `VERGEN_GIT_*`).

Upstream `just install` is not RPM packaging: no ownership, upgrade path, SELinux
context, file manifest, or dependency resolution. Recreating that for 32
components is the real cost of a pure-GitHub build.

| Approach | Source provenance | Packaging effort | EL10 integration | Long-term control |
|---|---|---|---|---|
| Raw GitHub + own specs | Best | Very high (write 32 specs) | You own it | You own it |
| COPR SRPMs (this guide) | Verified (28/32 exact SHA) | Low | Already done | Depends on COPR |
| Fork specs + pin upstream commits | Best | Medium | Kept, you own it | You own it |

This guide uses the middle option as a bootstrap, not as a permanent vendor. The
SRPMs are verified before building; the long-term exit path is in section 11.

### 4.2. Source provenance (COPR vs upstream)

COPR is a third-party build service, but the SRPMs contain the upstream source
tarball plus a distro spec/vendor bundle. All 32 SRPMs were checked against the
upstream archives:

| Result | Packages |
|---|---|
| Source tarball SHA256 identical to upstream | 28 |
| Content identical, tarball only adds `.git` | 2 (`cosmic-initial-setup`, `cosmic-wallpapers`) |
| Different upstream (Pagure, same commit) | 1 (`cosmic-config-fedora`) |
| Meta package, no source | 1 (`cosmic-epoch`) |
| Specs with patches | 5 packages, 6 patches |

The two data packages include a `.git` directory; their `HEAD` matches the
`%global commit` in the spec and the remote is `github.com/pop-os/...`. The
`cosmic-config-fedora` tarball matches Pagure commit
`d35e0874b5c1d350d831fdf9b94e234e6e7dfdb5` (verified by git clone).

Patches (all visible in the SRPMs):

- `cosmic-applets`: relative symlink in justfile (packaging)
- `cosmic-greeter`: display-manager service file (integration)
- `cosmic-settings-daemon`: battery sounds use freedesktop theme (branding)
- `cosmic-viewer`: use system libheif; fix `.desktop` validation (dependency/packaging)
- `pop-launcher`: `POP_LAUNCHER_LIB_DIR` backport from upstream PR #242 (functional)

So the code is upstream; the differences are packaging/build metadata. Run the
included checker before trusting a package set:

```bash
chmod +x scripts/verify-provenance.sh
./scripts/verify-provenance.sh ~/cosmic-srpms
```

It extracts each SRPM, reads `Source0`/`Patch*`/`%global commit`, downloads the
upstream archive, compares SHA256, and writes `provenance-report.tsv`. Packages
with a local-only `Source0` or a meta spec are flagged `NO_URL`/`NO_SOURCE` for
manual review.

If you require a pure-upstream build, use `git clone --recurse-submodules`
`https://github.com/pop-os/cosmic-epoch` at `epoch-1.12.0` and write your own
packaging; the code is the same, but packaging effort is much higher. The
superproject has about 31 submodules and covers most components, but not
`greetd`, `cosmic-config-fedora`, or the `cosmic-epoch` meta package. AlmaLinux's
atomic-desktop image uses this COPR at build time; it is not an official full
desktop.

## 5. Install build dependencies

```bash
sudo dnf install -y \
  rpm-build rpmdevtools dnf-plugins-core \
  cargo rust cargo-rpm-macros just lld \
  gcc gcc-c++ make git pkgconf-pkg-config \
  systemd-devel mesa-libgbm-devel libseat-devel libdisplay-info-devel \
  libinput-devel wayland-devel libxkbcommon-devel libglvnd-devel pixman-devel \
  dbus-devel libdav1d-devel flatpak-devel appstream-devel libxmlb-devel \
  ostree-devel clang-devel pam-devel \
  gstreamer1-devel gstreamer1-plugins-base-devel

rpmdev-setuptree
```

> On Alma 10.3 do **not** install `rust-toolset` together with EPEL
> `cargo-rpm-macros`; they conflict. Use `rust` + `cargo` + `cargo-rpm-macros`.

## 6. Build

Manual loop:

```bash
mkdir -p ~/build-cosmic-logs
for src in ~/cosmic-srpms/*.src.rpm; do
  name=$(basename "$src" | sed 's/-[0-9].*//')
  echo "=== $name ==="
  rpm -i --replacefiles "$src"
  spec="$HOME/rpmbuild/SPECS/$name.spec"
  [ -f "$spec" ] || { echo "missing $spec"; continue; }

  sudo dnf builddep -y "$spec"

  start=$(date +%s)
  rpmbuild -ba --define "debug_package %{nil}" "$spec" \
    > "$HOME/build-cosmic-logs/$name.log" 2>&1
  rc=$?
  echo "$name build=$rc wall=$(( $(date +%s) - start ))s" \
    | tee -a "$HOME/build-cosmic-logs/summary.txt"
done
```

Or use the included script:

```bash
./scripts/build-cosmic-el10.sh
```

> **Optional CapsLock/NumLock fix:** if you use fcitx5 or another IME, rebuild
> `cosmic-comp` with the patch in
> `BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`. It is a two-hunk change and does not
> affect the rest of the RPM set.

Result:

```text
~/rpmbuild/RPMS/x86_64/
~/rpmbuild/RPMS/noarch/
~/build-cosmic-logs/
```

## 7. OOM tuning

Large Rust packages can exceed 16 GB when built with default jobs and debuginfo.
If a package is killed with `SIGKILL`:

```bash
export CARGO_BUILD_JOBS=2
export CARGO_PROFILE_RELEASE_DEBUG=0
export CARGO_PROFILE_RELEASE_LTO=false
rpmbuild -ba --define "debug_package %{nil}" \
  --define "_smp_mflags -j2" ~/rpmbuild/SPECS/<package>.spec
```

Add swap, or use a host with more RAM. `debug_package %{nil}` already skips
debuginfo RPMs but the Rust profile may still emit debug info; the env above
reduces memory.

## 8. Optional: local repo

```bash
sudo dnf install -y nginx createrepo_c
sudo mkdir -p /var/www/html/cosmic
sudo cp ~/rpmbuild/RPMS/x86_64/*.rpm ~/rpmbuild/RPMS/noarch/*.rpm \
  /var/www/html/cosmic/
sudo createrepo_c --database /var/www/html/cosmic
sudo restorecon -Rv /var/www/html/cosmic
```

Example nginx snippet:

```nginx
server {
    listen 8080;
    root /var/www/html/cosmic;
    autoindex on;
}
```

Client:

```ini
[cosmic-local]
name=COSMIC 1.12 local
baseurl=http://<server>:8080/
enabled=1
gpgcheck=0
```

For production, sign packages and metadata, use `gpgcheck=1`, and host over HTTPS.

## 9. Signing (optional)

```bash
gpg --full-generate-key
KEYID=$(gpg --list-keys --with-colons | awk -F: '/^pub/{getline; print $5; exit}')
echo "%_gpg_name $KEYID" >> ~/.rpmmacros

# If re-signing existing RPMs:
rpm --delsign /path/*.rpm
rpm --addsign /path/*.rpm

createrepo_c --database /var/www/html/cosmic
gpg --detach-sign --armor \
  -o /var/www/html/cosmic/repodata/repomd.xml.asc \
  /var/www/html/cosmic/repodata/repomd.xml
```

Publish the public key and use `gpgcheck=1`/`repo_gpgcheck=1` on clients.
Never put the private signing key on a shared build worker.

## 10. Test

- Log out and select **COSMIC** at GDM.
- Verify:
  ```bash
  rpm -q cosmic-epoch cosmic-comp cosmic-session
  ls /usr/share/wayland-sessions/
  loginctl
  ```
- Use a real GPU for COSMIC; virtual GPUs (QXL/virtio without virgl) are known to
  trigger the blur/EGL crash. See `KNOWN-ISSUES.md`.

## 11. Maintenance: COPR is a dependency, not a foundation

The COPR is a community project, not a vendor with an SLA. Using it is fine for a
bootstrap; depending on it forever is the risk.

### 11.1. Risks

- **Maintenance lag**: new COSMIC releases or CVE fixes may not be packaged
  promptly, or the COPR may stop updating. EPEL/toolchain changes can break old
  specs with nobody fixing them.
- **Drift**: specs, patches, and vendor bundles can diverge from upstream. This
  set already shows small examples: two tarballs are repacked with `.git`, two
  have local-only `Source0`, and one patch (`pop-launcher`) changes behavior.
- **Availability/immutability**: COPR can be unavailable or a project removed, and
  an SRPM at the same version can be replaced. Re-downloading "latest" is not a
  reproducible build input.
- **Trust**: the spec `%build` runs commands on your builder; the COPR maintainer
  is a supply-chain trust anchor. Source verification helps, but review matters.
- **Atomic-first testing**: COPR packages are exercised by Alma's atomic image
  build. A normal `dnf` desktop exposes integration gaps (display-manager alias,
  `/usr/lib64` plugin paths, sound themes, session presets) that image compose can
  hide.

### 11.2. Keep COPR at arm's length

1. **Snapshot** the SRPMs and a `SHA256SUMS` file for every release; build from the
   snapshot, not from whatever COPR has today.
2. **Verify** with `scripts/verify-provenance.sh` each time and keep the report.
3. **Pin** the version (`1.12.0` in this guide) and record upstream commit/tag.
4. **Build in a disposable VM**; do not put signing keys or secrets on the builder.
5. **Sign offline** after testing.
6. **Test the normal desktop**, not only an image/VM boot: GDM/session choice,
   greeter, launcher plugins, battery sound, portal, fcitx5.

### 11.3. Moving to self-owned specs

When you need long-term control, keep the COPR packaging but stop depending on
COPR at build time:

1. Copy the spec, patches, and vendor config from the SRPM snapshot into your git.
2. Point `Source0` at an **immutable commit URL**, not a moving tag:
   ```text
   https://github.com/pop-os/<repo>/archive/<full-commit-sha>/<repo>-<sha>.tar.gz
   ```
   or host the tarball internally with a checksum.
3. Keep `%global commit`/`commitdatestring` (needed for `VERGEN_GIT_*`).
4. Keep patches as files with a short rationale; do not hide forward-ports.
5. Regenerate the vendor bundle (`cargo vendor vendor`) and update the config.
6. Build in mock/koji against EL10/EPEL/CRB with the COPR repo **disabled**.
7. Sign and publish with your own key; you now own CVEs and upgrade paths.

### 11.4. When to leave COPR

| Trigger | Action |
|---|---|
| Upstream releases 1.13/1.14 | Test early; do not wait for COPR |
| COPR inactive > 60 days after an upstream release | Fork specs, build from upstream commits |
| COPR build broken > 2 weeks | Fix locally / fork; do not block users |
| CVE in a component | Patch and rebuild immediately |
| Unexplained spec/patch change | Diff, pin the previous SRPM, review before use |
| Needed EL10 patch not accepted by COPR | Carry it in your own spec |

## 12. Notes

- Build is CPU-bound; 6 vCPU/15 GB took ~9 h for 32 RPMs including OOM retries.
- 12 vCPU/48 GB is a much better build host.
- COPR/SRPM content can change; review specs, licenses, and version pinning.
- This guide does not grant support or endorsement from AlmaLinux, Rocky Linux,
  Red Hat, or System76.
