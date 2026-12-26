#!/usr/bin/env bash
# =====================================================================
#  mpv-linux installer
#  把本仓库的 config/ 安装到 ~/.config/mpv，并从上游拉取第三方组件
#  （uosc / thumbfast / 着色器）。第三方组件不在本仓库 git 历史里；
#  GitHub Release 离线整包会附带它们及 licenses/ 协议文本。
#
#  用法： ./install.sh [选项]
# =====================================================================
set -euo pipefail

# ------------------------------ 常量 ------------------------------
VERSION="1.0.1"

# 上游：版本锁定在这里，升级只改这几行
UOSC_TAG="5.13.0"                       # https://github.com/tomasklaen/uosc
THUMBFAST_SHA="330d25ff55c749046051370a2afe5cd045e8f9fe"   # https://github.com/po5/thumbfast（无 tag，用 commit 锁定）
UPSTREAM_REPO="hooke007/mpv_PlayKit"    # https://github.com/hooke007/mpv_PlayKit
UPSTREAM_REF="main"                     # 可改成 commit sha 以完全锁定（推荐长期使用）

SHADER_FILES=(
  "QCOM/QCOM_SGEDS_ms_RT.glsl"
  "AMD/AMD_FSR1_RT.glsl"
  "AMD/AMD_CAS_AIO_RT.glsl"
  "Anime4K/Anime4K_Restore_CNN_L.glsl"
  "Anime4K/Anime4K_Upscale_GAN_x2_M.glsl"
  "Ani/Ani4Kv2_ArtCNN_C4F32_i2.glsl"
  "Ani/AniSD_ArtCNN_C4F32_i4.glsl"
  "FSRCNNX/FSRCNNX_x2_16_0_4_1.glsl"
  "EDI/nnedi3_nns64_win8x4.glsl"
  "Adaptive_sharpen/Adaptive_sharpen_lite_RT.glsl"
)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SRC="$SCRIPT_DIR/config"
CACHE_DIR="$SCRIPT_DIR/.cache"
CONFIG_DIR="${MPV_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mpv}"
MARKER=".mpv-linux-install"

SYMLINK=0
DRY_RUN=0
ASSUME_YES=0
INSTALL_DEPS=0
UNINSTALL=0
OFFLINE=0
CHECK_ONLY=0
FETCH_ONLY=0
FAILED=0

# ------------------------------ 输出 ------------------------------
if [[ -t 1 ]]; then
  C_R=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_E=$'\033[1;31m'; C_D=$'\033[2m'; C_N=$'\033[0m'
else
  C_R=""; C_Y=""; C_E=""; C_D=""; C_N=""
fi
log()  { printf '%s==>%s %s\n' "$C_R" "$C_N" "$*"; }
note() { printf '%s - %s%s\n' "$C_D" "$*" "$C_N"; }
warn() { printf '%s[!]%s %s\n' "$C_Y" "$C_N" "$*" >&2; }
err()  { printf '%s[x]%s %s\n' "$C_E" "$C_N" "$*" >&2; FAILED=$((FAILED+1)); }
die()  { printf '%s[x]%s %s\n' "$C_E" "$C_N" "$*" >&2; exit 1; }

run() {   # 执行（尊重 --dry-run）
  if [[ $DRY_RUN -eq 1 ]]; then printf '    %s%s%s\n' "$C_D" "would run: $*" "$C_N"; else "$@"; fi
}

confirm() {
  [[ $ASSUME_YES -eq 1 ]] && return 0
  read -r -p "$1 [y/N] " a; [[ ${a,,} == y* ]]
}

usage() {
  cat <<EOF
mpv-linux $VERSION —— Linux 版 mpv-lazy 精简配置

用法: $(basename "$0") [选项]

选项:
  -y, --yes          所有询问直接同意
  -n, --dry-run      只打印将要做的事，不落盘
  -d, --deps         用 dnf 安装依赖（mpv / ffmpeg / unzip / curl），需要 sudo 密码
  -o, --offline      不联网，使用 .cache 里已下载的资产
      --fetch-only   只把第三方资产下载/校验到 .cache，不安装（打包离线版用）
  -l, --symlink      顶层 conf 用软链接指向本仓库（方便直接改仓库里的文件）
  -c, --check        只做自检（装完 mpv 后跑一遍看有没有问题）
  -u, --uninstall    卸载：删除安装内容并恢复安装前的备份
  -h, --help         显示本帮助
  -V, --version      版本号

环境变量:
  MPV_CONFIG_DIR     目标配置目录，默认 \${XDG_CONFIG_HOME:-\$HOME/.config}/mpv

例:
  ./install.sh --dry-run
  ./install.sh --deps
  MPV_CONFIG_DIR=/tmp/mpvtest ./install.sh -y
EOF
}

# ------------------------------ 参数 ------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes)        ASSUME_YES=1 ;;
    -n|--dry-run)    DRY_RUN=1 ;;
    -d|--deps)       INSTALL_DEPS=1 ;;
    -o|--offline)    OFFLINE=1 ;;
    --fetch-only)    FETCH_ONLY=1 ;;
    -l|--symlink)    SYMLINK=1 ;;
    -c|--check)      CHECK_ONLY=1 ;;
    -u|--uninstall)  UNINSTALL=1 ;;
    -h|--help)       usage; exit 0 ;;
    -V|--version)    echo "mpv-linux $VERSION"; exit 0 ;;
    *)               die "未知参数: $1（用 --help 查看）" ;;
  esac
  shift
done

# ------------------------------ 工具函数 ------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

download() {   # download <url> <dest> [optional]
  local url="$1" dest="$2" optional="${3:-}"
  [[ -s "$dest" ]] && { note "已存在缓存: $(basename "$dest")"; return 0; }
  if [[ $OFFLINE -eq 1 ]]; then
    if [[ "$optional" == optional ]]; then warn "离线模式缺少可选缓存: $(basename "$dest")"
    else err "离线模式但缺少缓存: $(basename "$dest")"; fi
    return 1
  fi
  mkdir -p "$(dirname "$dest")"
  note "下载: $url"
  if have curl; then
    if curl -fL --retry 3 --retry-delay 2 --connect-timeout 15 -o "$dest.part" "$url"; then
      mv -f "$dest.part" "$dest"; return 0
    fi
  elif have wget; then
    if wget -nv --tries=3 -O "$dest.part" "$url"; then
      mv -f "$dest.part" "$dest"; return 0
    fi
  else
    err "需要 curl 或 wget"; return 1
  fi
  rm -f "$dest.part"
  if [[ "$optional" == optional ]]; then warn "可选文件下载失败: $url"
  else err "下载失败: $url"; fi
  return 1
}

# ------------------------------ 卸载 ------------------------------
do_uninstall() {
  local marker="$CONFIG_DIR/$MARKER"
  if [[ ! -e "$marker" ]]; then
    die "在 $CONFIG_DIR 里没找到 $MARKER，这里可能不是本脚本安装的，已中止（不动任何文件）。"
  fi
  local backup partial
  backup="$(sed -n 's/^backup=//p' "$marker" | head -1)"
  partial="$(sed -n 's/^backup_partial=//p' "$marker" | head -1)"
  log "卸载 $CONFIG_DIR"

  if [[ -z "$backup" || ! -d "$backup" ]]; then
    run rm -rf -- "$CONFIG_DIR"
    note "无备份可恢复"
    log "完成。"
    return 0
  fi

  if [[ "$partial" == yes ]]; then
    # 重装场景：备份里只有 conf，把装进来的资产删掉，再把 conf 还原进去
    run rm -rf -- "$CONFIG_DIR/scripts" "$CONFIG_DIR/shaders" "$CONFIG_DIR/fonts" \
                  "$CONFIG_DIR/_cache" "$CONFIG_DIR/script-opts"
    run rm -f -- "$CONFIG_DIR/mpv.conf" "$CONFIG_DIR/input.conf" "$CONFIG_DIR/$MARKER"
    log "恢复安装前的 conf: $backup"
    run cp -a "$backup/." "$CONFIG_DIR/"
    run rm -rf -- "$backup"
  else
    log "恢复安装前的备份: $backup"
    run rm -rf -- "$CONFIG_DIR"
    run mv -- "$backup" "$CONFIG_DIR"
  fi
  log "完成。"
}

# ------------------------------ 依赖 ------------------------------
do_deps() {
  if ! have dnf; then
    warn "没检测到 dnf，请自行安装: mpv ffmpeg unzip curl"
    return 0
  fi
  local pkgs=(mpv ffmpeg unzip curl)
  log "将安装依赖: ${pkgs[*]}（需要 sudo 密码）"
  confirm "继续？" || { note "跳过依赖安装"; return 0; }
  run sudo dnf install -y --allowerasing "${pkgs[@]}" || warn "dnf 安装失败，手动装即可"
}

# ------------------------------ 拉取资产 ------------------------------
fetch_assets() {
  local out="$CACHE_DIR/assets"

  # --- uosc：官方 release zip + 官方默认 conf ---
  local uz="$out/uosc-$UOSC_TAG.zip" uconf="$out/uosc-$UOSC_TAG.conf"
  download "https://github.com/tomasklaen/uosc/releases/download/$UOSC_TAG/uosc.zip" "$uz" || return 1
  download "https://github.com/tomasklaen/uosc/releases/download/$UOSC_TAG/uosc.conf" "$uconf" optional || true

  # --- thumbfast：单个 lua，目录名必须叫 thumbfast（uosc 按这个名字发 script-message）---
  download "https://raw.githubusercontent.com/po5/thumbfast/$THUMBFAST_SHA/thumbfast.lua" \
           "$out/thumbfast/thumbfast.lua" || return 1

  # --- 着色器子集 ---
  local s
  for s in "${SHADER_FILES[@]}"; do
    download "https://raw.githubusercontent.com/$UPSTREAM_REPO/$UPSTREAM_REF/portable_config/shaders/$s" \
             "$out/shaders/$s" || return 1
  done
  return 0
}

# ------------------------------ 安装资产 ------------------------------
install_assets() {
  local out="$CACHE_DIR/assets" tmp

  # uosc
  log "安装 uosc $UOSC_TAG 到 $CONFIG_DIR/scripts/uosc"
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '    %swould unzip %s -> %s/scripts/uosc%s\n' "$C_D" "$out/uosc-$UOSC_TAG.zip" "$CONFIG_DIR" "$C_N"
  else
    have unzip || die "需要 unzip（sudo dnf install unzip）"
    tmp="$(mktemp -d)"
    unzip -q -o "$out/uosc-$UOSC_TAG.zip" -d "$tmp" || { err "uosc 解压失败"; rm -rf "$tmp"; return 1; }
    mkdir -p "$CONFIG_DIR/scripts" "$CONFIG_DIR/fonts"
    rm -rf "$CONFIG_DIR/scripts/uosc"
    cp -a "$tmp/scripts/uosc" "$CONFIG_DIR/scripts/uosc"
    [[ -d "$tmp/fonts" ]] && cp -a "$tmp/fonts/." "$CONFIG_DIR/fonts/"
    # 只留 linux 的 ziggy 二进制，省掉 darwin/windows 的 ~6MB
    find "$CONFIG_DIR/scripts/uosc/bin" -maxdepth 1 -type f \
      ! -name 'ziggy-linux*' -delete 2>/dev/null || true
    chmod +x "$CONFIG_DIR/scripts/uosc/bin/"ziggy-linux* 2>/dev/null || true
    rm -rf "$tmp"
  fi
  note "uosc 官方默认配置留档在 $out/uosc-$UOSC_TAG.conf（本仓库的 script-opts/uosc.conf 只覆盖必要项）"

  # thumbfast
  log "安装 thumbfast 到 $CONFIG_DIR/scripts/thumbfast"
  run rm -rf -- "$CONFIG_DIR/scripts/thumbfast" "$CONFIG_DIR/scripts/thumb_engine"
  run mkdir -p "$CONFIG_DIR/scripts/thumbfast"
  # mpv 要求目录型脚本的入口文件必须叫 main.lua
  run cp -f "$out/thumbfast/thumbfast.lua" "$CONFIG_DIR/scripts/thumbfast/main.lua"

  # shaders
  log "安装 ${#SHADER_FILES[@]} 个着色器到 $CONFIG_DIR/shaders"
  local s
  for s in "${SHADER_FILES[@]}"; do
    run mkdir -p "$CONFIG_DIR/shaders/$(dirname "$s")"
    run cp -f "$out/shaders/$s" "$CONFIG_DIR/shaders/$s"
  done
}

# ------------------------------ 安装配置 ------------------------------
install_config() {
  log "安装配置到 $CONFIG_DIR"

  # 备份旧配置
  local backup="" partial="no"
  if [[ -f "$CONFIG_DIR/$MARKER" ]]; then
    # 已由本脚本装过：只匀一份可能被用户改过的 conf，不重复存 8.9MB 的着色器/脚本
    backup="${CONFIG_DIR}.bak-$(date +%Y%m%d-%H%M%S)"
    partial="yes"
    log "检测到本脚本已安装过，备份 conf 到 $backup"
    run mkdir -p "$backup"
    run cp -a "$CONFIG_DIR/mpv.conf" "$CONFIG_DIR/input.conf" "$backup"/
    run cp -a "$CONFIG_DIR/script-opts" "$backup"/
  elif [[ -d "$CONFIG_DIR" && -n "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ]]; then
    backup="${CONFIG_DIR}.bak-$(date +%Y%m%d-%H%M%S)"
    log "发现已有配置（非本脚本安装），整体备份为 $backup"
    run mv -- "$CONFIG_DIR" "$backup"
  fi

  run mkdir -p "$CONFIG_DIR"

  if [[ $SYMLINK -eq 1 ]]; then
    # 顶层 conf 走软链接，直接改仓库里的文件即可生效
    local rel
    for rel in mpv.conf input.conf; do
      run ln -sfn "$CONFIG_SRC/$rel" "$CONFIG_DIR/$rel"
    done
    run mkdir -p "$CONFIG_DIR/script-opts"
    for rel in "$CONFIG_SRC"/script-opts/*.conf "$CONFIG_SRC"/script-opts/*.json; do
      [[ -e "$rel" ]] || continue
      run ln -sfn "$rel" "$CONFIG_DIR/script-opts/$(basename "$rel")"
    done
  else
    run cp -a "$CONFIG_SRC/." "$CONFIG_DIR/"
  fi

  run mkdir -p "$CONFIG_DIR/_cache/shader" "$CONFIG_DIR/_cache/icc" "$CONFIG_DIR/_cache/watch_later"

  # 记录安装信息，供 --uninstall 使用
  if [[ $DRY_RUN -eq 0 ]]; then
    {
      printf 'version=%s\n' "$VERSION"
      printf 'installed=%s\n' "$(date -Iseconds)"
      printf 'backup=%s\n' "${backup:-}"
      printf 'backup_partial=%s\n' "$partial"
      printf 'uosc=%s\n' "$UOSC_TAG"
      printf 'upstream=%s@%s\n' "$UPSTREAM_REPO" "$UPSTREAM_REF"
    } > "$CONFIG_DIR/$MARKER"
  fi
}

# ------------------------------ 自检 ------------------------------
self_check() {
  log "自检"
  local c="$CONFIG_DIR"
  [[ -f "$c/mpv.conf" ]]                             || err "缺少 mpv.conf"
  [[ -f "$c/input.conf" ]]                           || err "缺少 input.conf"
  [[ -f "$c/script-opts/uosc.conf" ]]                || err "缺少 script-opts/uosc.conf"
  [[ -f "$c/script-opts/thumbfast.conf" ]]         || err "缺少 script-opts/thumbfast.conf"
  [[ -f "$c/script-opts/uosc-zh-hans-extra.json" ]] || err "缺少 script-opts/uosc-zh-hans-extra.json（中文词条补全）"
  [[ -f "$c/scripts/uosc/main.lua" ]]                || err "缺少 scripts/uosc/main.lua（uosc 未装好）"
  [[ -f "$c/scripts/thumbfast/main.lua" ]]           || err "缺少 scripts/thumbfast/main.lua"
  [[ -d "$c/shaders/QCOM" ]]                         || err "缺少 shaders/QCOM（默认着色器）"

  # input.conf 里引用的着色器文件必须都存在
  local sh
  while read -r sh; do
    [[ -f "$c/$sh" ]] || err "input.conf 引用的着色器缺失: $sh"
  done < <(grep -o 'shaders/[^"]*\.glsl' "$c/input.conf" 2>/dev/null | sort -u)

  if have mpv; then
    note "mpv: $(mpv --version | head -1)"
    local maj min
    maj="$(mpv --version | sed -n 's/^mpv \([0-9]*\)\.\([0-9]*\).*/\1/p' | head -1)"
    min="$(mpv --version | sed -n 's/^mpv \([0-9]*\)\.\([0-9]*\).*/\2/p' | head -1)"
    if [[ -n "${maj:-}" ]] && (( maj == 0 && min < 40 )); then
      warn "mpv 版本较旧（< 0.40）：mpv.conf 里的部分新选项会被忽略，控制台命令与 select 菜单可能不可用"
    fi
  else
    warn "没检测到 mpv。安装命令： sudo dnf install mpv   （建议先启用 RPM Fusion 以获取完整编解码）"
  fi
  have ffmpeg || note "没有 ffmpeg：缩略图用 mpv 后端（正常），如想更快可 sudo dnf install ffmpeg"

  if [[ $FAILED -gt 0 ]]; then
    warn "自检有 $FAILED 项问题（见上）"
  else
    log "自检通过"
  fi
}

# ------------------------------ 主流程 ------------------------------
main() {
  [[ $UNINSTALL -eq 1 ]] && { do_uninstall; exit 0; }
  if [[ $CHECK_ONLY -eq 1 ]]; then
    log "mpv-linux $VERSION 自检"
    note "目标目录: $CONFIG_DIR"
    self_check
    exit $(( FAILED > 0 ))
  fi

  log "mpv-linux $VERSION"
  note "源目录:   $SCRIPT_DIR"
  note "目标目录: $CONFIG_DIR"
  note "uosc=$UOSC_TAG  upstream=$UPSTREAM_REPO@$UPSTREAM_REF"

  if [[ $FETCH_ONLY -eq 1 ]]; then
    fetch_assets || die "部分资产下载失败"
    log "资产已缓存到 $CACHE_DIR/assets"
    exit $(( FAILED > 0 ))
  fi

  if [[ $INSTALL_DEPS -eq 1 ]]; then do_deps; fi

  if [[ $DRY_RUN -eq 0 ]] && ! have unzip; then
    die "需要 unzip（sudo dnf install unzip，或加 -d 自动装）"
  fi

  fetch_assets || warn "部分资产下载失败，后面会跳过缺失项"
  install_config
  install_assets || warn "资产安装有缺失，见自检结果"
  if [[ $DRY_RUN -eq 1 ]]; then
    note "dry-run 模式，跳过自检"
  else
    self_check
  fi

  cat <<EOF

下一步：
  1) 如果还没装 mpv：
       sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-\$(rpm -E %fedora).noarch.rpm
       sudo dnf install -y --allowerasing mpv ffmpeg
  2) 起播测试：
       mpv --msg-level=all=v 你的视频.mkv
     重点看 stderr 有没有 “Failed to load script” / “Error parsing option”
  3) 播放中按 \` 打开控制台，看脚本报错；按 Ctrl+i 看按键表；按 I 看统计面板
  4) 还原安装前状态：
       $(basename "$0") --uninstall
EOF
}

main
