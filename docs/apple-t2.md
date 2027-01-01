# Apple T2 Intel Macs (`MacBookAir8,1` / MacBook Air 2018)

Support for Apple Intel Macs with the T2 Security Chip, verified on a **MacBook Air 2018 (`MacBookAir8,1`)** (Intel Core i5-8210Y, Intel UHD Graphics 615, 8 GB RAM, Apple ANS2 NVMe, Broadcom BCM4355 Wi-Fi/Bluetooth).

## Hardware Status (`MacBookAir8,1`)

| Component | Status | Notes |
|---|---|---|
| Boot (USB & internal NVMe dual-boot) | Working | Needs rEFInd + CVE-2026-161710 Apple EFI `UINTN` fix (`kernel/t2linux/apply.sh`) |
| Display (`2560×1600`) + Intel UHD 615 (`i915`) | Working | Hardware Vulkan/GPU + screen brightness controls |
| Internal keyboard, trackpad & media keys | Working | `t2bce_core` + `t2bce_vhci` + Asahi `hid-magicmouse` patches (loaded in stage0) |
| Battery telemetry & percentage | Working | `CONFIG_ACPI_SBS=y` (Apple Smart Battery System `ACPI0001`/`ACPI0002`) |
| Wi-Fi (2.4 GHz & 5 GHz) | Working | Requires manual Broadcom firmware extraction from macOS (see below) + `brcmfmac.feature_disable=0x82000` |
| Bluetooth | Working | `hci0` (`BCM4355C1` UART) |
| Speakers & volume control | Working | `t2bce_audio` software ring adapter (`kernel/t2linux/patch_t2audio_pcm.py`) |
| Google Play Store updates | Working | Works once Wi-Fi connects and User 10 GMS check-in completes |
| YouTube in Chrome | Working | Needs the time zone set by hand, as on any gbOS86 laptop: [setup guide](setup.md#set-the-time-zone) |
| Sleep / wake | Pending hardware test | Default (`T2_SLEEP=screen_off`): the screen turns off, the Mac does not sleep. Real sleep (`T2_SLEEP=s3`, ACPI S3, kernel `#76`): tested in an emulator only |
| 3.5 mm headphone jack / internal mic / webcam / Touch ID | Not yet verified | Audio PCM/jack routes are wired (`Codec Output`, `Digital Mic`); Touch ID has no Linux driver |

---

## Manual Setup Steps

These are only the steps specific to T2 Macs. Use them together with the general [setup guide](setup.md), which also covers what to do
after the first start (time zone, Google account).

### 1. Disable Secure Boot & Allow External Boot (Once)
1. Shut down the Mac, then power it on holding **`⌘R`** to enter **macOS Recovery**.
2. Open **Utilities → Startup Security Utility**.
3. Select **No Security** and **Allow booting from external or removable media**.

---

### 2. Extract Broadcom Wi-Fi Firmware from macOS
Apple's Broadcom Wi-Fi firmware (`/usr/share/firmware/wifi/`) is proprietary and **must never be committed to git**. You extract it once from your own Mac's macOS installation and place it in `gbos/firmware/brcm/` on the USB stick (the dual-boot installer then copies it to the internal SSD automatically).

> **Note:** On `MacBookAir8,1`, Bluetooth (`hci0`) worked without copying macOS Bluetooth firmware.

1. On the T2 Mac booted into macOS, locate your Wi-Fi chip directory under `/usr/share/firmware/wifi/` (on `MacBookAir8,1`, this is `C-4355__s-C1`).
2. Follow the [t2linux Wi-Fi firmware guide](https://wiki.t2linux.org/guides/wifi-bluetooth/) (using t2linux's `firmware.sh`) to rename the macOS `.trx`/`.clmb`/`.txcb`/`.txt` files to Linux `brcmfmac` names and strip NVRAM whitespace:
   - Example using a temporary folder on macOS:
     ```bash
     mkdir -p ~/t2-wifi-fw/src
     cp -R /usr/share/firmware/wifi/C-4355__s-C1 ~/t2-wifi-fw/src/
     ```
   - Run `firmware.sh` (`rename_only` mode on macOS/Linux) to produce `brcm/` containing regular files. For `MacBookAir8,1` (`BCM4355` / `hawaii`), the expected files are:
     ```text
     brcmfmac4355c1-pcie.apple,hawaii.bin
     brcmfmac4355c1-pcie.apple,hawaii.clm_blob
     brcmfmac4355c1-pcie.apple,hawaii.txcap_blob
     brcmfmac4355c1-pcie.apple,hawaii-YSBC-m-2.3.txt
     brcmfmac4355c1-pcie.apple,hawaii-YSBC-m-2.5.txt
     brcmfmac4355c1-pcie.apple,hawaii-YSBC-u-4.1.txt
     brcmfmac4355c1-pcie.apple,hawaii-YSBC-u-4.3.txt
     ```
3. Copy the renamed files onto your `gbos-x86` USB stick (or internal `GBOSSYS` volume) under `gbos/firmware/brcm/`:
   ```bash
   mkdir -p /Volumes/GBOS/gbos/firmware/brcm
   cp -RL /path/to/brcm/* /Volumes/GBOS/gbos/firmware/brcm/
   ```
   > **FAT32 gotcha:** `t2linux`'s firmware tarball uses symlinks/hardlinks, which fail on FAT32 (`GBOS`/`GBOSSYS`). Always copy dereferenced regular files (`cp -RL`, or extract to APFS/ext4 first and copy the regular files).

Wi-Fi association also relies on `brcmfmac.feature_disable=0x82000` (already set in `usb/gbos.cfg`'s `MODOPTS`) to disable Broadcom `FWSUP`/`SAE` firmware offload, which conflicts with Android's `wpa_supplicant` 2.11+.

---

### 3. Booting with rEFInd (USB Stick & Internal SSD)
Apple's Startup Manager (**Option `⌥`**) does not list `\EFI\gbos86\BOOTX64.EFI`, and `efibootmgr` NVRAM entries should not be mutated on Apple's EFI v1.10 firmware (`usb/install.sh` skips `efibootmgr` on Apple hardware). Use **rEFInd** at `\EFI\BOOT\BOOTX64.EFI` with our kernel at `\EFI\gbos86\BOOTX64.EFI`.

Recommended `EFI/BOOT/refind.conf`:

```ini
timeout 3
use_nvram false
scanfor manual
default_selection 1
showtools reboot, shutdown

menuentry "1. gbOS86 T2" {
    icon    \EFI\BOOT\icons\os_chrome.png
    loader  \EFI\gbos86\BOOTX64.EFI
    options "quiet loglevel=3 iommu=pt brcmfmac.feature_disable=0x82000"
}

menuentry "2. gbOS86 T2 (verbose debug)" {
    icon    \EFI\BOOT\icons\os_linux.png
    loader  \EFI\gbos86\BOOTX64.EFI
    options "earlycon=efifb loglevel=7 iommu=pt brcmfmac.feature_disable=0x82000"
}
```

- Change `scanfor manual` to `scanfor manual,internal` if you want macOS to appear inside the rEFInd menu too.
- **Boot speed tip:** Keep `earlycon=efifb loglevel=7` only on the debug entry. On the `2560×1600` Retina EFI framebuffer, scrolling early printk lines costs ~184 ms per line (~27 seconds wasted before `init` starts).

---

### 4. Dual-Booting on the Internal SSD Alongside macOS

#### 4a. Back Up macOS & Shrink the APFS Container
Always resize APFS from **inside macOS** (never from Linux):

1. Back up important data first.
2. Check your disk layout and current APFS shrink limit (read-only):
   ```bash
   diskutil list
   diskutil apfs resizeContainer disk0s2 limits
   ```
   `gbos-x86` dual-boot requires at least **21 GB** of unallocated GPT free space (12 GiB `GBOSSYS` + ≥8 GiB `GBOS_DATA`); **32–64+ GB** is recommended.
3. **If APFS reports a higher minimum than expected (purgeable space / snapshots):**
   - Check and delete local Time Machine snapshots on the Data volume:
     ```bash
     diskutil apfs listSnapshots /System/Volumes/Data
     sudo tmutil thinlocalsnapshots / 10000000000 4
     ```
   - To force macOS to evict remaining purgeable caches, temporarily allocate real (non-sparse) space with `mkfile` into the purgeable pool (leaving several GB free), wait ~15 s, then delete the temporary files and re-run `diskutil apfs resizeContainer disk0s2 limits`.
   - If live extents still pin the minimum high, reboot into **macOS Recovery (`⌘R`)**, unmount the Data volume, and run `resizeContainer` offline.
4. Shrink the APFS container (leaving a few GB of cushion above `limits`):
   ```bash
   sudo diskutil apfs resizeContainer disk0s2 <new-macOS-size>G
   ```

#### 4b. Run the gbOS86 Dual-Boot Installer
1. Ensure the USB stick's FAT32 volume is labelled **`GBOS`** (not `GBOSSYS`, otherwise `stage0_init.sh` forces `MODE=boot`) and `gbos/gbos.cfg` has `MODE=ask` (or `MODE=install`).
2. Boot the USB stick via **Option (`⌥`) → EFI Boot → rEFInd Option 1**.
3. At the `gbOS86` menu, choose **`2`** *(Install or update gbOS86 on this laptop's internal SSD)*.
4. Select **`/dev/nvme0n1`** and verify it shows:
   - `Kernel source: /gbos/EFI/gbos86/BOOTX64.EFI`
   - `/dev/nvme0n1p1` (macOS EFI), `/dev/nvme0n1p2` (macOS APFS), and `[Unallocated Free Space]` (≥21 GB).
5. Choose **`1` (Dual-Boot)** and confirm with the serial number (or `yes`).
   - `install.sh` appends `GBOSSYS` (12 GiB FAT32, with 64 MB loopback `metadata.img`) and `GBOS_DATA` (ext4) into the unallocated space and copies the kernel to `nvme0n1p1:/EFI/gbos86/BOOTX64.EFI` without touching macOS.
6. Choose **`2` (Power off)** and **unplug the USB stick**.

#### 4c. Install rEFInd on the Internal EFI Partition (`disk0s1`)
Boot normally into macOS, plug the USB stick back in (so `/Volumes/GBOS` mounts), and copy rEFInd onto `disk0s1:/EFI/BOOT/` (macOS does not use `/EFI/BOOT/`):

```bash
sudo diskutil mount disk0s1
ls -la /Volumes/EFI/EFI/gbos86/BOOTX64.EFI   # verify kernel was installed
sudo mkdir -p /Volumes/EFI/EFI/BOOT
sudo cp -R /Volumes/GBOS/EFI/BOOT/. /Volumes/EFI/EFI/BOOT/
# Update /Volumes/EFI/EFI/BOOT/refind.conf with the fast-boot config above
sudo diskutil unmount disk0s1
```

Eject and unplug the USB stick:
- **Normal power-on** boots straight into **macOS**.
- **Hold Option (`⌥`) → `EFI Boot`** launches rEFInd → **gbOS86** from the internal NVMe.
- *(Optional: hold **Control** while clicking **`EFI Boot`** in Apple's Option picker to make rEFInd the default boot menu.)*

---

## Implementation Summary

- **`kernel/t2linux/apply.sh`** + **`kernel/t2linux/patches/`**: Vendors the 19 selected `t2linux/linux-t2-patches` 6.18 patches (commit `cd1458d7a43f`, GPL-2.0) adapted for AOSP `android17-6.18` (`6.18.21`, commit `3938c8d9`), plus the **CVE-2026-161710** fix (`apple_properties_protocol_t::get_all()` writes an 8-byte `UINTN` through `size`, which overflowed a stack `u32` under Clang 22 and zeroed the protocol pointer).
- **`kernel/t2linux/patch_t2audio_pcm.py`**: Adds an in-kernel software ring + sample converter to `t2bce_audio`. BridgeOS on `MacBookAir8,1` exposes a fixed-size right-justified `S24_LE` DMA ring (`flags=0x4, bpc=24, bpf=8`, bits 0–23), whereas Android's `dras` HAL opens 480-frame periods and packs `S24_LE` (`FIXED_Q_8_24`) left-justified in bits 8–31 (`2³¹` scale → +48.16 dB boost and 24-bit wraparound). Hiding `S24_LE` and advertising `S32_LE | S16_LE` makes `dras` select unambiguous `S16_LE`, which the adapter shifts cleanly (`<< 8`) into BridgeOS's native 24-bit ring.
- **`kernel/configure_whl.py` & `kernel/stage0_modules.txt`**: Enables `ACPI_SBS=y`, fixes `BRCMFMAC_PCIE`/`BRCMFMAC_USB` (`_y` instead of `_m`), adds `BT_HCIBCM4377` and T2 modules, and bundles `t2bce_{dma,core,vhci}` in stage0 so the internal keyboard/trackpad work at the boot menu and installer.
- **`usb/stage0_init.sh` & `usb/hwdetect.sh`**: Explicitly loads `t2bce_core` → `t2bce_vhci`/`t2bce_audio`/`t2bce_ave` (BusyBox `modprobe` ignores `MODULE_SOFTDEP`) and preloads `brcmfmac-{wcc,bca,cyw}` (kernel `request_module` is disabled) when matching PCI IDs are present, plus waits for Apple T2 Audio (`106b:1803`).
- **`usb/audio/gen_config.sh` & `usb/audio/jacks.sh`**: Recognizes `Digital Mic` and `"<card> Codec Output"` jack names for `Apple T2 Audio`.
- **`kernel/t2linux/patches/9101-*` and `9102-*`** (gbOS86's own, GPL-2.0): make ACPI S3 usable. 9101 keeps the Thunderbolt controller in D0 for S3, so waking does not wait 7.7 s for it. 9102 logs what ended each S3 sleep and adds `button.user_wake_only`: no `KEY_WAKEUP` after a clock alarm, after an aborted suspend, or while the lid is closed. Covered by `kernel/isa_emu_test/run_t2_s3_qemu.py`.
- **`usb/hook.sh`, `usb/sleepdiag.sh` & `usb/gbos.cfg`**: `gbos_t2_sleep_config()` applies `T2_SLEEP`, only on Apple T2 Macs (PCI `106b:1801`). `screen_off` (default) holds the kernel wake lock `gbos_t2_nosleep`. `s3` allows real sleep if the kernel has patch 9102 and Android listens to "Power Button" again (the hook takes it off Google's ignore list); otherwise it falls back to `screen_off` and logs why. `s2idle` and `off` are for comparing. `SLEEP_DIAG=1` also logs each device's suspend and resume time and copies the ACPI tables to the boot's log folder. Covered by `tools/test_t2_sleep.sh`, `tools/test_sleepdiag.sh` and `tools/test_input_ignore.sh`.
- **`usb/install.sh`**: Prefers `/gbos/EFI/gbos86/BOOTX64.EFI`, ignores the installer stick's own partitions (`findfs_not_stick`) so persistent USB sticks don't collide with dual-boot checks or skip `metadata.img`, skips `efibootmgr` on Apple hardware, skips APFS/HFS+ in the GRUB probe, and adds an NVMe GPT disk-ID serial fallback.

---

## Handover: Current State & Next Steps

> Updated: 2026-12-31. Branch: `t2-macbook-air-2018` (fork `leonzdev/gbos-x86`, branched from upstream `linuxkid473/gbos-x86` `main` @ `6a6ba3b`).

### Current State

- **Hardware-verified on internal NVMe dual-boot (`MacBookAir8,1`, kernel `#75`):** boot (fast via rEFInd without `earlycon=efifb`), `2560×1600` Intel UHD 615 hardware Vulkan + brightness, internal keyboard & Force Touch trackpad, battery percentage (`ACPI_SBS`), 2.4/5 GHz Wi-Fi (`BCM4355` firmware + `brcmfmac.feature_disable=0x82000`), Bluetooth (`hci0`), speakers + volume control (`t2bce_audio` `S16_LE` → `S24_LE` adapter), Google Play Store updates, and YouTube in Chrome once the time zone is set (confirmed 2026-12-31).
- **Implemented & host-tested, pending hardware verification:**
  - **Real S3 sleep (`T2_SLEEP=s3`, kernel `#76`):** see Next Steps 1.
  - **Screen-off guard (`T2_SLEEP=screen_off`, the default on Apple T2):** holds the kernel wake lock `gbos_t2_nosleep`, so the screen turns off and the CPUs idle without ACPI S3.
- **Host tests passing on this branch:** `tools/test_t2_sleep.sh`, `test_sleepdiag.sh`, `test_input_ignore.sh`, `test_virtual_lid.sh` and `test_wait_devices.sh` on the Mac; `test_t2_sleep.sh`, `test_input_ignore.sh` and `test_wait_devices.sh` also with the stick's busybox `ash`; `tools/test_audio_config.sh` (139/139) in Linux; `tools/test_cfg_editor.sh` 54 of 55 in a VM (the one failure compares `diff` output, which busybox prints in another format; the commit before this work fails it too). Kernel `#76`: `kernel/isa_emu_test/run_t2_s3_qemu.py`, `run_qemu.py` and `run_ksu_qemu.py` pass, and the T2, Thunderbolt, Wi-Fi and Bluetooth modules built for `#75` load the same way on both kernels. `kernel/t2linux/apply.sh` applies cleanly to AOSP commit `3938c8d9` up to step 6 (checked before this work); step 7's two patches match the tree `#76` was built from.
  - *(Note: `tools/test_build_lists.sh` currently has a pre-existing upstream failure on `ipu7hal` from `6a6ba3b`.)*

### Next Steps (In Priority Order)

#### 1. Test Real S3 Sleep on the Laptop (`T2_SLEEP=s3`, Kernel `#76`)
`MacBookAir8,1` has `S0 S3 S4 S5` and no `S0ix`, so only S3 gives real standby battery life.

What was wrong, from the 34 S3 sleeps in the logs of NVMe `boot-2` and `boot-4`:

| Problem | Cause | Fix |
|---|---|---|
| Every wake took 10.2–10.7 s | 7.7 s of it is one gap in the kernel's `noirq` resume phase, where the PCI core powers devices up again. On a MacBookPro16,1 an ACPI trace showed the Thunderbolt controller's `_PS0` methods waiting there for a mailbox that never answers after S3 ([linux-t2-patches PR 78](https://github.com/t2linux/linux-t2-patches/pull/78)). **Not yet proven for this Mac.** | Patch 9101: the NHI (`0000:05:00.0`, `8086:15eb`) and the two ports above it stay in D0 for S3, so neither `_PS3` nor `_PS0` runs |
| The screen stayed dark after a wake | The kernel's "Power Button" devices send `KEY_WAKEUP` after every sleep, but Google's `/vendor/etc/excluded-input-devices.xml` makes Android ignore them | `hook.sh` takes "Power Button" off that list, only with `T2_SLEEP=s3` and patch 9102 |
| The Mac also wakes by itself (`boot-4` has 20 wakes in an hour) | Clock alarms of Android's. At least seven of them, the 2nd to the 8th, are its network client's retry timer: those sleeps double (5, 15, 30, 62, 117, 246, 522 s) and a DHCP request follows each | Patch 9102: such a wake sends no `KEY_WAKEUP`, so the screen stays off and Android goes back to sleep |

Earlier notes blamed the Thunderbolt xHCI (`0000:06:00.0`) and a missing NHI driver. Both were wrong: in all 34 wakes the gap is over before the xHCI driver resumes (its `USBSTS 0x401, Reinit` only says that S3 cut its power), and `thunderbolt.ko` is bound to the NHI on every boot.

**On the stick since 2026-12-31:** kernel `#76` in `EFI/gbos86/`, `#75` in `EFI/gbos86-75/` (boot entry 4), the new `hook.sh` and `sleepdiag.sh`, and `T2_SLEEP=s3` and `SLEEP_DIAG=1` in `gbos.cfg`.

**On the laptop:**
1. Start the stick (entry 1 is kernel `#76`). Type `2` and Enter (Install or update), then `1` and Enter (Update). The first menu waits 15 s and then starts the installed system without updating. Check that the screen shows a single `1`: last time it read `11` and cancelled. If `#76` does not start, nothing has been written: start the laptop from its own disk, or use entry 4 (`#75`) on the stick.
2. Remove the stick and start the laptop from its own disk; do not test in live mode, where the system runs from the stick. Let the screen time out (10 minutes in `boot-4`, shorter if set in Settings). In `boot-4` S3 began 46 s after the screen went off. No log has a lid event yet, so whether closing the lid starts sleep is unknown. Let it sleep for a minute, then wake it: once by opening the lid, once with a key, once with the power button. The screen should come on after about 3 s (an estimate).
3. Leave it asleep for 10 minutes or more with the lid open. The screen must stay dark.
4. After a wake, check Wi-Fi, Bluetooth, sound, keyboard, trackpad and a USB-C device. While awake, press the power button once: the screen must go off and stay off.
5. Start the stick again, type `2`, then `3` (Only save its logs). If the Mac did not wake, hold the power button until it is off and do this step next: only the last 3 boots are saved.

**In the logs** (`nvme-logs`):
- `stage0-dmesg.txt`: `hook: apple t2 sleep: ACPI S3 on (T2_SLEEP=s3)`. `NOT applied` instead means it fell back to `screen_off`; the line says why.
- `kmsg.log`: `quirk: Thunderbolt controller stays in D0 for S3` at every sleep, `S3 wake source:` after it, and the time from `Low-level resume complete` to `PM: suspend exit` (was 10.2–10.7 s).
- Every sleep must be `PM: suspend entry (deep)`. `T2_SLEEP=s3` does not select `deep` itself: it relies on the kernel's default, which a boot option such as `mem_sleep_default=s2idle` would change. No logged boot has one.
- If the gap is still there, the per-device times in `kmsg.log` (first 5 sleeps) name the device, and `acpi/` has the methods it runs. Those tables are Apple's: never commit them.

**Still unknown:**
- Whether Apple's firmware leaves the clock alarm's status bit readable. If not, alarms are logged as `not named by PM1`, count as a person, and light the screen while the lid is open.
- Whether one press of the power button reaches Android twice (the Mac has two such devices, `PWRB` and `PWRF`).

To go back: `T2_SLEEP=screen_off` in `gbos.cfg`. If all of it works, decide whether `auto` should mean `s3` on T2 Macs.

#### 2. If S3 Does Not Work: Verify the Screen-Off Guard
Set `T2_SLEEP=screen_off`, update, and check that the screen turns off, that any key, the trackpad or the lid wakes it at once, and that `kmsg.log` has no `PM: suspend entry (deep)`. `stage0-dmesg.txt` must say `hook: apple t2 sleep: holding kernel wake lock gbos_t2_nosleep`. It has never run on the laptop: the last Update attempt (stick `boot-3`) ended with `Cancelled. Nothing was written.`

#### 3. Remaining Untested Peripherals
- 3.5 mm headphone jack (`Codec Output`, jack name `Apple T2 Audio Codec Output`), internal microphone (`Digital Mic`), FaceTime HD webcam (`05ac:8514`, `uvcvideo`), and optional `volume_curves.xml` tuning if desired later.

#### 4. Upstream PR Plan (`linuxkid473/gbos-x86`)
The maintainer/user prefers **separate, focused PRs** rather than one large branch PR:
1. **PR 1 (Kernel):** `kernel/t2linux/{apply.sh,patch_t2audio_pcm.py,patches/}`, `kernel/configure_whl.py`, `kernel/stage0_modules.txt` (including the CVE-2026-161710 Apple EFI fix), and the S3 test `kernel/isa_emu_test/{aml.py,run_t2_s3_qemu.py,t2_s3_mod/}`.
2. **PR 2 (Runtime & Audio/Sleep):** `usb/stage0_init.sh`, `usb/hwdetect.sh`, `usb/audio/{gen_config.sh,jacks.sh}`, `usb/hook.sh` (`T2_SLEEP`), `usb/sleepdiag.sh`, `usb/gbos.cfg`, `tools/test_t2_sleep.sh`, `tools/test_sleepdiag.sh`, plus the T2 cases in `tools/test_audio_config.sh` and `tools/test_wait_devices.sh`.
3. **PR 3 (Dual-boot Installer):** `usb/install.sh` (`findfs_not_stick`, `/gbos/EFI/gbos86/BOOTX64.EFI` preference, Apple `efibootmgr` skip, APFS skip, NVMe GPT disk-ID serial fallback).
4. **PR 4 (Docs):** `docs/apple-t2.md` and `HANDOFF.md` (or fold into PR 2).
5. **Setup guide:** `docs/setup.md` and its README links are not Mac-specific and do not depend on the PRs above, except for the guide's link to `docs/apple-t2.md`.

### Local Build & Artifact Notes (Mac Host)
- The kernel (`6.18.21-gbos-whl` `#75`) was built in Docker (`gbos-kbuild`, volume `gbos-ksrc`, Clang 22 at `/build/inputs/clang-r584948{b,c}/bin/clang-22`).
- Kernel `#76` = `#75` + patches 9101 and 9102, same `.config`. Only the symbol `acpi_s3_user_wake` is new, so the modules built for `#75` load. In the volume: `/build/out` is `#76`, `/build/keep-75/` has `#75`'s `bzImage`, `.config` and symbol tables.
- **Emulator test of the S3 patches:** `kernel/isa_emu_test/t2_s3_mod/build.sh /tmp/t2_s3_mod.ko`, then `python3 kernel/isa_emu_test/run_t2_s3_qemu.py <bzImage> /tmp/t2_s3_mod.ko` (about a minute; `T2_S3_TEST_PASS`). `#75` fails it with the stall and the unwanted wake key; `#76` passes.
- **Do not run `tools/deploy_stick.sh` for this Mac's stick.** It would replace `gbos/kmod/{btusb,btrtl,btintel}.ko`, which belong to this Mac's kernel, with the release kernel's. Copy single files and compare them after a remount.
- On a Mac host, run `tools/test_cfg_editor.sh` in a Linux VM (it runs the stick's busybox) and `tools/test_audio_config.sh` in Linux (on macOS it searches all of `/System`).
- Outside git, local backups exist for the hardware-verified `#75` `BOOTX64.EFI`/`t2bce_audio.ko` (`MacBookAir8,1-build-backup/`) and extracted Broadcom Wi-Fi firmware (`MacBookAir8,1-brcm-firmware/`) in the parent directory alongside this repo.
- **Always read FAT32 logs safely** (`LC_ALL=C dd conv=noerror,sync | LC_ALL=C tr -d '\000'`) and `sync && diskutil eject` before unplugging USB media.

