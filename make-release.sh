#!/usr/bin/env bash
# =====================================================================
#  打包 GitHub Release 离线整包 dist/mpv-linux.tar.gz
#  内容：仓库已提交的全部文件 + .cache/assets（uosc / thumbfast / 着色器）
#  用法： ./make-release.sh   （需工作区干净、已提交）
#  发布： gh release create v$VERSION dist/mpv-linux.tar.gz dist/mpv-linux.tar.gz.sha256
# =====================================================================
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
VERSION="$(sed -n 's/^VERSION="\([^"]*\)"/\1/p' install.sh | head -1)"
OUT="dist/mpv-linux.tar.gz"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "[x] 工作区有未提交改动，请先提交再打包（包内容取自 git HEAD）" >&2
  exit 1
fi

echo "==> 准备第三方资产（.cache/assets）"
./install.sh --fetch-only

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

echo "==> 组装 mpv-linux $VERSION"
mkdir -p "$stage/mpv-linux/.cache"
git archive --format=tar --prefix=mpv-linux/ HEAD | tar -x -C "$stage"
cp -a .cache/assets "$stage/mpv-linux/.cache/assets"

echo "==> 压缩 $OUT"
mkdir -p dist
tar -czf "$OUT" -C "$stage" mpv-linux
( cd dist && sha256sum mpv-linux.tar.gz > mpv-linux.tar.gz.sha256 )

echo "==> 完成：$OUT ($(du -h "$OUT" | cut -f1))"
echo "    sha256: $(cut -d' ' -f1 dist/mpv-linux.tar.gz.sha256)"
echo "    发布： gh release create v$VERSION $OUT ${OUT}.sha256 --title \"mpv-linux $VERSION\""
