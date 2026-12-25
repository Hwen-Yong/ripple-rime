#!/bin/bash
# 独立使用项目模板和已编译的内置方案，不读取用户配置。
set -euo pipefail
cd "$(dirname "$0")/.."
sq="$PWD/squirrel"
ime="${1:-$PWD/build/ripple/RippleIME.app}"
test -f "$ime/Contents/SharedSupport/rime_frost.schema.yaml"
work=$(mktemp -d "$PWD/build/settings-test.XXXXXX")
mkdir "$work"/{Rime,Support,Cache,Logs}
cp rime/{default.custom.yaml,squirrel.custom.yaml,custom_phrase.txt} "$work/Rime/"
export CLANG_MODULE_CACHE_PATH="$PWD/build/settings-modules"
swiftc -D RIPPLE_MODEL_TEST -swift-version 5 -Onone -enable-bare-slash-regex -target arm64-apple-macos14.0 \
  -import-objc-header "$sq/sources/Squirrel-Bridging-Header.h" -I "$sq/librime/src" -I "$sq/librime/include" \
  -L "$sq/lib" -lrime.1 -Xlinker -rpath -Xlinker "$sq/lib" \
  "$sq/sources/BridgingFunctions.swift" settings/Sources/Model/*.swift settings/Tests/main.swift -o "$work/settings-tests"
"$work/settings-tests" "$work" "$ime"
