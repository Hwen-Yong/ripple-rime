#!/usr/bin/env bash
# 准备官方 Squirrel 依赖并构建独立 Ripple，不运行系统安装器。
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"

# 首次检出使用主仓库锁定的官方 Squirrel 提交。
if [ ! -f "$root/squirrel/Makefile" ]; then
  git -C "$root" submodule update --init squirrel
fi
cd "$root/squirrel"

# librime 源码只用于头文件（rime/key_table.h）；二进制用官方预编译版
if [ ! -f librime/src/rime_api_stdbool.h ]; then
  git submodule update --init --depth 1 librime
fi
if [ ! -f lib/librime.1.dylib ] || [ ! -d Frameworks/Sparkle.framework ] || [ ! -f data/plum/default.yaml ]; then
  bash action-install.sh
fi

ice="$root/.cache/rime-ice/full.zip"
if [ ! -f "$ice" ]; then
  mkdir -p "$(dirname "$ice")"
  curl -fL --retry 3 --connect-timeout 20 -o "$ice.part" https://github.com/iDvel/rime-ice/releases/latest/download/full.zip
  unzip -tq "$ice.part"
  mv "$ice.part" "$ice"
fi
exec "$root/scripts/ripple.command" build
