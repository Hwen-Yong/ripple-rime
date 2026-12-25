#!/bin/bash
# 双击重新编译并启动。只管理工作区内的 Ripple 进程。
set -euo pipefail
cd "$(dirname "$0")/.."
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
dev="$PWD/build/ripple"
for folder in build build/ripple build/ripple/Cache; do
  [[ ! -L "$folder" ]] || { echo "拒绝使用链接目录 $folder"; exit 1; }
done
export CLANG_MODULE_CACHE_PATH="$dev/Cache/Modules"
export SWIFT_MODULECACHE_PATH="$CLANG_MODULE_CACHE_PATH"
mkdir -p "$dev/Cache"
if [[ ! -x "$dev/control" || tools/ripple/Control.swift -nt "$dev/control" ]]; then
  swiftc tools/ripple/Control.swift -o "$dev/control"
fi
case "${1:-run}" in
  test|stop|status) exec "$dev/control" "$1" ;;
  run|build)
    for dep in squirrel/lib/librime.1.dylib squirrel/Frameworks/Sparkle.framework squirrel/data/plum/default.yaml squirrel/data/opencc/t2s.json .cache/rime-frost/rime-frost-schemas.zip; do
      [[ -e "$dep" ]] || { echo "缺少 $dep，请参阅 docs/development.md 的 Ripple 部分"; exit 1; }
    done
    "$dev/control" stop
    if [[ -L "$dev/RippleIME.app" ]]; then python3 tools/ripple/seed.py; fi
    python3 tools/ripple/build.py
    scripts/ripple-upgrade-data.sh
    [[ "${1:-run}" == build ]] && exit 0
    ;;
  open) ;;
  *) echo "用法：$0 [run|build|open|stop|status|test]"; exit 64 ;;
esac
engine="$dev/RippleIME.app"
if [[ -L "$engine" ]]; then
  "$dev/register" refresh
  engine="$HOME/Library/Input Methods/RippleIME.app"
fi
open -g "$engine"
open "$dev/Ripple 设置.app"
