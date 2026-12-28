#!/bin/sh
# ============================================================
# 内存占用数字（显示在 Touch Bar 上）
# ------------------------------------------------------------
# 每 3 秒显示活跃、固定及压缩内存的总量，单位为 GiB。
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
exec 2>/dev/null

PS=16384                                       # 页面大小 16KB（M1 芯片）
TOTAL=$(/usr/sbin/sysctl -n hw.memsize)
/usr/bin/vm_stat | /usr/bin/awk -v ps=$PS -v tot=$TOTAL '
/Pages active/                  {a=$NF}       # 活跃内存
/Pages wired/                   {w=$NF}       # 系统占用，不可换出
/Pages occupied by compressor/  {c=$NF}       # 压缩内存
END{
  gsub(/[^0-9]/,"",a); gsub(/[^0-9]/,"",w); gsub(/[^0-9]/,"",c);
  if(tot<=0){printf "RAM --"; exit}
  used=(a+w+c)*ps;
  printf "RAM %.1fG %d%%", used/1073741824, used/tot*100
}'
exit 0
