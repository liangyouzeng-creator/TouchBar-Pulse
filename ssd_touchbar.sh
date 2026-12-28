#!/bin/sh
# ============================================================
# 固态硬盘占用（显示在 Touch Bar 内存项左侧）
# ------------------------------------------------------------
# 每 10 秒显示 APFS 容器已用容量，单位为十进制 GB。
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
exec 2>/dev/null

INFO=$(/usr/sbin/diskutil info /)
TOT=$(echo "$INFO" | /usr/bin/sed -n 's/.*Container Total Space:[^(]*(\([0-9]*\) Bytes).*/\1/p')
FRE=$(echo "$INFO" | /usr/bin/sed -n 's/.*Container Free Space:[^(]*(\([0-9]*\) Bytes).*/\1/p')

[ -z "$TOT" ] && { printf "SSD --"; exit 0; }
[ -z "$FRE" ] && { printf "SSD --"; exit 0; }

/usr/bin/awk -v t="$TOT" -v f="$FRE" 'BEGIN{
  u = t - f
  printf "SSD %dG %d%%", u/1000000000, u/t*100
}'
exit 0
