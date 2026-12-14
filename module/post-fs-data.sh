#!/system/bin/sh
##########################################################################
# 开机阶段（hybrid_mount metamount 之前）补写一次挂载配置。
#
# 场景：先装了本模块，之后才安装 hybrid_mount。KernelSU 会先执行常规模块的
# post-fs-data.sh，再执行元模块的 metamount.sh，所以这里写入的配置能在本次
# 开机生效。配置版本没变时不重复写。
##########################################################################

MODDIR=${0%/*}
MARKER="$MODDIR/.metamodule_configured"

. "$MODDIR/meta-config.sh"

meta_detect >/dev/null || exit 0

[ -f "$MARKER" ] && [ "$(cat "$MARKER" 2>/dev/null)" = "$META_CONFIG_VER" ] && exit 0

if meta_apply; then
  echo "$META_CONFIG_VER" > "$MARKER"
fi
