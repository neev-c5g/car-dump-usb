#!/system/bin/sh
# Copies the stock software of this head unit to CAR_DUMP on this USB stick, to try the theme for this type of car in an
# emulator. Changes nothing on the car. Only what is named here is read: the system (the navigation app is in it), boot
# and dtb partitions, the navigation's programs and screens on the map disk, three program files of the navigation in its
# own folder, and the type and version of the car. Nothing else of /data is opened, and the partitions that hold what
# belongs to the driver (oem_data, log, settings, secure, misc and the like) are never opened. mksh and toolbox only.
export PATH=${NEEV_TEST_PATH:-/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin:/data/nemesis/bin}
R=${NEEV_TEST_ROOT:-}
U=${0%/*}; [ "$U" != "$0" ] && [ -d "$U" ] || U=/storage/usb0
O=$U/CAR_DUMP; MB=${NEEV_TEST_MB:-1048576}; PIECE=256
say() { am broadcast -a com.hkmc.intent.action.TOAST -e com.hkmc.intent.extra.TOAST_MESSAGE "$1" --ez com.hkmc.intent.extra.TOAST_POPUPSHOWING true >/dev/null 2>&1; }
log() { echo "$1" >> "$O/log.txt"; }
fail() { say "$1"; nemesis ui error "$1" >/dev/null 2>&1; log "FAILED $1"; sync; exit 1; }

# one car, one folder: another car's dump on the same stick stays
P=$(getprop ro.build.product)
if [ -d "$O" ] && [ "$(cat "$O/car.txt" 2>/dev/null)" != "$P" ]; then n=1; while [ -e "$O-$n" ]; do n=$((n + 1)); done; mv "$O" "$O-$n"; fi
V=$(getprop ro.build.version.incremental)
if [ -f "$O/DONE.txt" ] && [ "$(cat "$O/DONE.txt")" = "done $V" ]; then say '이 차의 복사는 이미 끝났습니다. USB를 빼고 CAR_DUMP 폴더를 압축해서 보내 주세요'; exit 0; fi
for d in part engine navi navi2; do [ ! -d "$O/$d" ] || rm -r "$O/$d"; done 2>/dev/null      # what a copy that was cut off left in our own folder
mkdir -p "$O/part" 2>/dev/null
rm -f "$O/DONE.txt" 2>/dev/null
{ echo "$P" > "$O/car.txt" && echo "dump 1" > "$O/log.txt"; } 2>/dev/null || { say 'USB에 쓸 수 없습니다. 다른 USB로 해 주세요'; exit 1; }
# room for all of it, or nothing is begun. toolbox: "/storage/usb0  14.9G  1.2G  13.7G  32768"
room=; n=0; for w in $(df "$U" 2>/dev/null); do case "$w" in *[0-9][GMK]) n=$((n + 1)); [ $n = 3 ] && room=$w ;; esac; done
case "$room" in *[MK]) short=1 ;; *G) g=${room%%.*}; g=${g%G}; short=0; [ "$g" -ge 4 ] || short=1 ;; *) short=0 ;; esac
[ $short = 0 ] || fail "USB에 빈 공간이 ${room%?}${room##*[0-9]}B뿐입니다. 4GB 이상 비워서 다시 꽂아 주세요"
BY=; for d in $R/dev/block/platform/*/by-name; do [ -e "$d/system" ] && BY=$d; done
SYS=$BY/system      # or what /system is mounted from, on a unit that names its partitions differently
[ -n "$BY" ] || { SYS=; while read -r a b c; do case "$b:$a" in /system:/*) SYS=$R$a; break ;; esac; done < "$R/proc/mounts"; } 2>/dev/null
[ -n "$SYS" ] && [ -e "$SYS" ] || fail '시스템 파티션을 찾지 못했습니다'
say '차종 자료 복사를 시작합니다. 10분쯤 걸립니다. USB를 빼지 마세요'

# ---- 1. type and version. Names of properties are chosen here; a value that could name a person, a phone or this one car is left out
H='[0-9A-Fa-f][0-9A-Fa-f]'; N='[0-9]'
own() {   # an address, a long number, a mail address, a name in other letters
  case "$1" in *@*|*[!\ -~]*|*$H:$H:$H:$H:$H:$H*|*$N$N$N$N$N$N$N$N$N*|*$N$N$N-$N$N$N$N-$N$N$N$N*|$H$H$H$H$H$H) return 0 ;; esac
  case "$1" in *[!0-9A-Za-z]*) return 1 ;; ?????????????????) return 0 ;; esac      # 17 letters and digits: a chassis number
  return 1
}
getprop 2>/dev/null | while IFS= read -r l; do
  case "$l" in "["*"]: ["*"]") ;; *) continue ;; esac
  k=${l%%"]: ["*}; k=${k#?}; v=${l#*"]: ["}; v=${v%?}
  case "$k" in
    *[Ss]erial*|*addr*|*mac*|*ssid*|*host*|*imei*|*imsi*|*iccid*|*msisdn*|*phone*|*passw*|*psk*|*token*|*key*|*[Vv][Ii][Nn]|*[Vv][Ii][Nn].*|*deviceid*|*[Uu]ser*|*account*|*bt.*|*[Nn]ame*[Dd]river*) [ "$k" = ro.build.user ] || [ "$k" = ro.product.name ] || continue ;;
    ro.build.*|ro.product.*|ro.device.*|ro.board.*|ro.hardware*|ro.config.*|ro.sf.*|ro.opengles.*|ro.hkmc.*|ro.mobis.*|ro.onebin*|persist.sys.country|persist.sys.language|persist.sys.dalvik*|persist.sys.climate.*|persist.sys.hvactype|persist.sys.onebin|persist.sys.amptype|persist.sys.seat*|persist.sys.showS[We]*|persist.sys.sports|persist.sys.usm*|persist.sys.launcher.version|persist.sys.setting.cluster|dalvik.vm.*|ro.vehicle*|ro.oem.*|ro.variant*) ;;
    *) continue ;;
  esac
  own "$v" && continue
  echo "$l"
done > "$O/properties.txt"
for w in $(cat "$R/proc/cmdline" 2>/dev/null); do case "$w" in vehicle_info=*|androidboot.hardware=*|androidboot.mode=*|*splash*|*lcd*|*display*) own "${w#*=}" || echo "$w" ;; esac; done > "$O/cmdline.txt"
cat "$R/proc/version" > "$O/kernel.txt" 2>/dev/null
nemesis version > "$O/nemesis.txt" 2>&1
log "type written"

# ---- 2. the navigation: its whole program folder (BIN), its skins and its engine. No places, no routes, not the map itself
L="BIN/Config/PRM6/KOR/MD_Config.bin BIN/Config/PRM6/KOR/MD_Config_ParkingLot.bin DATA/NATION/KOR/SKIN/VIT_KOR_3D_MODEL_SYM.hafmma DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_IMAGE.bin DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_SIMPLENIGHT.skn DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_SIMPLEWHITE.skn DATA/NATION/KOR/SKIN/VIT_KOR_EXTSYMBOL_ALL.hafmma DATA/NATION/KOR/SKIN/VIT_KOR_THEME_PK_BLACK.skn DATA/NATION/KOR/SKIN/VIT_KOR_THEME_PK_WHITE.skn DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_BLACK.skn DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_SIMPLEBROWN.skn DATA/NATION/KOR/SKIN/VIT_KOR_CE_THEME_SMARTBROWN.skn DATA/NATION/KOR/SKIN/VIT_KOR_3D_MODEL_SYM_CCIC.hafmma DATA/NATION/KOR/SKIN/VIT_KOR_THEME_PK_IMAGE.bin DATA/NATION/KOR/VIT_KOR_IMAGE_SYMBOL_48_48.hafmma"
one() { mkdir -p "$O/$t/${1%/*}"; cp "$M/$1" "$O/$t/$1" 2>/dev/null || { rm -f "$O/$t/$1"; fail 'USB 공간이 모자랍니다. 8GB 이상 빈 USB로 해 주세요'; }; }
walk() { for f in "$M/$1"/*; do if [ -d "$f" ]; then walk "$1/${f##*/}"; elif [ -f "$f" ]; then one "$1/${f##*/}"; fi; done; }
for t in navi navi2; do      # the car has two map disks and uses one of them
  M=$R/storage/$t/navi; [ -d "$M/BIN" ] || { log "no $t"; continue; }
  walk BIN
  for f in $L; do case "$f" in BIN/*) continue ;; esac; if [ -f "$M/$f" ]; then one "$f"; else log "none $t/$f"; fi; done
done
mkdir -p "$O/engine"
for f in libExSLNavi.so libExSLAndroidJNI.so libgnustl_shared.so; do
  cp "$R/data/data/com.mnsoft.navi/BIN/$f" "$O/engine/$f" 2>/dev/null || { rm -f "$O/engine/$f"; log "no engine $f"; }
done
sync; log "navigation written"
say '1/2 완료. 시스템을 복사합니다. USB를 빼지 마세요'

# ---- 3. the stock software itself, in pieces (FAT32 takes no big file)
for p in boot dtb; do dd if=$BY/$p of="$O/part/$p.img" bs=$MB 2>/dev/null || log "no $p"; done
exec 3< "$SYS" || fail '시스템을 읽지 못했습니다'      # read on from where the last piece ended: no jump past 2 GB
i=0
while [ $i -lt 32 ]; do
  f=$O/part/system.img.$((i / 10))$((i % 10))
  dd of="$f" bs=$MB count=$PIECE <&3 2>/dev/null || { rm -f "$f"; fail '끝내지 못했습니다. 8GB 이상 빈 USB로 다시 해 주세요'; }
  [ -s "$f" ] || { rm -f "$f"; break; }
  i=$((i + 1)); case $i in 2|4|6) say "시스템 복사 중 $((i * PIECE))MB. USB를 빼지 마세요" ;; esac
done
[ $i -gt 0 ] || fail '시스템을 읽지 못했습니다'
sync
( cd "$O/part" && md5 * ) > "$O/md5.txt" 2>/dev/null
log "system $i pieces"; ls -l "$O/part" "$O/engine" >> "$O/log.txt" 2>&1
echo "done $V" > "$O/DONE.txt"; sync
say '모두 끝났습니다. USB를 빼고 CAR_DUMP 폴더를 압축해서 보내 주세요'
exit 0
