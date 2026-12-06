#!/usr/bin/env python3
# annot.py trace.txt.gz -> annotated text: time(ms from start) kind details, with DCN 3.2 register names.
import sys, re, gzip, os
H=os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),'deps','linux-hdr','dcn_3_2_0_offset.h')  # from Linux drivers/gpu/drm/amd/include/asic_reg/dcn/
BASE={0:0x12,1:0xC0,2:0x34C0,3:0x9000,4:0x02403C00}
names={}; pend={}
for l in open(H):
    m=re.match(r'#define\s+reg(\w+)\s+(0x[0-9a-fA-F]+|\d+)',l)
    if not m: continue
    n,v=m.group(1),int(m.group(2),0)
    if n.endswith('_BASE_IDX'): 
        b=n[:-9]
        if b in pend: names.setdefault(BASE[v]+pend[b],b)
    else: pend[n]=v
def name(r): return names.get(r,'?')
if __name__=='__main__':
    t0=None
    for l in gzip.open(sys.argv[1],'rt'):
        m=re.search(r'\]\s+\S+\s+(\d+\.\d+): (\w+): (.*)',l)
        if not m: continue
        t=float(m.group(1)); t0=t0 or t; k=m.group(2); r=m.group(3)
        ms=(t-t0)*1000
        if k=='amdgpu_dc_wreg':
            mm=re.search(r'reg=0x([0-9a-f]+), value=0x([0-9a-f]+)',r); reg=int(mm.group(1),16)
            print(f'{ms:9.3f} W {reg:05x} {mm.group(2)} {name(reg)}')
        elif k=='vm_dmub':
            w=[int(x,16) for x in re.findall(r'w\d=0x([0-9a-f]+)',r)]
            d=[]; 
            for q in w: d+= [q&0xffffffff, q>>32]
            print(f'{ms:9.3f} DMUB '+' '.join(f'{x:08x}' for x in d))
        else:
            print(f'{ms:9.3f} {k} '+re.sub(r'^\(.*?\)\s*','',r))
