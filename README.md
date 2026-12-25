# HDMI on the StarFive VisionFive 2 with Ubuntu 24.04

Ubuntu 24.04's kernel (7.0) has no driver for the JH7110's display hardware, so the HDMI port on a
VisionFive 2 stays dark once Linux starts. This project builds a Linux 7.4 kernel with the
JH7110 display patches that are currently under review upstream, plus sound over HDMI, packages it
the Ubuntu way, and installs it **next to** Ubuntu's own kernel, with its own GRUB entry, so that
Ubuntu's kernel, its updates and the default boot entry stay exactly as they were.

> **Experimental.** The display patches are not merged into mainline Linux yet, and 7.4-rc7 is a
> release candidate. This kernel gets no automatic security updates: you rebuild it yourself.
> Keep Ubuntu's kernel as the default for anything that matters.

## VisionFive 2 project guide

```mermaid
flowchart LR
    U[Ubuntu Server 24.04] --> H[HDMI and audio]
    H --> D[XFCE desktop]
    H --> G[PowerVR kernel and Mesa]
    G --> V[Hardware video decoding]
    D -. optional acceleration .-> G
    U -. separate experiment .-> F[Fifth core]
```

Start here for a working display. Add [XFCE](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04) for a desktop with software rendering. The [experimental GPU project](https://github.com/jtpsinc/jh7110-gpu-ubuntu-24.04) reuses this repository's patches and adds a separate boot option for Vulkan and OpenGL. On top of the GPU kernel, the [video project](https://github.com/jtpsinc/jh7110-video-ubuntu-24.04) adds the JH7110's hardware decoder for H.264 and H.265. Separate from all of these, the [fifth-core project](https://github.com/jtpsinc/jh7110-fifth-core-ubuntu-24.04) runs a small program of your own on the JH7110's fifth core, next to Linux.

## Why Ubuntu 24.04 and not 26.04

**Ubuntu 26.04 LTS can't run on the VisionFive 2.** Its
[release notes](https://documentation.ubuntu.com/release-notes/26.04/summary-for-lts-users/) say
the RISC-V version only supports processors with the RVA23S64 profile. The JH7110's SiFive U74
cores are an older design (RVA20) and lack instructions that profile requires, such as the vector
extension. Ubuntu's programs are built for those instructions too, so a different kernel doesn't
help. 24.04 is the newest Ubuntu LTS that runs on this board.

You don't lose much by staying on it:

- **It is supported until 2029.** Ubuntu 24.04 gets standard security updates until
  [May 2029](https://ubuntu.com/about/release-cycle), and until May 2034 with Ubuntu Pro. This
  covers Ubuntu's own packages and kernels, not the kernel from this project, which you rebuild
  yourself.
- **The kernel here is newer.** This project builds Linux 7.4 (release candidate 7.4-rc7). Ubuntu
  26.04 was released with Linux 7.0, the same series Ubuntu 24.04.5 has.

> **Don't run `do-release-upgrade`.** Ubuntu 24.04 on this board may still announce "New release
> '26.04.1 LTS' available" (the test board did). To turn the offer off and keep normal 24.04
> updates:
>
> ```sh
> sudo sed -i 's/^Prompt=.*/Prompt=never/' /etc/update-manager/release-upgrades
> ```

## Status

Tested on a VisionFive 2 **v1.3B** (8 GB) with Ubuntu 24.04.5 LTS (`ubuntu-24.04.5-preinstalled-server-riscv64+jh7110`).

| | |
|---|---|
| Builds on the board (Ubuntu 24.04, gcc 13) | ✅ about 7½ hours |
| Boots Ubuntu 24.04 | ✅ no failed services, Ethernet and SSH work |
| HDMI picture / text console | ✅ boot messages and the login prompt on the HDMI monitor |
| Resolutions | ⚠️ only modes whose pixel clock is in the HDMI PHY's fixed list (see [Notes](#notes)); 3840×2160 and 2560×1440@60 tested |
| Monitor plugged in after boot (hotplug) | not tested yet |
| Desktop | ✅ XFCE on X11, without GPU acceleration: see [jh7110-desktop-ubuntu-24.04](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04) |
| GPU acceleration (PowerVR BXE-4-32) | ⚠️ experimental, as a separate GPU kernel built on this one: see [jh7110-gpu-ubuntu-24.04](https://github.com/jtpsinc/jh7110-gpu-ubuntu-24.04) |
| Hardware video decoding (H.264, H.265) | ⚠️ experimental, needs the GPU kernel: see [jh7110-video-ubuntu-24.04](https://github.com/jtpsinc/jh7110-video-ubuntu-24.04) |
| Smooth video playback on the desktop | ⚠️ experimental, needs the GPU kernel: see [jh7110-smooth-video-ubuntu-24.04](https://github.com/jtpsinc/jh7110-smooth-video-ubuntu-24.04) |
| Fifth core (SiFive S7) | ⚠️ experimental, for your own bare-metal program next to Linux; it doesn't make Ubuntu faster. Replaces the boot firmware, tested with the GPU kernel: see [jh7110-fifth-core-ubuntu-24.04](https://github.com/jtpsinc/jh7110-fifth-core-ubuntu-24.04) |
| Sixth core (SiFive E24) | ⚠️ experimental, for your own bare-metal program next to Linux; it doesn't make Ubuntu faster. Needs the GPU kernel, changes no boot file: see [jh7110-sixth-core-ubuntu-24.04](https://github.com/jtpsinc/jh7110-sixth-core-ubuntu-24.04) |
| HDMI audio | ✅ stereo, 16 and 32 bit at 48 kHz, heard on a Samsung monitor; 32 kHz plays without errors here and was heard on the GPU kernel, which has the same driver. See [HDMI audio](#hdmi-audio) |
| Headphone jack (PWM-DAC) | ✅ its sound card now appears (it got no DMA channel before, see the config below) and plays without errors, but wasn't listened to |
| Crypto engine | ✅ now starts too, for the same reason; all 18 of its algorithms pass the kernel's self-tests |

## What goes into the kernel

Linux **v7.4-rc7** from kernel.org, plus three patch series by Michal Wilczynski, fetched from
[lore.kernel.org](https://lore.kernel.org) with [b4](https://b4.docs.kernel.org) and stored unchanged in [`patches/`](patches):

| File | Series | Link |
|---|---|---|
| `01-hdmi-phy-v8.mbx` | phy: Add the StarFive JH7110 Innosilicon HDMI PHY (v8, 5 patches) | https://lore.kernel.org/r/20261124-jh7110-inno-hdmi-phy-v8-0-5e3008122cba@samsung.com |
| `02-inno-hdmi-fixes-v1.mbx` | drm/bridge: inno-hdmi: Fix sync polarity, hotplug and DDC adapter (v1, 3 patches) | https://lore.kernel.org/r/20261127-inno-hdmi-ddc-of-node-v1-0-465622e1b7ad@samsung.com |
| `03-display-subsystem-v9.mbx` | drm: starfive: jh7110: Enable display subsystem (v9, 16 patches) | https://lore.kernel.org/r/20261202-jh7110-clean-send-v9-0-6e546abf0ee8@samsung.com |

All 24 patches apply cleanly on v7.4-rc7. The Verisilicon DC8200 display-controller driver and the
JH7110 clock change the series needs are already in mainline by 7.4.

Then this project's own patches, also in [`patches/`](patches). Opvolger's Debian 13 project had
HDMI audio working before this one, with a very similar design: see [Credits](#credits).

| File | What it does |
|---|---|
| `04-hdmi-audio.mbx` (3 patches) | **Sound over HDMI.** The `inno-hdmi` bridge driver gets an I2S audio input: it registers an HDMI audio codec through the DRM bridge connector (so the monitor's audio capabilities come from its EDID), programs the transmitter's audio registers (I2S, a 256 × fs master clock, the N/CTS clock regeneration values), sends the audio infoframe, and mutes the audio when nothing plays; the register sequence follows StarFive's vendor driver. It is turned on for the JH7110, and the VisionFive 2 device tree gets a sound card, *StarFive-HDMI*, linking the I2S TX0 controller to the HDMI controller. I2S TX0 runs from the board's 12.288 MHz audio master clock, which comes in on GPIO4 (as in StarFive's vendor device tree); mainline never routed that pin, so without it I2S TX0 has no clock and playback stops with an I/O error |
| `05-cma-range.mbx` | lets the 512 MiB display-memory (CMA) pool go anywhere in the first 2 GiB instead of exactly 0x70000000–0x8fffffff. With `RANDOMIZE_BASE` the kernel sometimes lands inside that window; the reservation then failed, and the desktop got the 32 MiB default pool, too small for 2560×1440 |

The kernel config is **Ubuntu's own config** (the newest `/boot/config-*-generic`, 7.0.0-43 when
tested) with the changes in [`config.sh`](config.sh): the display path built in, no debug info,
some hardware a VisionFive 2 can't have (PCIe graphics cards, data-centre network/storage adapters,
InfiniBand, DVB tuners, staging drivers) left out to save build time, and **`ASYNC_TX_DMA` off**:
Ubuntu's initramfs loads the RAID modules, and with that option they claim every DMA channel at
boot, so the I2S and PWM-DAC sound drivers and the crypto engine got none and never started. RAID
parity is then computed by the CPU, as it already was (the JH7110 has no DMA engine that can do
it).

## Requirements

- VisionFive 2 **v1.3B** running Ubuntu 24.04 (the device tree used is `jh7110-starfive-visionfive-2-v1.3b.dtb`)
- about 15 GB free disk space and **about 7–8 hours** for the build on the board itself (4 cores at 1.5 GHz)
- build tools:

  ```sh
  sudo apt-get install --no-install-recommends bc bison flex libelf-dev libssl-dev dwarves cpio kmod rsync debhelper dpkg-dev zstd lz4 git
  ```

## Build

```sh
git clone https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04.git jh7110-hdmi-ubuntu
cd jh7110-hdmi-ubuntu
nohup ./build.sh > build.log 2>&1 &     # keeps going if your SSH session ends
tail -f build.log
```

The packages end up in `~/jh7110-hdmi-build/`. Settings (`TAG`, `WORK`, `BASECONFIG`) are at the top of [`build.sh`](build.sh).

**Updating from an earlier version** (one without HDMI audio): `git pull`, then run `build.sh`
again and install as below. The script starts a fresh source branch for the new patches in the
same source folder. Expect a full-length build if Ubuntu has updated gcc since the last one. The
new package has version `-2jh7110hdmi`. If you also use the
[GPU kernel](https://github.com/jtpsinc/jh7110-gpu-ubuntu-24.04), update both projects together:
its build applies this project's patches.

## Install, test, remove

```sh
sudo ./install.sh ~/jh7110-hdmi-build/linux-image-7.4.0-rc7-jh7110hdmi_7.4.0~rc7-2jh7110hdmi_riscv64.deb
sudo poweroff        # then unplug and replug the power
```

[`install.sh`](install.sh) puts the kernel, initramfs and device tree in `/boot/hdmi`, the modules in
`/lib/modules/7.4.0-rc7-jh7110hdmi`, and adds a GRUB entry *"Ubuntu, with Linux 7.4.0-rc7-jh7110hdmi
(HDMI kernel)"* (id `jh7110-hdmi`). It does **not** install the .deb with dpkg: on this board GRUB
would make the newest kernel the default. Instead it tells GRUB to use the HDMI kernel for the
**next boot only**. If that boot fails, power-cycle again and you're back on Ubuntu's kernel. You
can also pick either entry by hand in the GRUB menu on the serial console.

- Boot the HDMI kernel once more: `sudo grub-reboot jh7110-hdmi`, then power-cycle
- Make it the default: set `GRUB_DEFAULT=saved` in `/etc/default/grub`, run `sudo update-grub`, then `sudo grub-set-default jh7110-hdmi`
- Remove it: boot Ubuntu's kernel, then `sudo ./uninstall.sh`

Use a **power cycle** rather than `reboot`: on the VisionFive 2 a warm reset after Linux has used the
SD card often fails in the boot ROM ("BOOT fail") until the power is removed.

## Desktop

For a lightweight desktop on the HDMI monitor (XFCE with a login screen and a web browser, tuned to
run without a GPU, and the PipeWire sound server), see **[jh7110-desktop-ubuntu-24.04](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04)**.

## HDMI audio

The board then has two sound cards: **StarFive-HDMI** (the monitor's speakers, or its headphone
jack) and **StarFive-PWMDAC-Sound-Card** (the board's own headphone jack). Check with `aplay -l`
(from the `alsa-utils` package), and play a spoken left/right test straight to HDMI with

```sh
speaker-test -D hw:StarFiveHDMI -c 2 -r 48000 -t wav -l 1
```

This works from a desktop session, or as a member of the `audio` group. Start with the monitor's
volume low: there is no hardware volume control, and this test plays at full level.

For a volume control and sound from programs (a web browser, a video player) you need a sound
server. The [desktop project](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04) installs
PipeWire, names the two outputs *HDMI* and *Headphone jack*, and makes HDMI the default.

Limits:

- stereo only, at 48 or 32 kHz (16 or 32 bit). PipeWire converts other rates, such as 44.1 kHz,
  to 48 kHz.
- only the VisionFive 2 gets the HDMI sound card: other JH7110 boards may not bring the audio
  master clock in on GPIO4. Tested on a v1.3B.
- while sound plays, the kernel log shows `dw_axi_dmac_platform 16050000.dma-controller:
  apb_regs not initialized`. It is harmless: it shows for the board's headphone jack too, which
  plays normally.

## Notes

- The HDMI kernel's command line adds `console=tty0 console=ttyS0,115200n8`, so boot messages appear both on the screen and on the serial console.
- **Resolutions.** The JH7110's HDMI PHY can only generate a fixed list of pixel clocks, so the driver offers only the monitor modes that match one of them. The standard TV-style clocks (for 1920×1080@60, 2560×1440@60 and the 3840×2160 modes, among others) are in the list; many PC monitors' native modes are not. On the 3440×1440 ultrawide used for testing, none of its native modes were offered and the console came up at 3840×2160, which the monitor scales. To pick a mode for this kernel only, put kernel options in `/boot/hdmi/cmdline` and update GRUB:

  ```sh
  echo video=HDMI-A-1:1920x1080@60 | sudo tee /boot/hdmi/cmdline
  sudo update-grub
  ```
  `/boot/hdmi/cmdline` is read by the GRUB entry this project adds, and is kept when you reinstall. On the test monitor, `video=HDMI-A-1:2560x1440@60` gave a 2560×1440 console.
- "`[drm] HDMI VSI not implemented`" in the kernel log is harmless. The L2-cache ECC report seen at boot on the test board appears with Ubuntu's own 7.0 kernel too.
- With no cable in the second Ethernet port (`end1`), this kernel sometimes logs "`Failed to reset the dma`" / "`Hw setup failed`" for it at boot. The first port (`end0`) works normally; the second port has not been tested with a cable.
- On the test board the DHCP server handed out a different IPv4 address under this kernel than under Ubuntu's. If SSH can't find the board after booting it, check your router's list of clients.
- The device tree reserves 512 MB of memory for the display (`linux,cma`), somewhere in the first 2 GB (patch 05). That's fine on 4 and 8 GB boards; the series' review notes it is a problem on 1 GB boards.
- Ubuntu 24.04 stays on the 7.0 kernel series for the rest of its life, and this board [can't move to Ubuntu 26.04](#why-ubuntu-2404-and-not-2604). Until the display patches reach a kernel Ubuntu ships, a kernel like this one is the way to get HDMI on Ubuntu.

## Credits

- **Michal Wilczynski** for the JH7110 display, HDMI PHY and inno-hdmi patch series, and everyone who reviewed and tested them on the mailing lists.
- **Icenowy Zheng** for the Verisilicon DC8200 display-controller driver, and **Andy Yan** for turning the Innosilicon HDMI driver into a shared DRM bridge.
- **[Opvolger/linux-drm-jh7110](https://github.com/Opvolger/linux-drm-jh7110)**, which first showed this patch set working on a VisionFive 2 (on Debian 13, including the GPU). This project is the Ubuntu 24.04 counterpart, built independently from the upstream patch series.
- **Bas Magré (Opvolger)** also had **HDMI audio** working on the VisionFive 2 first, in November 2026, about a month before this project: see patches 0040–0042 in [that repository's `linux-7.4-patches`](https://github.com/Opvolger/linux-drm-jh7110/tree/b8ffb0103274b9c2c95db45fdd2d4cf1530035ed/linux-7.4-patches). The audio patches here were written separately, from StarFive's vendor driver and device tree, and ended up with a very similar design.

## License

GPL-2.0, like the Linux kernel. Patches 01–03 in `patches/` are unchanged copies of the
mailing-list originals and keep their authors' sign-offs; 04 and 05 are this project's own.
