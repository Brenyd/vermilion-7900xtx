// SPDX-License-Identifier: MIT
/* mode uw165: 3440x1440@165 for the AW3423DWF (HBR3 x4, 8 bpc), from a Linux amdgpu capture on the box (tools/capture/genplan.py): do not edit */
#ifndef PHX_S2_TYPES
#define PHX_S2_TYPES
enum { PHX_S2_W = 1, PHX_S2_DMUB = 2, PHX_S2_POLL = 3, PHX_S2_DELAY = 4, PHX_S2_CHECK = 5 };
struct phx_s2_step { uint8_t op, stage; uint16_t pad; uint32_t reg, val, mask; uint32_t dmub[16]; const char *name; };
struct phx_s2_req { uint8_t stage, cmp; uint16_t pad; uint32_t reg, mask, val; const char *name; };
#endif
#ifndef PHX_P0_TYPES
#define PHX_P0_TYPES
/* hz, OTG H_TOTAL / V_TOTAL register values, pclk kHz, DENTIST divider max (0 none), DTO convention (0 GOP, 1 Linux),
   ready (0 = refused: TODO-CAPTURE entries), TODO count, OTG1 H/V_TOTAL the values were planned next to (0 any), name */
struct phx_p0_info { uint32_t hz, hTotal, vTotal, pclkKhz, dentistMax, conv, ready, todo, pairHTotal, pairVTotal; const char *name; };
#endif
/* op W only; stage = group (1 DTO, 2 OTG timing, 3 frame position, 4 HUBP0 DLG/TTU, 5 MSA); pad = flags
   (1 TODO-CAPTURE, 2 DML rule, 4 double-buffered: compared at verify); mask = the bits written and compared */
static const struct phx_s2_step kPhxP0_uw165[] = {
  {PHX_S2_W, 1, 0, 0x00141, 0x1e607d40, 0xffffffff, {0}, "DP_DTO0_PHASE"},
  {PHX_S2_W, 1, 0, 0x0012F, 0x00000002, 0x00000007, {0}, "OTG_PIXEL_RATE_DIV"},
  {PHX_S2_W, 2, 4, 0x04FEA, 0x00000e0f, 0x00007fff, {0}, "OTG0_OTG_H_TOTAL"},
  {PHX_S2_W, 2, 4, 0x04FEC, 0x00200000, 0x7fff7fff, {0}, "OTG0_OTG_H_SYNC_A"},
  {PHX_S2_W, 2, 4, 0x04FEB, 0x00700de0, 0x7fff7fff, {0}, "OTG0_OTG_H_BLANK_START_END"},
  {PHX_S2_W, 2, 4, 0x04FED, 0x00000000, 0x00030001, {0}, "OTG0_OTG_H_SYNC_A_CNTL"},
  {PHX_S2_W, 2, 4, 0x04FEF, 0x000006b4, 0x00007fff, {0}, "OTG0_OTG_V_TOTAL"},
  {PHX_S2_W, 2, 4, 0x04FF7, 0x000a0000, 0x7fff7fff, {0}, "OTG0_OTG_V_SYNC_A"},
  {PHX_S2_W, 2, 4, 0x04FF6, 0x011206b2, 0x7fff7fff, {0}, "OTG0_OTG_V_BLANK_START_END"},
  {PHX_S2_W, 2, 4, 0x04FF8, 0x00000001, 0x00000101, {0}, "OTG0_OTG_V_SYNC_A_CNTL"},
  {PHX_S2_W, 3, 6, 0x05046, 0x00000114, 0x000003ff, {0}, "OTG0_OTG_VSTARTUP_PARAM"},
  {PHX_S2_W, 3, 6, 0x05047, 0x00760384, 0x03ffffff, {0}, "OTG0_OTG_VUPDATE_PARAM"},
  {PHX_S2_W, 3, 4, 0x05048, 0x00000096, 0x0000ffff, {0}, "OTG0_OTG_VREADY_PARAM"},
  {PHX_S2_W, 3, 6, 0x039EE, 0x06b20001, 0x7fff7fff, {0}, "VTG0_CONTROL"},
  {PHX_S2_W, 3, 4, 0x041CF, 0x00700de0, 0x3fff3fff, {0}, "DSCL0_OTG_H_BLANK"},
  {PHX_S2_W, 3, 4, 0x041D0, 0x011206b2, 0x3fff3fff, {0}, "DSCL0_OTG_V_BLANK"},
  {PHX_S2_W, 4, 6, 0x03B03, 0x01120005, 0x7fff1fff, {0}, "HUBPREQ0_BLANK_OFFSET_0"},
  {PHX_S2_W, 4, 6, 0x03B04, 0x00001acc, 0x0003ffff, {0}, "HUBPREQ0_BLANK_OFFSET_1"},
  {PHX_S2_W, 4, 6, 0x03B05, 0x0000b098, 0x001fffff, {0}, "HUBPREQ0_DST_DIMENSIONS"},
  {PHX_S2_W, 4, 4, 0x03B06, 0x0000000a, 0x00071fff, {0}, "HUBPREQ0_DST_AFTER_SCALER"},
  {PHX_S2_W, 4, 6, 0x03B1C, 0x00006476, 0x001fffff, {0}, "HUBPREQ0_REF_FREQ_TO_PIX_FREQ"},
  {PHX_S2_W, 4, 6, 0x03B1A, 0x000000a8, 0x1fff1fff, {0}, "HUBPREQ0_PER_LINE_DELIVERY"},
  {PHX_S2_W, 4, 4, 0x03B19, 0x00000053, 0x1fff1fff, {0}, "HUBPREQ0_PER_LINE_DELIVERY_PRE"},
  {PHX_S2_W, 4, 4, 0x03B07, 0x45084bda, 0xff3fffff, {0}, "HUBPREQ0_PREFETCH_SETTINGS"},
  {PHX_S2_W, 4, 4, 0x03B09, 0x00000201, 0x00003f7f, {0}, "HUBPREQ0_VBLANK_PARAMETERS_0"},
  {PHX_S2_W, 4, 6, 0x03AE9, 0x02c20000, 0x3fff3fff, {0}, "HUBPREQ0_DCN_TTU_QOS_WM"},
  {PHX_S2_W, 4, 4, 0x03AEA, 0xe000b23e, 0xfbffffff, {0}, "HUBPREQ0_DCN_GLOBAL_TTU_CNTL"},
  {PHX_S2_W, 4, 4, 0x03AEB, 0x08000000, 0x1f7fffff, {0}, "HUBPREQ0_DCN_SURF0_TTU_CNTL0"},
  {PHX_S2_W, 4, 4, 0x03AEC, 0x00000000, 0x007fffff, {0}, "HUBPREQ0_DCN_SURF0_TTU_CNTL1"},
  {PHX_S2_W, 5, 4, 0x0570C, 0x0e1006b5, 0xffffffff, {0}, "DP1_DP_MSA_TIMING_PARAM1"},
  {PHX_S2_W, 5, 4, 0x0570D, 0x00700112, 0xffffffff, {0}, "DP1_DP_MSA_TIMING_PARAM2"},
  {PHX_S2_W, 5, 4, 0x0570E, 0x0020800a, 0xffffffff, {0}, "DP1_DP_MSA_TIMING_PARAM3"},
  {PHX_S2_W, 5, 4, 0x0570F, 0x0d7005a0, 0xffffffff, {0}, "DP1_DP_MSA_TIMING_PARAM4"},
  {PHX_S2_W, 5, 0, 0x056C9, 0x41000000, 0x47000000, {0}, "DP1_DP_PIXEL_FORMAT"},
  {PHX_S2_W, 5, 0, 0x056CA, 0x20000000, 0xff000000, {0}, "DP1_DP_MSA_COLORIMETRY"},
  {PHX_S2_W, 5, 0, 0x056D0, 0x00000400, 0x00000c00, {0}, "DP1_DP_VID_TIMING"},
  {PHX_S2_W, 5, 0, 0x05651, 0x00000100, 0x00000100, {0}, "DIG1_DIG_FIFO_CTRL0"},
};
static const struct phx_p0_info kPhxP0_uw165Info = {165, 0xe0f, 0x6b4, 1019280, 0x10, 1, 1, 0, 0, 0, "uw165"};
