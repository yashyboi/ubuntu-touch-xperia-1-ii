# Xperia 1 II (`pdx203`) — Ubuntu Touch Feature Status

Tracking table for all hardware and software features in the **Sony Xperia 1 II (`XQ-AT51` / `XQ-AT52`, `pdx203`)** Ubuntu Touch 24.04-2.x (Halium 11 / VNDK 30) port.

Status legend: **Working** | **Partial** | **In Progress** | **Planned** | **Blocked**

---

## Core Hardware & System

| Feature | Status | Implementation / Notes |
| --- | --- | --- |
| Boot & Kernel (`4.19.325`, pure LLVM) | Working | `LineageOS/android_kernel_sony_sm8250` (`lineage-24.0`) + `patches/0001-halium12-pdx203-defconfig.patch` |
| 4K OLED Display & Lomiri UI | Working | Vendor SELinux policy loaded pre-LXC via `load-android-sepolicy` |
| Touchscreen (`sec_touchscreen`) | Working | Native kernel driver |
| USB RNDIS & SSH | Working | `10.15.19.82` |
| Wireless SSH & Tailscale remote dev | Working | Key-only `ssh` over Wi-Fi; optional Tailscale via `tools/setup-tailscale.sh` (binaries in `~/.local/tailscale`, unit hardened by `tailscaled.service.d/10-pdx203.conf`); `pdx203-remote-access.service` holds a wake lock while charging or an SSH session is open (`KEEPAWAKE=auto\|always\|never` in `/etc/default/pdx203-remote-access`) |
| Persistent journal size cap | Working | `journald.conf.d/10-pdx203-size.conf` (64M); the 3.4G rootfs filled to 100% without it |
| Wi-Fi (`qca6390` / `qcacld-3.0`) | Working | `pdx203-wifi-init.service` + `99-pdx203-routes` (`proto static` IPv4 gateway) |
| Click App Launching (non-AppArmor) | Working | `/usr/bin/aa-exec` fallback wrapper + `libbiometryd-noapparmor.so` for `media-hub` |
| Fingerprint Sensor (`ets_hal` / `/dev/esfp0`) | Partial | HAL & `biometryd` active; verifying QSEE `GatekeeperHalDevice` `-30` fix (`ro.build.version.security_patch=2022-06-01`) |
| Camera (`0.7x` / `1x` / `3x` / Front) | Working | `pdx203-camera-launch` cold-start retry + `ViewFinderOverlay.qml` multi-lens bar (0.7x=cam 4, 1x=cam 0, 3x=cam 3), patched `libcameraservice.so` |
| Physical Two-Stage Camera Shutter Button | Working | `pdx203-shutter.service`: half-press (`528` → `F12`) autofocus, full-press (`766` → `KEY_CAMERA` / launch) |
| Desktop Mode (external display + phone screen) | Working (sim-verified) | External DP output -> Lomiri windowed desktop, phone screen becomes touchpad; Android nav bar hidden in desktop; "Desktop mode on phone screen" toggle in Gestures settings switches to windowed when a mouse is attached. Verified with `tools/dpsim-ctl.sh` (DP sink simulator); real USB-C monitor test pending |
| NFC (`pn553` / `nfcd`) | Working | `/dev/pn553`, `vendor.nfc_hal_service` (`android.hardware.nfc@1.2`), `nfcd.service` active with `/nfc0` adapter |
| 3.5 mm Headphone Jack & Audio | Planned | Phase 3: verify jack switching & expose Dolby/EQ audio profile toggle |

---

## Xperia-Specific & Custom UX Features

| Feature | Status | Phase | Implementation / Notes |
| --- | --- | --- | --- |
| Navigation Modes (Lomiri / Gesture / 3-Button) | Working | Phase 1 | `com.pdx203.settings` `navigation-mode` + Gestures Settings UI + `AndroidNavBar.qml` |
| Battery Protection (Charge Separation & Charge Limits) | Working | Phase 1 | `pdx203-battery-care.service` + Battery Settings UI (H.S. Power, Sony LRC 70%–95%, auto >38°C thermal separation) |
| Side Sense (`sec_touchscreen_side`) | Planned | Phase 2 | Edge-touch daemon on `input3` + floating quick-launch / gesture menu |
| Creator Mode / Display Color Profiles | Planned | Phase 2 | `somc,9_panel` color mode & white balance toggle in Display Settings |
| RGB Notification LED | Working | Phase 2 | `pdx203-battery-care` drives `/sys/class/leds/{red,green,blue}` (charging red/amber/green, full green, H.S. Power blue, low-battery pulse) + Gestures Settings toggle |
| Double-Tap to Wake & Glove Mode | Working | Phase 2 | `sec_touchscreen` (`doze_mode_change`, `set_lowpower_mode`, `aod_enable`) + Double-Tap to Wake toggle in Gestures Settings |
| Stamina Mode (Battery Saver) | Planned | Phase 3 | Manual/auto CPU governor cap, brightness limit, and background sync pause |
| Dynamic Vibration & Haptics Tuning | Planned | Phase 3 | `qti-haptics` strength slider and optional media-synced vibration |
| Photo Pro-Style Camera Controls | Planned | Phase 3 | Manual ISO, exposure compensation, grid/level, focus peaking in Camera UI |
| 21:9 Split-Screen / Multi-Window | Planned | Phase 4 | Quick split-screen shortcut in Recents / Side Sense using Lomiri `Stage` |
