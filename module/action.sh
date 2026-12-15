#!/system/bin/sh
# “动作”按钮：检查 FM 的安装位置、权限与全局可见性状态
# 用法：KernelSU / APatch 模块列表 → 本模块 → 操作

MODDIR=${0%/*}
VER=$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
APP_PKG=com.motorola.fmplayer
FEATURE=com.motorola.software.fmradioservice
XML=privapp-permissions-com.motorola.fmplayer.xml

echo "Moto FM Radio 系统化 ${VER:-v3.4.3}"
echo

P=$(pm path "$APP_PKG" 2>/dev/null | head -n 1 | cut -d: -f2)
echo "包路径:"
echo "  ${P:-未安装}"
case "$P" in
  /system/priv-app/*) echo "  priv-app: 是" ;;
  /data/app/*)
    echo "  /data/app 更新包"
    if dumpsys package "$APP_PKG" 2>/dev/null | grep -q 'UPDATED_SYSTEM_APP'; then
      echo "  系统应用更新: 是（可继承 priv-app 权限）"
    else
      echo "  系统应用更新: 否"
      echo "  如权限异常，重新安装一次同签名 APK 即可"
    fi
    ;;
  "") ;;
  *) echo "  priv-app: 否（白名单不会授予 signature|privileged 权限）" ;;
esac
echo

echo "特权权限:"
PERMS=$(dumpsys package "$APP_PKG" 2>/dev/null | grep -E "CAPTURE_AUDIO_OUTPUT|USEFMRADIO|MOD_ACCESS_INFO|ACCESS_CHECKIN" | head -n 8)
echo "${PERMS:-  无}"
echo

echo "白名单文件:"
FOUND=0
for base in /system /system_ext /product /vendor /odm; do
  if [ -f "$base/etc/permissions/$XML" ]; then
    echo "  $base/etc/permissions/$XML"
    FOUND=1
  fi
done
[ "$FOUND" -eq 1 ] || echo "  未找到（确认 hybrid_mount 已启用并重启）"
echo

echo "系统特性:"
pm list features 2>/dev/null | grep -i "$FEATURE" || echo "  未声明 $FEATURE"
echo

echo "可见性建议:"
if grep -qsE '^[[:space:]]*disable_umount[[:space:]]*=[[:space:]]*true' /data/adb/hybrid-mount/config.toml; then
  echo "  ! 全局 disable_umount = true（所有模块挂载对所有应用可见）"
  echo "  可在 Hybrid 中关闭，或重新刷入本模块恢复 false"
else
  echo "  全局隐藏（disable_umount = false/未设置）"
fi
echo "  /data/app 更新包：不需要额外放行"
echo "  /system/priv-app 且启动崩溃：KernelSU → 应用配置 → FM → 关闭 Umount modules"
echo "  需要生成 /data/app 更新：pm install -r <模块内 FMPlayer.apk>"
