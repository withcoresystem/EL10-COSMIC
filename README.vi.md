# COSMIC 1.12 trên EL10.3 — hướng dẫn cài đặt (không chính thức)

[English](./README.md) | [Tiếng Việt](./README.vi.md)

Hướng dẫn cài đặt cho **RHEL 10.3 / AlmaLinux 10.3 / Rocky Linux 10.3**
(x86_64).

> **Trạng thái: thử nghiệm cá nhân — không chính thức.** Đây là bản thử nghiệm
> COSMIC trên EL10, **không** liên kết, không được bảo trợ và không được hỗ trợ
> bởi Rocky Linux, AlmaLinux, Red Hat, System76 hay dự án COSMIC. Không có gì ở
> đây là bản build/gói chính thức. Mọi thứ được cung cấp nguyên trạng, không bảo
> hành; tự chịu rủi ro khi dùng. COSMIC do System76 phát triển và không phải
> desktop chính thức của AlmaLinux, Rocky Linux hay Red Hat.

Hướng dẫn này cài từ **repo RPM test** dựng sẵn. Nếu muốn tự build toàn bộ, xem
[`BUILD.md`](./BUILD.md).

`cosmic-comp` trong repo test là upstream **1.12.0 cộng patch 2 hunk** sửa lỗi
CapsLock/NumLock bị tắt khi IME (fcitx5, VNSnowKey) đổi keymap bàn phím ảo. Phần
còn lại của COSMIC 1.12.0 giữ nguyên. Chi tiết:
[`docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md`](./docs/COSMIC-CAPSLOCK-KEYMAP-PATCH.md).

![COSMIC 1.12 trên Rocky Linux 10.3](docs/images/el10-cosmic.webp)

*Ảnh chụp từ laptop thật: ASUS VivoBook X421IAY (Ryzen 5 4500U, Radeon Vega,
1920×1080) chạy Rocky Linux 10.3. COSMIC, fcitx5 + Ngó Sen và applet panel chạy
ổn, chưa thấy lỗi; đây vẫn là bản test.*

## Chọn tình huống

| Tình huống | Cài gì |
|---|---|
| Máy đã có GNOME/KDE, chỉ muốn thêm COSMIC | `sudo dnf group install cosmic-desktop` |
| Máy EL10 server/base, chưa có desktop | `sudo dnf group install cosmic-desktop-environment` |
| Chỉ cần fcitx5 (không cần bộ gõ tiếng Việt) | `sudo dnf install fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool` |
| Người Việt: fcitx5 + Ngó Sen + applet panel | `sudo dnf install ngosen-cosmic` |

Cả 4 tình huống dùng chung repo test; cấu hình repo một lần ở dưới.

Repo chỉ có **x86_64**. Nội dung gồm COSMIC 1.12 (với `cosmic-comp` đã patch),
bộ fcitx5, các gói Ngó Sen và một số RPM build/dependency; `dnf` chỉ cài những
gì cần cho tình huống bạn chọn.

## 1. Thêm repo test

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

### Repo và key ký

```bash
BASE=https://repo.coresystem.vn/el10/cosmic
sudo curl -fsSL -o /etc/yum.repos.d/el10-cosmic.repo "$BASE/el10-cosmic.repo"
sudo curl -fsSL -o /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic \
  "$BASE/RPM-GPG-KEY-el10-cosmic"
sudo rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic

# metadata đổi: xoá cache của cả root và user
sudo dnf clean all && dnf clean all
```

Kiểm tra fingerprint trước khi tin key:

```bash
gpg --show-keys --with-fingerprint /etc/pki/rpm-gpg/RPM-GPG-KEY-el10-cosmic
```

```text
632D A6D2 5AE7 4622 5EA8  A4C8 9C11 A04D DF31 5CA7
EL10 COSMIC community build (unofficial test) <support@coresystem.vn>
```

Repo được ký bằng key test nằm trên card Pico 2 OpenPGP. **Không có backup**
private key; repo có thể bị build lại hoặc xoá bất kỳ lúc nào và **không phải**
nguồn gói chính thức của AlmaLinux/Rocky/RHEL/COSMIC.

Lưu ý:

- Lần đầu user thường chạy `dnf`, dnf sẽ hỏi import key. Trong script/CI phải
  dùng `dnf -y`, nếu không dnf coi như trả lời "no" và báo
  `Signing key not found`.
- `repo_gpgcheck=1` được bật: `dnf makecache` sẽ verify `repomd.xml.asc`.
- Nếu `dnf group list` không thấy group, chạy lại `sudo dnf clean all` **và**
  `dnf clean all` (cache root và user tách riêng).

## 2. Máy đã có desktop

Dùng khi đã có GDM/SDDM/GNOME/KDE và chỉ muốn thêm phiên COSMIC.

```bash
sudo dnf group install cosmic-desktop

# tuỳ chọn: vài app group không kéo
sudo dnf install cosmic-term cosmic-files cosmic-edit
```

`cosmic-session` yêu cầu `cosmic-greeter`, nên gói greeter/greetd cũng được cài.
Nếu preset của gói đổi display manager sang `cosmic-greeter` mà bạn muốn giữ
GDM/SDDM:

```bash
systemctl status display-manager --no-pager
sudo systemctl enable gdm      # hoặc: sudo systemctl enable sddm
sudo systemctl set-default graphical.target
```

Logout rồi chọn phiên **COSMIC** ở màn hình đăng nhập. Kiểm tra trong phiên:

```bash
loginctl show-session "$XDG_SESSION_ID" -p Type -p Desktop -p Active
pgrep -a cosmic-comp
```

## 3. Máy base server — chưa có desktop

Dùng trên bản EL10 tối giản (không GNOME/KDE).

```bash
sudo dnf group install cosmic-desktop-environment
```

Group gồm:

- `cosmic-epoch` (session, compositor, panel, applets, term/files/edit, store,
  settings, portal);
- Mesa DRI/Vulkan, `xorg-x11-server-Xwayland`;
- `xdg-desktop-portal` + GTK portal, Noto Sans;
- weak deps như Firefox, `gnome-keyring`, `xrdb`.

Muốn cài tối giản, bỏ weak deps: thêm `--setopt=install_weak_deps=False`.

### Cách khởi động

**A. Greeter (khuyến nghị cho máy có màn hình/console):**

```bash
sudo systemctl set-default graphical.target
sudo systemctl enable --now cosmic-greeter cosmic-greeter-daemon
sudo reboot
```

**B. Từ TTY, không cần display manager:**

```bash
start-cosmic
```

Cách này giữ `multi-user.target`; thoát phiên là về console. Phù hợp để thử
nhanh.

**C. GDM/SDDM nếu muốn quen thuộc:**

```bash
sudo dnf install gdm                 # hoặc: sudo dnf install sddm (EPEL)
sudo systemctl enable gdm
sudo systemctl set-default graphical.target
```

### Lưu ý phần cứng

- VM cần virtio-gpu (hoặc GPU thật) + Mesa; không có tăng tốc GPU thì llvmpipe
  chạy được nhưng chậm, và các warning EGL/Zink trong journal là bình thường.
- Console BMC (ast/mgag200) chạy được nhưng chậm.
- SELinux Enforcing đã test; kiểm tra `ausearch -m avc -ts boot` nếu có bất
  thường.
- `cosmic-ext-storage` trong repo test là `-2.el10`, đã sửa lỗi tên unit
  systemd trong `%post` của upstream.

### Rollback về console

```bash
sudo systemctl disable cosmic-greeter cosmic-greeter-daemon
sudo rm -f /etc/systemd/system/display-manager.service
sudo systemctl set-default multi-user.target
sudo reboot
```

## 4. Chỉ fcitx5 (không cần bộ gõ tiếng Việt)

```bash
sudo dnf install fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool
```

- `fcitx5-qt`: module cho app Qt5/Qt6.
- `fcitx5-gtk`: module GTK3/GTK4 (Firefox, app GNOME).
- `fcitx5-configtool`: GUI cấu hình Qt6 (kéo KF6 từ EPEL).

Bộ gõ khác: `sudo dnf install fcitx5-bamboo`, hoặc engine bạn cần.

fcitx5 có file XDG autostart nên COSMIC sẽ chạy khi đăng nhập. Với app dùng IM
module (nhất là X11/GTK), export biến môi trường:

```bash
mkdir -p ~/.config/environment.d
cat > ~/.config/environment.d/50-fcitx5.conf <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
QT_IM_MODULES=wayland;fcitx
XMODIFIERS=@im=fcitx
EOF
```

Logout/login (hoặc restart app), sau đó:

```bash
fcitx5-configtool     # thêm bàn phím/bộ gõ, đặt phím chuyển
fcitx5-remote -n      # bộ gõ hiện tại
```

## 5. Người Việt — fcitx5 + Ngó Sen + applet

```bash
sudo dnf install ngosen-cosmic
```

Meta `ngosen-cosmic` kéo:

```text
fcitx5, fcitx5-ngosen (engine có menu tray checkable),
fcitx5-configtool, fcitx5-qt, fcitx5-gtk, cosmic-applet-ngosen
weak deps: cutecosmic-qt6, python3-pyqt6, qt6-qtsvg
```

Sau khi cài:

1. Áp dụng môi trường fcitx5 ở mục 4 rồi logout/login.
2. Mở `fcitx5-configtool` và thêm **Ngó Sen** (hoặc Bamboo).
3. Trong COSMIC Settings → Desktop → Panel → Applets, thêm **NgoSen** vào panel.

Applet điều khiển bật/tắt tiếng Việt qua D-Bus controller của fcitx5; không cần
tray icon. Các mục trong menu tray là checkable cho hợp COSMIC.

## 6. Kiểm tra repo

```bash
# metadata + chữ ký repomd
sudo dnf makecache

# group phải hiện
dnf group list --hidden | grep -i cosmic
dnf group info cosmic-desktop-environment

# tải thử một gói và kiểm tra chữ ký RPM
dnf download --destdir /tmp/el10-check cosmic-comp
rpm -Kv /tmp/el10-check/*.rpm
```

Chữ ký RPM mong đợi: `key ID df315ca7: OK`.

Xử lý sự cố:

| Hiện tượng | Cách sửa |
|---|---|
| `Signing key not found` | import lại key ở mục 1; trong script dùng `dnf -y` |
| Không thấy group | `sudo dnf clean all` và `dnf clean all`, rồi thử lại |
| `display-manager` trỏ `cosmic-greeter` nhưng muốn GDM | `sudo systemctl enable gdm` |
| `cosmic-comp` crash/EGL lỗi trên VM | dùng virtio-gpu có tăng tốc, hoặc GPU thật; xem `docs/KNOWN-ISSUES.md` |
| CapsLock/NumLock bị reset khi đổi IME | `cosmic-comp` trong repo đã có patch; xem mục 7 |

## 7. Khác gì so với upstream 1.12.0

`cosmic-comp-1.12.0-2.el10` trong repo test là **upstream 1.12.0 + patch 2 hunk
CapsLock/NumLock**. Khi IME đổi keymap bàn phím ảo, COSMIC 1.11/1.12 xoá trạng
thái locked modifier nên CapsLock/NumLock bị tắt (gõ tiếng Việt là trường hợp
hay gặp). Patch:

- bỏ qua các phím lock khi cập nhật keymap bàn phím ảo;
- lưu và khôi phục locked modifier mask quanh `set_keymap_from_string` /
  `set_xkb_config`.

Phần còn lại của COSMIC 1.12.0 giữ nguyên. Engine `fcitx5-ngosen` có patch nhỏ
riêng (menu tray checkable, xem mục 5). Nếu tự build từ source, phải áp patch
CapsLock — xem [`BUILD.md`](./BUILD.md).

## 8. Tự build từ source

Nếu cần reproducible hoặc muốn tự build lại RPM:

- Tổng quan và quick start: [`BUILD.md`](./BUILD.md)
- Hướng dẫn chi tiết: [`docs/BUILD-COSMIC-1.12-EL10.md`](./docs/BUILD-COSMIC-1.12-EL10.md)
- Build `cosmic-comp` có patch: [`docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md`](./docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md)
- Patch: [`patches/cosmic-comp-capslock-keymap.patch`](./patches/cosmic-comp-capslock-keymap.patch)

## 9. Cấu trúc repo

```text
README.md                                  hướng dẫn cài đặt (English)
README.vi.md                               hướng dẫn cài đặt (tiếng Việt)
BUILD.md                                   tổng quan build từ source
docs/
  BUILD-COSMIC-1.12-EL10.md                hướng dẫn build chi tiết
  BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md      build cosmic-comp có patch
  COSMIC-CAPSLOCK-KEYMAP-PATCH.md          phân tích, probe, lý do patch
  KNOWN-ISSUES.md                          lỗi đã biết
  deps-el10.txt                            checklist package/toolchain
  images/el10-cosmic.webp                  ảnh minh họa (Rocky 10.3 laptop)
patches/
  cosmic-comp-capslock-keymap.patch        patch 2 hunk (GPL-3.0-only)
scripts/
  build-cosmic-el10.sh                     build bộ RPM 1.12
  build-cosmic-comp-patched.sh             build binary cosmic-comp có patch
  verify-provenance.sh                     đối chiếu source SRPM với upstream
tools/
  cosmic-capslock-probe.c                  probe CapsLock tự động
  cosmic-numlock-probe.c                   probe NumLock tự động
  virtual-keyboard-unstable-v1.xml         protocol XML (MIT)
LICENSE
SHA256SUMS
```

## 10. Lỗi đã biết

Xem [`docs/KNOWN-ISSUES.md`](./docs/KNOWN-ISSUES.md). Các lỗi hay gặp trên VM:

- warning EGL/Zink/Mesa và render chậm khi không có tăng tốc GPU;
- `cosmic-files` có thể log lỗi layer surface lúc khởi động; app vẫn chạy;
- group không cài screen reader (`dnf install orca` nếu cần);
- `cosmic-greeter` có thể log `Failed to create watcher for
  com.system76.CosmicTheme.*`; không ảnh hưởng trong phiên greeter.

## Giấy phép / phân phối lại

- Repo này (docs, scripts, probes) là **MIT**; xem [`LICENSE`](./LICENSE).
- Patch CapsLock là derivative của `cosmic-comp`, phát hành dưới
  **GPL-3.0-only** (giấy phép của component). Protocol XML của Wayland là
  **MIT** với copyright header gốc.
- Source COSMIC là open source; giữ license và SRPM.
- Không phân phối lại font, wallpaper hay driver máy in độc quyền.
- Không ngụ ý được AlmaLinux, Rocky Linux, Red Hat hay System76 bảo trợ.
- Nếu bạn phát hành RPM, bạn tự chịu trách nhiệm license, CVE và hỗ trợ.
