
#!/usr/bin/env bash

# =========================================================
# AnyKernel3 - MIKU Custom Kernel
# Samsung Galaxy A14 5G
# SM-A146P / SM-A146U
#Device codename: a14xm
# GKI 2.0 | Android 15 | Kernel 6.6.127
# Based on AnyKernel3 by osm0sis @ XDA Developers
# =========================================================

### AnyKernel3 properties
properties() {
cat <<'PROPS'
kernel.string=MIKU Custom GKI-2.0 Kernel - Galaxy A14 5G
do.devicecheck=0
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
do.check_boot_version=0
device.name1=a14xm
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
PROPS
}

### Installation configuration
BLOCK=boot
IS_SLOT_DEVICE=auto
RAMDISK_COMPRESSION=auto
PATCH_VBMETA_FLAG=auto

### Load AnyKernel3 core
. tools/ak3-core.sh

# =========================================================
# INSTALLER HEADER
# =========================================================

ui_print ""
ui_print "================================"
ui_print "          MIKU KERNEL"
ui_print "================================"
ui_print ""
ui_print " Device : Samsung Galaxy A14 5G"
ui_print " Codename: a14xm"
ui_print " Platform: GKI 2.0"
ui_print " Kernel  : 6.6.127"
ui_print ""
ui_print "================================"
ui_print ""

# =========================================================
# INSTALLATION
# =========================================================

ui_print "[1/3] Preparing boot image..."
split_boot

ui_print ""
ui_print "[2/3] Installing kernel..."
flash_boot

ui_print ""
ui_print "[3/3] Installation finished."
ui_print ""

# =========================================================
# COMPLETION
# =========================================================

ui_print "================================"
ui_print "       MIKU KERNEL INSTALLED"
ui_print "================================"
ui_print ""
ui_print " Installation completed."
ui_print " Device: SM-A146P/U"
ui_print ""
ui_print " Reboot your device to use"
ui_print " the installed kernel."
ui_print ""
ui_print "================================"

## End of AnyKernel3 installer
