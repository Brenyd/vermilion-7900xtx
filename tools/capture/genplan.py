#!/usr/bin/env python3
# genplan.py: writes src/vermilion-boot/phx_p0_plan_uw60.inc (from logs/plan60-live.txt, the GOP's values read on the box)
# and phx_p0_plan_uw100.inc (from the Linux capture, state E / trace T5). Register list, masks and flags follow
# phx_p0_plan_1080p144.inc.
import re, os, sys
V=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); S=V+'/src/vermilion-boot'
tmpl=open(S+'/phx_p0_plan_1080p144.inc').read()
head=tmpl[tmpl.index('#ifndef PHX_S2_TYPES'):tmpl.index('static const struct phx_s2_step')]
rows=re.findall(r'\{PHX_S2_W, (\d), (\d), 0x([0-9A-F]+), 0x[0-9a-f]+, 0x([0-9a-f]+), \{0\}, "(\w+)"\}',tmpl)
def emit(name, vals, info, note, extra=()):
    global rows
    base=rows
    rows=sorted(list(rows)+[(str(a),str(b),'%05X'%c,'%08x'%d,e) for a,b,c,d,e in extra], key=lambda r:int(r[0]))
    try: _emit(name, vals, info, note)
    finally: rows=base
def _emit(name, vals, info, note):
    out=['// SPDX-License-Identifier: MIT', f'/* mode {name}: {note} (tools/capture/genplan.py): do not edit */', head.rstrip(), f'static const struct phx_s2_step kPhxP0_{name}[] = {{']
    for g,f,reg,mask,n in rows:
        r=int(reg,16); m=int(mask,16)
        if r not in vals: sys.exit(f'{name}: no value for {n} 0x{r:05X}')
        out.append(f'  {{PHX_S2_W, {g}, {f}, 0x{r:05X}, 0x{vals[r]&m:08x}, 0x{m:08x}, {{0}}, "{n}"}},')
    out.append('};')
    out.append(f'static const struct phx_p0_info kPhxP0_{name}Info = {{{info}, "{name}"}};')
    open(f'{S}/phx_p0_plan_{name}.inc','w').write('\n'.join(out)+'\n'); print('wrote',name,len(rows),'entries')
# 3440x1440@100, CTA DTD of the AW3423DWF: 538370 kHz, 3566 x 1510. Linux state E (pipe 0 next to HDMI 4K60, DISPCLK =
# DPPCLK 614 MHz, DENTIST 0x1c). DP_DTO0_PHASE in the GOP convention (the full pclk in Hz).
e100={0x141:538370000,0x4fea:0xded,0x4fec:0x00200000,0x4feb:0x00700de0,0x4fed:0,0x4fef:0x5e5,0x4ff7:0x000a0000,0x4ff6:0x004305e3,0x4ff8:1,
 0x5046:0x45,0x5047:0x0064037c,0x5048:0x95,0x39ee:0x05e30001,0x41cf:0x00700de0,0x41d0:0x004305e3,
 0x3b03:0x0043000a,0x3b04:0x1790,0x3b05:0x00014b2f,0x3b06:0x13,0x3b1c:0xbe34,0x3b1a:0x13f,0x3b19:0x13f,0x3b07:0x28080000,0x3b09:0x201,
 0x3ae9:0x052c0000,0x3aea:0xe0004bfa,0x3aeb:0x08000000,0x3aec:0,0x570c:0x0dee05e6,0x570d:0x00700043,0x570e:0x0020800a,0x570f:0x0d7005a0}
emit('uw100', e100, '100, 0xded, 0x5e5, 538370, 0x1c, 0, 1, 0, 0, 0', '3440x1440@100 for the AW3423DWF, from a Linux amdgpu capture on the box')
# b130 3440x1440@165 (DisplayID timing: 1019280 kHz, 3600 x 1717), Linux state A / trace T4 (pipe 0 next to HDMI 4K60, one
# pipe, DISPCLK = DPPCLK 1075 MHz, DENTIST 0x0f/0x10). Linux convention (conv 1): DP_DTO0_PHASE = pclk / 2, OTG0 K2 /2,
# two pixels per clock in DP1 / DIG1, DP_VID_N_MUL 1; 8 bpc (HBR3 x4 without DSC carries 1019 MHz only at 24 bpp).
e165={0x141:0x1e607d40,0x4fea:0xe0f,0x4fec:0x00200000,0x4feb:0x00700de0,0x4fed:0,0x4fef:0x6b4,0x4ff7:0x000a0000,0x4ff6:0x011206b2,0x4ff8:1,
 0x5046:0x114,0x5047:0x00760384,0x5048:0x96,0x39ee:0x06b20001,0x41cf:0x00700de0,0x41d0:0x011206b2,
 0x3b03:0x01120005,0x3b04:0x1acc,0x3b05:0xb098,0x3b06:0xa,0x3b1c:0x6476,0x3b1a:0xa8,0x3b19:0x53,0x3b07:0x45084bda,0x3b09:0x201,
 0x3ae9:0x02c20000,0x3aea:0xe000b23e,0x3aeb:0x08000000,0x3aec:0,0x570c:0x0e1006b5,0x570d:0x00700112,0x570e:0x0020800a,0x570f:0x0d7005a0,
 0x12f:2,0x56c9:0x41000000,0x56ca:0x20000000,0x56d0:0x400,0x5651:0x100}
emit('uw165', e165, '165, 0xe0f, 0x6b4, 1019280, 0x10, 1, 1, 0, 0, 0', '3440x1440@165 for the AW3423DWF (HBR3 x4, 8 bpc), from a Linux amdgpu capture on the box',
     extra=[(1,0,0x12f,0x7,'OTG_PIXEL_RATE_DIV'),(5,0,0x56c9,0x47000000,'DP1_DP_PIXEL_FORMAT'),(5,0,0x56ca,0xff000000,'DP1_DP_MSA_COLORIMETRY'),
            (5,0,0x56d0,0xc00,'DP1_DP_VID_TIMING'),(5,0,0x5651,0x100,'DIG1_DIG_FIFO_CTRL0')])
live=V+'/logs/plan60-live.txt'
if os.path.exists(live):
    d={}
    for l in open(live):
        m=re.match(r'0x([0-9a-f]+): (?:\(error\) )?0x([0-9a-f]+)',l)
        if m: d[int(m.group(1),16)]=int(m.group(2),16)
    emit('uw60', d, f"60, 0x{d[0x4fea]&0x7fff:x}, 0x{d[0x4fef]&0x7fff:x}, 319750, 0, 0, 1, 0, 0, 0", '3440x1440@60 as the GOP lights the AW3423DWF, read on the box')
else: print('no',live,'- uw60 not written')
