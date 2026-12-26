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

## 踩坑全记录（按阶段，全部是这次实测遇到的）

### A. 构建主机与环境

- **WSL 一开始没装**：`wsl --install -d Ubuntu-24.04 --no-launch` 要管理员（UAC），装完**必须重启一次**才生效。用 `Start-Process -FilePath wsl.exe -Verb RunAs` 提权；注意 `-Verb RunAs` 不能和 `-Wait` / `-RedirectStandardOutput` 同用（PowerShell 会报参数集歧义），直接发命令再轮询。
- **WSL 的虚拟盘默认在 C 盘**（`%LOCALAPPDATA%\wsl\{GUID}\ext4.vhdx`）；C 盘只剩 80 多 GB 而构建要 ~70 GB 时很紧。先 `wsl --terminate Ubuntu-24.04` 再 `wsl --manage Ubuntu-24.04 --move D:\WSL`（管理员，等它完成）；可用注册表 `HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss\{GUID}` 的 `BasePath` 确认。
- **`/dev/kvm`**：Win11 的 WSL2 自带嵌套虚拟化，实测可用；`HypervisorPresent=True` 而 `VirtualizationFirmwareEnabled=False` 是 Hyper-V 遮蔽的假象，**不要去 BIOS 关虚拟化**，也不用开。
- **组权限**：构建用户要进 `kvm` 组；安装还要 `plugdev`、`dialout`（WSL 里 fastboot 看不到设备十有八九是缺 plugdev），`usermod -aG plugdev,dialout,kvm builder` 后**开新 shell** 才生效。Linux 主机另要装 `tools/installer/70-*.rules` 到 `/etc/udev/rules.d/`。
- **apt 依赖**（Ubuntu 24.04 自带 Python 3.12）：`git tar cpio dpkg zstd file busybox-static qemu-system-x86 mtools python3-cryptography liblzfse1 python3-venv`。用清华源快。
- **PowerShell 执行策略**：直接跑 `.ps1` 被拒 → `powershell.exe -NoProfile -ExecutionPolicy Bypass -File xxx.ps1`。后台任务环境里 `pwsh` 不在 PATH（用 `powershell.exe`）；Windows PowerShell 没有 `tail`（用 `Select-Object -Last N`）。
- **wsl.exe 输出是 UTF-16**：在 PowerShell 里直接读会乱码——看 `wsl.exe --status` 的中文报错时别被吓到，用 `wsl -l -v` 的状态判断。
- **长时间命令**放后台、留日志；轮次/会话切换会把后台任务切掉，但文件和断点还在，重跑可续（`curl -C -`、build 复用已完成产物）。
- **不要把源码/仓库放在 `/mnt/d`（drvfs）里做 git 操作**：`git init` 会报 `chmod ... Operation not permitted`；构建源码树放 WSL 自己的文件系统（如 `/home/builder/...`）。

### B. 下载与版本对齐

- **GitHub 网络时通时不通**：`github.com` 主站常 000 / TLS 握手失败；`api.github.com`、`objects.githubusercontent.com` 相对稳；`raw.githubusercontent.com` 间歇性挂；`codeload` 很慢。替代：`gcore.jsdelivr.net`（读仓库文件）、`ghproxy.net` / `gh-proxy.com`（下 Release 附件）、API 的 releases/assets 接口（会跳 release-assets 域名）。国内 Apple CDN（`updates.cdn-apple.com`）反而 45–53 MB/s。
- **大文件龟速 + 常断**：实测 GitHub 文件 15–24 KB/s 且会 reset。用 `curl -C -` 断点续传加循环重试；**多连接分段并行不会更快**（单连接被限速）；浏览器挂 VPN 下载往往比命令行快——可以让用户帮忙下。
- **版本必须整套对齐**：上游 `main` 的 `VERSION` 是 0.16.0 时，拿 v0.15.0 的预构建包会报 `Prebuilt release does not match this repository checkout`。同版本要凑齐 7 个文件：4 个 `erhai-prebuilt-*.tar.zst`、`prebuilt-manifest.json`、`PREBUILT-SHA256SUMS`、`installer.img`（96 MiB）。新旧版本的 installer.img **SHA-256 不同**，别用旧的顶替。
- **合规闸门**：`PREBUILT-SHA256SUMS` 列出的 6 个文件必须全在场且 SHA-256 全对；缺一个就 `… is missing …`。下载后跑 `sha256sum` 对照。
- **256 GB 机型**：`--disk-gib 256`；扇区数不标准的先用 `inspect` 读 `Disk: N sectors`，再 `--disk-sectors N`。512 GB 默认即可，不要加 `--disk-gib`。
- **磁盘**：输入 ~13 GiB（Apple 系统文件，首次自动下载，密钥来自 `wkms-public.apple.com`）、输出 ~35 GiB、bundle ~22 GiB。

### C. 构建

- **源码必须用 `git clone`**：用 zip 解压的源码没有 `.git`，构建报 `git ls-files ... exit status 128`。`git clone --branch v0.16.0` 或 main。
- **`--output` 必须在源码目录之外**，否则报 `Build outside the source repository ...`。
- **改了 `--android-gib` 之后**，旧的布局相关产物要清掉（`build/desktop`、`build/BOOT.BIN`、`build/bundle-work`）再构建；build 会复用「没变」的产物，不清会按旧尺寸复用。`build/inputs` 里的 Apple 文件可以保留。
- **预构建路线（`--prebuilt`）不需要 Docker / Xcode / KDK / Apple 开发者账号**；源码构建才要。
- **构建日志长时间没输出是正常的**（desktop 在 QEMU 里组装系统盘，约 1 小时）；成功标志 `Bundle: <路径>`。
- **首次构建会从 Apple 下 ~13 GiB**（`141-*.dmg.aea` 等），完成后再 `desktop` 组装；`du -sh build` 涨到 ~50 GB 是正常的中间产物。
- **构建产物校验**：对照 `install.json` 里的 SHA-256 逐文件核对（实测 15 个文件全 PASS）；`bundle` 目录下的 `VERSION` 是 JSON（含 version / macos / disk_bytes）。
- **别动 `--development`**（给日常机开放无认证 USB root shell）。

### D. 安装（电脑路线，最容易翻车）

- **不要用 Windows 原生串口（COM）跑安装器**：Windows 版 `tools/install` 缺 `grp`/`termios`/`tty`（Unix-only），读 TOML 默认 GBK 会 `UnicodeDecodeError`（要 `PYTHONUTF8=1`）；更要命的是 **usbser + CDC ACM 在 115200 下持续大流量会随机替换字节**（实测约 0.1%：315 KB 里 341 字节不同、每次下载结果都不一样）→ 安装器的 CRC/SHA 校验必然失败。**串口部分一定要在 Linux/WSL 里跑。**
- **安装器串口是 Linux gadget**（VID:PID `1d6b:0104`，Linux Foundation composite），不是手机 ADB（`22d9:2769`）或 bootloader（`18d1:d00d`）；pyserial 过滤要带 `1d6b`。串口只有安装协议（`BEGIN/END <token>` 行），**没有交互式 shell**，不要往里面敲 shell 命令。
- **usbipd-win 5.x 语法变了**：`usbipd wsl attach` 已移除 → 管理员 `usbipd bind --busid <BUSID>`，再 `usbipd attach --busid <BUSID> --wsl`。WSL 发行版要先在运行（`wsl -d Ubuntu-24.04 -- sleep 7200` 保活），否则 “no WSL 2 distribution running”；设备要先 “Shared”。
- **usbipd 挂上后 WSL 里 fastboot 还是看不到设备** → 十有八九 builder 不在 `plugdev` 组（不是网络模式问题，NAT / mirrored 都一样）。`usermod -aG plugdev,dialout,kvm builder` + 新 shell 解决。
- **USB 掉线/“信号灯超时(121)”/“Device Descriptor Request Failed”**：先物理拔插、换 USB 口/"换数据线"、重启平板重新进 fastboot；Windows 侧用 `usbipd list` 和 `Get-PnpDevice` 看枚举状态。蓝牙/键鼠/扩展坞别和它抢口，优先机箱后置口。
- **Windows 侧 fastboot 本身可靠**（`fastboot boot installer.img` 实测秒过），但电脑路线要同一个进程同时跑 fastboot + 串口，拆主机不现实 → 整体放 WSL。
- **进入 fastboot**：音量下 + 电源 ~10 秒（或 `adb reboot bootloader`）。体检三连：`is-userspace: no`、`current-slot: a`、`unlocked: yes`。槽位是 B 时不要 `fastboot --set-active=a`，按上游 INSTALL.md（在 B 槽原厂系统里本地安装同版本完整包，让系统自己写 A 槽）。
- **安装命令必须带 `--android-gib 275`**（预览和正式都要）。漏了会报 `This bundle is for a 197526532096-byte macos partition; the plan gives 475625664512. Build one with --disk-sectors 124196864 and the --android-gib ...`。`--disk-gib` / `--disk-sectors` 只在构建时用，安装器自己读容量。
- **预览是只读的**（结尾 `Read-only plan. Add --erase-android to execute this destructive installation.` / `Returned to fastboot without issuing storage write commands.`）；确认无误才加 `--erase-android`。预览会 fastboot 启动一次 `installer.img`（96 MiB，几秒），然后等 RAM 安装器串口出现（最多 120 秒）。
- **RAM 安装器 900 秒无命令自动回 fastboot**；中途断了用同一个 bundle 和 `--work` 运行 `resume`（全新安装 `resume` 仍要带 `--erase-android`）。分区表改之前中断 → 刷回 `<WORK>/backup/current/boot_a.img`；分区表已改 → `resume`；**不要自己 `fastboot erase` 分区**。
- **安装中平板会多次重启**：不要拔线、不要按键、不要中断；预计 30–40 分钟（写入 22 GiB）。
- **成功标志**：`Installation written and boot_a verified by temporary boot + full readback. Keep the host backup.`，并且 `boot_a` 在分区表里标记为“启动成功”。之前会经历试启动验证（`boot_a`、`boot-target.img`）。
- **失败过的症状都要记**：`fastboot` 报 121/timeout、设备变成“未知 USB 设备（配置描述符请求失败）”、幽灵设备节点 → 清理（`pnputil /remove-device` 管理员）后重新插拔。安装器第一步要下 `/sys/firmware/fdt`（约 1.4 MB）做内存校验——之前 Windows 串口损坏就在这里挂了，WSL 里一次通过。
- **平板触屏安装器不能自定义分区**（固定安卓 16 GiB + macOS ~443 GiB）。屏幕上看到 “安卓 16GB / macOS 442GB” 就是默认布局，不是我们的 275/184；自定义只有电脑路线。

### E. 装好之后

- 默认账户 **`erhai` / `yzddmr6`**（自动登录）；进桌面第一件事：终端 `passwd` 改密码。`sw_vers` 应为 `27.3.1` / `26C91`。
- 不要接收 ColorOS 系统更新、不要升 ColorOS 17；以后换 macOS 版本用新 bundle 的“更新到 N”或 `tools/install update`（数据保留），命令里继续带 `--android-gib 275`，否则报 `macos partition size differs from bundle`。
- 保留整个 `<WORK>` 目录和 bundle（恢复 Android / 重装 / resume 都要）；恢复 Android 会清空数据。

### F. 这个仓库与发布流程（维护者参考）

- 在 D 盘（NTFS）直接 `git init` 会失败（`chmod ... Operation not permitted`）；先放 WSL 文件系统再同步。从 D 盘 `cp -r` 时被一个残留 `.git` 覆盖会导致 `Committer identity unknown` → 删掉 D 盘 `.git`、重设 `user.name` / `user.email`。
- 推仓库用 PAT（`POST /user/repos` 建公开仓库，`git push https://x-access-token:<PAT>@github.com/<user>/<repo>.git HEAD:main`），不要把 token 写进 remote 配置或提交里；用完提醒用户撤销。
- README 表格不渲染：可能只是浏览器缓存（强制刷新 Ctrl+F5）；若真不渲染，检查分隔行列数是否等于表头列数（6 列 → 6 个 `|---|---|`）。
- 头像上传：`share_*.png` 实际是 WebP，GitHub 会拒（“文件内容与扩展名不符”）→ 用 Pillow 转真正的 PNG，裁 500×500 再传。
- GitHub 网页中文用 Chrome 的“GitHub 中文化”扩展；桌面客户端官方英文，第三方汉化（如 kakbga/desktop-tool）升级后失效、`restore.cmd` 还原；要从开始菜单/资源管理器启动，别从命令行启动。
- **不要上传** bundle（22 GiB 且含 Apple 文件）、备份、含序列号/GUID 的日志；本仓库只放文档、参数脚本、脱敏后的分区表。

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
