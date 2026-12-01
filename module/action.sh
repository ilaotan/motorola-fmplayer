#!/system/bin/sh
# 模块“动作”按钮：手动重装一次 /data 里的系统应用更新（只装主用户）

MODDIR=${0%/*}
PKG=com.motorola.fmplayer
MARKER="$MODDIR/.data_update_done"
APK=$(find "$MODDIR" -type f -name 'FMPlayer.apk' 2>/dev/null | head -n1)

[ -z "$APK" ] && { echo "找不到 FMPlayer.apk"; exit 1; }

echo "安装到 /data/app（仅 user 0）..."
OUT=$(pm install -r -d --user 0 "$APK" 2>&1 | tail -n 2)
echo "$OUT"
case "$OUT" in
  *Success*)
    touch "$MARKER"
    for p in POST_NOTIFICATIONS READ_PHONE_STATE READ_MEDIA_AUDIO; do
      pm grant --user 0 "$PKG" "android.permission.$p" 2>/dev/null
    done
    for u in $(pm list users 2>/dev/null | tr '}' '\n' | grep -o 'UserInfo{[0-9]*' | grep -o '[0-9]*'); do
      [ "$u" = "0" ] && continue
      pm uninstall --user "$u" "$PKG" >/dev/null 2>&1
    done
    echo "完成: $(pm path "$PKG" | head -n1)"
    ;;
  *)
    echo "安装失败"
    exit 1
    ;;
esac