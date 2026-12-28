#!/usr/bin/env bash

### Samsung Galaxy A14 5G SM-A146P (a14xm), GKI 2.0
properties() { '
kernel.string=SM-A146P GKI 2.0 custom kernel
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
'; }

BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

ui_print "Installing SM-A146P GKI 2.0 kernel"
split_boot
flash_boot
ui_print "Kernel installation completed"
