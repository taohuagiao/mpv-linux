#!/usr/bin/env bash
# =====================================================================
#  mpv-linux installer
#  Installs config/ into ~/.config/mpv and fetches third-party components
#  (uosc / thumbfast / shaders) from upstream. Third-party components are
#  not in this repo's git history; GitHub Release offline bundles include
#  them together with license texts in licenses/.
#
#  Usage: ./install.sh [options]     (see --help; UI language: --lang zh|en)
# =====================================================================
set -euo pipefail

# ------------------------------ Constants ------------------------------
VERSION="1.0.2"

# Upstream: versions are pinned here; update only these lines
UOSC_TAG="5.13.0"                       # https://github.com/tomasklaen/uosc
THUMBFAST_SHA="330d25ff55c749046051370a2afe5cd045e8f9fe"   # https://github.com/po5/thumbfast (no tags; pinned by commit)
UPSTREAM_REPO="hooke007/mpv_PlayKit"    # https://github.com/hooke007/mpv_PlayKit
UPSTREAM_REF="main"                     # Can be a commit sha for full pinning (recommended long-term)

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

# ------------------------------ Language ------------------------------
# Pre-scan --lang so even early output/help uses the requested language.
UI_LANG="${MPV_LINUX_LANG:-}"
_prev=0
for _a in "$@"; do
  if [[ $_prev == 1 ]]; then UI_LANG="$_a"; _prev=0; continue; fi
  case "$_a" in
    --lang) _prev=1 ;;
    --lang=*) UI_LANG="${_a#*=}" ;;
  esac
done
if [[ -z "$UI_LANG" && -f "$SCRIPT_DIR/.default-lang" ]]; then
  UI_LANG="$(head -1 "$SCRIPT_DIR/.default-lang" | tr -d '[:space:]')"
fi
UI_LANG="${UI_LANG:-zh}"

# ------------------------------ Output ------------------------------
if [[ -t 1 ]]; then
  C_R=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_E=$'\033[1;31m'; C_D=$'\033[2m'; C_N=$'\033[0m'
else
  C_R=""; C_Y=""; C_E=""; C_D=""; C_N=""
fi

say() {   # say <zh-format> <en-format> [printf args...]
  local zh="$1" en="$2"; shift 2
  local s="$zh"
  [[ "$UI_LANG" == en ]] && s="$en"
  if [[ $# -gt 0 ]]; then printf -- "$s" "$@"; else printf '%s' "$s"; fi
}
log()  { printf '%s==>%s %s\n' "$C_R" "$C_N" "$*"; }
note() { printf '%s - %s%s\n' "$C_D" "$*" "$C_N"; }
warn() { printf '%s[!]%s %s\n' "$C_Y" "$C_N" "$*" >&2; }
err()  { printf '%s[x]%s %s\n' "$C_E" "$C_N" "$*" >&2; FAILED=$((FAILED+1)); }
die()  { printf '%s[x]%s %s\n' "$C_E" "$C_N" "$*" >&2; exit 1; }

case "$UI_LANG" in
  zh|en) ;;
  *) die "$(say '不支持的语言: %s（可选 zh / en）' 'Unsupported language: %s (expected zh or en)' "$UI_LANG")" ;;
esac

run() {   # Execute (respects --dry-run)
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '    %s%s%s\n' "$C_D" "$(say '将执行: %s' 'would run: %s' "$*")" "$C_N"
  else
    "$@"
  fi
}

confirm() {
  [[ $ASSUME_YES -eq 1 ]] && return 0
  read -r -p "$1 [y/N] " a; [[ ${a,,} == y* ]]
}

usage() {
  if [[ "$UI_LANG" == en ]]; then
    cat <<EOF
mpv-linux $VERSION — streamlined mpv-lazy configuration for Linux

Usage: $(basename "$0") [options]

Options:
  -y, --yes          Answer yes to all prompts
  -n, --dry-run      Only print what would be done; do not write anything
  -d, --deps         Install dependencies with dnf (mpv / ffmpeg / unzip / curl); needs sudo password
  -o, --offline      Do not use network; use assets already downloaded in .cache
      --fetch-only   Only download/verify third-party assets into .cache (for packaging)
  -l, --symlink      Symlink top-level conf files to this repo (easier to edit repo files)
      --lang <zh|en> Interface and config language (default zh; English bundle defaults to en)
  -c, --check        Self-check only (run after installing mpv)
  -u, --uninstall    Uninstall: remove installed files and restore the pre-install backup
  -h, --help         Show this help
  -V, --version      Show version

Environment:
  MPV_CONFIG_DIR     Target config dir, default \${XDG_CONFIG_HOME:-\$HOME/.config}/mpv
  MPV_LINUX_LANG     Interface language zh / en (equivalent to --lang)

Examples:
  ./install.sh --dry-run
  ./install.sh --deps
  ./install.sh --lang en
  MPV_CONFIG_DIR=/tmp/mpvtest ./install.sh -y
EOF
  else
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
      --lang <zh|en> 界面与配置语言（默认 zh；英文整包默认 en）
  -c, --check        只做自检（装完 mpv 后跑一遍看有没有问题）
  -u, --uninstall    卸载：删除安装内容并恢复安装前的备份
  -h, --help         显示本帮助
  -V, --version      版本号

环境变量:
  MPV_CONFIG_DIR     目标配置目录，默认 \${XDG_CONFIG_HOME:-\$HOME/.config}/mpv
  MPV_LINUX_LANG     界面语言 zh / en（等价于 --lang）

例:
  ./install.sh --dry-run
  ./install.sh --deps
  ./install.sh --lang en
  MPV_CONFIG_DIR=/tmp/mpvtest ./install.sh -y
EOF
  fi
}

# ------------------------------ Arguments ------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes)        ASSUME_YES=1 ;;
    -n|--dry-run)    DRY_RUN=1 ;;
    -d|--deps)       INSTALL_DEPS=1 ;;
    -o|--offline)    OFFLINE=1 ;;
    --fetch-only)    FETCH_ONLY=1 ;;
    -l|--symlink)    SYMLINK=1 ;;
    --lang)
      [[ $# -ge 2 ]] || die "$(say '--lang 需要一个值（zh 或 en）' '--lang requires a value (zh or en)')"
      UI_LANG="$2"; shift ;;
    --lang=*)        UI_LANG="${1#*=}" ;;
    -c|--check)      CHECK_ONLY=1 ;;
    -u|--uninstall)  UNINSTALL=1 ;;
    -h|--help)       usage; exit 0 ;;
    -V|--version)    echo "mpv-linux $VERSION"; exit 0 ;;
    *)               die "$(say '未知参数: %s（用 --help 查看）' 'Unknown option: %s (see --help)' "$1")" ;;
  esac
  shift
done

case "$UI_LANG" in
  zh|en) ;;
  *) die "$(say '不支持的语言: %s（可选 zh / en）' 'Unsupported language: %s (expected zh or en)' "$UI_LANG")" ;;
esac

# ------------------------------ Helpers ------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

download() {   # download <url> <dest> [optional]
  local url="$1" dest="$2" optional="${3:-}"
  [[ -s "$dest" ]] && { note "$(say '已存在缓存: %s' 'Using cached: %s' "$(basename "$dest")")"; return 0; }
  if [[ $OFFLINE -eq 1 ]]; then
    if [[ "$optional" == optional ]]; then
      warn "$(say '离线模式缺少可选缓存: %s' 'Offline mode: optional cache missing: %s' "$(basename "$dest")")"
    else
      err "$(say '离线模式但缺少缓存: %s' 'Offline mode: missing cache: %s' "$(basename "$dest")")"
    fi
    return 1
  fi
  mkdir -p "$(dirname "$dest")"
  note "$(say '下载: %s' 'Downloading: %s' "$url")"
  if have curl; then
    if curl -fL --retry 3 --retry-delay 2 --connect-timeout 15 -o "$dest.part" "$url"; then
      mv -f "$dest.part" "$dest"; return 0
    fi
  elif have wget; then
    if wget -nv --tries=3 -O "$dest.part" "$url"; then
      mv -f "$dest.part" "$dest"; return 0
    fi
  else
    err "$(say '需要 curl 或 wget' 'curl or wget is required')"; return 1
  fi
  rm -f "$dest.part"
  if [[ "$optional" == optional ]]; then
    warn "$(say '可选文件下载失败: %s' 'Optional file download failed: %s' "$url")"
  else
    err "$(say '下载失败: %s' 'Download failed: %s' "$url")"
  fi
  return 1
}

# ------------------------------ Uninstall ------------------------------
do_uninstall() {
  local marker="$CONFIG_DIR/$MARKER"
  if [[ ! -e "$marker" ]]; then
    die "$(say '在 %s 里没找到安装标记 %s，这里可能不是本脚本安装的，已中止（不动任何文件）。' 'In %s, install marker %s was not found; this may not be installed by this script. Aborted (no files touched).' "$CONFIG_DIR" "$MARKER")"
  fi
  local backup partial
  backup="$(sed -n 's/^backup=//p' "$marker" | head -1)"
  partial="$(sed -n 's/^backup_partial=//p' "$marker" | head -1)"
  log "$(say '卸载 %s' 'Uninstalling %s' "$CONFIG_DIR")"

  if [[ -z "$backup" || ! -d "$backup" ]]; then
    run rm -rf -- "$CONFIG_DIR"
    note "$(say '无备份可恢复' 'No backup to restore')"
    log "$(say '完成。' 'Done.')"
    return 0
  fi

  if [[ "$partial" == yes ]]; then
    # Reinstall case: backup has only conf files; remove installed assets, restore conf
    run rm -rf -- "$CONFIG_DIR/scripts" "$CONFIG_DIR/shaders" "$CONFIG_DIR/fonts" \
                  "$CONFIG_DIR/_cache" "$CONFIG_DIR/script-opts"
    run rm -f -- "$CONFIG_DIR/mpv.conf" "$CONFIG_DIR/input.conf" "$CONFIG_DIR/$MARKER"
    log "$(say '恢复安装前的 conf: %s' 'Restoring pre-install conf: %s' "$backup")"
    run cp -a "$backup/." "$CONFIG_DIR/"
    run rm -rf -- "$backup"
  else
    log "$(say '恢复安装前的备份: %s' 'Restoring pre-install backup: %s' "$backup")"
    run rm -rf -- "$CONFIG_DIR"
    run mv -- "$backup" "$CONFIG_DIR"
  fi
  log "$(say '完成。' 'Done.')"
}

# ------------------------------ Dependencies ------------------------------
do_deps() {
  if ! have dnf; then
    warn "$(say '没检测到 dnf，请自行安装: mpv ffmpeg unzip curl' 'dnf not found; please install manually: mpv ffmpeg unzip curl')"
    return 0
  fi
  local pkgs=(mpv ffmpeg unzip curl)
  log "$(say '将安装依赖: %s（需要 sudo 密码）' 'Installing dependencies: %s (sudo password required)' "${pkgs[*]}")"
  confirm "$(say '继续？' 'Continue?')" || { note "$(say '跳过依赖安装' 'Skipping dependency installation')"; return 0; }
  run sudo dnf install -y --allowerasing "${pkgs[@]}" || warn "$(say 'dnf 安装失败，手动装即可' 'dnf install failed; please install manually')"
}

# ------------------------------ Fetch assets ------------------------------
fetch_assets() {
  local out="$CACHE_DIR/assets"

  # --- uosc: official release zip + default conf ---
  local uz="$out/uosc-$UOSC_TAG.zip" uconf="$out/uosc-$UOSC_TAG.conf"
  download "https://github.com/tomasklaen/uosc/releases/download/$UOSC_TAG/uosc.zip" "$uz" || return 1
  download "https://github.com/tomasklaen/uosc/releases/download/$UOSC_TAG/uosc.conf" "$uconf" optional || true

  # --- thumbfast: single lua; directory must be named thumbfast (uosc sends script-message by that name) ---
  download "https://raw.githubusercontent.com/po5/thumbfast/$THUMBFAST_SHA/thumbfast.lua" \
           "$out/thumbfast/thumbfast.lua" || return 1

  # --- shader subset ---
  local s
  for s in "${SHADER_FILES[@]}"; do
    download "https://raw.githubusercontent.com/$UPSTREAM_REPO/$UPSTREAM_REF/portable_config/shaders/$s" \
             "$out/shaders/$s" || return 1
  done
  return 0
}

# ------------------------------ Install assets ------------------------------
install_assets() {
  local out="$CACHE_DIR/assets" tmp

  # uosc
  log "$(say '安装 uosc %s 到 %s/scripts/uosc' 'Installing uosc %s to %s/scripts/uosc' "$UOSC_TAG" "$CONFIG_DIR")"
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '    %s%s%s\n' "$C_D" "$(say 'would unzip %s -> %s/scripts/uosc' 'would unzip %s -> %s/scripts/uosc' "$out/uosc-$UOSC_TAG.zip" "$CONFIG_DIR")" "$C_N"
  else
    have unzip || die "$(say '需要 unzip（sudo dnf install unzip）' 'unzip is required (sudo dnf install unzip)')"
    tmp="$(mktemp -d)"
    unzip -q -o "$out/uosc-$UOSC_TAG.zip" -d "$tmp" || { err "$(say 'uosc 解压失败' 'Failed to extract uosc')"; rm -rf "$tmp"; return 1; }
    mkdir -p "$CONFIG_DIR/scripts" "$CONFIG_DIR/fonts"
    rm -rf "$CONFIG_DIR/scripts/uosc"
    cp -a "$tmp/scripts/uosc" "$CONFIG_DIR/scripts/uosc"
    [[ -d "$tmp/fonts" ]] && cp -a "$tmp/fonts/." "$CONFIG_DIR/fonts/"
    # Keep only the Linux ziggy binary; drop darwin/windows (~6MB)
    find "$CONFIG_DIR/scripts/uosc/bin" -maxdepth 1 -type f \
      ! -name 'ziggy-linux*' -delete 2>/dev/null || true
    chmod +x "$CONFIG_DIR/scripts/uosc/bin/"ziggy-linux* 2>/dev/null || true
    rm -rf "$tmp"
  fi
  note "$(say 'uosc 官方默认配置留档在 %s（本仓库的 script-opts/uosc.conf 只覆盖必要项）' 'Official default uosc.conf archived at %s (this repo only overrides needed options)' "$out/uosc-$UOSC_TAG.conf")"

  # thumbfast
  log "$(say '安装 thumbfast 到 %s' 'Installing thumbfast to %s' "$CONFIG_DIR/scripts/thumbfast")"
  run rm -rf -- "$CONFIG_DIR/scripts/thumbfast" "$CONFIG_DIR/scripts/thumb_engine"
  run mkdir -p "$CONFIG_DIR/scripts/thumbfast"
  # mpv requires the entry file of a directory script to be main.lua
  run cp -f "$out/thumbfast/thumbfast.lua" "$CONFIG_DIR/scripts/thumbfast/main.lua"

  # shaders
  log "$(say '安装 %s 个着色器到 %s' 'Installing %s shaders to %s' "${#SHADER_FILES[@]}" "$CONFIG_DIR/shaders")"
  local s
  for s in "${SHADER_FILES[@]}"; do
    run mkdir -p "$CONFIG_DIR/shaders/$(dirname "$s")"
    run cp -f "$out/shaders/$s" "$CONFIG_DIR/shaders/$s"
  done
}

# ------------------------------ Install config ------------------------------
install_config() {
  log "$(say '安装配置到 %s' 'Installing configuration to %s' "$CONFIG_DIR")"

  # Backup old config
  local backup="" partial="no"
  if [[ -f "$CONFIG_DIR/$MARKER" ]]; then
    # Already installed by this script: back up only conf files that may have been edited
    backup="${CONFIG_DIR}.bak-$(date +%Y%m%d-%H%M%S)"
    partial="yes"
    log "$(say '检测到本脚本已安装过，备份 conf 到 %s' 'Existing install detected; backing up conf to %s' "$backup")"
    run mkdir -p "$backup"
    run cp -a "$CONFIG_DIR/mpv.conf" "$CONFIG_DIR/input.conf" "$backup"/
    run cp -a "$CONFIG_DIR/script-opts" "$backup"/
  elif [[ -d "$CONFIG_DIR" && -n "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ]]; then
    backup="${CONFIG_DIR}.bak-$(date +%Y%m%d-%H%M%S)"
    log "$(say '发现已有配置（非本脚本安装），整体备份为 %s' 'Existing config found (not installed by this script); backing up to %s' "$backup")"
    run mv -- "$CONFIG_DIR" "$backup"
  fi

  run mkdir -p "$CONFIG_DIR"

  local lang_src="$SCRIPT_DIR/lang/$UI_LANG/config"
  if [[ "$UI_LANG" == en && ! -d "$lang_src" ]]; then
    warn "$(say '缺少英文配置覆盖层: %s（将使用中文配置）' 'Missing English config overlay: %s (Chinese config will be used)' "$lang_src")"
  fi
  if [[ $SYMLINK -eq 1 ]]; then
    # Symlink top-level conf files so edits in this repo take effect directly
    local rel src rel_name target
    for rel in mpv.conf input.conf; do
      src="$CONFIG_SRC/$rel"
      if [[ "$UI_LANG" == en && -f "$lang_src/$rel" ]]; then src="$lang_src/$rel"; fi
      run ln -sfn "$src" "$CONFIG_DIR/$rel"
    done
    run mkdir -p "$CONFIG_DIR/script-opts"
    for rel in "$CONFIG_SRC"/script-opts/*.conf "$CONFIG_SRC"/script-opts/*.json; do
      [[ -e "$rel" ]] || continue
      rel_name="$(basename "$rel")"
      target="$rel"
      if [[ "$UI_LANG" == en && -f "$lang_src/script-opts/$rel_name" ]]; then
        target="$lang_src/script-opts/$rel_name"
      fi
      run ln -sfn "$target" "$CONFIG_DIR/script-opts/$rel_name"
    done
  else
    run cp -a "$CONFIG_SRC/." "$CONFIG_DIR/"
    if [[ "$UI_LANG" == en && -d "$lang_src" ]]; then
      run cp -a "$lang_src/." "$CONFIG_DIR/"
    fi
  fi

  run mkdir -p "$CONFIG_DIR/_cache/shader" "$CONFIG_DIR/_cache/icc" "$CONFIG_DIR/_cache/watch_later"

  # Record install info for --uninstall
  if [[ $DRY_RUN -eq 0 ]]; then
    {
      printf 'version=%s\n' "$VERSION"
      printf 'lang=%s\n' "$UI_LANG"
      printf 'installed=%s\n' "$(date -Iseconds)"
      printf 'backup=%s\n' "${backup:-}"
      printf 'backup_partial=%s\n' "$partial"
      printf 'uosc=%s\n' "$UOSC_TAG"
      printf 'upstream=%s@%s\n' "$UPSTREAM_REPO" "$UPSTREAM_REF"
    } > "$CONFIG_DIR/$MARKER"
  fi
}

# ------------------------------ Self-check ------------------------------
self_check() {
  log "$(say '自检' 'Self-check')"
  local c="$CONFIG_DIR"
  [[ -f "$c/mpv.conf" ]]                             || err "$(say '缺少 mpv.conf' 'Missing mpv.conf')"
  [[ -f "$c/input.conf" ]]                           || err "$(say '缺少 input.conf' 'Missing input.conf')"
  [[ -f "$c/script-opts/uosc.conf" ]]                || err "$(say '缺少 script-opts/uosc.conf' 'Missing script-opts/uosc.conf')"
  [[ -f "$c/script-opts/thumbfast.conf" ]]         || err "$(say '缺少 script-opts/thumbfast.conf' 'Missing script-opts/thumbfast.conf')"
  if grep -q 'uosc-zh-hans-extra.json' "$c/script-opts/uosc.conf" 2>/dev/null; then
    [[ -f "$c/script-opts/uosc-zh-hans-extra.json" ]] || err "$(say '缺少 script-opts/uosc-zh-hans-extra.json（中文词条补全）' 'Missing script-opts/uosc-zh-hans-extra.json (Chinese translation supplement)')"
  fi
  [[ -f "$c/scripts/uosc/main.lua" ]]                || err "$(say '缺少 scripts/uosc/main.lua（uosc 未装好）' 'Missing scripts/uosc/main.lua (uosc not installed properly)')"
  [[ -f "$c/scripts/thumbfast/main.lua" ]]           || err "$(say '缺少 scripts/thumbfast/main.lua' 'Missing scripts/thumbfast/main.lua')"
  [[ -d "$c/shaders/QCOM" ]]                         || err "$(say '缺少 shaders/QCOM（默认着色器）' 'Missing shaders/QCOM (default shader)')"

  # Shader files referenced by input.conf must exist
  local sh
  while read -r sh; do
    [[ -f "$c/$sh" ]] || err "$(say 'input.conf 引用的着色器缺失: %s' 'Shader referenced by input.conf is missing: %s' "$sh")"
  done < <(grep -o 'shaders/[^"]*\.glsl' "$c/input.conf" 2>/dev/null | sort -u)

  if have mpv; then
    note "mpv: $(mpv --version | head -1)"
    local maj min
    maj="$(mpv --version | sed -n 's/^mpv \([0-9]*\)\.\([0-9]*\).*/\1/p' | head -1)"
    min="$(mpv --version | sed -n 's/^mpv \([0-9]*\)\.\([0-9]*\).*/\2/p' | head -1)"
    if [[ -n "${maj:-}" ]] && (( maj == 0 && min < 40 )); then
      warn "$(say 'mpv 版本较旧（< 0.40）：mpv.conf 里的部分新选项会被忽略，控制台命令与 select 菜单可能不可用' 'mpv is old (< 0.40): some new options in mpv.conf will be ignored; console commands and select menu may not work')"
    fi
  else
    warn "$(say '没检测到 mpv。安装命令： sudo dnf install mpv   （建议先启用 RPM Fusion 以获取完整编解码）' 'mpv not found. Install with: sudo dnf install mpv   (enable RPM Fusion for full codecs)')"
  fi
  have ffmpeg || note "$(say '没有 ffmpeg：缩略图用 mpv 后端（正常），如想更快可 sudo dnf install ffmpeg' 'No ffmpeg: thumbnails fall back to the mpv backend (fine); install ffmpeg for faster thumbnails')"

  if [[ $FAILED -gt 0 ]]; then
    warn "$(say '自检有 %s 项问题（见上）' 'Self-check found %s problem(s) (see above)' "$FAILED")"
  else
    log "$(say '自检通过' 'Self-check passed')"
  fi
}

# ------------------------------ Main ------------------------------
main() {
  [[ $UNINSTALL -eq 1 ]] && { do_uninstall; exit 0; }
  if [[ $CHECK_ONLY -eq 1 ]]; then
    log "$(say 'mpv-linux %s 自检' 'mpv-linux %s self-check' "$VERSION")"
    note "$(say '目标目录: %s' 'Target dir: %s' "$CONFIG_DIR")"
    self_check
    exit $(( FAILED > 0 ))
  fi

  log "mpv-linux $VERSION"
  note "$(say '源目录:   %s' 'Source dir: %s' "$SCRIPT_DIR")"
  note "$(say '目标目录: %s' 'Target dir: %s' "$CONFIG_DIR")"
  note "$(say '界面语言: %s  uosc=%s  upstream=%s@%s' 'Language: %s  uosc=%s  upstream=%s@%s' "$UI_LANG" "$UOSC_TAG" "$UPSTREAM_REPO" "$UPSTREAM_REF")"

  if [[ $FETCH_ONLY -eq 1 ]]; then
    fetch_assets || die "$(say '部分资产下载失败' 'Some asset downloads failed')"
    log "$(say '资产已缓存到 %s' 'Assets cached in %s' "$CACHE_DIR/assets")"
    exit $(( FAILED > 0 ))
  fi

  if [[ $INSTALL_DEPS -eq 1 ]]; then do_deps; fi

  if [[ $DRY_RUN -eq 0 ]] && ! have unzip; then
    die "$(say '需要 unzip（sudo dnf install unzip，或加 -d 自动装）' 'unzip is required (sudo dnf install unzip, or use -d to install automatically)')"
  fi

  fetch_assets || warn "$(say '部分资产下载失败，后面会跳过缺失项' 'Some asset downloads failed; missing items will be skipped')"
  install_config
  install_assets || warn "$(say '资产安装有缺失，见自检结果' 'Some assets were not installed; see self-check')"
  if [[ $DRY_RUN -eq 1 ]]; then
    note "$(say 'dry-run 模式，跳过自检' 'Dry-run mode; skipping self-check')"
  else
    self_check
  fi

  if [[ "$UI_LANG" == en ]]; then
    cat <<EOF

Next steps:
  1) If mpv is not installed yet:
       sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-\$(rpm -E %fedora).noarch.rpm
       sudo dnf install -y --allowerasing mpv ffmpeg
  2) Test playback:
       mpv --msg-level=all=v your-video.mkv
     Watch stderr for "Failed to load script" / "Error parsing option"
  3) While playing, press \` for the console; Ctrl+i for key bindings; I for the stats overlay
  4) Restore pre-install state:
       $(basename "$0") --uninstall
EOF
  else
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
  fi
}

main
