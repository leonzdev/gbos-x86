# Setup guide

From an empty USB stick to a laptop you can use every day, in order. Steps 1 to 3 link to the full instructions. Step 4 is written
out here, because nothing on the laptop asks you for those settings.

## 1. Check your laptop

Look it up in [Tested laptops](../README.md#tested-laptops). Some need extra steps of their own:

| Laptop | Also read |
|---|---|
| MacBook Air 2018 (`MacBookAir8,1`) | [apple-t2.md](apple-t2.md): allowing USB boot on the T2 chip, Wi-Fi firmware from macOS, the rEFInd boot menu, installing next to macOS |
| Microsoft Surface Laptop 7 (Intel) | [Its section in the README](../README.md#microsoft-surface-laptop-7-intel-core-ultra-7-266v--lunar-lake) |
| Dell Latitude 7320 Detachable | [Its own image](../README.md#try-it-build-and-flash-in-3-steps), built with `--model latitude-7320` |

## 2. Build and flash the stick

Follow [Try it](../README.md#try-it-build-and-flash-in-3-steps) in the README.

## 3. Boot it, and install it if you want to keep it

Boot the stick with Secure Boot off. The gbOS86 menu offers:

- **1, Live:** runs from the stick and saves nothing.
- **2, Install or update:** read [Install to the internal disk](../README.md#install-to-the-internal-disk-nvme-emmc-or-sata) first.
  Dual-boot needs free space on the disk, and a full install erases it.

## 4. After the first start

gbOS86 skips Google's setup wizard (`SKIP_SETUP=1` in `gbos.cfg`), so these are up to you:

1. Connect to Wi-Fi.
2. **[Set the time zone](#set-the-time-zone).** Until you do, YouTube videos stop after about 45 seconds.
3. Add your Google account in Settings → Passwords & accounts.
4. Set a screen lock in Settings, if you want one.

From then on, always shut down from the power menu on the screen. Holding the power button can damage the system volume, because
its file system (FAT) has no journal.

### Set the time zone

gbOS86 starts on GMT and may stay there, because a laptop has no SIM card to learn its time zone from.

On GMT the clock is wrong, and **YouTube stops every video after 42 to 45 seconds** with "Something went wrong. Refresh or try again
later." Ads and other video sites keep playing, so it looks like a video or network fault. It is neither: YouTube's integrity check
refuses Chrome in that time zone and stops sending the video.

1. Open Settings → System → Date & time.
2. Turn off the automatic time zone and choose your own.
3. Close Chrome completely and open it again.

An installed system remembers the setting. A Live session saves nothing, so you set it again each time.

Choose your real zone, not "GMT" or "UTC". London worked in a test even in winter, when it is on UTC+0. Reykjavik, which is on UTC+0
all year, was refused like GMT. How this was found is in [`HANDOFF.md`](../HANDOFF.md), 2026-12-31.
