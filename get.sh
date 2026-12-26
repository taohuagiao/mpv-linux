#!/usr/bin/env bash
# =====================================================================
#  mpv-linux 一键安装引导脚本（无需 git clone）
#
#  用法：
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- -d
#  额外参数会原样传给 install.sh（-n 试跑、-u 卸载、-d 装依赖…）；
#  -l/--symlink 不适用于一键安装（临时目录会被删除），会被拒绝。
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
    wget -nv --tries=3 -T 15 -O "$dest.part" "$url" \
      && mv -f "$dest.part" "$dest"
  else
    printf '[x] 需要 curl 或 wget\n' >&2
    return 1
  fi
}

have tar || die "需要 tar"

for a in "$@"; do
  case "$a" in
    -l|--symlink) die "一键安装不支持 --symlink（临时目录会清理，软链会悬空）；请 git clone 后运行 ./install.sh -l" ;;
    -h|--help)
      echo "用法：curl -fsSL https://raw.githubusercontent.com/$REPO/main/get.sh | bash [-s -- 选项]"
      echo "选项原样传给 install.sh：-n 试跑 / -d 装依赖 / -u 卸载 / -y 跳过确认 / -c 自检"
      exit 0
      ;;
  esac
done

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
  if have sha256sum && fetch "${RELEASE_URL}.sha256" "$tmp/pkg.tar.gz.sha256" 2>/dev/null; then
    expected="$(awk 'NR==1{print $1}' "$tmp/pkg.tar.gz.sha256")"
    actual="$(sha256sum "$tmp/pkg.tar.gz" | awk '{print $1}')"
    if [[ -n "$expected" && "$expected" == "$actual" ]]; then
      note "sha256 校验通过"
    else
      die "sha256 校验失败：下载包与发布校验和不一致"
    fi
  else
    note "未取到 .sha256 校验文件，跳过校验"
  fi
elif fetch "$FALLBACK_URL" "$tmp/pkg.tar.gz"; then
  note "未取到 Release 整包，改用 main 源码包（资产将由 install.sh 联网拉取）"
else
  die "下载失败：$RELEASE_URL"
fi

tar -xzf "$tmp/pkg.tar.gz" -C "$tmp/src" --strip-components=1 \
  || die "解压失败（压缩包损坏）：$tmp/pkg.tar.gz"
[[ -f "$tmp/src/install.sh" ]] || die "压缩包内容不对，缺少 install.sh"

if bash "$tmp/src/install.sh" "$@"; then
  exit 0
else
  exit $?
fi
