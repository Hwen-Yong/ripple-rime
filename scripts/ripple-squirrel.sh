#!/bin/bash
# Track only the official branch configured in .gitmodules.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-check}
case "$mode" in
  check|try|restore) ;;
  *) echo "用法：$0 [check|try|restore]" >&2; exit 64 ;;
esac
fail() { echo "$*" >&2; exit 1; }
[[ -e squirrel/.git ]] || fail '先运行 git submodule update --init --recursive squirrel'
sq() { git -C squirrel "$@"; }
pin=$(git rev-parse HEAD:squirrel)
current=$(sq rev-parse HEAD)
branch=$(git config -f .gitmodules submodule.squirrel.branch)
url=$(git config -f .gitmodules submodule.squirrel.url)
[[ $url == https://github.com/rime/squirrel.git && $branch == master ]] || fail '请核对官方 Squirrel 来源。'

if [[ $mode != check ]]; then
  git diff --cached --quiet -- squirrel .gitmodules || fail '子模块指针或配置已暂存，停止切换。'
  git diff --quiet -- .gitmodules || fail '.gitmodules 有本地改动，停止切换。'
  [[ -z $(sq status --porcelain --ignore-submodules=none) ]] || fail 'squirrel 有本地改动，停止切换。'
  if sq symbolic-ref -q HEAD >/dev/null; then fail 'squirrel 当前在本地分支上，停止切换。'; fi
fi

if [[ $mode == restore ]]; then
  if [[ $current != "$pin" ]]; then
    sq merge-base --is-ancestor "$current" "refs/remotes/origin/$branch" ||
      fail '当前提交不在已知上游历史中，请先确认本地提交已保留。'
  fi
  git submodule update --init --checkout --recursive -- squirrel
  echo "已恢复 Ripple 锁定的版本 ${pin:0:12}"
  exit 0
fi

[[ $(sq remote get-url origin) == "$url" ]] || fail '子模块 origin 与 .gitmodules 不一致，请先核对。'
sq fetch --no-tags --no-recurse-submodules origin "refs/heads/$branch:refs/remotes/origin/$branch"
target=$(sq rev-parse "refs/remotes/origin/$branch")
echo "Ripple 锁定 ${pin:0:12}，当前检出 ${current:0:12}，官方上游 $branch ${target:0:12}"
if [[ $pin != "$target" ]]; then
  sq merge-base --is-ancestor "$pin" "$target" || fail '上游历史发生分叉或回退，需手动核对。'
  sq log --oneline "$pin..$target"
  sq diff --stat "$pin" "$target"
else
  echo '官方上游已同步。'
fi

[[ $mode != check ]] || exit 0

[[ $current == "$pin" ]] || fail '已检出其他版本，先确认或恢复后再试。'
[[ $pin != "$target" ]] || exit 0
sq checkout --detach --no-overwrite-ignore "$target"
sq submodule update --init --recursive --checkout
echo '已试用上游提交，尚未暂存。请检查依赖变化并运行 Ripple 构建和测试。'
