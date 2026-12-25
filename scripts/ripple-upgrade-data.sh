#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dev="$PWD/build/ripple"
data="$dev/Rime"
if [[ -L "$dev/RippleIME.app" ]]; then data="$HOME/Library/Ripple"; fi
[[ -d "$data/build" || -f "$data/cn_dicts/base.dict.yaml" ]] || exit 0
swiftc -parse-as-library -module-cache-path "$dev/Cache/Modules" tools/ripple/{Migration,UpgradeData}.swift -o "$dev/upgrade-data"
"$dev/upgrade-data"
