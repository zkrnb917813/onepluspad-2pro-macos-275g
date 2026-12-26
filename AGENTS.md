# AGENTS.md — 给 AI 助手的速查

本文件写给接手本仓库的 AI 助手：把「安卓 275 GiB + macOS 184 GiB」分区方案
在另一台一加平板 2 Pro 上复现出来，需要知道的事实、命令和坑。

**先读 [README.md](README.md) 和上游 [AGENTS-INSTALL.md](https://github.com/yzddmr6/onepluspad-2pro-macos/blob/main/docs/AGENT-INSTALL.md)。**
本仓库只有分区参数和实测记录；移植本身（内核、驱动、构建/安装工具）全部来自上游 yzddmr6。

## 一句话方案

512 GB 的 OPD2413，用**电脑路线**构建并安装：

```
--layout android-macos --android-gib 275
```

结果：`userdata` 275 GiB（295,279,001,600 字节），`macos` 184 GiB（197,526,532,096 字节）。
**这两个值构建和安装两次都要传**；只传一次会在安装预览报
`This bundle is for a …-byte macos partition; the plan gives …`。

## 前提（缺一不可）

- 一加平板 2 Pro **OPD2413**，512 GB（124,196,864 扇区 × 4096 字节），12/16 GB 内存；
- Bootloader **已解锁**，活动槽 **A**（`fastboot getvar current-slot` 为 `a`）；
- 原厂 ColorOS 15 / 16；**不要升级 ColorOS 17**，装好后**不要**在安卓里接收系统更新；
- 全新安装会清空平板全部数据（只备份分区表和启动分区，不备份文件）——动手前让用户确认并自行备份；
- 需要一台能跑 **x86_64 Linux + /dev/kvm + Python 3.12** 的电脑（实测 WSL2 Ubuntu 24.04 可行），或一台 Linux 主机。

## 构建

源码与预构建包用上游 v0.16.0（或更新版本，见 Release）：

```sh
# 预构建路线：不需要 Docker / Xcode / KDK / Apple 开发者账号
python3 -u tools/build bundle --prebuilt /path/to/prebuilt \
  --layout android-macos --android-gib 275 \
  --inputs /path/to/inputs --output /path/to/build
```

- `--prebuilt` 六件套（四个 `.tar.zst` + `prebuilt-manifest.json` + `PREBUILT-SHA256SUMS`）
  来自上游 Release；本地目录传 `--prebuilt <目录>`，否则用 `--prebuilt auto` 自动下载。
- **512 GB 机型不用加 `--disk-gib`**（默认 512）；256 GB 机型要加 `--disk-gib 256`
  （扇区数不标准时用 `--disk-sectors N`，先 inspect 读出）。
- 输入目录要留约 13 GiB 给 Apple 系统文件（首次构建自动从 `updates.cdn-apple.com` 下载，
  密钥来自 `wkms-public.apple.com`）；输出目录约 35 GiB；产物 bundle 约 22 GiB。
- 构建环境依赖：`git tar cpio dpkg zstd file busybox-static qemu-system-x86 mtools
  python3-cryptography liblzfse1 python3-venv`，`/dev/kvm` 可读写且当前用户在 `kvm` 组。
- 产物在 `<output>/bundle-android-macos/`。**含 Apple 文件和账户数据，禁止上传、分发、发我。**

## 安装（电脑路线）

1. 平板进 bootloader fastboot（音量下+电源约 10 秒），连线后核对：

   ```sh
   fastboot devices
   fastboot -s <SERIAL> getvar is-userspace   # 应为 no
   fastboot -s <SERIAL> getvar current-slot   # 应为 a
   fastboot -s <SERIAL> getvar unlocked       # 应为 yes
   ```

2. **先预览**（只读，不写盘，命令里必须有 `--android-gib 275`）：

   ```sh
   python3 tools/install --serial <SERIAL> \
     --bundle <output>/bundle-android-macos \
     --layout android-macos --android-gib 275 --work <WORK>
   ```

   预览里确认：`userdata` = 295,279,001,600 字节、`macos` = 197,526,532,096 字节，
   最后一行是 `Read-only plan. Add --erase-android to execute this destructive installation.`。
   得到用户**明确同意**后再执行。

3. 正式执行（加 `--erase-android`，会清空全部数据）：

   ```sh
   python3 tools/install --serial <SERIAL> \
     --bundle <output>/bundle-android-macos \
     --layout android-macos --android-gib 275 --work <WORK> --erase-android
   ```

4. 成功标志：`Installation written and boot_a verified by temporary boot + full readback.
   Keep the host backup.`，并且 `boot_a` 在分区表里被标记为“启动成功”。
   全程约 30–40 分钟，平板会自己重启几次，**不要拔线、不要按键、不要中断**。

5. 完成后首次启动：UniXNU 启动菜单 5 秒后进 macOS 27.3.1（26C91）。
   默认账户 **`erhai` / `yzddmr6`**（公开的默认密码）；进桌面后用“终端”跑 `passwd` 让用户改掉。

6. **保留整个 `<WORK>` 目录和 bundle**：以后 `update`、恢复 Android、`resume` 都要用。

## 实测踩过的坑（Windows + WSL2 环境）

- **udev / 权限**：WSL 里 fastboot 看不到设备 → 把用户加进 `plugdev`、`dialout`、`kvm` 组
  （`usermod -aG plugdev,dialout,kvm builder`），再开新的 shell；Linux 主机需装
  `tools/installer/70-*.rules` 到 `/etc/udev/rules.d/`。
- **USB 透传（Windows）**：usbipd-win 5.x 语法变成
  `usbipd bind --busid <BUSID>`（管理员）→ `usbipd attach --busid <BUSID> --wsl`；
  WSL 发行版**必须先处于运行状态**（可用 `wsl -d Ubuntu-24.04 -- sleep 7200` 保活）。
  fastboot 状态设备 `18d1:d00d`，RAM 安装器设备是 Linux gadget `1d6b:0104`（CDC ACM + NCM）。
- **不要用 Windows 原生串口（COM）跑安装器**：11 万波特下 usbser/CDC ACM 会随机替换字节
  （实测两千字节丢几个），安装器校验必然失败；电脑路线请在 Linux/WSL 里跑。
- **RAM 安装器空闲超时**：安装器启动后 900 秒没有命令会自动回 fastboot；中途断了用同样的
  bundle 和 `--work` 运行 `resume`（全新安装要带 `--erase-android`）。
- **中断恢复**：分区表没改前中断 → 刷回 `<WORK>/backup/current/boot_a.img` 再重启；
  分区表已改 → `resume`；不要自己 `fastboot erase` 分区。
- **换 macOS 大版本**：用新版本 bundle 的“更新到 N”或 `tools/install update`，数据保留；
  换版本时命令里要继续带 `--android-gib 275`，否则会报分区大小不符。
- **256 GB 机型的扇区数不统一**：先让平板进 fastboot，用官方 `installer.img` 跑只读
  `inspect` 读出 `Disk: N sectors`，再决定 `--disk-gib 256` 或 `--disk-sectors N`。

## 红线（照做，别问为什么）

- ❌ 不要给 Bootloader 上锁——会变砖；恢复原厂 Android 后 Bootloader 也保持解锁。
- ❌ 不要在 ColorOS 里接收系统更新，更不要升级到 ColorOS 17（会破坏启动菜单/进不了 fastboot）。
- ❌ 不要擦除 `boot_a`（本机 ABL 在没有 AVB 尾部时拒绝 `fastboot boot`，安装器就起不来）。
- ❌ 不要在 fastbootd 里跑安装器（`is-userspace: yes` 时先 `fastboot reboot bootloader`）。
- ❌ 不要加 `--development` 构建给日常机用（会开无认证 USB root shell）。
- ❌ 不要把 bundle、备份、含序列号的日志上传或发给别人。

## 耗时参考（实测）

| 步骤 | 时间 |
|---|---|
| 下载 Apple 系统文件 13 GiB（国内 CDN） | 约 5 分钟（45–53 MB/s） |
| QEMU 组装系统盘 | 约 1 小时 |
| 打包 + 校验 | 几分钟 |
| 电脑路线安装（改分区表 + 刷 22 GiB） | 约 30–40 分钟 |

## 许可

本仓库文档与脚本按 BSD-2-Clause-Patent 发布，仅供学习与个人使用；上游版权声明见 [NOTICE](NOTICE)。
