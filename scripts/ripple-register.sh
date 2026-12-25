#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dev="$PWD/build/ripple"
export CLANG_MODULE_CACHE_PATH="$dev/Cache/Modules"
swiftc -parse-as-library tools/ripple/Register.swift -o "$dev/register"
if [[ ${1:-} == test ]]; then exec "$dev/register" test; fi
[[ $# == 0 ]] || exit 64
"$dev/register" test
scripts/ripple.command stop
python3 tools/ripple/seed.py
"$dev/register" install
scripts/ripple-upgrade-data.sh
scripts/ripple.command open
