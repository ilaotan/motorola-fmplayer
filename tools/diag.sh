#!/system/bin/sh
# 手动诊断脚本：adb push 到手机后 su -c "sh /data/local/tmp/diag.sh"
# 一次性打印关键信息，排查“模块刷了但打不开/提示服务不可用”

APP_PKG=com.motorola.fmplayer
SVC_PKG=com.motorola.android.fmradio
FEATURE=com.motorola.software.fmradioservice

echo "======== 1. 播放器安装位置 / priv-app ========"
APP_PATH=$(pm path $APP_PKG 2>/dev/null | head -n 1 | cut -d: -f2)
echo "${APP_PATH:-未安装}"
case "$APP_PATH" in
  */priv-app/*) echo "priv-app: 是" ;;
  /data/app/*)
    echo "priv-app: 否（可能是系统应用的更新包）"
    if dumpsys package $APP_PKG 2>/dev/null | grep -q 'UPDATED_SYSTEM_APP'; then
      echo "UPDATED_SYSTEM_APP: 是（继承 priv-app 权限）"
    else
      echo "UPDATED_SYSTEM_APP: 否（可重新安装一次 APK 生成更新）"
    fi
    ;;
  "") ;;
  *) echo "! priv-app: 否（白名单不会授予 signature|privileged 权限）" ;;
esac
dumpsys package $APP_PKG 2>/dev/null | grep -E "codePath=|versionCode=|flags=\[|enabled=" | head -n 6

echo
echo "======== 2. 特权权限是否真的授予 ========"
dumpsys package $APP_PKG 2>/dev/null | grep -E "CAPTURE_AUDIO_OUTPUT|USEFMRADIO|MOD_ACCESS_INFO|ACCESS_CHECKIN"

echo
echo "======== 3. 运行时权限 ========"
dumpsys package $APP_PKG 2>/dev/null | grep -E "RECORD_AUDIO|READ_PHONE_STATE|POST_NOTIFICATIONS|READ_MEDIA_AUDIO" | head -n 12

echo
echo "======== 4. 元模块（挂载提供者） ========"
if [ -e /data/adb/metamodule ]; then
  echo "活动元模块: $(readlink /data/adb/metamodule 2>/dev/null || echo /data/adb/metamodule)"
  grep -E '^(id|name|version)=' /data/adb/metamodule/module.prop 2>/dev/null
  HM_BIN=/data/adb/metamodule/hybrid-mount
  [ -x "$HM_BIN" ] || HM_BIN=/data/adb/modules/hybrid_mount/hybrid-mount
  if [ -x "$HM_BIN" ]; then
    echo "--- hybrid_mount 配置 ---"
    "$HM_BIN" show-config 2>/dev/null
  fi
else
  echo "没有 /data/adb/metamodule：当前没有元模块，/system 内容不会被挂载"
fi

echo
echo "======== 5. FM 服务层（关键） ========"
pm path $SVC_PKG 2>/dev/null || echo "缺失: $SVC_PKG —— 放播放器也没用，必然会提示服务不可用"
dumpsys package $SVC_PKG 2>/dev/null | grep -E "codePath=|versionCode=|enabled=" | head -n 6

echo
echo "======== 6. 系统特性 ========"
pm list features 2>/dev/null | grep -i fm || echo "没有 fm 相关特性（模块应已补上 $FEATURE）"

echo
echo "======== 7. Moto 共享库 ========"
ls -l /system/framework/motosignature.jar 2>/dev/null || echo "缺少 motosignature.jar：清单里 required=true，会扫描失败"

echo
echo "======== 8. FM 设备节点 ========"
ls -l /dev/radio* /dev/fm* /dev/fmradio* 2>/dev/null || echo "没有 FM 设备节点"

echo
echo "======== 9. 最近的 SELinux 拒绝 ========"
dmesg 2>/dev/null | grep -i "avc:.*denied" | tail -n 10

echo
echo "======== 10. 相关 logcat ========"
logcat -d -t 300 2>/dev/null | grep -iE "fmplayer|fmradio|FMRadioService" | tail -n 30
