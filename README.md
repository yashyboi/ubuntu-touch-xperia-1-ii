> [!WARNING]
> **Experimental software — flashing this port can brick your device, wipe all data, or leave it unbootable. Use at your own risk. The author and contributors are not liable for any damage, data loss, or hardware failure caused by installing or using this project.**

# Ubuntu Touch for Sony Xperia 1 II (`pdx203`)

Community port of **Ubuntu Touch 24.04-2.x** (Lomiri, Halium 11 / VNDK 30) to the
**Sony Xperia 1 II** (`XQ-AT51` / `XQ-AT52`, Qualcomm SM8250 `kona`).

> **Status: experimental.** It boots to a usable Lomiri session and most core
> hardware works, but this is a work in progress. Flashing replaces the Android
> system on the active slot and **wipes userdata**. Back up first, and keep the
> stock firmware and a fastbootd-capable recovery available for rollback.

This README is the full build, install, first-boot, update and rollback guide.
Per-feature status is in [FEATURES.md](FEATURES.md).

## Device support

| Item | Value |
| --- | --- |
| Device | Sony Xperia 1 II (`pdx203`) |
| Models | XQ-AT51 (single SIM), XQ-AT52 (dual SIM) |
| SoC | Qualcomm SM8250 `kona` |
| Required stock firmware | Android 12 **58.2.A.7.93** |
| Ubuntu Touch | 24.04-2.x |
| Halium | 11 |
| Android vendor / VNDK | Android 12 / VNDK 30 |
| Bootloader | Unlocked |
| Partition layout | A/B with a `super` partition |

The examples below use **slot `a`**. Check the active slot and use the matching
`_a` or `_b` names everywhere:

```sh
fastboot getvar current-slot
```

If the active slot is `b`, replace `boot_a`, `system_a`, `product_a`,
`recovery_a` and `vbmeta_a` with their `_b` equivalents.

## What works

Full per-feature tracker: [FEATURES.md](FEATURES.md).

| Area | Status |
| --- | --- |
| Boot, 4K OLED display, Lomiri UI, touchscreen | Working |
| Wi-Fi, USB networking + SSH, wireless SSH, optional Tailscale | Working |
| Camera (0.7x / 1x / 3x / front) + two-stage shutter key | Working |
| NFC, RGB notification LED, battery charge limits | Working |
| Navigation modes (Lomiri / Android gesture / 3-button) | Working |
| Desktop mode (external display, mouse on phone screen) | Working, verified with a DP simulator; real USB-C monitor testing welcome |
| Fingerprint | Partial: HAL and `biometryd` up, enrollment blocked by TrustZone gatekeeper (`-30`) |
| Headphone jack, Side Sense, Creator Mode, Stamina | Not yet |

## Before you start

### Device requirements

- **Xperia 1 II with stock Android 12 `58.2.A.7.93` firmware.** This provides
  the Android 12 / VNDK 30 vendor the port expects.
- **Unlocked bootloader.** Unlocking wipes the phone; do it before continuing.
- **A fastbootd-capable recovery** on the phone. The install method below
  flashes into the `super` partition and needs `fastbootd` (userspace fastboot).
  LineageOS recovery was used during development; TWRP alone does not provide
  fastbootd.
- **`adb` and `fastboot`** on the host, and a USB data cable.
- A copy of the **stock `58.2.A.7.93` firmware** for rollback. Because the
  install deletes `product_a`, a full stock restore — not just a boot image —
  is the reliable way back to Android.

### Host requirements

- Ubuntu 22.04 is the tested build host. Ubuntu 24.04 works for most of the
  toolchain, but the build scripts still reference `python2`; if you use 24.04,
  provide a Python 2 compatibility path or build on 22.04.
- At least **8 GB RAM** and **25 GB free disk**. The rootfs image alone is
  3.5 GB.
- A build path **without spaces** (the Halium scripts break on spaces).
- Passwordless or interactive `sudo`; the image build uses loop mounts.

Install the host packages:

```sh
sudo apt update
sudo apt install -y \
  adb fastboot android-sdk-libsparse-utils \
  bc bison build-essential ca-certificates cpio curl fakeroot flex git \
  kmod libelf-dev libssl-dev libtinfo5 lz4 python2 python3 sudo unzip wget \
  xz-utils pahole libbpf-dev qemu-user-static
```

Verify the tools:

```sh
fastboot --version
adb version
```

## 1. Build the images

### 1.1 Clone

```sh
git clone https://github.com/yashyboi/ubuntu-touch-xperia-1-ii.git
cd ubuntu-touch-xperia-1-ii
```

Use a path without spaces. The commands below use `/tmp/pdx203-workdir` as the
kernel/build work directory.

### 1.2 Build the kernel, device tarball and boot image

```sh
./build.sh -b /tmp/pdx203-workdir
```

`build.sh` clones the UBports
[`halium-generic-adaptation-build-tools`](https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools)
into `build/` on first use, builds the LineageOS `lineage-24.0` kernel with the
port defconfig, and produces:

```text
out/device_pdx203.tar.xz
```

### 1.3 Build the Ubuntu Touch rootfs image

This downloads the Ubuntu Touch 24.04-2.x rootfs, combines it with the device
tarball, and creates the flashable images:

```sh
./build/prepare-fake-ota.sh out/device_pdx203.tar.xz ota
./build/system-image-from-ota.sh ota/ubuntu_command out
```

The second command uses `sudo` for loop mounts. It can take a few minutes.

### 1.4 Confirm the artifacts

```sh
ls -lh out/boot.img out/rootfs.img out/system.img
stat -c '%s' out/rootfs.img
```

| Artifact | Purpose |
| --- | --- |
| `out/boot.img` | Kernel + Halium 11 ramdisk; flash to `boot_a` (or `boot_b`) |
| `out/rootfs.img` | Raw 3.5 GB ext4 Ubuntu Touch rootfs; flash to `system_a` (or `system_b`) |
| `out/system.img` | Sparse version of the same rootfs; not needed for the fastbootd method below |
| `out/device_pdx203.tar.xz` | Device tarball; build/OTA input, not a direct fastboot image |
| `ota/rootfs.tar.xz` | Ubuntu Touch rootfs tarball; used by `halium-install` style workflows |

`rootfs.img` must be exactly **3,758,096,384 bytes** (3.5 GiB) for this
deviceinfo. If it is much smaller, the OTA/rootfs build did not complete.

## 2. Install

> **Read this section completely before flashing.** It:
> - replaces the Android system image on the active slot;
> - deletes the `product_a` logical partition to make room in `super`;
> - wipes `userdata` and `metadata`.
>
> Your Android apps, photos and internal storage will be gone. Back them up
> before starting.

### 2.1 Prepare the recovery and back up

1. Copy anything you need off the phone.
2. Install a **fastbootd-capable recovery** on the active recovery slot. With
   LineageOS recovery:

   ```sh
   fastboot flash recovery_a recovery.img
   fastboot reboot recovery
   ```

   Use `recovery_b` if slot `b` is active.

3. Keep the stock firmware package somewhere off the phone. You will need it
   if you want to return to Android later.

4. Confirm the phone is visible:

   ```sh
   fastboot devices
   ```

### 2.2 Flash the boot image

```sh
fastboot flash boot_a out/boot.img
```

If the bootloader reports an AVB/verity error when booting, you need a vbmeta
image with verification disabled. The port does not ship a vbmeta image; use a
vbmeta built for this device and flash it only when needed:

```sh
fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta.img
```

Do not flash a random vbmeta from another device.

### 2.3 Enter fastbootd

`system_a` is a logical partition inside `super`; the bootloader fastboot cannot
resize or flash it. Enter **fastbootd** from the recovery:

```sh
fastboot reboot fastboot
fastboot devices
```

The device should appear with `fastbootd` in the mode/description. If
`fastboot reboot fastboot` returns to the bootloader instead, boot the recovery
and use its **Enter fastboot** / **Fastboot** menu, or run:

```sh
adb reboot fastboot
```

Do not continue until `fastboot devices` shows a fastbootd device.

### 2.4 Free space and resize `system_a`

Ubuntu Touch needs the whole 3.5 GB rootfs in `system_a`. The stock
`product_a` partition is deleted to free space in `super`.

```sh
ROOTFS_SIZE=$(stat -c '%s' out/rootfs.img)

fastboot delete-logical-partition product_a
fastboot resize-logical-partition system_a "$ROOTFS_SIZE"
fastboot getvar partition-size:system_a
```

Notes:

- If `product_a` is already gone, the delete command may report an error; that
  is fine — continue.
- The resize must succeed. If it reports **not enough space**, stop and restore
  stock. Do not force a smaller size; a truncated rootfs will not boot.
- `partition-size:system_a` should now be at least `$ROOTFS_SIZE`.

### 2.5 Flash the rootfs

```sh
fastboot flash system_a out/rootfs.img
```

This sends the 3.5 GB image in sparse chunks and usually takes **1–3 minutes**.
Do not unplug the cable or interrupt the transfer.

Use `out/rootfs.img`, not `out/system.img`, for this fastbootd method. The raw
image is the one this port was installed and tested with.

### 2.6 Wipe userdata and metadata

```sh
fastboot erase userdata
fastboot erase metadata
```

If `erase` is unsupported, format userdata instead:

```sh
fastboot format:ext4 userdata
```

This is required on a first install and destroys all existing data.

### 2.7 Reboot

```sh
fastboot reboot
```

The first boot can take **5–15 minutes**: the kernel initializes the Android
container, the vendor SELinux policy is loaded, and Lomiri starts. A black
screen or a long logo is normal during this time. Do not interrupt it unless it
has been more than 20 minutes.

### 2.8 First-boot setup

1. Complete the Lomiri first-run setup and set a passcode.
2. Load the vendor SELinux policy. This is required for the display to come up
   after a fresh install:

   ```sh
   sudo secilc -N -m -M true -G -c 30 \
     /android/system/etc/selinux/plat_sepolicy.cil \
     /android/system/etc/selinux/mapping/30.0.cil \
     /android/vendor/etc/selinux/plat_pub_versioned.cil \
     /android/vendor/etc/selinux/vendor_sepolicy.cil \
     -o /usr/lib/halium/android-sepolicy
   ```

   `load-android-sepolicy` loads this file on every boot. The overlay ships the
   service; the compile step only needs to be done once per rootfs.
3. The overlay replaces `/usr/bin/aa-exec` with a pass-through wrapper because
   this kernel runs SELinux. If your rootfs has the real AppArmor binary, move
   it to `/usr/bin/aa-exec.real` before applying the overlay.
4. Connect USB. The phone exposes RNDIS at **`10.15.19.82`**. SSH:

   ```sh
   ssh -p 8022 phablet@10.15.19.82
   ```

   Add your public key to `~phablet/.ssh/authorized_keys` before enabling
   wireless SSH.
5. Open **Settings → Wi-Fi** and join a network. If no networks appear, see
   [Troubleshooting](#troubleshooting).
6. For remote access, run the Tailscale helper from the host:

   ```sh
   tools/setup-tailscale.sh phablet@10.15.19.82
   ```

## 3. Updating an existing install

There is no over-the-air channel configured for this port. “Updating” means
updating Ubuntu Touch packages on the device and/or rebuilding and reflashing
the port images. Userdata is separate from `system_a` and is preserved when you
reflash only the boot and system images.

### 3.1 Update Ubuntu Touch packages on the device

```sh
sudo apt update
sudo apt full-upgrade
sudo reboot
```

This updates the Ubuntu Touch userland. It does **not** update the kernel or the
Halium boot image. Back up important data before a full-upgrade.

### 3.2 Update the port source and rebuild

On the host:

```sh
cd ubuntu-touch-xperia-1-ii
git pull --ff-only

# Refresh the adaptation tools so kernel/boot tooling is current
rm -rf build

./build.sh -b /tmp/pdx203-workdir
./build/prepare-fake-ota.sh out/device_pdx203.tar.xz ota
./build/system-image-from-ota.sh ota/ubuntu_command out
```

Then reflash the boot image and rootfs. **Do not wipe userdata or metadata on an
update:**

```sh
fastboot flash boot_a out/boot.img
fastboot reboot fastboot

ROOTFS_SIZE=$(stat -c '%s' out/rootfs.img)
fastboot resize-logical-partition system_a "$ROOTFS_SIZE"
fastboot flash system_a out/rootfs.img

fastboot reboot
```

If `resize-logical-partition` reports not enough space, the new rootfs no
longer fits in `super` with the existing partitions. Stop and restore stock;
do not flash a truncated image.

### 3.3 Update the recovery

If you use LineageOS recovery, install the current recovery build for `pdx203`:

```sh
fastboot flash recovery_a recovery.img
```

### 3.4 Check what changed

```sh
git log -1 --oneline
```

Review [FEATURES.md](FEATURES.md) after an update for the current feature
status and any new limitations.

## 4. Rollback to stock Android

Because the install deletes `product_a`, restoring only the boot partition is
not enough. The reliable rollback is a full stock flash:

1. Download the Sony **`58.2.A.7.93`** firmware for `XQ-AT51`/`XQ-AT52`.
2. Put the phone into Sony **Flashmode** (hold **Volume Down** while connecting
   USB) and flash with `newflasher`.
3. Boot Android once to let it recreate the dynamic partitions and userdata.

Keep a fastbootd-capable recovery on `recovery_a` until you are sure you no
longer need to reinstall Ubuntu Touch.

## 5. Troubleshooting

### `fastboot devices` shows nothing

- Try a different USB cable and a direct USB port (avoid hubs).
- On Linux, check `lsusb`; Sony devices may need a udev rule and the
  `android-sdk-platform-tools-common` package.
- Restart the host tools: `adb kill-server; fastboot devices`.
- On the phone, use the **Volume Down + USB** combination to enter fastboot.

### `fastboot reboot fastboot` returns to the bootloader

The installed recovery does not provide fastbootd. Install a fastbootd-capable
recovery (LineageOS recovery was used for this port), boot it, and choose
**Enter fastboot**, or run `adb reboot fastboot` from recovery.

### `delete-logical-partition product_a` fails

If `product_a` is already deleted, the command may fail with “partition not
found”. Continue with the resize. If the failure is a permission/transport
error, re-enter fastbootd and retry.

### `resize-logical-partition` says not enough space

`super` does not have room for the 3.5 GB rootfs. Make sure `product_a` was
deleted. If it still fails, stop: flashing a smaller image will not boot. The
safe path is a full stock restore, then reinstall.

### `flash system_a` fails mid-transfer

- Reconnect the cable, re-enter fastbootd, and retry.
- Do not interrupt a sparse flash; a partial image will not boot.
- Confirm you are flashing `out/rootfs.img`, not a truncated or sparse variant.

### Boot loops, Sony logo, or “corrupt” warning

- Confirm the correct slot was used for **both** `boot` and `system`.
- If the bootloader enforces AVB, flash a device-appropriate vbmeta with
  verification disabled:

  ```sh
  fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta.img
  ```

- Reflash `out/boot.img` after any vbmeta change.
- If it still will not boot, restore stock with `newflasher` and reinstall.

### Black screen after boot

The vendor SELinux policy is probably missing. Boot the phone, connect over
USB, and run the `secilc` command from
[First-boot setup](#28-first-boot-setup), then reboot. Check:

```sh
systemctl status load-android-sepolicy
```

### No Wi-Fi networks

Check the Wi-Fi init service and kernel messages:

```sh
systemctl status pdx203-wifi-init
dmesg | grep -iE 'cnss|wlan|qca'
ls -l /dev/wlan
```

The port expects the stock Android 12 vendor and the QCA6390 firmware under
`/android/vendor/firmware_mnt/image`. If the vendor was replaced or the stock
firmware is not `58.2.A.7.93`, Wi-Fi will not come up.

### No SSH over USB

- Confirm the USB network interface appears on the host with `ip -br addr`.
- The phone address is `10.15.19.82`; SSH is on port `8022`.
- If the phone is in mass-storage mode instead of RNDIS, replug USB and choose
  the USB network mode on the phone.

### Camera app shows no lenses or crashes

The port uses a patched `libcameraservice.so` and maps the lens bar to camera
IDs 4 (0.7x), 0 (1x) and 3 (3x). Reboot once after the first install, then check:

```sh
systemctl status pdx203-camera-launch
```

## 6. Repository layout

| Path | Contents |
| --- | --- |
| `deviceinfo` | Kernel, boot image and partition configuration for the UBports build tools |
| `patches/` | Kernel defconfig patch for `LineageOS/android_kernel_sony_sm8250` (`lineage-24.0`) |
| `overlay/system/` | Files layered onto the Ubuntu Touch rootfs: systemd units, daemons, Lomiri / Settings QML changes, LD_PRELOAD shims (sources in `usr/local/src/`) |
| `tools/` | Developer helpers: Tailscale setup, DisplayPort sink simulator, fingerprint enroll test |
| `build.sh` | Clones the UBports `halium-generic-adaptation-build-tools` into `build/` and runs them |
| `FEATURES.md` | Per-feature status tracker |

## 7. Contributors

- **Gemini (Antigravity)** — port development, device bring-up and testing.
- **DeepSeek (DeepSeek Harness / `dsh`)** — documentation, install/update guide and repository maintenance.

## 8. License and credits

Port-specific code is GPL-3.0 (see [LICENSE](LICENSE)); the modified Lomiri and
System Settings QML files keep their upstream GPL-3.0 headers.
`libcameraservice.so` is a patched AOSP binary under Apache-2.0. Vendor firmware
is not included and comes from your own device.

Thanks to UBports and the Halium project, LineageOS (kernel sources), and the
Lomiri developers.
