# Benchmark baseline on this RX 7900 XTX under Linux (2026-12-05)

Kernel 7.3.6-3-cachyos, Mesa 26.3.1 (RADV NAVI31; OpenCL = rusticl on radeonsi), KDE Wayland, DP 3440x1440@165 +
HDMI 3840x2160@60, default power profile (`power_dpm_force_performance_level = auto`), nothing overclocked.
Geekbench **7.1.0** for Linux (the newest 7.x on Primate Labs' CDN; say if macOS used a different 7.x).

## Geekbench 7.1.0 GPU

| Run | API | Score | Result |
|---|---|---|---|
| 1 | Vulkan | 68,340 | (link omitted) |
| 2 | Vulkan | 212,840 | (link omitted) |
| 3 | Vulkan | 67,757 | (link omitted) |
| 4 | Vulkan | 214,180 | (link omitted) |
| 5 | Vulkan | 68,941 | (link omitted) |
| 6 | Vulkan | 68,083 | (link omitted) |
| 7 | Vulkan | 216,512 | (link omitted) |
| 1 | OpenCL | 39,311 | (link omitted) |
| 2 | OpenCL | 39,085 | (link omitted) |
| 3 | OpenCL | 39,118 | (link omitted) |

### The Vulkan total is bimodal, and the cause is one sub-test scoring 0
The command line prints only the total. Sub-scores below were read from three of the result pages:

| Workload | Vulkan run 4 (214,180) | Vulkan run 5 (68,941) | OpenCL run 1 (39,311) |
|---|---|---|---|
| Background Blur | 135,966 (351.2 images/s) | 136,022 (351.3) | 62,921 (162.5) |
| Face Tracking | 235,860 (292.5 images/s) | 239,739 (297.3) | 77,687 (96.3) |
| Super Resolution | 452,352 (834.5 Kimages/s) | 441,458 (814.4) | 91,918 (169.6) |
| Horizon Detection | 183,261 (7.06 Gpixels/s) | 202,759 (7.82) | 141,131 (5.44) |
| Photo Filter | 210,061 (3.45 Kpixels/s) | 212,880 (3.49) | 140,276 (2.30) |
| Video Filter | 151,790 (41.1 Gpixels/s) | 163,559 (44.3) | 70,846 (19.2) |
| RAW | 248,144 (10.0 Gpixels/s) | 234,631 (9.48) | 146,629 (5.93) |
| **Feature Matching** | **306,416** (578.4 Mpixels/s) | **0** (573.5 Mpixels/s) | **0** (297.5 Mpixels/s) |
| Path Tracer | 128,890 (230.9 Mpixels/s) | 131,656 (235.8) | 121,429 (217.5) |
| Particle Physics | 211,301 (37,882 FPS) | 212,172 (38,038) | 159,920 (28,671) |
| Fluid Simulation | 247,868 (3,652 FPS) | 251,034 (3,699) | 193,092 (2,845) |

- Every other workload is within a few percent between the high and the low Vulkan run. In the low run Feature
  Matching runs at the same speed but is **scored 0**, and the total collapses from ~214k to ~68k.
- I read this as Geekbench rejecting that workload's output (a validation failure) in some runs. That is an
  inference from the numbers; Geekbench does not print a reason. It happened in 4 of 7 Vulkan runs. I only opened
  one OpenCL page; all three OpenCL totals are ~39k, so the same zero is probably in all of them.
- **Check the macOS result's Feature Matching sub-score.** If it is 0 there too, 46,413 is not comparable to a
  143,233 result in which it validated, and the real gap is in the per-workload numbers, not the total. If it is
  non-zero, compare workload by workload against the "run 4" column, which is this card's clean Linux result.

### Load during the runs (`load-geekbench-vulkan.txt` = run 1, `geekbench/load-Vulkan-run4..7.txt`)
Once-a-second samples of `gpu_busy_percent`, `mem_busy_percent`, active `pp_dpm_sclk`/`pp_dpm_mclk`, hwmon
`freq1_input`, `power1_average`, `temp1_input`, `mem_info_vram_used`.
- Each run lasts ~100 s but the GPU is at 50 % load or more for only 9-10 of those seconds: the benchmark is short
  bursts. Peak GFX clock 2536-2771 MHz, peak power 250-347 W, VRAM use rises from ~2.4 GiB to ~3.4 GiB.
- High and low runs look the same in these samples, which fits the "one workload scored 0" explanation and rules
  out a clock or power state difference.
- Idle (`load-idle.txt`, 60 s): ~6 % load, ~39 W, sclk 76-180 MHz, mclk 456 MHz.
- `amdgpu_pm_info` mid-benchmark was not captured (debugfs needs root at that moment); the idle one is in
  `amdgpu_pm_info-idle.txt`.

## vkmark 2025.01 (`vkmark/`, `--present-mode immediate`, default 800x600 window on the desktop)
| Run | Score |
|---|---|
| 1 | 24,665 |
| 2 | 24,895 |
| 3 | 24,736 |

Every scene sits at ~24,400-25,400 FPS (0.040 ms per frame) regardless of content, so at this window size the
number is bounded by the CPU and presentation path, not the GPU. Useful as a "frame submission overhead" figure,
not as a rendering score.

Not run: Geekbench 6.
