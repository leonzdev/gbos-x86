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
| 3.5 mm headphone jack / internal mic / webcam / Touch ID | Not yet verified | Audio PCM/jack routes are wired (`Codec Output`, `Digital Mic`); Touch ID has no Linux driver |

---

## Manual Setup Steps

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
- **`usb/install.sh`**: Prefers `/gbos/EFI/gbos86/BOOTX64.EFI`, ignores the installer stick's own partitions (`findfs_not_stick`) so persistent USB sticks don't collide with dual-boot checks or skip `metadata.img`, skips `efibootmgr` on Apple hardware, skips APFS/HFS+ in the GRUB probe, and adds an NVMe GPT disk-ID serial fallback.
