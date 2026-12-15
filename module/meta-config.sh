#!/system/bin/sh
##########################################################################
# 可见性收窄辅助
#
# hybrid_mount 的 disable_umount 是全局开关：开了以后该元模块下所有模块的
# 挂载都会对所有应用可见。这里把它恢复为 false（默认隐藏），只保留本模块
# 的 overlay 后端；FM 的可见性改由 KernelSU 应用配置单独放行。
##########################################################################

META_MODULE_ID=moto_fmplayer_systemizer

# 检测活动的 hybrid_mount，成功时输出其目录
meta_detect() {
  for d in /data/adb/metamodule /data/adb/modules/hybrid_mount; do
    [ -f "$d/module.prop" ] || continue
    id=$(grep -m1 '^id=' "$d/module.prop" 2>/dev/null | cut -d= -f2)
    if [ "$id" = hybrid_mount ] && [ -x "$d/hybrid-mount" ]; then
      echo "$d"
      return 0
    fi
    [ "$d" = /data/adb/metamodule ] && return 1
  done
  return 1
}

# hybrid_mount 的 save-config 要求十六进制编码的 JSON
meta_hex() {
  printf '%s' "$1" | od -An -tx1 | tr -d ' \n'
}

# 恢复全局隐藏，并保留本模块的 overlay 后端
meta_narrow() {
  META_DIR=$(meta_detect) || {
    echo "! 未检测到可配置的 hybrid_mount 元模块"
    return 1
  }
  echo "- 当前元模块: hybrid_mount ($META_DIR)"

  JSON="{\"disable_umount\":false,\"rules\":{\"$META_MODULE_ID\":{\"default_mode\":\"overlay\"}}}"

  RC=0
  OUT=$("$META_DIR/hybrid-mount" save-config --payload "$(meta_hex "$JSON")" 2>&1) || RC=$?
  OUT_COMPACT=$(printf '%s' "$OUT" | tr -d ' \n\r\t')
  case "$RC:$OUT_COMPACT" in
    0:*'"ok":true'*)
      echo "- 已恢复全局隐藏（disable_umount=false），保留本模块 overlay 后端"
      return 0
      ;;
    *)
      echo "! 写入 hybrid_mount 配置失败: $OUT"
      return 1
      ;;
  esac
}

# 作为脚本直接运行时，等于“手动收窄”
case "${0##*/}" in
  meta-config.sh) meta_narrow ;;
esac
