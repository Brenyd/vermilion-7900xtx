# The RX 7900 XTX port

What this fork adds to upstream Vermilion, how each piece works, and how to switch it on. The build-by-build notes
are in [`src/vermilion-boot/CHANGELOG.md`](../src/vermilion-boot/CHANGELOG.md) (builds 128 to 137).

Everything here was done on one machine:

| | |
|---|---|
| GPU | AMD Radeon RX 7900 XTX, AMD reference board, PCI `1002:744c` rev `0xc8`, subsystem `1002:0e3b` |
| CPU / board | Ryzen 9 7950X, ASUS ROG STRIX X670E-A, 64 GB DDR5-4800 |
| DisplayPort | Dell Alienware AW3423DWF, 3440x1440 at 165 Hz |
| HDMI | LG HDR 4K, 3840x2160 at 60 Hz |
| Software | macOS Tahoe 26.7.3 (25G342), OpenCore 1.0.8, SMBIOS `MacPro7,1` |

The same card was also booted into Linux (amdgpu) to capture register values and to check the memory layout. Those
notes are in [`docs/xtx`](xtx).

## 1. The ultrawide: 3440x1440 at 60, 100 and 165 Hz

Upstream's first output drove a 1080p panel. On this machine the firmware lights the AW3423DWF at its native size at
60 Hz, on a DisplayPort link that is too slow for anything above 100 Hz.

| Build | Change |
|---|---|
| 128 | Scan-out slots of 20 MiB (were 8 MiB), so a 3440x1440 surface fits |
| 129 | Plans `uw60` (the firmware's own values, read on the machine) and `uw100` (from a Linux capture). The driver recognises the ultrawide from the firmware's timing and no longer assumes the link rate; it works it out and refuses a mode that does not fit |
| 130 | Plan `uw165` (1019.28 MHz pixel clock, 8 bits per colour) and a link retrain to HBR3 on four lanes: transmitter off, on at the new rate, 8b/10b training over AUX, up to three attempts, with a retrain back if the mode is reverted |
| 131 | The retrain switches the encoder's source select off and on around the transmitter commands and after training, as Linux does, and waits for the symbol clock. In build 130 the link trained and the stream never started; this was the missing step |

The accelerator kext also measured the refresh rate before the stream had settled and labelled the mode "169 Hz";
it now waits 600 ms first.

Limits: 165 Hz is 8 bits per colour, and going from 165 Hz down to 100 or 60 needs a reboot.

## 2. The 4K monitor: 3840x2160 at 60 Hz on HDMI

| Build | Change |
|---|---|
| 132 | Second-pipe plan `2160p60`: HDMI 2.0, 594 MHz, SCDC scrambling, generated from a Linux capture by [`tools/capture/gens2_2160.py`](../tools/capture/gens2_2160.py) |
| 133 | The HDMI PHY's firmware image can be loaded after the DisplayPort relink. The driver compares how many firmware commands it has sent with how many it expects; the relink's commands are now counted separately. The SCDC repair is allowed while the stream is still coming up |
| 134 | The second head may bind to the 4K stream |

Two more pieces live outside the boot kext:

- **Second head surface.** `VermilionAccel` gives head 1 a 32 MiB surface (3840x2160x4). It sits at 64 to 96 MiB of
  card memory, which overlaps the GPU-present scan-out slots from build 128, so `debug.phxhead2` must stay off.
- **The SCDC keeper.** The LG clears its TMDS configuration (scrambling and clock ratio) a short while after the
  stream starts and then shows "no signal". `m7_boot.sh keep` checks every three seconds and writes
  `debug.phxscdc_fix=1` when the monitor reads back `0x00`. The boot daemon starts it after the second head binds.

WindowServer only adopts a new display when it starts, so the boot daemon lights the HDMI stream before its single
WindowServer restart.

Limit: head 1 is drawn by copying, with no second buffer, so it can tear.

## 3. GPU buffers in the card's own memory

Upstream allocates every GPU buffer from system RAM and maps those pages into the GPU's address space, with fixed
budgets (256 MiB "visible", 6 GiB "high"). On a 24 GB card macOS therefore reported 6 GB, and every texture read
went through system memory.

With `debug.phxvram=1` (builds 135 and 136):

- Buffers that the Vulkan driver marks as GPU-only (VRAM domain, no CPU access) are given a range of the card's
  memory instead. The pool is everything between 1 GiB and 512 MiB below the top of the card: 23,040 MiB. Buffers
  of 2 MiB or more are aligned to 2 MiB.
- They are mapped into the GPU's address space with the same page-table code upstream already used for scan-out
  surfaces. The entry format (valid, read, write, execute, no "system" bit, offset from the start of card memory)
  was confirmed against Linux on this card: see [xtx/linux-memory-layout.md](xtx/linux-memory-layout.md).
- A buffer in card memory cannot be mapped by the CPU; the driver refuses the request. Buffers that need CPU access
  stay in system RAM as before.
- If the pool cannot satisfy a request, the buffer falls back to system RAM.
- Metal's reported working set becomes the pool size.

`sysctl debug.phxvram_stat` shows the pool, bytes in use, peak, number of buffers, fallbacks and refused CPU maps.

Limit: card-memory buffers are **not cleared** before they are handed out. No visual garbage has shown up in use,
but a GPU-side clear is still to be written.

## 4. The XTX profile and name

On macOS RADV cannot ask the kernel driver for a full device description, so it uses a canned one, and upstream's
only described the XT. [Mesa patch 0018](../patches/mesa) adds `navi31_xtx`: revision `0xc8`, 96 compute units, a
384-bit memory bus, 24 GB. The boot kext reports the PCI device and revision to RADV, which picks the XTX entry for
`744c` / `c8` and otherwise keeps the XT one. `RADV_DARWIN_CANNED` still overrides the choice.

Firmware versions and the address-space layout in the XTX entry are copied from the XT entry, not read from an XTX.

## 5. Benchmarks

Geekbench 6.7.1 Metal on macOS, same boot, boot kext 136, `debug.phxvram` off and then on:

| | Off | On |
|---|---:|---:|
| **Score** | **46,245** | **162,350** |
| Background Blur | 18,529 | 39,827 |
| Face Detection | 12,567 | 55,131 |
| Horizon Detection | 31,921 | 213,657 |
| Edge Detection | 33,565 | 291,377 |
| Gaussian Blur | 24,986 | 269,509 |
| Feature Matching | 13,471 | 30,936 |
| Stereo Matching | 544,233 | 633,742 |
| Particle Physics | 457,737 | 668,217 |

Counters after the second run: 2,486 buffers placed, peak 659 MiB in the pool, 0 fallbacks, 0 map failures.

Linux on the same card, for reference ([xtx/linux-benchmarks.md](xtx/linux-benchmarks.md)): Geekbench 7.1.0 Vulkan
about 214,000, OpenCL about 39,000, vkmark about 24,700. These are a different Geekbench version and different
APIs, so they show the order of magnitude and nothing more. Geekbench 7 would not start its Metal test on this
setup; the reason has not been looked into.

### Clocks

Under a game load (Rise of the Tomb Raider, 3440x1440) the power firmware reports about 3050 MHz average graphics
clock, 1249 MHz memory clock and about 300 W, the same range as Linux amdgpu on this card. An earlier version of
this section said the clocks stay at 1200 MHz and 456 MHz. That was a measuring mistake: the logger printed
`CurrClock[0]`, which is not the live graphics clock. `tools/phxctl/smumetrics.py` now also prints the averaged
graphics clock (the value Linux reports), and [`gpuload.sh`](../tools/xtx/gpuload.sh) logs it once a second.

### Games: what Rise of the Tomb Raider needed

| Symptom | Cause | Fix |
|---|---|---|
| Crash shortly after loading | The boot kext's buffer handle table was fixed at 4,096 entries | Tables start at 4,096 and double on demand up to 2^20 (b137, Mesa patch 0019); `sysctl debug.phxvm` prints the doublings |
| Missing effects | Two compute kernels using atomics on threadgroup arrays did not translate | The translator accepts an array as the pointee of an atomic |
| Corrupt terrain | Hierarchical depth (HTILE HiZ) in RADV | Off by default on Darwin (patch 0020); `RADV_DARWIN_HIZ=1` turns it back on. A workaround: the cause is not known |
| Shaders recompiled on every launch from Steam | Apps started at login inherit a shader cache directory they cannot write | The Metal plugin drops an unwritable `MESA_SHADER_CACHE_DIR` |
| 1 to 2 fps | Two light-culling kernels (405 ms and 141 ms per frame) were emitted as one loop over a switch of every block | The whole-function dispatch is declined so the SPIR-V level structurer emits real loops; `METAL2VULKAN_WHOLE_CFG=1` restores the old order |

The last one was found with the plugin's pass timer, which now also times compute dispatches (rows with `fmt 9999`):
`touch /tmp/nvmtl-passtime-request` while the app is in front, then read `$TMPDIR/nvmtl-passtime-<pid>.log`. No frame
rate was recorded after the fix; the game went from unplayable to playable.

### Games: what Total War: WARHAMMER II needed

| Symptom | Cause | Fix |
|---|---|---|
| Crash before any window (`EXC_GUARD`, `INVALID_RIGHT` on a Mach port) | Not the driver. The game's bundled `libsteam_api.dylib` deallocates port rights it does not own inside `SteamAPI_Init`; macOS 26 kills a hardened process for it. The game refuses a modified copy of the library | [`tools/gamefix`](../tools/gamefix): `steamportfix.dylib` interposes `mach_port_deallocate` and drops those calls. Steam launch option: `/path/to/steamfix-launch.sh %command%` (Steam passes the `.app`, and rejects a bare `VAR=value %command%` with "OS Error 260") |
| Crash loading a campaign (`newBufferWithLength` fails, `debug.phxvm` shows `ctx tables 4096/4096`) | RADV placed every allocation on 256 KiB of address space; 35,000 small buffers need more than a context's 4,096 leaf page tables (8 GiB of span) | Mesa patch 0021: an allocation smaller than the alignment takes its own size rounded up to a power of two. `RADV_DARWIN_VA_ALIGN_FULL=1` restores the old placement |

`debug.phxpt_reclaim=1` was tried first and did not help: the buffers were live, not freed.

Build the helper with `cc -dynamiclib -arch x86_64 -O2 -o steamportfix.dylib steamportfix.c && codesign -f -s - steamportfix.dylib`
and keep it beside `steamfix-launch.sh`.

## 6. Switching things on

Install as [INSTALL.md](INSTALL.md) describes. The boot daemon reads these extra flag files from `~/gpu`:

| File | Value | Effect at boot |
|---|---|---|
| `phxboot-uw-rate` | `100` or `165` | The ultrawide's refresh rate |
| `phxboot-m7` | (empty) | Bring up the second monitor |
| `phxboot-m7-rate` | `2160` | The second monitor at 3840x2160@60 |
| `phxboot-m7-trial` | (empty) | Second monitor for one boot only; the file is removed before anything runs |
| `phxboot-vram` | (empty) | `debug.phxvram=1` before any Metal client starts. A marker file is written first and removed once the boot succeeds; if a boot fails with it still present, the next boot leaves card memory off |
| `phxboot-uclk` | `456` | Memory clock hard minimum |

If a step fails the daemon carries on without it: one monitor, 60 Hz, or system-RAM buffers.

## 7. Helper scripts

[`tools/xtx`](../tools/xtx) holds the scripts used while doing the port. They expect this checkout at `~/vermilion`
and the tools directory at `~/gpu`, write a log under `~/vermilion/logs`, and most have an `undo`. Their wording
names this machine's monitors. Run with `sudo bash`.

| Script | Purpose |
|---|---|
| `hz.sh 60\|100\|165` | Change the ultrawide's refresh rate on a running system |
| `hdmi4k.sh` | Start the 4K60 HDMI signal (black picture) |
| `lg4k.sh` | The 4K monitor as a second desktop on a running system |
| `lgfix.sh` | Read the monitor's SCDC state and restore scrambling if it was lost |
| `vramtest.sh on\|off` | Card-memory switch, a Metal self-test, and the counters |
| `gpuload.sh [seconds]` | Log clocks, activity, power and temperature once a second |
| `smuinfo.sh` | Read-only questions to the power firmware: features and clock levels |
| `install-accel.sh`, `install-radv.sh` | Install a rebuilt accelerator kext or RADV, keeping the previous copy |

[`tools/capture`](../tools/capture) holds the generators that turned Linux register captures into the display
plans. `annot.py` needs `dcn_3_2_0_offset.h` from the Linux source under `deps/linux-hdr/`.

The host test `tests/host/p0_uw165_test.cpp` needs `phx_c3_image.inc`, which `scripts/build/kext.sh` generates from
your own copy of AMD's firmware; build the boot kext once before compiling it.

## 8. Open items

- Hierarchical depth is off in RADV (section 5).
- Card-memory buffers are not cleared.
- No double buffering on the 4K head.
- 165 Hz at 8 bits per colour; leaving 165 Hz needs a reboot.
- Geekbench 7 does not offer Metal here.
- Not re-tested on the RX 7900 XT that upstream targets.
