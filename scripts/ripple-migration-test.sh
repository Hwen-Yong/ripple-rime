#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/ripple/Cache/Modules
work=$(mktemp -d "$PWD/build/ripple/migration.XXXXXX")
swiftc -parse-as-library -module-cache-path build/ripple/Cache/Modules \
  tools/ripple/Migration.swift tools/ripple/tests/MigrationTest.swift -o "$work/test"
"$work/test" "$work"
