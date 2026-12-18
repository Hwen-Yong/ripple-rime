#!/bin/bash
# 让上游的卷轴用例使用 Ripple 的面板源码和资源。
set -euo pipefail
cd "$(dirname "$0")/.."
dev="$PWD/build/ripple"
shared="$dev/RippleIME.app/Contents/SharedSupport"
test -d "$shared"
export CLANG_MODULE_CACHE_PATH="$dev/Cache/Modules"
RIPPLE_PANEL="$(mktemp -d "$dev/panel.XXXXXX")"
export RIPPLE_PANEL
export HARNESS_WORK="$RIPPLE_PANEL/run"
export RIPPLE_SHARED="$shared"
export RIPPLE_SOURCE="$dev/RippleIME"
cd squirrel
sed -e 's|^cd .*|:|' -e 's|^shared=.*|shared="$RIPPLE_SHARED"|' \
    -e 's|bash tests/scroll_mode/build-harness.sh|bash "$RIPPLE_PANEL/compile.sh"|' \
    tests/scroll_mode/run.sh > "$RIPPLE_PANEL/run.sh"
sed -e 's|^cd .*|:|' -e 's|  sources/{|  "$RIPPLE_SOURCE"/{|' \
    tests/scroll_mode/build-harness.sh > "$RIPPLE_PANEL/compile.sh"
bash "$RIPPLE_PANEL/run.sh"
