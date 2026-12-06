#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash hdmi4k.sh        -> first 4K step (kext b132+): start a 3840x2160@60 HDMI signal to the LG, picture = solid black.
#                               Steps: PHY D firmware load (as the old second-screen boot step did), survey (reads only),
#                               one firmware ping, then the stream. Any refusal or failure is undone by the kext / this script.
# sudo bash hdmi4k.sh undo   -> turn the HDMI signal off again.
# The Alienware is guarded: the kext stops at once if anything of the main screen's state changes.
P=$UH/gpu/phxctl.bin
OUT=$UH/vermilion/logs/hdmi4k-$(date +%H%M%S).txt
st() { sysctl -n debug.phxpipe2_stat 2>/dev/null | cut -c1-900; }
run() {
  echo "== $(date +%T) ${1:-light}  kext build $(ioreg -l | grep -m1 '"phx-build"' | awk '{print $NF}')"
  if [ "${1:-}" = undo ]; then sysctl -w debug.phxpipe2=0; echo "rc=$?"; st; return; fi
  echo "-- before"; $P regs 0x124 0x4fea 0x4fef 0x5081 0x5872 0x163 0x584b 0x53d4 0x397b 0x397c 0x12f
  st | head -3
  echo "-- PHY D firmware load (debug.phxc3=9)"
  sysctl -w debug.phxc3=9; echo "rc=$?"
  sysctl -n debug.phxc3_stat | cut -c1-600
  echo "-- mode 2160"
  sysctl -w debug.phxpipe2_mode=2160 || { echo "mode refused"; st; return; }
  for lv in 1 2 3; do
    echo "-- level $lv"
    sysctl -w debug.phxpipe2=$lv; rc=$?
    echo "rc=$rc"; st
    if [ $rc != 0 ]; then
      echo "-- level $lv did not pass: undo"
      [ $lv != 1 ] && { sysctl -w debug.phxpipe2=0; echo "undo rc=$?"; st | head -2; }
      sysctl -w debug.phxpipe2_mode=60 >/dev/null 2>&1
      break
    fi
  done
  echo "-- after"; $P regs 0x506a 0x506f 0x5081 0x508c 0x5872 0x163 0x5851 0x144 0x4f9a 0x4fea 0x4fef 0x3ab3 0x4f8a
  sleep 1; $P regs 0x508c 0x500c
  echo "-- sink state 1 s after the stream started"; sysctl -n debug.phxscdc 2>/dev/null | head -3
  if [ "$(sysctl -n debug.phxpipe2_stat 2>/dev/null | grep -c 'stream passed')" != 0 ]; then
    for n in 1 2 3; do
      echo "-- scrambling repair $n (debug.phxscdc_fix: re-sends the HDMI 2.0 setting to the LG with the signal running)"
      sysctl -w debug.phxscdc_fix=1; echo "rc=$?"
      sysctl -n debug.phxscdc_fix_stat 2>/dev/null | cut -c1-400
      sleep 2; sysctl -n debug.phxscdc 2>/dev/null | head -3
    done
  fi
  sysctl -n debug.phxpipe0_stat | cut -c1-140
}
run "$1" 2>&1 | tee "$OUT"
chown "$XU" "$OUT"
echo "log: $OUT"
