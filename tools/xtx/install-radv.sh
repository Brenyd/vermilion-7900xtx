#!/bin/bash
# SPDX-License-Identifier: MIT
# Paths: the user's home (the sudo caller's), ~/vermilion = this checkout, ~/gpu = the boot daemon's directory (docs/INSTALL.md).
XU=${SUDO_USER:-$USER}; UH=$(eval echo "~$XU"); mkdir -p "$UH/vermilion/logs" 2>/dev/null
# sudo bash install-radv.sh        -> put ~/vermilion/build/libvulkan_radeon.dylib (the Vulkan driver the Metal plugin loads)
#                                     into /Library/GPUBundles/nvmtl. The one in use is saved to
#                                     ~/vermilion/backup/libvulkan_radeon-previous.dylib first. Used by apps started
#                                     afterwards; WindowServer picks it up at the next boot.
# sudo bash install-radv.sh undo   -> put the saved one back.
set -u
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
V=$UH/vermilion; D=/Library/GPUBundles/nvmtl/libvulkan_radeon.dylib; B=$V/backup/libvulkan_radeon-previous.dylib
put() {   # a new file renamed into place: processes that have the old one mapped keep it
  cp "$1" "$D.new" && chown root:wheel "$D.new" && chmod 755 "$D.new" && codesign --verify --strict "$D.new" && mv -f "$D.new" "$D"; }
if [ "${1:-}" = undo ]; then
  [ -f "$B" ] || { echo "no saved copy at $B"; exit 1; }
  put "$B" && echo "previous Vulkan driver is back. Reboot to use it everywhere."; exit $?
fi
N=$V/build/libvulkan_radeon.dylib
[ -f "$N" ] || { echo "no build at $N"; exit 1; }
codesign --verify --strict "$N" || { echo "the build's signature does not verify: nothing changed"; exit 1; }
if [ -f "$D" ]; then cp "$D" "$B" && chown "$XU" "$B" || { echo "backup failed: nothing changed"; exit 1; }; echo "saved the current one to $B"; fi
put "$N" || { rm -f "$D.new"; echo "install failed: the old one is still in place"; exit 1; }
echo "installed. Reboot to use it everywhere. Undo: sudo bash $V/stage/install-radv.sh undo"
