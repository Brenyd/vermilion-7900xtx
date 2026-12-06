#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash vramtest.sh on    -> kext b135+: new GPU-only buffers go into the card's own memory (debug.phxvram=1), then a
#                                Metal compute self-test and the counters. Buffers that already exist stay where they are.
# sudo bash vramtest.sh off   -> new buffers back to system memory (existing card-memory buffers stay until freed).
# sudo bash vramtest.sh       -> counters only.
V=$UH/vermilion; OUT=$V/logs/vramtest-$(date +%H%M%S).txt
{
  echo "== $(date +%T) vramtest ${1:-stat}  kext build $(ioreg -l | grep -m1 '"phx-build"' | awk '{print $NF}')"
  sysctl -n debug.phxvram >/dev/null 2>&1 || { echo "no debug.phxvram: needs kext b135"; exit 0; }
  case "${1:-}" in
    on)  sysctl -w debug.phxvram=1
         echo "-- Metal self-test"; sudo -u "$XU" $UH/gpu/metaltest 2>&1 | grep -E "radv-darwin|Metal devices|COMPUTE|rror|fail" | cut -c1-220 ;;
    off) sysctl -w debug.phxvram=0 ;;
  esac
  sysctl -n debug.phxvram_stat
  sysctl -n debug.phxvm | cut -c1-200
} 2>&1 | tee "$OUT"
chown "$XU" "$OUT"; echo "log: $OUT"
