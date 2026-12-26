#!/usr/bin/env bash
# =====================================================================
#  mpv-linux one-command installer bootstrap (no git clone needed)
#
#  Usage:
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- -d
#    curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- --lang en
#  Extra args are passed to install.sh (-n dry-run, -u uninstall, -d deps, --lang zh|en, ...).
#  -l/--symlink is rejected for one-command installs (the temp dir is removed).
#
#  Behavior: prefers the GitHub Release offline bundle (Chinese: mpv-linux.tar.gz,
#            English: mpv-linux-en.tar.gz; contains uosc, thumbfast, 10 shaders, works offline);
#            falls back to the main branch source archive, where install.sh fetches assets.
# =====================================================================
set -euo pipefail

REPO="${MPV_LINUX_REPO:-taohuagiao/mpv-linux}"
FALLBACK_URL="${MPV_LINUX_FALLBACK_URL:-https://github.com/$REPO/archive/refs/heads/main.tar.gz}"

# ------------------------------ Language ------------------------------
UI_LANG="${MPV_LINUX_LANG:-zh}"
_prev=0
for _a in "$@"; do
  if [[ $_prev == 1 ]]; then UI_LANG="$_a"; _prev=0; continue; fi
  case "$_a" in
    --lang) _prev=1 ;;
    --lang=*) UI_LANG="${_a#*=}" ;;
  esac
done
case "$UI_LANG" in
  zh|en) ;;
  *) printf '[x] Unsupported language: %s (expected zh or en)\n' "$UI_LANG" >&2; exit 1 ;;
esac

say() {
  local zh="$1" en="$2"; shift 2
  local s="$zh"
  [[ "$UI_LANG" == en ]] && s="$en"
  if [[ $# -gt 0 ]]; then printf -- "$s" "$@"; else printf '%s' "$s"; fi
}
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
    printf '[x] %s\n' "$(say '需要 curl 或 wget' 'curl or wget is required')" >&2
    return 1
  fi
}

have tar || die "$(say '需要 tar' 'tar is required')"

for a in "$@"; do
  case "$a" in
    -l|--symlink)
      die "$(say '一键安装不支持 --symlink（临时目录会清理，软链会悬空）；请 git clone 后运行 ./install.sh -l' 'One-command install does not support --symlink (temp dir is removed, leaving dangling links); git clone and run ./install.sh -l instead')" ;;
    -h|--help)
      if [[ "$UI_LANG" == en ]]; then
        echo "Usage: curl -fsSL https://raw.githubusercontent.com/$REPO/main/get.sh | bash [-s -- options]"
        echo "Options are passed to install.sh: -n dry-run / -d deps / -u uninstall / -y skip prompts / -c check / --lang zh|en"
      else
        echo "用法：curl -fsSL https://raw.githubusercontent.com/$REPO/main/get.sh | bash [-s -- 选项]"
        echo "选项原样传给 install.sh：-n 试跑 / -d 装依赖 / -u 卸载 / -y 跳过确认 / -c 自检 / --lang zh|en"
      fi
      exit 0
      ;;
  esac
done

ASSET="mpv-linux.tar.gz"
[[ "$UI_LANG" == en ]] && ASSET="mpv-linux-en.tar.gz"
RELEASE_URL="${MPV_LINUX_RELEASE_URL:-https://github.com/$REPO/releases/latest/download/$ASSET}"

# In pipe mode stdin is not a tty; add -y automatically so install.sh prompts do not block
if [[ ! -t 0 ]]; then
  set -- -y "$@"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/src"

note "$(say '下载 mpv-linux 安装包…' 'Downloading mpv-linux package...')"
if fetch "$RELEASE_URL" "$tmp/pkg.tar.gz"; then
  note "$(say '使用 Release 离线整包（自带 uosc / thumbfast / 着色器）' 'Using Release offline bundle (includes uosc / thumbfast / shaders)')"
  if have sha256sum && fetch "${RELEASE_URL}.sha256" "$tmp/pkg.tar.gz.sha256" 2>/dev/null; then
    expected="$(awk 'NR==1{print $1}' "$tmp/pkg.tar.gz.sha256")"
    actual="$(sha256sum "$tmp/pkg.tar.gz" | awk '{print $1}')"
    if [[ -n "$expected" && "$expected" == "$actual" ]]; then
      note "$(say 'sha256 校验通过' 'sha256 verified')"
    else
      die "$(say 'sha256 校验失败：下载包与发布校验和不一致' 'sha256 mismatch: downloaded bundle does not match published checksum')"
    fi
  else
    note "$(say '未取到 .sha256 校验文件，跳过校验' 'No .sha256 checksum file available; skipping verification')"
  fi
elif fetch "$FALLBACK_URL" "$tmp/pkg.tar.gz"; then
  note "$(say '未取到 Release 整包，改用 main 源码包（资产将由 install.sh 联网拉取）' 'Release bundle unavailable; using main source archive (install.sh will fetch assets online)')"
else
  die "$(say '下载失败：%s' 'Download failed: %s' "$RELEASE_URL")"
fi

tar -xzf "$tmp/pkg.tar.gz" -C "$tmp/src" --strip-components=1 \
  || die "$(say '解压失败（压缩包损坏）：%s' 'Extraction failed (corrupt archive): %s' "$tmp/pkg.tar.gz")"
[[ -f "$tmp/src/install.sh" ]] || die "$(say '压缩包内容不对，缺少 install.sh' 'Unexpected archive contents: install.sh is missing')"

if bash "$tmp/src/install.sh" "$@"; then
  exit 0
else
  exit $?
fi
