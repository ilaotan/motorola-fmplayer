#!/system/bin/sh
##########################################################################
# 元模块挂载策略
#
# 本模块只提供 system/ 内容，挂载交给 hybrid_mount：
#   https://github.com/Hybrid-Mount/meta-hybrid_mount
#
# KernelSU 默认会对普通应用“卸载模块挂载”（kernel_umount），而 FM 播放器
# 必须能 open 自己的 APK，否则一启动就 ENOENT。hybrid_mount 只有全局
# 可见性开关，没有按模块粒度的可见性：disable_umount = true。
# 这里负责把开关写对；不直接 bind mount，也不往 /data/app 安装副本。
##########################################################################

META_MODULE_ID=moto_fmplayer_systemizer
# 配置版本：本模块升级需要改写元模块配置时递增，post-fs-data 会据此重新写入
META_CONFIG_VER=2

# 检测活动的 hybrid_mount，成功时输出其目录
meta_detect() {
  for d in /data/adb/metamodule /data/adb/modules/hybrid_mount; do
    [ -f "$d/module.prop" ] || continue
    id=$(grep -m1 '^id=' "$d/module.prop" 2>/dev/null | cut -d= -f2)
    if [ "$id" = hybrid_mount ] && [ -x "$d/hybrid-mount" ]; then
      echo "$d"
      return 0
    fi
    # /data/adb/metamodule 指向了别的元模块：不再回退猜测，避免给未启用的 hybrid 写配置
    [ "$d" = /data/adb/metamodule ] && return 1
  done
  return 1
}

# hybrid_mount 的 save-config 要求十六进制编码的 JSON
meta_hex() {
  printf '%s' "$1" | od -An -tx1 | tr -d ' \n'
}

# 写入挂载配置，成功返回 0
meta_apply() {
  META_DIR=$(meta_detect) || {
    echo "! 未检测到可配置的 hybrid_mount 元模块"
    return 1
  }
  echo "- 当前元模块: hybrid_mount ($META_DIR)"

  # 用 overlay 而不是 magic：magic 是逐文件 bind mount，会在 mountinfo 里留下
  # 非连续的挂载 ID / peer-group，容易被“挂载间隙”类检测命中。
  # disable_umount 让应用能读到挂载，同时避免 KernelSU 卸载造成 ID 空洞。
  JSON="{\"disable_umount\":true,\"rules\":{\"$META_MODULE_ID\":{\"default_mode\":\"overlay\"}}}"

  RC=0
  OUT=$("$META_DIR/hybrid-mount" save-config --payload "$(meta_hex "$JSON")" 2>&1) || RC=$?
  # CLI 成功时输出 {"ok":true}（不同版本可能带空格），失败时非零退出
  OUT_COMPACT=$(printf '%s' "$OUT" | tr -d ' \n\r\t')
  case "$RC:$OUT_COMPACT" in
    0:*'"ok":true'*)
      echo "- 已写入 hybrid_mount 配置: $JSON"
      return 0
      ;;
    *)
      echo "! 写入 hybrid_mount 配置失败: $OUT"
      return 1
      ;;
  esac
}

# 作为脚本直接运行时，等于“手动重新配置”
case "${0##*/}" in
  meta-config.sh) meta_apply ;;
esac
