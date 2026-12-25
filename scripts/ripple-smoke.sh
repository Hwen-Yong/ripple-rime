#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
dev="$PWD/build/ripple"
ime="$dev/RippleIME.app/Contents"
shared="$ime/SharedSupport"
work=$(mktemp -d "$dev/test.XXXXXX")
mkdir "$work/log" "$work/user" "$work/staging"
data="$dev/Rime"
if [[ -L "$dev/RippleIME.app" ]]; then data="$HOME/Library/Ripple"; fi
[[ -d "$data" && ! -L "$data" ]] || exit 1
rsync -a --exclude 'build/' --exclude '*.userdb*' --exclude 'sync/' --exclude 'installation.yaml' "$data/" "$work/user/"
clang -O1 -I squirrel/librime/dist/include tools/rime-smoke.c -L "$ime/Frameworks" -lrime.1 -Wl,-rpath,"$ime/Frameworks" -o "$work/smoke"
if [[ $# -eq 0 ]]; then set -- nihao shijie 'shi{Page_Down}'; fi
RIPPLE_TEST_STAGING="$work/staging" "$work/smoke" "$shared" "$work/user" "$work/log" "$@"
test -s "$work/staging/default.yaml"
test ! -d "$work/user/build"
if grep -q '^E' "$work"/log/*.ERROR 2>/dev/null; then echo "部署异常，查看 $work/log"; exit 1; fi
echo "测试目录 $work"
