#!/system/bin/sh
##########################################################################
# KernelSU / APatch 安装脚本（hybrid_mount · APK 覆盖 + 权限补全）
#
# - APK 覆盖到 /system/priv-app，XML 补 priv-app 白名单/特性/默认权限
# - 不做任何 mount / bind；只把全局 disable_umount 恢复为 false
# - FM 跑在 /data/app 更新包时不需要额外放行；直接跑 /system/priv-app 时才需要
##########################################################################

APP_PKG=com.motorola.fmplayer
FMSVC_PKG=com.motorola.android.fmradio
FM_FEATURE=com.motorola.software.fmradioservice

# 由安装器 source，不要用 exit
if [ "$KSU" != true ] && [ "$APATCH" != true ]; then
  abort "! 请使用 KernelSU / APatch 管理器安装"
fi
[ "$BOOTMODE" = true ] || abort "! 不支持 Recovery 安装"

VER=$(grep '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2)
ui_print "- Moto FM Radio 系统化（hybrid_mount · APK 覆盖）${VER:-v3.4.3}"

# ---------- 活动元模块检查 ----------
META_OK=0
case "${KSU_METAMODULE:-}" in
  hybrid_mount|meta-hybrid_mount) META_OK=1 ;;
esac
[ "${HYBRID_MOUNT:-}" = true ] && META_OK=1 || :
if [ "$META_OK" -eq 0 ] && [ -f /data/adb/metamodule/module.prop ]; then
  META_ID=$(grep -m1 '^id=' /data/adb/metamodule/module.prop 2>/dev/null | cut -d= -f2)
  [ "$META_ID" = hybrid_mount ] && META_OK=1 || :
fi
if [ "$META_OK" -eq 0 ]; then
  abort "! 未检测到活动的 hybrid_mount，请先安装并启用 meta-hybrid_mount 并重启"
fi
ui_print "- 活动元模块: hybrid_mount"

# ---------- 内容检查 ----------
[ -f "$MODPATH/system/priv-app/FMPlayer/FMPlayer.apk" ] || abort "! 模块内缺少 FMPlayer.apk"

# ---------- 设备依赖检查 ----------
APP_PATH=$(pm path $APP_PKG 2>/dev/null | head -n 1 | cut -d: -f2)
SVC_PATH=$(pm path $FMSVC_PKG 2>/dev/null | head -n 1 | cut -d: -f2)

ui_print " "
ui_print "--- 设备依赖检查 ---"

case "$APP_PATH" in
  /data/app/*)
    ui_print "- 检测到 /data/app 版本: $APP_PATH"
    ui_print "- 模块不会卸载它，它可作为系统应用的更新包"
    if dumpsys package "$APP_PKG" 2>/dev/null | grep -q 'UPDATED_SYSTEM_APP'; then
      ui_print "- 已登记为系统应用更新，priv-app 权限会继承"
    else
      ui_print "- 尚未登记为系统应用更新；重启后如权限异常，重新安装一次同签名 APK"
    fi
    ;;
  /system/priv-app/*)
    ui_print "- 系统已有 priv-app 版: $APP_PATH"
    ui_print "- 模块会以同包名覆盖为自带版本"
    ;;
  /system/app/*|/system_ext/app/*|/product/app/*|/vendor/app/*|/odm/app/*)
    ui_print "! 系统里已有非 priv-app 副本: $APP_PATH"
    ui_print "! 可能出现同名包冲突；若无法生效，需要先从 ROM 移除该副本"
    ;;
  "")
    ui_print "- 未安装 $APP_PKG（正常，由模块提供）"
    ;;
  *)
    ui_print "- 已安装: $APP_PATH"
    ;;
esac

if [ -n "$SVC_PATH" ]; then
  ui_print "- FM 硬件服务层存在: $SVC_PATH"
else
  ui_print "! 没有找到 $FMSVC_PKG (FMRadioService)"
  ui_print "! 播放器会提示服务不可用，需要先从同系列 Moto 固件补齐该服务"
fi

if pm list features 2>/dev/null | grep -q "$FM_FEATURE"; then
  ui_print "- 已声明特性 $FM_FEATURE"
else
  ui_print "- 特性 $FM_FEATURE 缺失，模块会补上"
fi

# ---------- 可见性：恢复全局隐藏，FM 单独放行 ----------
ui_print " "
ui_print "--- Hybrid Mount 可见性 ---"
. "$MODPATH/meta-config.sh"
META_HIDDEN=0
if meta_narrow; then
  META_HIDDEN=1
  ui_print "- 已关闭全局 disable_umount，其他模块仍保持隐藏"
else
  ui_print "! 未能恢复全局隐藏，请确认 hybrid_mount 已启用"
fi
ui_print "! 如果 FM 运行在 /data/app 更新包，不需要额外放行"
ui_print "! 如果 pm path 是 /system/priv-app 且启动报 Failed to open APK，"
ui_print "! 再到 KernelSU 应用配置对 com.motorola.fmplayer 关闭 Umount modules"

# ---------- 文件权限与标签 ----------
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/customize.sh" 0 0 0755
  set_perm "$MODPATH/meta-config.sh" 0 0 0755
  set_perm "$MODPATH/action.sh" 0 0 0755
fi
chmod 0755 "$MODPATH"/*.sh 2>/dev/null
chmod -R a+rX "$MODPATH" 2>/dev/null
if command -v chcon >/dev/null 2>&1; then
  chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null || :
fi

ui_print " "
if [ "$META_HIDDEN" -eq 1 ]; then
  ui_print "- 已恢复全局隐藏；/data/app 更新包通常无需额外配置"
else
  ui_print "! 全局 disable_umount 可能仍为 true，请确认 hybrid_mount 后重新刷入"
fi
ui_print "- 安装完成后重启，再按上面的提示检查 FM"
