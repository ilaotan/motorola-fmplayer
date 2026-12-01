#!/system/bin/sh
# 卸载模块时：把模块曾装到 /data/app 的“系统应用更新”一并清掉，避免残留图标
PKG=com.motorola.fmplayer
CUR=$(pm path "$PKG" 2>/dev/null | head -n1)
case "$CUR" in
  *"/data/app/"*)
    pm uninstall "$PKG" >/dev/null 2>&1
    echo "已卸载 /data 中的 $PKG"
    ;;
  *)
    echo "没有 /data 残留，跳过"
    ;;
esac
