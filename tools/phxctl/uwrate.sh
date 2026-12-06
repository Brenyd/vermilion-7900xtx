#!/bin/sh
# SPDX-License-Identifier: MIT
# uwrate.sh <hz>: the 3440x1440 panel on pipe 0 to <hz> (100; 60 = back), run as root by phxboot-navi31.sh before the
# WindowServer restart (flag file ~/gpu/phxboot-uw-rate holding the rate) or by hand. Kext b129+.
# 100: underflow stickies cleared, DET0 9 segments, DAL hard mins DISPCLK / DPPCLK 614 MHz (the Linux state the uw100
# plan was captured in), then the kext's macOS sequence (debug.phxpipe0=4: round trip, set, verify; it reverts by itself).
# 165 (kext b131+): the same with hard mins 1075 MHz; the kext retrains the DisplayPort link to HBR3 (8 bpc). While the
# attempt runs the flag file holds 100 and gets 165 back only when the kext reports done / same, so a boot whose 165
# attempt went dark, hung or was cut off comes up at 100 the next time (put 165 back in the flag file to try again).
# Never fatal: every refusal leaves the panel at 60.
HZ=${1:-100}; G=${PHXBOOT_G:-$HOME/gpu}; P=$G/phxctl.bin
case "$HZ" in 60|100|165) ;; *) echo "uwrate: rate '$HZ' not 60, 100 or 165"; exit 0;; esac
MIN=0x266; F=$G/phxboot-uw-rate
[ "$HZ" = 165 ] && MIN=0x433
h=$($P regs 0x4fea | awk '{print $NF}')
case "$h" in 0x00000e0f|0x00000ded) ;; *) echo "uwrate: OTG0 H_TOTAL $h is not the 3440x1440 panel: nothing done"; exit 0;; esac
if [ "$HZ" != 60 ]; then
  SUDO= PHXCTL=$P sh "$G/det.sh" clear >/dev/null 2>&1
  d=$($P regs 0x397b | awk '{print $NF}')
  if [ $(( d & 0x1f )) -lt 9 ]; then SUDO= PHXCTL=$P sh "$G/det.sh" set 9 >/dev/null 2>&1 || { echo "uwrate: DET0 step failed: stays at 60"; exit 0; }; fi
  $P smu $((0x10009)) $((0x00080000 | MIN)) >/dev/null 2>&1
  $P smu $((0x10009)) $((0x00090000 | MIN)) >/dev/null 2>&1
  sleep 1
fi
if [ "$HZ" = 165 ] && [ -e "$F" ] && [ "$(tr -d ' \t\r\n' < "$F")" = 165 ]; then echo 100 > "$F"; sync; ARMED=1; fi
sysctl -w debug.phxpipe0_enable=1 >/dev/null 2>&1
sysctl -w debug.phxpipe0_mode=$HZ >/dev/null 2>&1
sysctl -w debug.phxpipe0=4 >/dev/null 2>&1; RC=$?
[ "${ARMED:-0}" = 1 ] && [ $RC = 0 ] && { echo 165 > "$F"; sync; }
echo "uwrate: target $HZ: DENTIST $($P regs 0x124 | awk '{print $NF}') $(sysctl -n debug.phxpipe0_stat 2>/dev/null | sed 's/.*why=//' | cut -c1-160)"
