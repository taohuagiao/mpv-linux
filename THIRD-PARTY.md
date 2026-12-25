# 第三方组件与许可

本仓库**不包含**下列组件，`install.sh` 在安装时按固定版本从上游拉取到你的 `~/.config/mpv`。
列出它们的来源与协议，一是致谢，二是明确二次分发的边界。

| 组件 | 来源 | 协议 | 本仓库如何取用 |
|---|---|---|---|
| **uosc** | https://github.com/tomasklaen/uosc （固定 tag，见 `install.sh` 里的 `UOSC_TAG`） | LGPL-2.1 | 下载官方 release 的 `uosc.zip`，解压到 `scripts/uosc`；只保留 `bin/ziggy-linux` |
| **thumb_engine** | https://github.com/hooke007/mpv_PlayKit （`portable_config/scripts/thumb_engine`） | 衍生自 [thumbfast](https://github.com/po5/thumbfast)（MPL-2.0），文件级 copyleft | 逐个 `raw` 下载 5 个 `.lua` 到 `scripts/thumb_engine` |
| **着色器**（QCOM / AMD FSR·CAS / Anime4K / Ani(ArtCNN) / FSRCNNX / EDI / Adaptive_sharpen） | 同上，`portable_config/shaders/` | 各自文件头声明的协议（多数为 MIT / CC BY-NC，以文件内声明为准） | 逐个 `raw` 下载到 `shaders/`，没有改动 |
| **配置思路与参数取值** | 同上，`portable_config/mpv.conf`、`input.conf`、`script-opts.conf` | 上游仓库 `LICENSE.MD` 声明：未列出的文件默认 **UNLICENSED** | **未搬运**。本仓库的 conf 是针对 Linux 重新编写/精简的独立文本，仅参考其参数组合；引用来源见下方 |

## 关于上游 mpv_PlayKit 的许可

上游 https://github.com/hooke007/mpv_PlayKit 的 `LICENSE.MD` 写明：

> 大量文件原始来自上游，分别使用不同协议
> ……未列出的文件，以最新文件内容为准，否则默认视作 **UNLICENSED**

因此**不要把这个仓库里 hooke007 自写的 conf/scripts 直接复制到你自己要公开的项目里**。
本项目的做法是：conf 自己重写，第三方资产在用户机器上按版本拉取，不进入仓库的 git 历史。

如果你确实想再分发上游文件，正确做法是给上游发 issue 询问授权，或者直接 fork 上游仓库并保留其全部声明。

## 参考

- mpv 手册：https://mpv.io/manual/master/
- mpv_PlayKit Wiki：https://github.com/hooke007/mpv_PlayKit/wiki
- 新整合包快速说明：https://github.com/hooke007/mpv_PlayKit/discussions/194
- uosc 文档：https://github.com/tomasklaen/uosc#readme
- thumb_engine 说明：https://github.com/hooke007/mpv_PlayKit/discussions/668
