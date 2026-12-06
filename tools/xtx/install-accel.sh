#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash install-accel.sh        -> put ~/vermilion/build/VermilionAccel.kext into /Library/Extensions (the copy in use is
#                                      saved to ~/vermilion/backup/VermilionAccel-previous.kext first). Takes effect at the next boot.
# sudo bash install-accel.sh undo   -> put the saved copy back.
set -u
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
V=$UH/vermilion; D=/Library/Extensions/VermilionAccel.kext; B=$V/backup/VermilionAccel-previous.kext
put() { rm -rf "$D" && cp -R "$1" "$D" && chown -R root:wheel "$D" && chmod -R go-w "$D" && touch /Library/Extensions; }
if [ "${1:-}" = undo ]; then
  [ -d "$B" ] || { echo "no saved copy at $B"; exit 1; }
  put "$B" && echo "previous VermilionAccel.kext is back in /Library/Extensions. Reboot to use it."; exit $?
fi
N=$V/build/VermilionAccel.kext
[ -f "$N/Contents/MacOS/VermilionAccel" ] || { echo "no build at $N"; exit 1; }
codesign -v "$N" 2>/dev/null || { echo "the build's signature does not verify: nothing changed"; exit 1; }
if [ -d "$D" ]; then rm -rf "$B"; cp -R "$D" "$B" && chown -R "$XU" "$B" || { echo "backup failed: nothing changed"; exit 1; }; echo "saved the current one to $B"; fi
put "$N" || { echo "copy failed"; exit 1; }
echo "installed. It loads at the next boot (the boot daemon loads it). Undo: sudo bash $V/stage/install-accel.sh undo"
