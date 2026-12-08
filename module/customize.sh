#!/system/bin/sh
##########################################################################
# KernelSU / APatch 安装脚本（元模块兼容版）
#
# 本模块只提供 /system 内容，挂载完全交给元模块：
#   - magic_mount_rs / hybrid_mount
# 不再直接 bind mount 单个文件，也不再往 /data/app 安装一份 APK。
##########################################################################

APP_PKG=com.motorola.fmplayer
FMSVC_PKG=com.motorola.android.fmradio
FM_FEATURE=com.motorola.software.fmradioservice

VER=$(grep '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2)
ui_print "- Moto FM Radio 系统化模块（元模块版）${VER:-v2.0.0}"

# ---------- 文件权限 ----------
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/customize.sh" 0 0 0755
  set_perm "$MODPATH/meta-config.sh" 0 0 0755
  set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
  set_perm "$MODPATH/action.sh" 0 0 0755
fi
# 兜底：部分环境没有 set_perm*，或 zip 在 Windows 上打包丢了权限位
chmod 0755 "$MODPATH"/*.sh 2>/dev/null
chmod -R a+rX "$MODPATH" 2>/dev/null

# ---------- 设备依赖检查 ----------
APP_PATH=$(pm path $APP_PKG 2>/dev/null | head -n 1 | cut -d: -f2)
SVC_PATH=$(pm path $FMSVC_PKG 2>/dev/null | head -n 1 | cut -d: -f2)

ui_print " "
ui_print "--- 设备依赖检查 ---"

case "$APP_PATH" in
  /data/app/*)
    # 旧版模块会把 APK 安装到 /data/app 作为“系统应用更新”，现在改由元模块挂载。
    # 若那是系统应用的更新包，移除后会自动回退到模块提供的系统副本。
    if dumpsys package "$APP_PKG" 2>/dev/null | grep -q 'UPDATED_SYSTEM_APP'; then
      ui_print "- 检测到旧版模块留下的 /data/app 更新包，正在移除（回退到系统副本）"
      pm uninstall "$APP_PKG" >/dev/null 2>&1
    else
      ui_print "! /data/app 中存在 $APP_PKG，可能遮蔽系统副本，请自行确认"
    fi
    ;;
  "")
    ui_print "- 系统内没有 $APP_PKG（正常，由模块提供）"
    ;;
  *)
    ui_print "- 系统分区已有同名应用: $APP_PATH（模块会合并覆盖）"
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

# ---------- 元模块挂载配置 ----------
ui_print " "
ui_print "--- 元模块挂载 ---"
. "$MODPATH/meta-config.sh"
META_LOG=$(meta_apply 2>&1)
META_RC=$?
if [ "$META_RC" -eq 0 ]; then
  META_INFO=$(meta_detect)
  echo "${META_INFO%%|*}:$META_CONFIG_VER" > "$MODPATH/.metamodule_configured"
  ui_print "- 已写入元模块挂载配置（${META_INFO%%|*}）"
else
  ui_print "$META_LOG"
  ui_print "! 当前没有可配置的元模块；安装/切换元模块后重启会自动重试"
fi

ui_print " "
ui_print "- 内容位于 /system/priv-app 与 /system/etc，由元模块统一挂载"
ui_print "- 安装完成后重启生效"
