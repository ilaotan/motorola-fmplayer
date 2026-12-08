#!/usr/bin/env bash
# 打包成可刷入的 KernelSU / Magisk 模块
set -e

cd "$(dirname "$0")"
NAME="moto-fmplayer-systemizer"
VER="$(grep '^version=' module/module.prop | cut -d= -f2)"
OUT="dist/${NAME}-${VER}.zip"

rm -rf dist
mkdir -p dist

command -v zip >/dev/null 2>&1 || { echo "需要 zip 命令"; exit 1; }

# 统一换行，避免 CRLF 让设备上的 sh 解析出错
for f in $(find module -type f \( -name '*.sh' -o -name '*.prop' -o -name '*.xml' \)); do
  tr -d '\r' < "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done
# 换行转换会新建文件，恢复脚本可执行位
chmod 0755 module/*.sh 2>/dev/null

( cd module && zip -r9 -X "../${OUT}" . -x '.*' -x '*/.*' ) >/dev/null

echo "已生成: $OUT"
ls -lh "$OUT"
unzip -l "$OUT"