#!/usr/bin/env bash
# =====================================================================
#  mpv-linux 一键安装引导脚本（无需 git clone）
#
#  用法：
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- -d
#  额外参数会原样传给 install.sh（-n 试跑 / -o 离线 / -u 卸载 / -d 装依赖…）。
#
#  行为：优先下载 GitHub Release 的离线整包 mpv-linux.tar.gz（内含 uosc、thumbfast、
#        10 个着色器，断网也能装）；若还没有 Release，则回退到 main 分支源码包，
#        由 install.sh 自行联网拉取第三方资产。
# =====================================================================
set -euo pipefail

REPO="${MPV_LINUX_REPO:-taohuagiao/mpv-linux}"
RELEASE_URL="${MPV_LINUX_RELEASE_URL:-https://github.com/$REPO/releases/latest/download/mpv-linux.tar.gz}"
FALLBACK_URL="${MPV_LINUX_FALLBACK_URL:-https://github.com/$REPO/archive/refs/heads/main.tar.gz}"

have() { command -v "$1" >/dev/null 2>&1; }
note() { printf ' - %s\n' "$*"; }
die()  { printf '[x] %s\n' "$*" >&2; exit 1; }

fetch() {   # fetch <url> <dest>
  local url="$1" dest="$2"
  if have curl; then
    curl -fL -sS --retry 3 --retry-delay 2 --connect-timeout 15 -o "$dest.part" "$url" \
      && mv -f "$dest.part" "$dest"
  elif have wget; then
    wget -q --tries=3 -T 15 -O "$dest.part" "$url" \
      && mv -f "$dest.part" "$dest"
  else
    printf '[x] 需要 curl 或 wget\n' >&2
    return 1
  fi
}

have tar || die "需要 tar"

# 管道方式运行时 stdin 不是终端，自动加 -y，避免 install.sh 里的确认读不到输入
if [[ ! -t 0 ]]; then
  set -- -y "$@"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/src"

note "下载 mpv-linux 安装包…"
if fetch "$RELEASE_URL" "$tmp/pkg.tar.gz"; then
  note "使用 Release 离线整包（自带 uosc / thumbfast / 着色器）"
elif fetch "$FALLBACK_URL" "$tmp/pkg.tar.gz"; then
  note "未取到 Release 整包，改用 main 源码包（资产将由 install.sh 联网拉取）"
else
  die "下载失败：$RELEASE_URL"
fi

tar -xzf "$tmp/pkg.tar.gz" -C "$tmp/src" --strip-components=1
[[ -f "$tmp/src/install.sh" ]] || die "压缩包内容不对，缺少 install.sh"

if bash "$tmp/src/install.sh" "$@"; then
  exit 0
else
  exit $?
fi
