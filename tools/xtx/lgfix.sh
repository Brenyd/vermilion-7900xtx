#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash lgfix.sh  -> reads the LG's HDMI 2.0 state and, when it lost the scrambling setting, sends it again
#                        (debug.phxscdc_fix, signal stays on). Writes logs/lgfix-*.txt.
V=$UH/vermilion; P=$UH/gpu/phxctl.bin; OUT=$V/logs/lgfix-$(date +%H%M%S).txt
{
  echo "== $(date +%T) pipe2 level $(sysctl -n debug.phxpipe2) mode $(sysctl -n debug.phxpipe2_mode) head-1 state $(sysctl -n debug.phxfb1_state) scan $(sysctl -n debug.phxfb1_scan)"
  $P regs 0x5081 0x508c 0x5872 0x163 0x3b8f 0x4f9a 0x397c 0x12f
  echo "HPD sense $(sysctl -n debug.phxhpd_sense)"
  for n in 1 2 3; do
    echo "-- read $n: $(sysctl -n debug.phxscdc | head -1)"
    sysctl -w debug.phxscdc_fix=1; echo "rc=$?"
    sysctl -n debug.phxscdc_fix_stat | cut -c1-400
    sleep 2
  done
  echo "-- final: $(sysctl -n debug.phxscdc | head -1)"
  sysctl -n debug.phxpipe2_stat | grep "^last" | cut -c1-300
} 2>&1 | tee "$OUT"
chown "$XU" "$OUT"; echo "log: $OUT"
