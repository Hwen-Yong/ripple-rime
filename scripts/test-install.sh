#!/bin/bash
# 仅在临时目录验证注册和冲突保护。
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 0 || ( $# == 1 && $1 == --ripple ) ]] || exit 64
exec scripts/ripple-register.sh test
