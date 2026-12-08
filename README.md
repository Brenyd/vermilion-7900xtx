<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/vermilion-logo-dark.svg">
    <img alt="Vermilion" src="assets/brand/vermilion-logo-light.svg" width="480">
  </picture>
</p>

# Vermilion for the RX 7900 XTX

**A GPU-accelerated macOS desktop on the AMD Radeon RX 7900 XTX (Navi 31, RDNA 3): two monitors, 3440x1440 at
165 Hz and 3840x2160 at 60 Hz, with the card's own 24 GB of memory in use.**

This is a fork of [Vermilion](https://github.com/leolivm/vermilion), a display and acceleration driver for macOS
Tahoe written for one RX 7900 XT. The fork ports it to one RX 7900 XTX and one pair of monitors, and fixes the things
that did not carry over: the ultrawide's native mode and refresh rate, a 4K HDMI monitor, the card's name, and
where the driver keeps GPU memory. Everything else (the two kernel extensions, the Metal plugin on Mesa RADV, the boot
daemon) is upstream's work and is described further down.

> [!IMPORTANT]
> Like upstream, this is specific to **one machine**. Register plans and display timings were captured from this
> card and these two monitors. It has not been run on any other RX 7900 XTX, and the fork has not been re-tested on
> the RX 7900 XT upstream was written for. Treat it as a worked example, not as a driver to install as is.

> [!WARNING]
> Independent and unofficial. It is **not affiliated with, reviewed, endorsed or supported by** the upstream
> Vermilion author, NullMoth Systems, luuumi-dev (nullarc), AMD, Apple or any other project named in
> [CREDITS.md](CREDITS.md). Please do not ask them for support with it.

## The machine

| | |
|---|---|
| **GPU** | AMD Radeon RX 7900 XTX, AMD reference board: PCI `1002:744c`, revision `0xc8`, subsystem `1002:0e3b`, 24 GB |
| **CPU / board** | AMD Ryzen 9 7950X on an ASUS ROG STRIX X670E-A |
| **Memory** | 64 GB DDR5-4800 |
| **Monitor 1** | Dell Alienware AW3423DWF on DisplayPort: 3440x1440 at 165 Hz |
| **Monitor 2** | LG HDR 4K on HDMI: 3840x2160 at 60 Hz |
| **macOS** | Tahoe 26.7.3 (25G342), SMBIOS `MacPro7,1` |
| **Boot loader** | OpenCore 1.0.8 |

## Status

| | |
|---|---|
| **Works** | Metal acceleration · both monitors from boot, 3440x1440@165 and 3840x2160@60 at the same time · GPU buffers in the card's own memory (23 GB Metal working set) · the card reports as "AMD Radeon RX 7900 XTX" |
| **Limits** | the 4K monitor has no double buffering, so it can tear · 165 Hz runs at 8 bits per colour · going from 165 Hz to a lower rate needs a reboot · buffers placed in card memory are not cleared first |
| **Not yet** | Sleep / wake · HDMI / DisplayPort audio from the GPU · a third or fourth monitor |

Verified on the machine above in December 2026 with boot kext build 137.

## What this fork changes

Boot kext builds 128 to 137; the full notes for each are in
[`src/vermilion-boot/CHANGELOG.md`](src/vermilion-boot/CHANGELOG.md), and the longer write-up is in
[docs/XTX.md](docs/XTX.md).

### 3440x1440 at 165 Hz on DisplayPort

Upstream drove a 1080p panel on this output. The firmware lights the ultrawide at 60 Hz on a link too slow for 165.

- **Native ultrawide modes (b128, b129).** Scan-out slots large enough for a 3440x1440 surface, and register plans
  for 60 Hz (the firmware's own values, read on the machine) and 100 Hz (from a Linux capture).
- **165 Hz (b130, b131).** 165 Hz needs a 1019 MHz pixel clock, which only fits a DisplayPort link at HBR3 on four
  lanes. The driver now retrains the link itself: it takes the transmitter down, brings it up at the new rate, runs
  link training over AUX, and rewrites the encoder's source select around the training the way Linux does. Without
  that last step the link trained and the screen stayed dark.
- **Refresh label (accelerator kext).** System Settings showed "169 Hz" because the rate was measured too early;
  the measurement now waits for the stream to settle.

### 3840x2160 at 60 Hz on HDMI

- **4K60 plan (b132).** A 594 MHz HDMI 2.0 plan for the second pipe, generated from a Linux capture, with SCDC
  scrambling.
- **Working together with the 165 Hz relink (b133, b134).** The HDMI PHY's firmware image has to be loaded after the
  DisplayPort relink; the driver's bookkeeping refused that order until it counted the relink's own firmware
  commands separately.
- **Keeping the LG lit.** This monitor clears its scrambling setting shortly after the stream starts and then
  reports no signal. A watcher in the boot daemon (`m7_boot.sh keep`) notices and sets it again.
- **A 4K desktop on the second head.** The second framebuffer's surface grew to 32 MiB, and the boot daemon brings
  the monitor up before its single WindowServer restart so macOS adopts it as a display.

### The card's own memory

Upstream backed every GPU buffer with system RAM and reported a fixed 6 GB budget, which is what macOS showed for
this 24 GB card. With `debug.phxvram=1` (b135, b136) buffers the CPU never needs to map are placed in the card's
memory instead, from a 23,040 MiB pool, and Metal reports that as the working set. Buffers the CPU maps still live
in system RAM, and if the pool is ever full the driver falls back to the old path. The address layout was checked
against Linux amdgpu on the same card ([docs/xtx/linux-memory-layout.md](docs/xtx/linux-memory-layout.md)).

### The right name and hardware description

RADV on macOS takes its description of the card from a built-in table that only knew the XT. Mesa patch 0018 adds
an XTX entry (96 compute units, 384-bit memory bus, 24 GB) and picks it when the kernel side reports device `744c`
revision `c8`. Metal, System Information and Geekbench now show "AMD Radeon RX 7900 XTX".

## Performance

Geekbench 6.7.1, Metal, same boot, same build (136). The only difference is `debug.phxvram`.

| | Buffers in system RAM | Buffers in card memory | |
|---|---:|---:|---:|
| **Metal score** | **46,245** | **162,350** | **3.5x** |
| Background Blur | 18,529 | 39,827 | 2.1x |
| Face Detection | 12,567 | 55,131 | 4.4x |
| Horizon Detection | 31,921 | 213,657 | 6.7x |
| Edge Detection | 33,565 | 291,377 | 8.7x |
| Gaussian Blur | 24,986 | 269,509 | 10.8x |
| Feature Matching | 13,471 | 30,936 | 2.3x |
| Stereo Matching | 544,233 | 633,742 | 1.2x |
| Particle Physics | 457,737 | 668,217 | 1.5x |

During the second run the driver placed 2,486 buffers in card memory (peak 659 MiB) with no fallbacks and no
mapping failures.

**Clocks.** Under a game load the card runs at about 3050 MHz graphics clock and 1249 MHz memory clock, drawing
about 300 W, the same range as Linux on this card. An earlier version of this page said the clocks stay at
1200 MHz; that was a measuring mistake (the logger read a field that is not the live graphics clock) and
`tools/phxctl/smumetrics.py` now prints the averaged clock Linux reports. Linux scores about 214,000 in Geekbench 7.1
Vulkan on the same card (a different Geekbench version and API, so not directly comparable:
[docs/xtx/linux-benchmarks.md](docs/xtx/linux-benchmarks.md)).

**Games.** Rise of the Tomb Raider (Feral, Metal) went from crashing, corrupt terrain and 1 to 2 fps to playable
at 3440x1440. What it took, all of it general: a buffer handle table that grows on demand (boot kext b137, Mesa patch
0019), atomics on threadgroup arrays in the shader translator, hierarchical depth off by default in RADV (patch
0020; a workaround, the cause is not known), a shader disk cache that works for apps started at login such as Steam,
and real loops instead of a whole-function state machine for compute shaders the translator's first structuring pass
declines (two light-culling kernels took 405 ms and 141 ms per frame in that form). No frame rate was recorded
after the fix.

Total War: WARHAMMER II (Feral, Metal) now starts and loads a campaign. It needed a Steam start-up workaround that is
not a driver matter ([`tools/gamefix`](tools/gamefix)) and Mesa patch 0021, which stops every small allocation from
taking 256 KiB of GPU address space. Details for both games: [docs/XTX.md](docs/XTX.md).

## Trying the pieces

Build and install as upstream describes ([docs/BUILD.md](docs/BUILD.md), [docs/INSTALL.md](docs/INSTALL.md)), then
see [docs/XTX.md](docs/XTX.md) for the flag files and the helper scripts in [`tools/xtx`](tools/xtx).

## What is in here

| Component | What it does | Source |
|---|---|---|
| **Boot kext** — `VermilionBoot.kext` | Injected by OpenCore. Starts the GPU (loads AMD's firmware, power management, graphics engines, GPU memory), drives the monitor outputs (DisplayPort and HDMI, monitor detection, refresh rates, hot-plug) and gives the Vulkan driver its access to the card | [`src/vermilion-boot`](src/vermilion-boot) |
| **Accelerator kext** — `VermilionAccel.kext` | Installed in `/Library/Extensions` (Auxiliary Kernel Collection). The part macOS sees as the graphics card: one framebuffer per monitor, the accelerator WindowServer and apps draw through, and display control | [`src/vermilion-accel`](src/vermilion-accel) |
| **Metal plugin** — `NVMTLDriver` | The Metal driver WindowServer and apps load. It runs Metal on top of Vulkan (RADV) | [`src/metal-plugin`](src/metal-plugin) |
| **Shader translator** — `libnvmtl_translate.dylib` | Converts Metal shaders to Vulkan (SPIR-V) for the plugin (LGPL-3.0-or-later) | [`src/translator`](src/translator) |
| **Vulkan driver** — RADV (`libvulkan_radeon.dylib`) | Mesa's AMD Vulkan driver with a macOS backend, built from Mesa with this patch series | [`patches/mesa`](patches/mesa) |
| **Video decoder** (optional) — `libphxdec_hevc.dylib`, `PhxVideoDecoder.bundle` | Hardware HEVC / AV1 decoding for VideoToolbox, through FFmpeg's Vulkan video path | [`src/video-decoder`](src/video-decoder), [`patches/ffmpeg`](patches/ffmpeg) |
| **Video acceleration bundle** — `PhxVA.bundle` | The bundle macOS's video acceleration (AppleGVA) looks for on this card. A placeholder for now: it declines every request, so VideoToolbox falls back to its software decoders | [`src/video-accel`](src/video-accel) |
| **Boot daemon and tools** — `phxboot-navi31.sh`, `phxctl`, `mesboot` | A LaunchDaemon that runs at every boot: powers the GPU up and moves WindowServer onto it, with optional steps (second monitor, refresh rate, display power settings) switched on by flag files. If a step fails, the next boot falls back to the firmware framebuffer. Plus the command-line tools and scripts it runs | [`tools/phxctl`](tools/phxctl) |
| **Metal check** — `metaltest` | The small program the boot daemon runs to confirm that apps get a working Metal device (it also runs a compute kernel on the GPU) | [`tools/metaltest`](tools/metaltest) |
| **Firmware fetcher** | Downloads the AMD microcode from linux-firmware at a pinned commit, checks every file, and generates the one header the boot kext is built with | [`tools/firmware`](tools/firmware) |
| Build scripts | One script per component, no machine-specific paths | [`scripts/build`](scripts/build) |
| Tests | Hardware-free tests of the boot daemon and the scripts it runs, and a host test of the 165 Hz plan | [`tests/mock`](tests/mock), [`tests/host`](tests/host) |
| XTX helpers | Scripts used during the port: refresh rate, 4K HDMI bring-up, card-memory switch, load and clock logging | [`tools/xtx`](tools/xtx) |
| Capture tools | Turn Linux register captures into the display plans | [`tools/capture`](tools/capture) |
| Documentation | [INSTALL](docs/INSTALL.md), [BUILD](docs/BUILD.md), [FIRMWARE](docs/FIRMWARE.md), [EDID](docs/EDID.md), [XTX](docs/XTX.md) (this port), [NAMING](docs/NAMING.md) (why classes, sysctls and tools keep their `phx` names) | [`docs/`](docs) |

## Building

See [docs/BUILD.md](docs/BUILD.md). In short, on an Intel or Apple Silicon Mac with the Command Line Tools:

```sh
tools/firmware/fetch_firmware.sh                        # AMD microcode from linux-firmware into ~/gpu/fw/navi31
MKSDK=/path/to/MacKernelSDK scripts/build/kext.sh       # VermilionBoot.kext
MKSDK=/path/to/MacKernelSDK scripts/build/accel.sh      # VermilionAccel.kext
scripts/build/translator.sh                             # libnvmtl_translate.dylib (needs Rust)
scripts/build/tools.sh && scripts/build/metaltest.sh    # phxctl, mesboot, metaltest
bash tests/mock/run.sh && bash tests/mock/b15test.sh    # boot daemon and display-power mocks
```

## Installing

There is no installer and none is planned: the kexts are installed the way other macOS kexts are. The guide is
[docs/INSTALL.md](docs/INSTALL.md).

## License

**Source-available, with noncommercial parts.** Code written for Vermilion is MIT. `VermilionAccel` (`src/vermilion-accel`) and the
Metal plugin (`src/metal-plugin`) are derived from NullMoth's driver and are under the **PolyForm Noncommercial License
1.0.0**: no commercial use. Files from nullarc keep nullarc's MIT-or-GPL-2.0 terms, material from Linux amdgpu keeps
AMD's MIT notice, the shader translator (`src/translator`) is LGPL-3.0-or-later, and the Mesa and FFmpeg patches
follow their projects. Details: [LICENSE](LICENSE),
[NOTICE](NOTICE), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [LICENSES/](LICENSES).

No AMD firmware, VBIOS or Apple software is distributed with this repository.

## Credits

Vermilion is built on NullMoth's macOS driver and its shader translator (metal2vulkan), nullarc, Cobalt64, RX4Darwin, RedNavi, Linux amdgpu, Mesa, FFmpeg and
Acidanthera's tools: see [CREDITS.md](CREDITS.md) for what came from each.

## Roadmap

- **Hierarchical depth in RADV**, off for now because it corrupts terrain in Rise of the Tomb Raider.
- **Clearing card-memory buffers** on the GPU before they are handed out.
- **Double buffering on the 4K head.**
- **Sleep and wake.** Today the machine has to be kept awake ([INSTALL.md](docs/INSTALL.md#10-known-limits)).
- **HDMI and DisplayPort audio** from the GPU.
- **A third and fourth monitor** as macOS displays.
