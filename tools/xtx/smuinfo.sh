#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash smuinfo.sh  -> read-only questions to the card's power firmware (SMU v13.0.0 Get* messages only,
#                          IDs checked against Linux smu_v13_0_0_ppsmc.h): running features, and for the core, SoC,
#                          memory and fabric clocks the level table plus current min / max. Writes logs/smuinfo-*.txt.
V=$UH/vermilion; P=$UH/gpu/phxctl.bin; OUT=$V/logs/smuinfo-$(date +%H%M%S).txt
q() { $P smu "$1" "$2" 2>&1 | tail -1 | sed -n 's/.*resp \(0x[0-9a-f]*\).*out \(0x[0-9a-f]*\).*/\1 \2/p'; }
{
  echo "== $(date +%T) kext build $(ioreg -l | grep -m1 '"phx-build"' | awk '{print $NF}')"
  echo "smu version (0x02): $(q 0x02 0)   driver-if (0x03): $(q 0x03 0)"
  echo "running features high (0x0D): $(q 0x0D 0)"
  echo "running features low  (0x0C): $(q 0x0C 0)"
  i=0
  for name in GFXCLK SOCCLK UCLK FCLK; do
    n=$(q 0x1F $(( (i << 16) | 0xff ))); cnt=$(( $(echo $n | awk '{print $2}') & 0xff ))
    printf '%s: levels=%s (resp %s):' $name $cnt "$(echo $n | awk '{print $1}')"
    k=0; while [ $k -lt $cnt ] && [ $k -lt 16 ]; do printf ' %d' $(( $(q 0x1F $(( (i << 16) | k )) | awk '{print $2}') & 0xffff )); k=$((k + 1)); done
    echo " MHz | min (0x1D) $(q 0x1D $(( i << 16 ))) | max (0x1E) $(q 0x1E $(( i << 16 ))) | dc-max (0x27) $(q 0x27 $(( i << 16 )))"
    i=$((i + 1))
  done
  SMU_CLOCKS=1 python3 $UH/gpu/smumetrics.py 2 1
} 2>&1 | tee "$OUT"
chown "$XU" "$OUT"; echo "log: $OUT"
