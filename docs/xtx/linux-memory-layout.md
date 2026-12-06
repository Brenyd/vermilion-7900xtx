# How Linux amdgpu lays out memory on this RX 7900 XTX

Kernel 7.3.6-3-cachyos, Mesa 26.3.1, Linux booted through OpenCore from the stick, idle KDE desktop with
DP 3440x1440@165 + HDMI 3840x2160@60. Numbers are from this card (`dmesg-amdgpu*.txt`, `registers-named.txt`,
`lspci-xtx.txt`, `sysfs-xtx.txt`). Source references are to torvalds/linux master as fetched on 2026-12-05,
`drivers/gpu/drm/amd/amdgpu/`; I did not have the 7.3 tree, so line numbers will differ and you should treat the
function names as the reference. Where I state behaviour from reading the code rather than from a measurement, it
says "source".

## Measured on this card

| Item | Value | Where |
|---|---|---|
| VRAM size | 24560 MiB (`RCC_CONFIG_MEMSIZE = 0x5ff0`) | registers, dmesg |
| VRAM in GPU address space | `0x8000000000 - 0x85FEFFFFFF` | dmesg `VRAM:` line |
| `GCMC_VM_FB_LOCATION_BASE / TOP` | `0x8000 / 0x85ff` (units of 16 MiB) | registers; MMHUB copies are identical |
| `GCMC_VM_FB_OFFSET` | `0` | registers |
| `SYSTEM_APERTURE_LOW / HIGH` | `0x200000 / 0x217fbf` (units of 256 KiB) = `0x8000000000 / 0x85FEFC0000` | registers |
| AGP aperture | disabled (`AGP_BOT 0x00ffffff` > `AGP_TOP 0`) | registers |
| GART (context 0) | 512 MiB at `0x7FFF00000000 - 0x7FFF1FFFFFFF`; `CONTEXT0_PAGE_TABLE_START/END = 0x7fff00000 / 0x7fff1ffff` (4 KiB pages) | dmesg, registers |
| GART page table | in VRAM at `0x8001300000` (`CONTEXT0_PAGE_TABLE_BASE_ADDR = 0x01300001`: VRAM offset 0x1300000 = 19 MiB, bit 0 = valid) | dmesg, registers |
| Context 1 (per-process VM) range | `0 - 0xFFFFFFFFF` pages (48-bit) | registers |
| `GCVM_L2_CNTL..CNTL5` | `0x00080e01, 0x3, 0x80130009, 0x1, 0x3fe0` | registers |
| `GCVM_CONTEXT0_CNTL / CONTEXT1_CNTL` | `0x01fffe01 / 0x01fffe07` | registers |
| `GB_ADDR_CONFIG` | `0x00000545` | registers |
| `CC_GC_SHADER_ARRAY_CONFIG / GC_USER_SHADER_ARRAY_CONFIG` | `0xfff00001 / 0xffe00000` (read without selecting an SE/SH; selecting one needs a GRBM write, not done) | registers |
| Shader topology | 6 SE, 2 SH per SE, 8 CU per SH, 96 active CUs; `enabled_rb_pipes_mask 0xffffff` | dmesg, `amdgpu_dump_states.txt` |
| PSP TMR | 0x1300000 (19 MiB) at `0x85fc000000` = VRAM offset 0x5FC000000 (24512 MiB) | dmesg |
| BAR 0 (FB aperture) | 32 GiB, 64-bit prefetchable; Resizable BAR supports 256 MiB - 32 GiB | lspci |
| BAR 2 (doorbell) | 256 MiB (supports 2 - 256 MiB) | lspci |
| BAR 5 (registers) | 1 MiB | lspci |
| CPU-visible VRAM | all of it: `mem_info_vis_vram_total == mem_info_vram_total == 25753026560` | sysfs |
| GTT size | 31712 MiB (half of 64 GiB RAM) | dmesg, sysfs |
| In use at idle | VRAM 2.4-2.6 GiB, GTT ~280 MiB; 572 VRAM BOs / 143 GTT BOs | sysfs, `amdgpu_gem_info-summary.txt` |
| PCIe link | 16 GT/s x16 | sysfs, lspci |
| VRAM vendor | Samsung | sysfs |

Not obtained: `regRLC_PG_ALWAYS_ON_CU_MASK` (not defined in `gc_11_0_0_offset.h`), per-SE/SH shader array config,
`amdgpu_pm_info` mid-benchmark (debugfs needs root during the run). Nothing here required a write.

## Your four questions (source)

**1. Where does the VRAM manager's range sit relative to `FB_LOCATION_BASE`?**
`gmc_v11_0_vram_gtt_location()` reads the base with `mmhub.funcs->get_fb_location()` and calls
`amdgpu_gmc_vram_location(adev, mc, base)`, so `vram_start = FB_LOCATION_BASE << 24` (`0x8000000000` here) and
`vram_end = vram_start + mc_vram_size - 1`. The VRAM manager (`amdgpu_vram_mgr_init()`) is a `drm_buddy` allocator over
**offsets** `0 .. real_vram_size` (4 KiB chunks; `amdgpu_vram_mm.txt` shows the order lists). A BO's GPU-physical
address is `vram_base_offset + offset`, with `vram_base_offset = mmhub.funcs->get_mc_fb_offset()`, i.e.
`FB_OFFSET << 24`, which is 0 on this card. So PTEs for VRAM pages carry the plain offset into VRAM, not an
address in the `0x80...` range. `amdgpu_gmc_vram_mc2pa()` is the conversion (`mc_addr - vram_start + vram_base_offset`).
The `0x80...` MC address is only used for things programmed by MC address (system aperture, page-table base,
firmware buffers).

**2. What is reserved?**
- Top: `amdgpu_ttm_init_fw_resv_region()` reserves the firmware area. With a VBIOS present it takes the size from
  `amdgpu_atomfirmware_get_fw_reserved_fb_size()` and places it at `real_vram_size - size`; the fallback is
  `DISCOVERY_TMR_OFFSET`. The memory-training region is placed just below it
  (`amdgpu_ttm_init_mem_train_resv_region()`: `ALIGN(mc_vram_size - fw_size - 1 MiB, 1 MiB)`). I did not read the
  size the VBIOS reports on this card; dmesg only shows the PSP's own TMR (19 MiB at offset 24512 MiB), which is
  an ordinary pinned kernel BO allocated top-down, not one of these reservations.
- Bottom: the "stolen" VGA/pre-OS framebuffer is reserved by `amdgpu_gmc_get_vbios_allocations()` and pinned with
  `amdgpu_bo_create_kernel_at()` from `amdgpu_ttm_init()` (stolen_vga, stolen_extended, stolen_reserved), then
  released once the driver's own framebuffer is up, depending on the ASIC. Sizes are computed from the scanout
  state at load; I have no dump of them for this boot.
- The GART table itself lives in VRAM (here at 19 MiB).
- Reserved ranges go through `amdgpu_vram_mgr_reserve_range()` and sit on `mgr->reserved_pages`.

**3. How do a VRAM BO's page-table entries differ from a GTT BO's?**
`amdgpu_ttm_tt_pde_flags()` / `amdgpu_ttm_tt_pte_flags()` in `amdgpu_ttm.c`:
- every mapped page: `AMDGPU_PTE_VALID` (bit 0), `AMDGPU_PTE_READABLE` (bit 5), `AMDGPU_PTE_WRITEABLE` (bit 6) unless
  read-only, plus `adev->gart.gart_pte_flags` (`AMDGPU_PTE_EXECUTABLE`, bit 4, on this generation);
- **GTT (`TTM_PL_TT`) adds `AMDGPU_PTE_SYSTEM` (bit 1)**, and `AMDGPU_PTE_SNOOPED` (bit 2) when the pages are cached;
  the address field is the page's DMA (bus) address;
- **VRAM (`TTM_PL_VRAM`) has no SYSTEM bit** (only set under SR-IOV SPM); the address field is
  `vram_base_offset + buddy block offset`.
Fragments: `amdgpu_vm_pte_fragment()` and `amdgpu_vm_ptes_update()` in `amdgpu_vm_pt.c` put the largest power-of-two
run that fits into `AMDGPU_PTE_FRAG(x)` (bits 7-11) and, for runs of 2 MiB or more that are aligned, write the PDE as
a huge-page PTE (`AMDGPU_PDE_PTE`, bit 54). VRAM blocks come from the buddy allocator in large contiguous pieces
(at idle here: 17 blocks of 32 MiB, 20 of 16 MiB, ...), so VRAM BOs get big fragments and 2 MiB entries; GTT pages
are scattered system pages and mostly end up as 4 KiB or small fragments. That difference alone affects TLB reach.

**4. How is CPU access done when BAR 0 is smaller than VRAM?**
On this Linux boot it never arises: BAR 0 is 32 GiB, `gmc_v11_0_mc_init()` sets `visible_vram_size = aper_size`
clamped to `real_vram_size`, and `amdgpu_device_resize_fb_bar()` would grow the BAR if it could. When the BAR is
smaller (your 256 MiB case), source says:
- The buddy allocator treats offsets below `visible_vram_size` as the CPU-visible part. A BO created with
  `AMDGPU_GEM_CREATE_CPU_ACCESS_REQUIRED` is placed there; one with `NO_CPU_ACCESS` is placed top-down, away from it.
- If user space mmaps a VRAM BO that is outside the visible part, the page fault calls
  `amdgpu_bo_fault_reserve_notify()` (`amdgpu_object.c`), which **moves the BO**: first tries the visible VRAM range,
  then falls back to GTT. So the BO migrates; there is no window remapping.
- Kernel-side reads/writes of arbitrary VRAM (`amdgpu_ttm_access_memory()`, used by ptrace/debugfs) use, in order:
  an SDMA copy to a bounce page (`amdgpu_ttm_access_memory_sdma()`), direct access through the aperture for the
  visible part (`amdgpu_device_aper_access()`), and the `MM_INDEX`/`MM_DATA` register pair for the rest
  (`amdgpu_device_mm_access()`).
- RADV plays along: it only asks for CPU access on buffers it will map, and keeps the rest GPU-only. With a
  256 MiB visible window that is the constraint to design around: either grow BAR 0 (the card supports 256 MiB to
  32 GiB; OpenCore's `ResizeAppleGpuBars = 0` is what pins it at 256 MiB on macOS, and the firmware default is
  32 GiB) or keep CPU-mapped buffers in system memory and move only GPU-only buffers to VRAM.

One practical note on that last point: `ResizeAppleGpuBars` is 0 on the stick because the Linux session feared
macOS could not handle a 32 GiB BAR during the first boots; that was never shown to be necessary. As I understand
OpenCore's encoding, the value is log2 of the size in MiB (8 = 256 MiB, 10 = 1 GiB) and a value below the card's
minimum is clamped to the smallest supported size, which is why 0 gives 256 MiB; check OpenCore's Configuration.pdf
before relying on that. Changing it is an EFI change and needs the owner's OK and a backup; this capture did not touch it.
