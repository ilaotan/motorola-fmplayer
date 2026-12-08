#!/system/bin/sh
##########################################################################
# 开机阶段（元模块 metamount 之前）补写一次挂载配置。
#
# 场景：先装了本模块，之后才安装/切换元模块。KernelSU 会先执行常规模块的
# post-fs-data.sh，再执行元模块的 metamount.sh，所以这里写入的配置能在本次
# 开机生效。只有“当前元模块”与记录不同时才写，之后尊重对配置的修改。
##########################################################################

MODDIR=${0%/*}
MARKER="$MODDIR/.metamodule_configured"

. "$MODDIR/meta-config.sh"

META_INFO=$(meta_detect) || exit 0
META_ID=${META_INFO%%|*}
MARKER_VALUE="$META_ID:$META_CONFIG_VER"

[ -f "$MARKER" ] && [ "$(cat "$MARKER" 2>/dev/null)" = "$MARKER_VALUE" ] && exit 0

if meta_apply; then
  echo "$MARKER_VALUE" > "$MARKER"
fi
