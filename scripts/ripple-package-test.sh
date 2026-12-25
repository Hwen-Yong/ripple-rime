#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dmg=${1:?provide a Ripple DMG}
work=$(mktemp -d "$PWD/build/release/test.XXXXXX")
mount="$work/volume"
mkdir "$mount" "$work/log" "$work/cache"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$dmg" >/dev/null
trap 'hdiutil detach "$mount" >/dev/null' EXIT
app="$mount/安装涟漪输入法.app"
codesign --verify --strict --deep "$app"
swiftc -parse-as-library -D INSTALL_TEST -module-cache-path build/release/Modules \
  tools/ripple/Installer.swift tools/ripple/SignedPreset.swift tools/ripple/tests/InstallerTest.swift -o "$work/test"
home="$work/home"
"$work/test" "$home" "$app/Contents/Resources"
ime="$home/Library/Input Methods/RippleIME.app/Contents"
ui="$home/Applications/Ripple 设置.app/Contents"
# Check operational identifiers separately from author credits in About and licensing.
for executable in "$ui"/MacOS/* "$ime"/MacOS/* "$app"/Contents/MacOS/*; do
  if LC_ALL=C grep -aEq 'im[.]rime[.]|[A-Z]+_RIME_DIR|rime-ice[.]sh|/Library/Input Methods/Squirrel[.]app' "$executable"; then
    echo "发现旧安装路径或标识符：$executable" >&2
    exit 1
  fi
done
test "$(plutil -extract CFBundleIdentifier raw "$ui/Info.plist")" = com.hwen.Ripple.Settings
test "$(plutil -extract CFBundleIdentifier raw "$ime/Info.plist")" = com.hwen.inputmethod.Ripple
if grep -En 'Library/Rime|鼠须管设置' "$app"/Contents/Resources/Defaults/*; then exit 1; fi
for binary in "$ime"/MacOS/* "$ui"/MacOS/* "$app"/Contents/MacOS/* "$ime"/Frameworks/{,rime-plugins/}*.dylib "$ui"/Frameworks/*.dylib; do
  lipo -verify_arch arm64 "$binary"
  otool -arch arm64 -L "$binary" | tail -n +2 >>"$work/links"
done
if grep -Ev '^[[:space:]]+(/usr/lib/|/System/Library/|@rpath/|@loader_path/|@executable_path/)' "$work/links"; then exit 1; fi
if find "$ime" "$ui" \( -name '*.userdb' -o -name user.yaml -o -name installation.yaml -o -name .DS_Store \) | grep .; then exit 1; fi
clang -DRIPPLE_PACKAGE_TEST -I squirrel/librime/dist/include tools/rime-smoke.c -L "$ime/Frameworks" -lrime.1 \
  -Wl,-rpath,"$ime/Frameworks" -o "$work/smoke"
cd "$work"
PATH=/usr/bin:/bin HOME="$home" RIPPLE_TEST_STAGING="$work/cache" ./smoke "$ime/SharedSupport" \
  "$home/Library/Ripple" "$work/log" nihao shijie 'shi{Page_Down}' | tee result
grep -q 'schema: rime_frost ' result
grep -q 'nihao.*你好' result
grep -q 'shijie.*世界' result
grep -q 'page 2:' result
test -s cache/default.yaml
test -s cache/squirrel.yaml
test ! -e "$home/Library/Ripple/build"
