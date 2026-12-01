#!/system/bin/sh
##########################################################################
# 开机后只执行一次：把系统分区里的 APK 以“系统应用更新”的方式安装到
# /data/app，并且只装给主用户（user 0）。
#
# 原因：本机 KernelSU 的 kernel_umount + magic_mount_rs 会把模块挂载从
# 普通应用进程的命名空间里卸载，系统里的 APK 只有 system_server 能读到，
# 应用自己 open 自己的 APK 会 ENOENT，一启动就崩。
# 系统分区里的副本负责“priv-app 身份 + 特权权限”，/data 里的这份负责“可读的代码”。
##########################################################################

MODDIR=${0%/*}
PKG=com.motorola.fmplayer
LOG=/data/local/tmp/moto_fmplayer_diag.txt
MARKER="$MODDIR/.data_update_done"
APK=$(find "$MODDIR" -type f -name 'FMPlayer.apk' 2>/dev/null | head -n1)

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 120 ]; do
  sleep 2
  i=$((i+1))
done
sleep 8

install_update() {
  [ -z "$APK" ] && { echo "[错误] 模块里找不到 FMPlayer.apk"; return 1; }
  echo "[安装] pm install -r -d --user 0（只装主用户）"
  for t in 1 2 3; do
    OUT=$(pm install -r -d --user 0 "$APK" 2>&1 | tail -n 2)
    echo "  尝试$t: $OUT"
    case "$OUT" in
      *Success*) return 0 ;;
    esac
    sleep 8
  done
  return 1
}

restrict_to_owner() {
  # 只保留主用户：系统应用在开机时会被装进所有用户/分身，这里逐个收回来
  for u in $(pm list users 2>/dev/null | tr '}' '\n' | grep -o 'UserInfo{[0-9]*' | grep -o '[0-9]*'); do
    [ "$u" = "0" ] && continue
    pm uninstall --user "$u" "$PKG" >/dev/null 2>&1
  done
}

grant_runtime() {
  for p in POST_NOTIFICATIONS READ_PHONE_STATE READ_MEDIA_AUDIO; do
    pm grant --user 0 "$PKG" "android.permission.$p" 2>/dev/null
  done
}

{
  echo "===== $(date) ====="
  echo "[模块 apk] $APK"
  echo "[当前代码位置] $(pm path "$PKG" 2>/dev/null | head -n1)"

  if [ -f "$MARKER" ]; then
    echo "[跳过] 本模块已经装过一次（需要重装请用模块的“动作”按钮）"
  else
    if install_update; then
      touch "$MARKER"
      echo "[新位置] $(pm path "$PKG" 2>/dev/null | head -n1)"
    fi
  fi

  grant_runtime
  restrict_to_owner

  echo
  echo "[特权权限]"
  dumpsys package "$PKG" 2>/dev/null | grep -E "codePath=|flags=\\[|CAPTURE_AUDIO_OUTPUT: |USEFMRADIO: " | head -5

  echo
  echo "[FM 服务层]"
  pm path com.motorola.android.fmradio 2>/dev/null

  echo
  echo "[系统特性]"
  pm list features 2>/dev/null | grep -i fm

  echo
  echo "[共享库 / 设备节点]"
  ls -l /system/framework/com.motorola.motosignature.jar 2>/dev/null
  ls -l /dev/radio* /dev/fm* 2>/dev/null

  echo
  echo "[SELinux 拒绝]"
  dmesg 2>/dev/null | grep -i "avc:.*denied" | grep -iE "fm|radio" | tail -n 10
  echo
} >> "$LOG" 2>&1

if [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 400 ]; then
  tail -n 300 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi