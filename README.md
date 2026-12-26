# 一加平板 2 Pro 原生 macOS：安卓 275G + macOS 184G 自定义分区

> **原作者：yzddmr6**（[GitHub 主页](https://github.com/yzddmr6)）
>
> 本项目改编自 **[yzddmr6/onepluspad-2pro-macos](https://github.com/yzddmr6/onepluspad-2pro-macos)**（v0.16.0，commit `99d7077`）。
>
> **整个 macOS 移植本身——XNU 内核补丁、TurnipMetal 图形驱动、驱动栈、构建与安装工具、文档——全部是原作者 yzddmr6 的成果，本仓库没有任何原创的移植或驱动代码。**
> 本仓库只是在其成果之上，记录把 512 GB 机型的分区改成「安卓 275 GiB + macOS 184 GiB」所用的参数和实测过程。
> 如果你觉得这个方案有用，请先给原作者的项目点 Star / 赞助。

## 这是什么

[一加平板 2 Pro（OPD2413）原生 macOS 移植](https://github.com/yzddmr6/onepluspad-2pro-macos) 让骁龙 8 至尊版平板直接跑 macOS 27.3.1（XNU 内核裸机运行，不是虚拟机）。

上游默认给 512G 机型的双系统分法是 **安卓 16 GiB + macOS 约 443 GiB**——对还要用安卓打游戏的人来说，16 GiB 只够装一个大作。

这个仓库记录的是把它改成 **安卓 275 GiB + macOS 184 GiB（约 3:2，安卓大头）** 的完整做法，在 512G 的 OPD2413 上实测通过。

## 分区结果（512 GB 机型）

| # | 起始扇区 | 结束扇区 | 大小 | 名称 | 说明 |
|---|---|---|---|---|---|
| 1 | 6 | 7 | 8 KiB | ssd | 固定 |
| 2 | 8 | 16391 | 64 MiB | persist | 固定 |
| 3 | 16392 | 16647 | 1 MiB | misc | 固定 |
| 4 | 16648 | 16775 | 512 KiB | keystore | 固定 |
| 5 | 16776 | 16903 | 512 KiB | frp | 固定 |
| 6 | 16904 | 16919 | 64 KiB | vbmeta_system_a | 固定 |
| 7 | 16920 | 16935 | 64 KiB | vbmeta_system_b | 固定 |
| 8 | 16936 | 16951 | 64 KiB | vbmeta_vendor_a | 固定 |
| 9 | 16952 | 16967 | 64 KiB | vbmeta_vendor_b | 固定 |
| 10 | 16968 | 33351 | 64 MiB | metadata | 固定 |
| 11 | 33352 | 98887 | 256 MiB | rawdump | 固定 |
| 12 | 98888 | 107243 | ~32.6 MiB | splash_odm | 固定 |
| 13 | 107244 | 369387 | 1 GiB | hybridswap | 固定 |
| 14 | 369388 | 3617585 | ~12.39 GiB | super | 安卓动态分区，固定 |
| 15 | 3617586 | 75707185 | **275 GiB** | userdata | 安卓数据区（`--android-gib 275` 的结果） |
| 16 | 75708416 | 75970559 | 1 GiB | macos_esp | macOS 启动分区 |
| 17 | 75970560 | 75972607 | 8 MiB | macos_nvram | macOS NVRAM |
| 18 | 75972608 | 124196858 | **~184 GiB** | macos | macOS 系统盘 |

扇区大小 4096 字节，磁盘共 124,196,864 扇区（约 473.8 GiB）。

更完整的实测分区表（含每分区字节数）见 [`docs/partitions-275g.md`](docs/partitions-275g.md)。

## 怎么复现

自定义分区大小**只在电脑路线提供**（平板触屏安装器固定安卓 16 GiB），所以要用一台 Linux（或 WSL2）电脑构建安装包再从电脑安装。

1. 按上游 [BUILD.md](https://github.com/yzddmr6/onepluspad-2pro-macos/blob/main/docs/BUILD.md) 准备环境：x86_64 Linux、`/dev/kvm`、Python 3.12、约 35 GiB 可用空间，外加预构建包（Release 的 6 个附件）。
2. 构建时**加上 `--android-gib 275`**：

   ```sh
   python3 -u tools/build bundle --prebuilt /path/to/prebuilt \
     --layout android-macos --android-gib 275 \
     --inputs /path/to/inputs --output /path/to/build
   ```

3. 安装时**传入同样的 `--android-gib 275`**（不带的话会按默认 16 GiB 出计划，安装器会报分区大小不符）：

   ```sh
   # 先预览（只读，不写盘）
   python3 tools/install --serial SERIAL \
     --bundle /path/to/build/bundle-android-macos \
     --layout android-macos --android-gib 275 --work /path/to/work

   # 确认无误后执行（会清空平板全部数据）
   python3 tools/install --serial SERIAL \
     --bundle /path/to/build/bundle-android-macos \
     --layout android-macos --android-gib 275 --work /path/to/work --erase-android
   ```

   本地 `scripts/build-275g.sh` 是按上述参数写的构建脚本，可按路径调整后使用。

## 适用范围与前提

- 一加平板 2 Pro（OPD2413），512 GB 存储，12 GB 或 16 GB 内存；
- Bootloader 已解锁，活动槽为 A（`fastboot getvar current-slot` 为 `a`）；
- 原厂系统 ColorOS 15 / 16（不要在装了之后升级 ColorOS 17，也不要接收安卓系统更新）；
- 全新安装会清空平板上**全部**数据（安卓、Linux、macOS），请先自行备份。安装器只备份分区表和启动分区，不备份文件。

## 注意事项

- 不要自己擦除 `boot_a`；本机 ABL 在 `boot_a` 没有 AVB 尾部时会拒绝 `fastboot boot`；
- 不要重新给 Bootloader 上锁（会无法启动/变砖）；
- 构建产物（安装包）内含 Apple 文件和账户数据，**不要上传或分发**；
- 本仓库仅包含分区方案和构建参数，没有、也不需要任何 Apple 文件或 macOS 系统文件。macOS 系统文件须由使用者自行从 Apple 获取并遵守 Apple 的许可协议。

## 致谢与许可

本方案的起点是 yzddmr6 的 [onepluspad-2pro-macos](https://github.com/yzddmr6/onepluspad-2pro-macos)（BSD-2-Clause-Patent），其 README 致谢了 UniXNU、Leo Zhang 的 UniXNU-xiaomipad8pro、Droid-VM、Mesa（Turnip）、Shad0w23333 的 Adreno830、Snapintosh、SunUEFI 以及多个 SM8750 设备的社区移植。

本仓库的文档和脚本按 BSD-2-Clause-Patent 许可发布，仅供学习与个人使用。
