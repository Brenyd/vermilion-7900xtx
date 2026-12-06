#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash hz.sh 100   -> switch the Alienware from 60 to 100 Hz (kext b129+)
# sudo bash hz.sh 165   -> from 60 or 100 to 165 Hz (kext b130+: retrains the DisplayPort link to HBR3, 8-bit colour;
#                          display clock hard minimum 1075 MHz). Going back down from 165 needs a reboot.
# sudo bash hz.sh 60    -> back to 60 Hz
# Steps for 100: clear stale underflow flags, line buffer 3 -> 9 segments, display clock hard minimum 614 MHz, then the
# kext's own sequence (self-test at 60, switch, verify; it reverts to 60 by itself when a check fails).
HZ=${1:-100}
G=$UH/gpu; P=$G/phxctl.bin; T=$UH/vermilion/tools/phxctl
OUT=$UH/vermilion/logs/hz-$(date +%H%M%S).txt
run() {
  echo "== $(date +%T) target $HZ"
  sysctl -n debug.phxpipe0_stat | cut -c1-200
  MIN=0x266; [ "$HZ" = 165 ] && MIN=0x433
  if [ "$HZ" = 100 ] || [ "$HZ" = 165 ]; then
    echo "-- stickies + DET"
    HOME=$UH SUDO= PHXCTL=$P sh $T/det.sh clear || return 1
    d=$($P regs 0x397b | awk '{print $NF}')
    if [ $(( d & 0x1f )) -lt 9 ]; then HOME=$UH SUDO= PHXCTL=$P sh $T/det.sh set 9 || { echo "DET step failed"; return 1; }; fi
    echo "-- display clock hard minimums (DISPCLK, DPPCLK $((MIN)) MHz)"
    $P regs 0x124
    $P smu $((0x10009)) $((0x00080000 | MIN))
    $P smu $((0x10009)) $((0x00090000 | MIN))
    sleep 1
    $P regs 0x124
  fi
  echo "-- switch"
  sysctl -w debug.phxpipe0_enable=1
  sysctl -w debug.phxpipe0_mode=$HZ
  sysctl -w debug.phxpipe0=4
  echo "rc=$?"
  sysctl -n debug.phxpipe0_stat
  $P regs 0x4fea 0x4fef 0x124 0x397b 0x3ab3 0x4f8a
  $P regs 0x56c8 0x56c9 0x56ca 0x56cb 0x56cc 0x56d0 0x56d2 0x5651 0x12f 0x141 0x5672 0x5671 0x564b 0x161
  sysctl -n debug.phxdmub_dead debug.phxpipe2_stat
  sysctl -n debug.phxdal_stat
}
run 2>&1 | tee "$OUT"
chown "$XU" "$OUT"
echo "log: $OUT"
