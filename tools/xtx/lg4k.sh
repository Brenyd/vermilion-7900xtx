#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash lg4k.sh        -> the LG as a second macOS desktop at 3840x2160@60 (kext b134+, VermilionAccel of 12-05+).
#                             1. hdmi4k.sh: the 4K60 HDMI signal (black)   2. a 3840x2160 second screen for macOS
#                             3. the display engine shows that screen on the LG   4. buffer split 9/9 as Linux uses for two screens
# sudo bash lg4k.sh undo   -> second screen off, HDMI signal off.
# The Alienware is guarded by the kext; any step that fails undoes the second screen and leaves the Alienware alone.
P=$UH/gpu/phxctl.bin; V=$UH/vermilion
OUT=$V/logs/lg4k-$(date +%H%M%S).txt
S() { sysctl -n "$1" 2>/dev/null || echo NA; }
W() { sysctl -w "$1" >/dev/null 2>&1; }
rd() { $P regs "$1" 2>/dev/null | sed -n 's/^0x[0-9a-f]*: \(0x[0-9a-f]*\)$/\1/p'; }
last() { S debug.phxpipe2_stat | sed -n 's/^last: //p' | head -1 | cut -c1-300; }
undo() {
  W debug.phxfb1_flip=0; W debug.phxhead2=0; sleep 1; W debug.phxpipe2=0
  W debug.phxfb1_force=0; W debug.phxfb1_w=1680; W debug.phxfb1_h=1050; W debug.phxpipe2_mode=60
  echo "undo: head2 $(S debug.phxhead2) head-1 state $(S debug.phxfb1_state) pipe2 $(S debug.phxpipe2) | $(last)"
}
fail() { echo "FAIL: $1"; undo; exit 1; }
det99() {
  for a in 0x3c6c 0x3d48; do c=$(rd $a); [ -n "$c" ] && [ $(( c & 1 )) -eq 0 ] || { echo "DET: HUBP clock $a = ${c:-?}: split kept as it is"; return 1; }; done
  for p in "0x397d 0" "0x397e 0" "0x397b 9" "0x397c 9"; do
    set -- $p; $P wreg "$1" "$2" >/dev/null 2>&1; i=0
    while [ $i -lt 20 ]; do c=$(rd "$1"); [ -n "$c" ] && [ $(( (c >> 8) & 0x1f )) -eq "$2" ] && break; sleep 0.05; i=$((i + 1)); done
    [ $i -lt 20 ] || { echo "DET $1 -> $2 never current (${c:-?}): stop"; return 1; }
  done
  c=$(rd 0x397a); [ $(( c >> 31 )) -eq 0 ] || { echo "COMPBUF config error ($c)"; return 1; }
  echo "DET 9/9/0/0: $($P regs 0x397b 0x397c 0x397d 0x397e 0x397a | awk '{print $NF}' | tr '\n' ' ')"; }
run() {
  echo "== $(date +%T) lg4k ${1:-on}  kext build $(ioreg -l | grep -m1 '"phx-build"' | awk '{print $NF}')"
  if [ "${1:-}" = undo ]; then undo; return; fi
  [ "$(S debug.phxhead2)" = NA ] && { echo "no debug.phxhead2: VermilionAccel is not loaded"; return; }
  if [ "$(S debug.phxpipe2)" != 3 ] || [ "$(S debug.phxpipe2_mode)" != 2160 ]; then
    echo "-- step 1: 4K60 HDMI signal"; bash $V/stage/hdmi4k.sh > /dev/null 2>&1
    echo "pipe2 level $(S debug.phxpipe2) mode $(S debug.phxpipe2_mode) | $(last)"
  fi
  [ "$(S debug.phxpipe2)" = 3 ] && [ "$(S debug.phxpipe2_mode)" = 2160 ] || { echo "the HDMI signal is not up (see the newest logs/hdmi4k-*.txt): stop, nothing else changed"; return; }
  s=$(S debug.phxscdc | head -1); echo "LG: $s"
  case "$s" in *tmds_config=0x03*scrambler=0x01*" locked=1 "*) ;; *) echo "the LG is not locked on the scrambled signal: stop (signal left on; undo with: sudo bash $V/stage/lg4k.sh undo)"; return ;; esac
  echo "-- step 2: second macOS screen 3840x2160"
  W debug.phxfb1_w=3840 && W debug.phxfb1_h=2160 && W debug.phxfb1_force=1 || fail "head-1 size sysctls refused"
  W debug.phxhead2=1 || fail "debug.phxhead2=1 refused"
  i=0; st=NA
  while [ $i -lt 40 ]; do st=$(S debug.phxfb1_state); case "$st" in 0|3) ;; *) break ;; esac; sleep 0.25; i=$((i + 1)); done
  [ "$st" = 1 ] || fail "head 1 did not start (debug.phxfb1_state $st; -4 = no room for the surface: old VermilionAccel?)"
  i=0; while [ $i -lt 12 ]; do [ $(( $(S debug.nvaccel_heads_registered) & 2 )) -ne 0 ] && break; sleep 0.25; i=$((i + 1)); done
  [ $(( $(S debug.nvaccel_heads_registered) & 2 )) -ne 0 ] || { W debug.nvaccelfb=3; sleep 2; }
  echo "head 1 up: $(S debug.phxfb1_w)x$(S debug.phxfb1_h), VRAM offset $(S debug.phxfb1_vram_off), OTG1 $(S debug.phxfb1_pipe_refresh) mHz, registered $(S debug.nvaccel_heads_registered), edid src $(S debug.phxfb1_edid_src)"
  echo "-- step 3: show it on the LG (debug.phxpipe2=4)"
  sysctl -w debug.phxpipe2=4; rc=$?; echo "rc=$rc | $(last)"
  [ $rc = 0 ] || fail "plane level refused or failed"
  echo "-- step 4: buffer split"; det99
  sleep 2
  echo "-- state"
  echo "head-1 scan $(S debug.phxfb1_scan) vbl_locked $(S debug.phxfb1_vbl_locked) | head 0 flips $(S debug.phxfb_flips)"
  echo "underflow: HUBP0 $(rd 0x3ab3) HUBP1 $(rd 0x3b8f) ODM0 $(rd 0x4f8a) ODM1 $(rd 0x4f9a) | OTG0 frame $(rd 0x500c) OTG1 frame $(rd 0x508c)"
  t0=$(date +%s); o=$($P smu 0x10009 0x00080433 2>&1 | tail -1); t1=$(date +%s)
  echo "power-firmware check (re-sends the display clock minimum already set): $((t1 - t0)) s: $o"
  echo "LG: $(S debug.phxscdc | head -1)"
  S debug.phxpipe0_stat | cut -c1-140
  system_profiler SPDisplaysDataType 2>/dev/null | grep -E "Resolution|Hz|Display Type|^ {8}[A-Za-z0-9].*:$" | sed 's/^ */  /'
}
run "${1:-}" 2>&1 | tee "$OUT"
chown "$XU" "$OUT"
echo "log: $OUT"
