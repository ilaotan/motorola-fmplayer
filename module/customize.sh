#!/system/bin/sh
##########################################################################
# KernelSU / Magisk 安装脚本
##########################################################################

VER=$(grep '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2)
ui_print "- Moto FM Radio 系统化模块 ${VER:-v1.2.0}"

APP_PKG=com.motorola.fmplayer
FMSVC_PKG=com.motorola.android.fmradio
FM_FEATURE=com.motorola.software.fmradioservice

APK_NAME=FMPlayer.apk
WHITELIST_XML=privapp-permissions-com.motorola.fmplayer.xml
FEATURE_XML=moto-fmradioservice-feature.xml
DEFAULT_PERM_XML=moto-fmplayer-default-permissions.xml

# ---------- 文件权限 ----------
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/customize.sh" 0 0 0755
  set_perm "$MODPATH/service.sh" 0 0 0755
  set_perm "$MODPATH/action.sh" 0 0 0755
  set_perm "$MODPATH/uninstall.sh" 0 0 0755
fi
# 兜底：有的环境没有 set_perm*（或 zip 是在 Windows 上打的，丢了权限位）
chmod 0755 "$MODPATH/customize.sh" "$MODPATH/service.sh" "$MODPATH/action.sh" "$MODPATH/uninstall.sh" 2>/dev/null
chmod -R a+rX "$MODPATH" 2>/dev/null

# ---------- 环境探测 ----------
APP_PATH="$(pm path $APP_PKG 2>/dev/null | head -n 1 | cut -d: -f2)"
SVC_PATH="$(pm path $FMSVC_PKG 2>/dev/null | head -n 1 | cut -d: -f2)"

ui_print " "
ui_print "--- 设备依赖检查 ---"

if [ -n "$APP_PATH" ]; then
  case "$APP_PATH" in
    /data/app/*)
      ui_print "- 已有 /data/app 版本: $APP_PATH"
      ui_print "  如果它没有特权权限，模块会在首次开机时重装为“系统应用更新”（仅主用户）"
      ;;
    *)
      ui_print "- 系统内已有该应用: $APP_PATH（模块覆盖同名路径）"
      ;;
  esac
else
  ui_print "- 系统内没有 $APP_PKG（正常，由模块提供）"
fi

if [ -n "$SVC_PATH" ]; then
  ui_print "- FM 硬件服务层存在: $SVC_PATH"
else
  ui_print "! 没有找到 $FMSVC_PKG (FMRadioService)"
  ui_print "! 播放器启动时 isFMServiceAvailable() 会判空并提示服务不可用，"
  ui_print "! 这不是权限问题，需要先从同系列 Moto 固件补齐该服务"
fi

if pm list features 2>/dev/null | grep -q "$FM_FEATURE"; then
  ui_print "- 已声明特性 $FM_FEATURE"
else
  ui_print "- 特性 $FM_FEATURE 缺失，模块会补上"
fi

# ---------- 选安装位置：优先填进 ROM 已有的空播放器目录 ----------
# 国行 ROM 经常把播放器 APK 裁掉，只留下空的 priv-app 目录。
# 空目录不影响扫描，但把 APK 放回原位置最稳，而且白名单必须与 APK 同分区。
FOUND=""

for base in /system/priv-app /system_ext/priv-app /product/priv-app; do
  [ -d "$base" ] || continue
  for d in "$base"/*; do
    [ -d "$d" ] || continue
    [ -z "$(ls -A "$d" 2>/dev/null)" ] || continue
    case "$(basename "$d")" in
      *Player*|*player*) FOUND="$base|$(basename "$d")"; break 2 ;;
    esac
  done
done

if [ -z "$FOUND" ]; then
  for base in /system/priv-app /system_ext/priv-app /product/priv-app; do
    [ -d "$base" ] || continue
    for d in "$base"/*; do
      [ -d "$d" ] || continue
      [ -z "$(ls -A "$d" 2>/dev/null)" ] || continue
      case "$(basename "$d")" in
        *FM*|*Fm*|*fm*|*Radio*|*radio*) FOUND="$base|$(basename "$d")"; break 2 ;;
      esac
    done
  done
fi

TARGET_PART=system
TARGET_DIR=FMPlayer

if [ -n "$FOUND" ]; then
  FOUND_BASE="${FOUND%%|*}"
  TARGET_DIR="${FOUND##*|}"
  case "$FOUND_BASE" in
    /system/priv-app)     TARGET_PART=system ;;
    /system_ext/priv-app) TARGET_PART=system_ext ;;
    /product/priv-app)    TARGET_PART=product ;;
  esac
fi

ui_print " "
if [ "$TARGET_PART" = "system" ] && [ "$TARGET_DIR" = "FMPlayer" ]; then
  ui_print "- 安装到 /system/priv-app/FMPlayer/$APK_NAME"
else
  ui_print "- 检测到 ROM 预留的空目录 /$TARGET_PART/priv-app/$TARGET_DIR"
  ui_print "- 安装到 /$TARGET_PART/priv-app/$TARGET_DIR/$APK_NAME（白名单放同分区）"

  mkdir -p "$MODPATH/$TARGET_PART/priv-app/$TARGET_DIR"
  mv "$MODPATH/system/priv-app/FMPlayer/$APK_NAME" \
     "$MODPATH/$TARGET_PART/priv-app/$TARGET_DIR/$APK_NAME"

  mkdir -p "$MODPATH/$TARGET_PART/etc/permissions" "$MODPATH/$TARGET_PART/etc/default-permissions"
  mv "$MODPATH/system/etc/permissions/$WHITELIST_XML" "$MODPATH/$TARGET_PART/etc/permissions/"
  mv "$MODPATH/system/etc/permissions/$FEATURE_XML" "$MODPATH/$TARGET_PART/etc/permissions/"
  mv "$MODPATH/system/etc/default-permissions/$DEFAULT_PERM_XML" "$MODPATH/$TARGET_PART/etc/default-permissions/"

  # 清理空出来的 /system 分支
  rmdir "$MODPATH/system/priv-app/FMPlayer" 2>/dev/null || true
  rmdir "$MODPATH/system/priv-app" 2>/dev/null || true
  rmdir "$MODPATH/system/etc/permissions" 2>/dev/null || true
  rmdir "$MODPATH/system/etc/default-permissions" 2>/dev/null || true
  rmdir "$MODPATH/system/etc" 2>/dev/null || true
  rmdir "$MODPATH/system" 2>/dev/null || true
fi

ui_print " "
ui_print "- 安装完成，重启后生效"
ui_print "- 开机后自检日志: /data/local/tmp/moto_fmplayer_diag.txt"