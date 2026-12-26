#!/usr/bin/env bash
# =====================================================================
#  Build GitHub Release offline bundles:
#    dist/mpv-linux.tar.gz     (Chinese default, zh UI/config)
#    dist/mpv-linux-en.tar.gz  (English default, en UI/config)
#  Content: committed repo files + listed assets in .cache/assets
#  Usage:  ./make-release.sh   (working tree must be clean)
#  Publish: gh release create v$VERSION dist/mpv-linux*.tar.gz*
# =====================================================================
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
VERSION="$(sed -n 's/^VERSION="\([^"]*\)"/\1/p' install.sh | head -1)"
UOSC_TAG="$(sed -n 's/^UOSC_TAG="\([^"]*\)".*/\1/p' install.sh | head -1)"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "[x] 工作区有未提交改动，请先提交再打包（包内容取自 git HEAD）" >&2
  exit 1
fi

# Shader list comes from install.sh so it is maintained in one place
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

# Only copy assets currently listed (never stale cache such as old thumb_engine or old uosc)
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

echo "==> 压缩 dist/mpv-linux.tar.gz (中文默认)"
mkdir -p dist
tar -czf dist/mpv-linux.tar.gz -C "$stage" mpv-linux
( cd dist && sha256sum mpv-linux.tar.gz > mpv-linux.tar.gz.sha256 )

echo "==> 压缩 dist/mpv-linux-en.tar.gz (英文默认)"
printf 'en\n' > "$stage/mpv-linux/.default-lang"
tar -czf dist/mpv-linux-en.tar.gz -C "$stage" mpv-linux
rm -f "$stage/mpv-linux/.default-lang"
( cd dist && sha256sum mpv-linux-en.tar.gz > mpv-linux-en.tar.gz.sha256 )

echo "==> 完成："
for f in dist/mpv-linux.tar.gz dist/mpv-linux-en.tar.gz; do
  echo "    $f ($(du -h "$f" | cut -f1))  sha256: $(sha256sum "$f" | cut -d' ' -f1)"
done
echo "    发布： gh release create v$VERSION dist/mpv-linux.tar.gz dist/mpv-linux.tar.gz.sha256 dist/mpv-linux-en.tar.gz dist/mpv-linux-en.tar.gz.sha256 --title \"mpv-linux $VERSION\""
