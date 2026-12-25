#!/bin/bash
# Adapted from tarnish233/squirrel tests/scroll_mode at bb37e66.
set -euo pipefail
cd "$(dirname "$0")/../squirrel"
root=$PWD
dev="$(dirname "$PWD")/build/ripple"
shared="$dev/RippleIME.app/Contents/SharedSupport"
test -d "$shared"
export CLANG_MODULE_CACHE_PATH="$dev/Cache/Modules"
work=$(mktemp -d "$dev/panel.XXXXXX")
mkdir -p "$work/user" "$work/log" "$work/out"
cat > "$work/user/default.custom.yaml" <<'YAML'
patch:
  menu/page_size: 5
  schema_list:
    - schema: luna_pinyin_simp
YAML
cat > "$work/user/squirrel.custom.yaml" <<'YAML'
patch:
  status_icon/show: false
  style/candidate_list_layout: linear
  style/scroll_mode/enable: true
  style/scroll_mode/max_rows: 4
  # keep the test panel invisible on screen; snapshots are rendered offscreen
  style/alpha: 0
YAML

swiftc -swift-version 5 -Onone -enable-bare-slash-regex \
  -import-objc-header sources/Squirrel-Bridging-Header.h -I librime/src -I librime/include \
  -L lib -lrime.1 -F Frameworks -framework Sparkle \
  -framework AppKit -framework InputMethodKit -framework Carbon -framework UserNotifications \
  -Xlinker -rpath -Xlinker "$root/lib" -Xlinker -rpath -Xlinker "$root/Frameworks" \
  "$dev/RippleIME"/{BridgingFunctions,InputSource,MacOSKeyCodes,ReservedProperty,SquirrelApplicationDelegate,SquirrelConfig,SquirrelInputController,SquirrelPanel,SquirrelScrollMode,SquirrelTheme,SquirrelView}.swift \
  ../tools/ripple/tests/main.swift -o "$work/harness" 2>&1 | { grep -v -E "SwiftUICore|^ld: warning: Could not parse" || true; }
test -x "$work/harness"


HARNESS_USER_DIR="$work/user" HARNESS_LOG_DIR="$work/log" HARNESS_OUT_DIR="$work/out" \
HARNESS_APP_DIR="$work" HARNESS_SHARED_DIR="$shared" "$work/harness"

# Visual variant: preedit inside the panel, paging arrows, long candidates.
mkdir -p "$work/visual/user" "$work/visual/log" "$work/visual/out"
cp "$work/user/default.custom.yaml" "$work/visual/user/"
cat > "$work/visual/user/squirrel.custom.yaml" <<'YAML'
patch:
  status_icon/show: false
  style/candidate_list_layout: linear
  style/scroll_mode/enable: true
  style/inline_preedit: false
  style/show_paging: true
  style/alpha: 0
YAML
HARNESS_VARIANT=visual HARNESS_USER_DIR="$work/visual/user" HARNESS_LOG_DIR="$work/visual/log" HARNESS_OUT_DIR="$work/visual/out" \
HARNESS_APP_DIR="$work" HARNESS_SHARED_DIR="$shared" "$work/harness"
