# 第三方组件与许可

本仓库的 git 历史**不包含**下列组件；`install.sh` 默认在安装时按固定版本从上游拉取到你的 `~/.config/mpv`。
GitHub Release 的离线整包（`mpv-linux.tar.gz` 中文 / `mpv-linux-en.tar.gz` 英文）为了断网可用，会附带这些组件（原样未改）及 `licenses/` 中对应的协议全文。
列出它们的来源与协议，一是致谢，二是明确二次分发的边界。

| 组件 | 来源 | 协议 | 本仓库如何取用 |
|---|---|---|---|
| **uosc** | https://github.com/tomasklaen/uosc （固定 tag，见 `install.sh` 里的 `UOSC_TAG`） | LGPL-2.1 | 下载官方 release 的 `uosc.zip`，解压到 `scripts/uosc`；只保留 `bin/ziggy-linux` |
| **thumbfast** | https://github.com/po5/thumbfast （固定 commit，见 `install.sh` 里的 `THUMBFAST_SHA`） | MPL-2.0 | `raw` 下载单个 `thumbfast.lua` 到 `scripts/thumbfast/main.lua`（目录名固定调用 thumbfast，入口必须叫 main.lua） |
| **着色器**（QCOM / AMD FSR·CAS / Anime4K / Ani(ArtCNN) / FSRCNNX / EDI / Adaptive_sharpen） | 同上，`portable_config/shaders/` | 见各 `.glsl` 文件头：MIT / BSD-2 / AMD / Snapdragon GSR（BSD-3）/ LGPL-3.0-or-later / CC BY-NC 4.0 | 逐个 `raw` 下载到 `shaders/`，没有改动 |
| **配置思路与参数取值** | 同上，`portable_config/mpv.conf`、`input.conf`、`script-opts.conf` | 上游仓库 `LICENSE.MD` 声明：未列出的文件默认 **UNLICENSED** | **未搬运**。本仓库的 conf 是针对 Linux 重新编写/精简的独立文本，仅参考其参数组合；引用来源见下方 |

## 关于上游 mpv_PlayKit 的许可

上游 https://github.com/hooke007/mpv_PlayKit 的 `LICENSE.MD` 写明：

> 大量文件原始来自上游，分别使用不同协议
> ……未列出的文件，以最新文件内容为准，否则默认视作 **UNLICENSED**

因此**不要把这个仓库里 hooke007 自写的 conf/scripts 直接复制到你自己要公开的项目里**。
本项目的做法是：conf 自己重写，第三方资产在用户机器上按版本拉取或仅在 Release 离线整包里附带，不进入仓库的 git 历史。

## 离线整包（Release）里的第三方资产

- 内容与版本固定于 `install.sh`：`UOSC_TAG`（uosc）、`THUMBFAST_SHA`（thumbfast）、`UPSTREAM_REPO@UPSTREAM_REF`（10 个着色器），打包时按清单写入 `.cache/assets/`，安装时不再联网。
- `licenses/uosc-LGPL-2.1.txt`：uosc 的 LGPL-2.1 协议全文（对应 `UOSC_TAG`）。uosc 源码见 https://github.com/tomasklaen/uosc 。
- `licenses/thumbfast-MPL-2.0.txt`：thumbfast 的 MPL-2.0 协议全文（对应 `THUMBFAST_SHA`）。thumbfast 源码见 https://github.com/po5/thumbfast 。
- `licenses/LGPL-3.0.txt`：GNU LGPL 3.0 协议全文，对应两个 LGPL-3.0-or-later 着色器：
  - `FSRCNNX/FSRCNNX_x2_16_0_4_1.glsl`（Copyright © 2017-2021 igv）
  - `EDI/nnedi3_nns64_win8x4.glsl`
  对应源码即包内原样文件，无修改。
- CC BY-NC 4.0：`Ani/Ani4Kv2_ArtCNN_C4F32_i2.glsl`、`Ani/AniSD_ArtCNN_C4F32_i4.glsl`（ArtCNN 由 Sirosky 训练，按 CC BY-NC 4.0 分发，许可链接 https://creativecommons.org/licenses/by-nc/4.0/ ；代码部分为 MIT © 2024 Joao Chrisostomo，已写在文件头）。仅限非商业用途。
- 其余着色器的许可声明已写在各自文件头：Anime4K（MIT © 2019-2021 bloc97）、Adaptive_sharpen（BSD-2，© 2015-2021 bacondither）、AMD FSR/CAS（AMD 许可）、QCOM（Snapdragon GSR LICENSE）。
- 离线包由仓库根的 `make-release.sh` 生成（只取 `git archive HEAD` 的内容 + 当前清单内的 `.cache/assets`，不会把旧缓存里已弃用的 `thumb_engine/` 等打进包），可用 `gh release create` 发布。

如果你确实想再分发上游文件，正确做法是给上游发 issue 询问授权，或者直接 fork 上游仓库并保留其全部声明。

## 参考

- mpv 手册：https://mpv.io/manual/master/
- mpv_PlayKit Wiki：https://github.com/hooke007/mpv_PlayKit/wiki
- 新整合包快速说明：https://github.com/hooke007/mpv_PlayKit/discussions/194
- uosc 文档：https://github.com/tomasklaen/uosc#readme
- thumbfast：https://github.com/po5/thumbfast
