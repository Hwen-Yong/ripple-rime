#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dev="$PWD/build/ripple"
swiftc -parse-as-library -module-cache-path "$dev/Cache/Modules" tools/ripple/{Runtime,IconImage,MenuIcon,IconTest}.swift "$dev/RippleSettings/Paths.swift" -o "$dev/icon-test"
"$dev/icon-test"
