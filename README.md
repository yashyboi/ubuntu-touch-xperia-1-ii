# Ubuntu Touch for Sony Xperia 1 II (`pdx203`)

Community port of **Ubuntu Touch 24.04-2.x** (Lomiri, Halium 11 / VNDK 30) to the
**Sony Xperia 1 II** (`XQ-AT51` / `XQ-AT52`, Qualcomm SM8250 `kona`).

> **Status: experimental.** It boots to a usable Lomiri session and most core
> hardware works, but this is a work in progress. Flashing it wipes Android.
> Back up first and keep a way to get back to stock (see [Rollback](#rollback-to-stock-android)).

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

## Repository layout

| Path | Contents |
| --- | --- |
| `deviceinfo` | Kernel, boot image and partition configuration for the UBports build tools |
| `patches/` | Kernel defconfig patch for `LineageOS/android_kernel_sony_sm8250` (`lineage-24.0`) |
| `overlay/system/` | Files layered onto the Ubuntu Touch rootfs: systemd units, daemons, Lomiri / Settings QML changes, LD_PRELOAD shims (sources in `usr/local/src/`) |
| `tools/` | Developer helpers: Tailscale setup, DisplayPort sink simulator, fingerprint enroll test |
| `build.sh` | Clones the UBports `halium-generic-adaptation-build-tools` into `build/` and runs them |

## Requirements

- Xperia 1 II on stock **Android 12 (`58.2.A.7.93`)** firmware, which provides the
  VNDK 30 vendor this port expects, with an **unlocked bootloader**.
- A Linux build host with the packages listed in the upstream
  [`gsi-port-ci.yml`](https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools/-/blob/main/gsi-port-ci.yml)
  (clang/LLVM toolchain, `bc bison flex libssl-dev cpio lz4 img2simg ...`).
- A build path **without spaces** (the Halium scripts break on them), for example
  `./build.sh -b /tmp/pdx203-workdir`.

## Building

```sh
git clone <this repo> pdx203 && cd pdx203
./build.sh -b /tmp/pdx203-workdir          # kernel + boot.img + out/device_pdx203.tar.xz
./build/prepare-fake-ota.sh out/device_pdx203.tar.xz ota
./build/system-image-from-ota.sh ota/ubuntu_command out   # out/boot.img, out/rootfs.img ...
```

Apply `patches/0001-halium12-pdx203-defconfig.patch` to the kernel tree if the
build tools have not already done so (kernel is built with `LLVM=1 LLVM_IAS=1`).

Flash from fastboot (`fastboot flash boot out/boot.img`, plus the system/rootfs
image to the partition your install method uses). The UBports
[porting guide](https://docs.ubports.com/en/latest/porting/introduction/index.html)
describes installing images for Halium GSI-based ports.

## First-boot setup on the device

1. **Vendor SELinux policy** (required for the display to come up). Compile it once
   from the device's own CIL files; `load-android-sepolicy` then loads it on every boot:
   ```sh
   sudo secilc -N -m -M true -G -c 30 \
     /android/system/etc/selinux/plat_sepolicy.cil \
     /android/system/etc/selinux/mapping/30.0.cil \
     /android/vendor/etc/selinux/plat_pub_versioned.cil \
     /android/vendor/etc/selinux/vendor_sepolicy.cil \
     -o /usr/lib/halium/android-sepolicy
   ```
2. **AppArmor shim.** This kernel runs SELinux, so the overlay replaces `/usr/bin/aa-exec`
   with a pass-through wrapper. If your rootfs ships the real binary, move it to
   `/usr/bin/aa-exec.real` before the overlay is applied.
3. **SSH.** Over USB the phone is at `10.15.19.82` (UBports default). For wireless or
   remote access, add your public key to `~phablet/.ssh/authorized_keys`, enable `ssh`,
   and optionally run `tools/setup-tailscale.sh phablet@<phone-ip>` from your PC.

## Key porting notes

- **SELinux / `vndservicemanager`:** Sony's Android 12 vendor rejects `addService()`
  without a loaded policy, so `display.qservice` never registers and the compositor
  can't open HWC. Loading the vendor policy (permissive) fixes it.
- **USB gadget panic:** `CONFIG_USB_CONFIGFS_F_MTP`/`F_PTP` are disabled to avoid a
  Qualcomm `alloc_inst_mtp_ptp` NULL dereference when Android and `usb-moded` both
  configure gadgets.
- **Wi-Fi:** `pdx203-wifi-init.service` points the firmware loader at
  `/android/vendor/firmware_mnt/image` and writes `ON` to `/dev/wlan`.
- **Keymaster / gatekeeper:** `pdx203-fix-vintf` strips a bogus keymaster HAL entry and
  `pdx203-keymaster-hmac.service` runs `wait_for_keymaster` for HMAC agreement.
- **Camera:** a patched `libcameraservice.so` (AOSP, Apache-2.0) is shipped in
  `overlay/system/opt/halium-overlay/`; the camera app's lens bar maps 0.7x/1x/3x to
  camera IDs 4/0/3.
- **Desktop mode:** with no monitor at hand, `tools/dpsim-ctl.sh` drives the msm
  `drm_dp` debugfs simulator to fake a 1080p DisplayPort sink.

## Rollback to stock Android

Keep a working recovery with `fastbootd` (e.g. LineageOS recovery) on `recovery_a`, or
re-flash stock Sony firmware `58.2.A.7.93` with `newflasher` in flash mode (hold
Volume Down while connecting USB).

## License

Port-specific code is GPL-3.0 (see [LICENSE](LICENSE)); the modified Lomiri and
System Settings QML files keep their upstream GPL-3.0 headers. `libcameraservice.so`
is a patched AOSP binary under Apache-2.0. Vendor firmware is not included and comes
from your own device.

## Credits

UBports and the Halium project, LineageOS (kernel sources), and the Lomiri developers.
