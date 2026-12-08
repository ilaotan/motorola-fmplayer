#!/system/bin/sh
# 模块“动作”按钮：手动重写元模块挂载配置（不安装文件、不直接挂载）

MODDIR=${0%/*}
. "$MODDIR/meta-config.sh"

echo "重新写入元模块挂载配置..."
if meta_apply; then
  echo "$META_ID:$META_CONFIG_VER" > "$MODDIR/.metamodule_configured"
  echo "完成，重启后生效。"
else
  echo "失败：请确认已安装 magic_mount_rs 或 hybrid_mount 元模块。"
  exit 1
fi
