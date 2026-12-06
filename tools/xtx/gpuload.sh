#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash gpuload.sh [seconds=90]  -> logs the GPU's clocks, activity, power and temperature once a second
#                                       (read-only SMU metrics table) to logs/gpuload-*.txt. Start it, then run the benchmark.
V=$UH/vermilion; G=$UH/gpu; N=${1:-90}
OUT=$V/logs/gpuload-$(date +%H%M%S).txt
{
  echo "== $(date +%T) kext build $(ioreg -l | grep -m1 '"phx-build"' | awk '{print $NF}')  ${N} samples"
  echo "-- memory clock levels"; PHXCTL=$G/phxctl.bin sh $G/uclk.sh levels 2>&1 | tail -6
  echo "-- clocks (MHz), activity, power"
  SMU_CLOCKS=1 python3 $G/smumetrics.py "$N" 1 2>&1
  sysctl -n debug.phxvm 2>/dev/null
} 2>&1 | tee "$OUT"
chown "$XU" "$OUT"; echo "log: $OUT"
