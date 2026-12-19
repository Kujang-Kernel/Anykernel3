### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=Kujang kernel by @Kujang_Project
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=sweet
device.name2=sweetin
supported.versions=11 - 17
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables
BLOCK=/dev/block/bootdevice/by-name/boot;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

choose_90hz() {
  local ge line pid wd key fifo;
  if [ "$BOOTMODE" = true ]; then
    ui_print "! App install: the 90Hz menu is only available in recovery";
    ui_print "! Using the stock DTBO";
    return 1;
  fi;
  if [ ! -f "$AKHOME/dtbo-90hz.img" ]; then
    ui_print "! dtbo-90hz.img is missing from this ZIP";
    ui_print "! Using the stock DTBO";
    return 1;
  fi;
  ge="";
  for ge in /sbin/getevent /system/bin/getevent /system/xbin/getevent /vendor/bin/getevent "$(command -v getevent 2>/dev/null)"; do
    [ -x "$ge" ] && break;
  done;
  if [ ! -x "$ge" ]; then
    ui_print "! getevent is not available in this recovery";
    ui_print "! Cannot read the volume keys, using the stock DTBO";
    return 1;
  fi;
  ui_print " ";
  ui_print "Volume Up   = 90Hz";
  ui_print "Volume Down = stock";
  ui_print "Press a volume key now (10s timeout)...";
  ui_print " ";
  fifo="$AKHOME/.ak3-key.$$";
  rm -f "$fifo";
  if ! "$BIN/busybox" mkfifo "$fifo" 2>/dev/null; then
    ui_print "! Cannot create the input pipe, using the stock DTBO";
    return 1;
  fi;
  # Read the event stream line by line so a key press is handled at once
  # instead of waiting for getevent to hit the timeout.
  "$ge" >"$fifo" 2>/dev/null &
  pid=$!;
  ( "$BIN/busybox" sleep 10; kill "$pid" 2>/dev/null ) &
  wd=$!;
  key="";
  while IFS= read -r line; do
    case "$line" in
      *VOLUMEUP*|*"0001 0073 "*) key=up; break;;
      *VOLUMEDOWN*|*"0001 0072 "*) key=down; break;;
    esac;
  done <"$fifo";
  kill "$pid" "$wd" 2>/dev/null;
  wait "$pid" 2>/dev/null;
  rm -f "$fifo";
  [ "$key" = "up" ];
}

choose_zram() {
  local ge line pid wd fifo key last mem_kb mem_gb auto idx size;
  if [ "$BOOTMODE" = true ]; then
    ui_print "! App install: zram menu only in recovery, using auto";
    mem_kb=$(grep -m1 MemTotal /proc/meminfo | awk '{print $2}');
    [ -z "$mem_kb" ] && mem_kb=8388608;
    mem_gb=$(( (mem_kb + 1048575) / 1048576 ));
    auto=$(( mem_gb / 2 ));
    [ "$auto" -lt 1 ] && auto=1;
    patch_cmdline "zram.override" "zram.override=$auto";
    ui_print "- zram auto: $auto GB";
    return 0;
  fi;
  mem_kb=$(grep -m1 MemTotal /proc/meminfo | awk '{print $2}');
  [ -z "$mem_kb" ] && mem_kb=8388608;
  mem_gb=$(( (mem_kb + 1048575) / 1048576 ));
  auto=$(( mem_gb / 2 ));
  [ "$auto" -lt 1 ] && auto=1;
  idx=0;
  ui_print " ";
  ui_print "Zram size (auto = RAM/2 = $auto GB):";
  ui_print "  no key / timeout = auto ($auto GB)";
  ui_print "  Vol Up  x1 = 4 GB, x2 = 6 GB";
  ui_print "  Vol Down    = back toward auto";
  ui_print " ";
  ge="";
  for ge in /sbin/getevent /system/bin/getevent /system/xbin/getevent /vendor/bin/getevent "$(command -v getevent 2>/dev/null)"; do
    [ -x "$ge" ] && break;
  done;
  if [ ! -x "$ge" ]; then
    ui_print "! getevent unavailable, using auto ($auto GB)";
    patch_cmdline "zram.override" "zram.override=$auto";
    return 0;
  fi;
  fifo="$AKHOME/.ak3-zram-key.$";
  rm -f "$fifo";
  if ! "$BIN/busybox" mkfifo "$fifo" 2>/dev/null; then
    ui_print "! pipe failed, using auto ($auto GB)";
    patch_cmdline "zram.override" "zram.override=$auto";
    return 0;
  fi;
  "$ge" >"$fifo" 2>/dev/null &
  pid=$!;
  ( "$BIN/busybox" sleep 30; kill "$pid" 2>/dev/null ) &
  wd=$!;
  key="";
  last="";
  while true; do
    if ! read -r -t 4 line <"$fifo"; then break; fi;
    v=${line##* };
    case "$line" in
      *VOLUMEUP*|*" 0001 0073 "*)
        if [ "$v" = "00000001" ] && [ "$last" != "up" ]; then key=up; last=up; fi;
        [ "$v" = "00000000" ] && last="";
        ;;
      *VOLUMEDOWN*|*" 0001 0072 "*)
        if [ "$v" = "00000001" ] && [ "$last" != "down" ]; then key=down; last=down; fi;
        [ "$v" = "00000000" ] && last="";
        ;;
    esac;
    [ -z "$key" ] && continue;
    if [ "$key" = "up" ]; then
      idx=$(( idx + 1 ));
      [ "$idx" -gt 2 ] && idx=2;
    else
      idx=$(( idx - 1 ));
      [ "$idx" -lt 0 ] && idx=0;
    fi;
    case "$idx" in
      0) ui_print "- zram: auto ($auto GB)";;
      1) ui_print "- zram: 4 GB";;
      2) ui_print "- zram: 6 GB";;
    esac;
    key="";
  done;
  kill "$pid" "$wd" 2>/dev/null;
  wait "$pid" 2>/dev/null;
  rm -f "$fifo";
  case "$idx" in
    0) size=$auto;;
    1) size=4;;
    2) size=6;;
  esac;
  patch_cmdline "zram.override" "zram.override=$size";
  ui_print "- zram selected: $size GB";
}
# boot install
dump_boot;
cd $AKHOME;

if choose_90hz; then
  mv -f dtbo-90hz.img dtbo.img;
  ui_print "- 90Hz DTBO selected";
else
  rm -f dtbo-90hz.img;
  ui_print "- Stock DTBO selected";
fi;

choose_zram;

write_boot;
## end boot install
