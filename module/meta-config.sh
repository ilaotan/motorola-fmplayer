#!/system/bin/sh
##########################################################################
# 元模块挂载策略
#
# 本模块只提供 system/ 内容，挂载交给 KernelSU / APatch 的元模块：
#   - magic_mount_rs  https://github.com/Tools-cx-app/meta-magic_mount-rs
#   - hybrid_mount    https://github.com/Hybrid-Mount/meta-hybrid_mount
#
# KernelSU 默认会对普通应用“卸载模块挂载”（kernel_umount），而 FM 播放器
# 必须能 open 自己的 APK，否则一启动就 ENOENT。两个元模块都只提供全局
# 可见性开关，没有按模块粒度的可见性：
#   - magic_mount_rs: umount = false
#   - hybrid_mount:   disable_umount = true
# 这里负责把开关写对；不直接 bind mount，也不往 /data/app 安装副本。
##########################################################################

META_MODULE_ID=moto_fmplayer_systemizer
# 配置版本：本模块升级需要改写元模块配置时递增，post-fs-data 会据此重新写入
META_CONFIG_VER=2

# 检测当前活动的元模块，输出 "元模块ID|目录"
meta_detect() {
  for d in /data/adb/metamodule \
           /data/adb/modules/hybrid_mount \
           /data/adb/modules/magic_mount_rs; do
    [ -f "$d/module.prop" ] || continue
    id=$(grep -m1 '^id=' "$d/module.prop" 2>/dev/null | cut -d= -f2)
    case "$id" in
      hybrid_mount)
        [ -x "$d/hybrid-mount" ] && { echo "hybrid_mount|$d"; return 0; } ;;
      magic_mount_rs)
        [ -x "$d/meta-mm" ] && { echo "magic_mount_rs|$d"; return 0; } ;;
    esac
  done
  return 1
}

# 元模块的 save-config 都要求十六进制编码的 JSON
meta_hex() {
  printf '%s' "$1" | od -An -tx1 | tr -d ' \n'
}

# 写入挂载配置，成功返回 0
meta_apply() {
  META_INFO=$(meta_detect) || {
    echo "! 未检测到可配置的元模块（magic_mount_rs / hybrid_mount）"
    return 1
  }
  META_ID=${META_INFO%%|*}
  META_DIR=${META_INFO##*|}
  echo "- 当前元模块: $META_ID ($META_DIR)"

  case "$META_ID" in
    hybrid_mount)
      BIN="$META_DIR/hybrid-mount"
      # 用 overlay 而不是 magic：magic 是逐文件 bind mount，会在 mountinfo 里留下
      # 非连续的挂载 ID / peer-group，容易被“挂载间隙”类检测命中。
      # disable_umount 让应用能读到挂载，同时避免 KernelSU 卸载造成 ID 空洞。
      JSON="{\"disable_umount\":true,\"rules\":{\"$META_MODULE_ID\":{\"default_mode\":\"overlay\"}}}"
      ;;
    magic_mount_rs)
      BIN="$META_DIR/meta-mm"
      JSON='{"umount":false}'
      ;;
  esac

  [ -x "$BIN" ] || {
    echo "! 找不到元模块命令: $BIN"
    return 1
  }

  OUT=$("$BIN" save-config --payload "$(meta_hex "$JSON")" 2>&1)
  case "$OUT" in
    *'"ok":true'*)
      echo "- 已写入元模块挂载配置: $JSON"
      return 0
      ;;
    *)
      echo "! 写入元模块配置失败: $OUT"
      return 1
      ;;
  esac
}

# 作为脚本直接运行时，等于“手动重新配置”
case "${0##*/}" in
  meta-config.sh) meta_apply ;;
esac
