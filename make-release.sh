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
UOSC_TAG="$(sed -n 's/^UOSC_TAG="\([^"]*\)".*/\1/p' install.sh | head -1)"
OUT="dist/mpv-linux.tar.gz"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "[x] 工作区有未提交改动，请先提交再打包（包内容取自 git HEAD）" >&2
  exit 1
fi

# 着色器清单直接取自 install.sh，避免两处维护
get_shader_list() {
  sed -n '/^SHADER_FILES=(/,/^)/p' install.sh | sed -n 's/^[[:space:]]*"\(.*\)"/\1/p'
}
mapfile -t shader_files < <(get_shader_list)
[[ ${#shader_files[@]} -gt 0 ]] || { echo "[x] 未能从 install.sh 解析 SHADER_FILES" >&2; exit 1; }

echo "==> 准备第三方资产（.cache/assets）"
./install.sh --fetch-only

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

echo "==> 组装 mpv-linux $VERSION"
mkdir -p "$stage/mpv-linux/.cache/assets/thumbfast"
git archive --format=tar --prefix=mpv-linux/ HEAD | tar -x -C "$stage"

# 只复制当前清单里的资产（不把 .cache 里旧的 thumb_engine / 旧版本 uosc 带进公开包）
src=".cache/assets"
dst="$stage/mpv-linux/.cache/assets"
must_copy() {
  [[ -s "$1" ]] || { echo "[x] 缺少资产: $1（先运行 ./install.sh --fetch-only 检查网络）" >&2; exit 1; }
  mkdir -p "$(dirname "$2")"
  cp -a "$1" "$2"
}
must_copy "$src/uosc-$UOSC_TAG.zip" "$dst/uosc-$UOSC_TAG.zip"
must_copy "$src/uosc-$UOSC_TAG.conf" "$dst/uosc-$UOSC_TAG.conf"
must_copy "$src/thumbfast/thumbfast.lua" "$dst/thumbfast/thumbfast.lua"
for s in "${shader_files[@]}"; do
  must_copy "$src/shaders/$s" "$dst/shaders/$s"
done

echo "==> 压缩 $OUT"
mkdir -p dist
tar -czf "$OUT" -C "$stage" mpv-linux
( cd dist && sha256sum mpv-linux.tar.gz > mpv-linux.tar.gz.sha256 )

echo "==> 完成：$OUT ($(du -h "$OUT" | cut -f1))"
echo "    sha256: $(cut -d' ' -f1 dist/mpv-linux.tar.gz.sha256)"
echo "    发布： gh release create v$VERSION $OUT ${OUT}.sha256 --title \"mpv-linux $VERSION\""
