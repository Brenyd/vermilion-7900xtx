#!/usr/bin/env python3
# gens2_2160.py: writes src/vermilion-boot/phx_s2_plan_2160p60.inc, the pipe-1 (HDMI, DIG3 / PHY D / PLL3) plan for
# 3840x2160@60 (594 MHz, HDMI 2.0 with SCDC scrambling), from phx_s2_plan_1080p165.inc (the step list, masks, checks,
# undo and the driver's own linear-surface / colour values) with the per-mode values Linux 7.3 amdgpu wrote on the box
# for the LG 4K on HDMI-A-1 next to the AW3423DWF (traces T3 C-to-D and T4 D-to-A; final state A = 165 Hz + 4K60,
# DISPCLK 1075 MHz). Linux used pipe 1 (OTG1 / HUBP1 / DPP1 / DIG3) for it, so the registers map one to one.
import re, os, sys
V=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); S=V+'/src/vermilion-boot'
t=open(S+'/phx_s2_plan_1080p165.inc').read()
W={  # (stage, idx) -> value
 (2,8):0x112f,(2,9):0x00580000,(2,10):0x01801080,(2,12):0x8c9,(2,13):0x000a0000,(2,14):0x005208c2,(2,15):0,
 (2,16):0x08c20006,(2,31):0x88c20006,(2,18):0x59,(2,19):0x0050044c,(2,20):0x95,(2,24):0x0f000870,
 # AVI InfoFrame: the driver's bytes (RGB, active-format valid, 16:9, full range) with VIC 97 (3840x2160@60); checksum redone
 (2,45):0x082810ce,(2,46):0x00000061,
 (3,17):0x00520020,(3,18):0x230c,(3,19):0x1725e,(3,20):0xd,(3,21):0xac63,(3,22):0x501,(3,25):0x9a,(3,27):0,(3,31):0x100,(3,32):0x1edd,
 (3,35):0x143,(3,36):0xa0,(3,37):0x40090e7d,(3,39):0x05c90000,(3,40):0xe00051ab,(3,41):0x08000000,(3,42):0,
 (3,51):0xeff,(3,53):0x08700f00,(3,55):0x08700f00,(3,69):0x01801080,(3,70):0x005208c2,(3,72):0x08700f00,(3,73):0x08700f00}
D={(2,6):(1,0x005aa320),(2,36):(2,0x0000e808),(2,62):(2,0x0000e808)}   # DMUB (stage, idx) -> (dword, value): 594000 kHz / symclk 59400
used=set()
def line(l, undo):
    m=re.match(r'(\s*\{PHX_S2_(\w+), (\d+), (\d+), 0x[0-9A-Fa-f]+, )(0x[0-9a-f]+)(, 0x[0-9a-f]+, \{)([^}]*)(\}.*)',l)
    if not m: return l
    k=(int(m.group(3)),int(m.group(4))); op=m.group(2)
    if undo:
        if op=='W' and 'VTG1_CONTROL' in l: return m.group(1)+'0x08c20006'+m.group(6)+m.group(7)+m.group(8)
        return l
    if op=='W' and k in W: used.add(k); return m.group(1)+'0x%08x'%W[k]+m.group(6)+m.group(7)+m.group(8)
    if op=='DMUB' and k in D:
        used.add(k); d=[x.strip() for x in m.group(7).split(',')]; d[D[k][0]]='0x%08x'%D[k][1]
        return m.group(1)+m.group(5)+m.group(6)+', '.join(d)+m.group(8)
    return l
out=[]; undo=False
for l in t.split('\n'):
    if 'kPhxS2_165Undo[]' in l: undo=True
    if 'kPhxS2_165NoRestore' in l: undo=False
    if l.startswith('/* Acer HDMI'): l='/* HDMI on pipe 1, 3840x2160@60 (594 MHz, SCDC scrambling), for the LG 4K on the box: tools/capture/gens2_2160.py from phx_s2_plan_1080p165.inc and a Linux amdgpu capture on the box: do not edit */'
    if 'DENTIST_DISPCLK_CNTL' in l: l=l.replace('0x0000002b','0x0000001c').replace('0x2b000000','0x1c000000')   # DISPCLK / DPPCLK >= 614 MHz
    if 'Otg1Hz' in l: l='static const uint32_t kPhxS2_2160Otg1Hz = 60;   /* the OTG1 rate the plane/stream post-check expects */'
    if 'DalMin' in l: l='static const uint32_t kPhxS2_2160DalMin[2] = {0x00080433, 0x00090433};   /* SetHardMinByFreq DISPCLK / DPPCLK 1075 MHz (Linux state A: next to 3440x1440@165) */'
    out.append(line(l,undo).replace('kPhxS2_165','kPhxS2_2160'))
miss=(set(W)|set(D))-used
if miss: sys.exit('entries not found: %s'%sorted(miss))
open(S+'/phx_s2_plan_2160p60.inc','w').write('\n'.join(out)); print('wrote phx_s2_plan_2160p60.inc,',len(used),'values changed')
