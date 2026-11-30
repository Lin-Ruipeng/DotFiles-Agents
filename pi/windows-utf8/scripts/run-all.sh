#!/usr/bin/env bash
# 跑全部验收脚本并汇总。任何一项 FAIL 则退出码非 0。
# 用法: bash pi/windows-utf8/scripts/run-all.sh   （或在本目录 bash run-all.sh）
set -u
cd "$(dirname "$0")" || exit 1

total_pass=0; total_fail=0; failed_suites=()
out=$(mktemp) || exit 1
trap 'rm -f "$out"' EXIT

for s in encoding-check.sh encoding-stress.sh; do
  printf '\n########## %s ##########\n' "$s"
  bash "$s" > "$out" 2>&1
  rc=$?
  # 只显示失败明细与汇总，避免刷屏
  grep -E '^\s+FAIL  ' "$out" || true
  summary=$(grep -E '^\s+PASS=' "$out" | tail -1)
  printf '  %s\n' "${summary:-（无汇总行）}"
  p=$(printf '%s' "$summary" | sed -n 's/.*PASS=\([0-9]*\).*/\1/p')
  f=$(printf '%s' "$summary" | sed -n 's/.*FAIL=\([0-9]*\).*/\1/p')
  total_pass=$((total_pass + ${p:-0}))
  total_fail=$((total_fail + ${f:-0}))
  [ "$rc" -eq 0 ] || failed_suites+=("$s")
done

printf '\n########## 总计 ##########\n'
printf '  PASS=%d  FAIL=%d\n' "$total_pass" "$total_fail"
if [ ${#failed_suites[@]} -gt 0 ]; then
  printf '  失败套件: %s\n' "${failed_suites[*]}"
  exit 1
fi
printf '  全部通过：输出侧 UTF-8 覆盖 MSYS / Git / cmd / PS5.1 / PS7 / Python / Node。\n'
