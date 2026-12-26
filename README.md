# mpv-linux

[English](README.en.md) | **简体中文**

给 Fedora（以及其他 Linux 发行版）用的 **mpv 精简配置包**，界面与操作逻辑移植自
[hooke007/mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) 的懒人包 **mpv-lazy**，
去掉了只能跑在 Windows 上的部分（`d3d11` 渲染后端、WinAPI 缩略图直写、DirectML/TensorRT 补帧、`.bat` 注册脚本）。

提供中/英两套界面与配置：默认中文；加 `--lang en` 或安装英文整包 `mpv-linux-en.tar.gz` 即用英文版（英文文档见 [README.en.md](README.en.md)）。

![status](https://img.shields.io/badge/mpv-%E2%89%A5%200.38-blue) ![license](https://img.shields.io/badge/license-MIT-green)

## 装完是什么效果

- **uosc 界面（全中文；英文版为全英文）**：进度条 + 缩略图预览、章节/轨道/播放列表菜单、右键菜单、模糊搜索文件、按键表（`Ctrl+i`）
- **快捷键体系**：速度/音量/字幕延迟/AB 循环/均衡器/截图/着色器开关
- **10 组着色器**：QCOM 缩放锐化（默认加载）、AMD FSR 1.0、AMD CAS、Anime4K、Ani(ArtCNN)、FSRCNNX、NNEDI3、自适应锐化
- **画质设置**：`gpu-next` + `display-resample` 补帧同步、硬解自动、着色器缓存、HDR 直通开关（注释状态）
- **字幕**：语言优先级 `chs,sc,zh-cn…`、模糊匹配同目录字幕、GB18030 回退、二级字幕回退
- **状态**：记住播放位置（`watch-later`）

**没有的东西**（上游懒人包有、这里刻意不要）：

| 功能 | 原因 |
|---|---|
| 着色器高级菜单 / 属性检查器 / VCS 缩略图阵列 / 字幕行跳转（`uosc_addons`） | 扩展脚本 ≈1600 行，出问题排查面大；需要时自行从上游 `portable_config/scripts/uosc_addons` 加 |
| MediaInfo 面板（`stats_mediainfo`） | 需要额外装 `mediainfo`，改用 mpv 自带 `stats`（按 `I`） |
| VapourSynth 补帧/超分 | `MEMC_*_DML/NV.vpy` 依赖 DirectML/TensorRT，Linux 跑不了 |
| 缩略图 WinAPI 直写 pipe | Windows 专属 |
| `installer/*.bat` 文件关联 | 用桌面项 + `xdg-mime` 代替 |

## 安装

### 1. 装 mpv（Fedora）

```bash
# 官方源的 mpv 链接 ffmpeg-free，编解码受限；建议加 RPM Fusion 拿完整版
sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm
sudo dnf install -y --allowerasing mpv ffmpeg
```

`ffmpeg` 命令行工具是可选：缩略图由 `mpv` 子进程生成，不依赖它；装完整 ffmpeg 主要是保证 mpv 编解码完整以及命令行转码可用。

硬解相关的驱动（按显卡选一个）：

```bash
sudo dnf install -y intel-media-driver          # Intel 锐炬/R/Arc 新平台
sudo dnf install -y libva-intel-driver          # Intel 老平台
sudo dnf install -y mesa-va-drivers mesa-vulkan-drivers   # AMD
```

### 2. 安装配置

**方法 A：一键命令（推荐，不用克隆仓库）**

```bash
curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash
# 英文版：
curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- --lang en
# 顺带装依赖（mpv / ffmpeg / unzip / curl，会要 sudo 密码）：
curl -fsSL https://raw.githubusercontent.com/taohuagiao/mpv-linux/main/get.sh | bash -s -- -d
```

会下载 GitHub Release 离线整包（中文版 `mpv-linux.tar.gz`；`--lang en` 时下载英文版 `mpv-linux-en.tar.gz`，内含 uosc / thumbfast / 10 个着色器），无需 `git clone`，不需要 root。
本地需要 `curl`（或 `wget`）、`tar`、`unzip`；缺 `unzip` 时加 `-d` 让脚本用 dnf 装。
额外参数（`-n` 试跑、`-u` 卸载、`-d` 装依赖、`--lang en` 英文…）直接附在后面；`-l/--symlink` 不适用（临时目录会被清理）。

**方法 B：离线整包**

到 [Releases](https://github.com/taohuagiao/mpv-linux/releases/latest) 下载 `mpv-linux.tar.gz`（中文默认）或 `mpv-linux-en.tar.gz`（英文默认），以及与包同名的 `.sha256` 文件：

```bash
sha256sum -c mpv-linux.tar.gz.sha256      # 英文包则用 mpv-linux-en.tar.gz.sha256
tar -xzf mpv-linux.tar.gz && cd mpv-linux # 英文包则解压 mpv-linux-en.tar.gz
./install.sh --dry-run     # 先看它要做什么
./install.sh -y -o         # -o 强制断网安装
```

英文整包内含 `.default-lang` 标记，直接运行 `./install.sh` 默认就是英文；仍可用 `--lang zh` 从英文包装回中文。

**方法 C：git clone（开发 / 自定义用）**

```bash
git clone https://github.com/taohuagiao/mpv-linux.git ~/mpv-linux
cd ~/mpv-linux
./install.sh --dry-run     # 先看它要做什么
./install.sh               # 真正安装（已存在的 ~/.config/mpv 会自动备份）
./install.sh --lang en     # 英文版
```

`install.sh` 会：

1. 准备第三方资产（固定版本的 `uosc` release zip、`thumbfast`、10 个着色器）：离线包/`.cache` 里已有就直接用，否则从 GitHub 下载；新增 `--fetch-only` 只下载不安装（打包用）
2. 把 `config/` 复制到 `~/.config/mpv`
3. 写入 `.mpv-linux-install` 标记（记录备份路径）
4. 自检：文件齐不齐、`input.conf` 引用的着色器是否存在、mpv 版本

常用参数：

| 参数 | 作用 |
|---|---|
| `-d`, `--deps` | 用 `dnf` 装 `mpv ffmpeg unzip curl`（要 sudo 密码） |
| `-l`, `--symlink` | conf 用软链接指向仓库，改仓库文件即生效（开发用） |
| `-o`, `--offline` | 不联网，用 `.cache` 里的已有资产 |
| `--fetch-only` | 只下载/校验第三方资产到 `.cache`，不安装 |
| `--lang <zh|en>` | 界面与配置语言（默认 `zh`；英文整包默认 `en`；也可设 `MPV_LINUX_LANG`） |
| `-c`, `--check` | 只跑自检，不安装（装完 mpv 后验证用） |
| `-u`, `--uninstall` | 删除安装内容并恢复安装前的备份 |
| `MPV_CONFIG_DIR=/tmp/x ./install.sh -y` | 装到别处（试装/多用户） |

### 3. 试跑

```bash
mpv --msg-level=all=v 你的视频.mkv 2>&1 | head -40   # 看有没有 Error/Failed
mpv 你的视频.mkv                                      # 正常播放
```

播放中：

- 按 `` ` `` 打开控制台看脚本报错
- 按 `Ctrl+i` 看按键表
- 按 `I` 常驻显示统计面板

## 按键（节选，完整见播放中的 `Ctrl+i`）

| 键 | 功能 |
|---|---|
| `空格` / 鼠标左键 | 暂停（点在控制栏按钮上时由按钮处理） |
| 鼠标右键 | 打开 uosc 右键菜单 |
| 双击 | 全屏 |
| `←` `→` / `Shift+滚轮` | 快退 / 快进 5s |
| `,` `.` | 上一帧 / 下一帧 |
| `[` `]` / `{` `}` | 速度档位 / 速度 ±0.1 |
| `-` `=` / 滚轮 | 音量 ∓ |
| `c` `v` `z` `x` | 音频延迟 / 字幕延迟 ∓100ms |
| `Shift+BS` | 重置音画同步 |
| `l` | AB 循环 |
| `Ctrl+1..4` | 亮度平面放大：Ani4Kv2 / AniSD / FSRCNNX / NNEDI3 |
| `Ctrl+5..6` | 主缩放：Anime4K 重建 / Anime4K 放大 |
| `Ctrl+7..0` | FSR 1.0 / CAS / QCOM 缩放锐化 / 自适应锐化 |
| `` Ctrl+` `` | 清空着色器链 |
| `1`~`0` | 对比度/亮度/伽马/饱和度/色相 ±1（`Ctrl+BS` 重置） |
| `Ctrl+s` `Ctrl+S` | 截图（带字幕 / 不带） |
| `Ctrl+i` / `I` / `` ` `` | 按键表 / 统计面板 / 控制台 |
| `Ctrl+q` | 退出 |

## 目录结构

```text
~/mpv-linux/
├── install.sh             安装/卸载脚本
├── get.sh                 一键安装引导（curl | bash，下载 Release 整包后调用 install.sh）
├── make-release.sh        打离线整包 dist/mpv-linux.tar.gz（中文）与 dist/mpv-linux-en.tar.gz（英文）并生成 sha256
├── config/                → 安装到 ~/.config/mpv（中文默认）
│   ├── mpv.conf           Linux 版主配置（每项都有注释）
│   ├── input.conf         快捷键 + uosc 菜单项
│   ├── script-opts/
│   │   ├── uosc.conf      uosc 覆盖项（其余走默认）
│   │   ├── uosc-zh-hans-extra.json  补全 uosc 官方中文缺失的 10 条词条
│   │   ├── thumbfast.conf
│   │   ├── console.conf   控制台字号
│   │   ├── stats.conf     I 键统计面板
│   │   └── commands.conf  控制台历史
│   ├── scripts/           ← 安装时填入 uosc / thumbfast
│   ├── shaders/           ← 安装时填入 10 个着色器
│   ├── fonts/             ← 安装时填入 uosc 图标字体
│   └── _cache/            着色器缓存 / ICC 缓存 / watch-later
├── lang/en/config/        英文配置覆盖层（mpv.conf / input.conf / script-opts/*）
├── licenses/              离线包附带的第三方协议全文（uosc LGPL-2.1 / thumbfast MPL-2.0 / LGPL-3.0）
├── LICENSE                MIT（只覆盖本仓库自己的部分）
├── README.en.md           英文 README
├── THIRD-PARTY.md         上游来源、协议、版本
└── THIRD-PARTY.en.md      上游来源、协议、版本（英文）
```

## 自定义

| 想改什么 | 改哪里 |
|---|---|
| 渲染后端 / 硬解 / HDR | `config/mpv.conf` 的「基础」「视频」段 |
| 默认字体 | `config/mpv.conf` 的 `sub-font`（想复刻上游观感：`sudo dnf install lxgw-wenkai-mono-lite`，再填 `"LXGW WenKai Mono Lite"`） |
| 控制栏按钮、进度条样式、配色 | `config/script-opts/uosc.conf` |
| uosc 界面语言 | `config/script-opts/uosc.conf` 的 `languages`（中文默认 `zh-hans,~~/script-opts/uosc-zh-hans-extra.json,slang,en`；英文版为 `en,slang`；或重装时用 `--lang zh|en`） |
| 缩略图尺寸/开关 | `config/script-opts/thumbfast.conf` |
| 着色器档位 | `config/input.conf` 里 `Ctrl+<数字>` 那十几行 |
| 去掉默认加载的 QCOM 着色器 | `config/mpv.conf` 里注释掉 `glsl-shaders-append` |
| 换一整套上游配置 | 换 [mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) 的 `scripts/`、`shaders/`，再按大小须知改 conf |

改完重装一次即可：`./install.sh`（会再次备份旧配置，所以能回滚）。

## 常见问题

**缩略图不出现**
看控制台（`` ` ``）有没有 `thumbfast` 报错。缩略图靠外部 `mpv` 进程生成，确认 `mpv` 在 PATH 里（`thumbfast.conf` 的 `mpv_path=mpv`）；`hidden=yes` 的窗口/无窗口环境下缩略图不会出现，这是正常的。

**界面没出现（还是 mpv 原生 OSC）**
`mpv.conf` 里 `osc = no` 是否生效、`~/.config/mpv/scripts/uosc/main.lua` 是否存在。

**报 `Error parsing option gpu-context` 或一堆 unknown option**
mpv 版本太旧。`mpv --version` 看下，低于 0.38 建议换源或自己编；`gpu-next` 需要 0.37+，`target-colorspace-hint*` 需要 0.40+。

**硬解花屏 / 报错**
把 `mpv.conf` 里 `hwdec = auto-safe` 临时改成 `no` 验证；确认驱动：`vainfo`（intel-media-driver 装上才有）。

**着色器切换后卡顿几秒**
正常：首次编译结果会写进 `_cache/shader`，第二次就快了。AI 超分着色器（Anime4K / Ani / FSRCNNX）对 GPU 要求不低，4K 下建议只用 `Ctrl+7`/`Ctrl+9` 这类轻量的。

**HDR 屏幕发灰**
`mpv.conf` 里把 `target-colorspace-hint = yes` 放开（需 mpv ≥ 0.40 且 Wayland 会话）。

**想加回上游的扩展脚本**
把上游 `portable_config/scripts/uosc_addons/` 拷到 `~/.config/mpv/scripts/`，再对应补 `input.conf` 的绑定即可；`script-opts` 的键名参考上游 `script-opts.conf`。注意 `uosc_addons` 依赖 hooke007 自己的 `thumb_engine`（本项目用的是上游 `thumbfast`）：要启用它需把 `scripts/thumbfast/thumbfast.lua` 换成上游 `portable_config/scripts/thumb_engine/`，并把 uosc 也换成他的 fork，否则批量缩略图相关菜单不会响应。

## 与上游的关系 / 许可

- 本仓库**只含**自己写的 conf、脚本、文档：MIT（见 `LICENSE`）
- `uosc`（LGPL-2.1）、`thumbfast`（MPL-2.0）、10 个着色器：git 历史不含，由 `install.sh` 安装时从上游拉取；GitHub Release 离线整包会附带（原样未改，并带 `licenses/` 协议文本）
- 上游 `mpv_PlayKit` 的自写文件为 UNLICENSED，所以这里没有直接搬运，只参考了参数组合方式
- 细节见 `THIRD-PARTY.md`（英文：[THIRD-PARTY.en.md](THIRD-PARTY.en.md)）

## Roadmap（想做但没做）

- [ ] `install.sh` 支持 `--shaders all` 拉上游全量着色器（150 MB）
- [ ] 可选装 `uosc_addons`（着色器高级菜单 + VCS 缩略图阵列）
- [ ] `xdg-mime` / desktop 文件关联脚本
- [ ] GNOME / KDE 下的 HiDPI 与窗口装饰适配预设
