#!/bin/bash
# 改编自: yzddmr6/onepluspad-2pro-macos (v0.16.0) 的 docs/BUILD.md
# 用途: 安装 安卓 275 GiB + macOS 184 GiB 布局。
# 默认只做只读预览；加上 --execute-destructive 才会真正写入（清空全部数据）。
# 用法: SERIAL=xxxx BUNDLE=/path/to/bundle-android-macos WORK=/path/to/work bash install-275g.sh
set -euo pipefail

SERIAL="${SERIAL:?需要 SERIAL（fastboot devices 显示的序列号）}"
BUNDLE="${BUNDLE:?需要 BUNDLE（bundle-android-macos 目录）}"
WORK="${WORK:?需要 WORK（新的工作目录）}"
ANDROID_GIB="${ANDROID_GIB:-275}"
REPO="${REPO:-$PWD}"

ARGS=(--serial "$SERIAL" --bundle "$BUNDLE" --layout android-macos \
  --android-gib "$ANDROID_GIB" --work "$WORK")

cd "$REPO"
if [ "${1:-}" = "--execute-destructive" ]; then
  echo ">>> 将清空平板全部数据后安装："
  python3 -u tools/install "${ARGS[@]}" --erase-android 2>&1 | tee "$WORK/install.log"
else
  echo ">>> 只读预览（不写盘）。确认无误后加 --execute-destructive 重新运行。"
  python3 -u tools/install "${ARGS[@]}" 2>&1 | tee "$WORK/preview.log"
fi
