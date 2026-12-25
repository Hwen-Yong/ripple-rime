#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ ! -L build && ! -L build/release ]] || exit 1
bash scripts/build.sh --dependencies-only
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
export CLANG_MODULE_CACHE_PATH="$PWD/build/release/Modules"
export SWIFT_MODULECACHE_PATH="$CLANG_MODULE_CACHE_PATH"
exec python3 -B tools/ripple/build.py --release
