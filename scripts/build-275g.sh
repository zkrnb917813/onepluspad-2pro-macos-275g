#!/bin/bash
# 改编自: yzddmr6/onepluspad-2pro-macos (v0.16.0) 的 docs/BUILD.md
# 用途: 构建 安卓 275 GiB + macOS 184 GiB 布局的安装包（512G OPD2413）
# 用法: BASE=/path/to/erhai-macos REPO=/path/to/onepluspad-2pro-macos bash build-275g.sh
set -euo pipefail

BASE="${BASE:-$HOME/erhai-macos}"
REPO="${REPO:-$PWD}"
PREBUILT="${PREBUILT:-$BASE/prebuilt}"
INPUTS="${INPUTS:-$BASE/inputs}"
OUTPUT="${OUTPUT:-$BASE/build}"
ANDROID_GIB="${ANDROID_GIB:-275}"

cd "$REPO"
python3 -u tools/build bundle \
  --prebuilt "$PREBUILT" \
  --layout android-macos \
  --android-gib "$ANDROID_GIB" \
  --inputs "$INPUTS" \
  --output "$OUTPUT" \
  2>&1 | tee "$BASE/build-275g.log"

ls -la "$OUTPUT/bundle-android-macos/" | head -25
