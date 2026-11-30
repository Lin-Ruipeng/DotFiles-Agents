#!/usr/bin/env bash
# 校验 pi 的 4 个推荐插件是否装好、已知冲突插件未被安装、关键配置没被覆盖。
# 用法: bash pi/plugins/verify.sh
set -u
cd "$(dirname "$0")/../.." || exit 1

EXPECTED=(pi-subagents pi-web-access @plannotator/pi-extension cc-safety-net)
FORBIDDEN=(billion-context)
SETTINGS="$HOME/.pi/agent/settings.json"
PASS=0; FAIL=0

ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s  <-- %s\n' "$1" "$2"; }

echo "=== pi 插件校验 ==="
if ! command -v pi >/dev/null 2>&1; then
  echo "  FAIL  pi 不在 PATH"; exit 1
fi
list=$(pi list 2>&1)

for p in "${EXPECTED[@]}"; do
  if grep -qF "npm:$p" <<<"$list"; then ok "已安装 $p"; else bad "已安装 $p" "pi list 里没有"; fi
done

# 已知会与其它插件冲突的，必须不存在
for p in "${FORBIDDEN[@]}"; do
  if grep -qF "npm:$p" <<<"$list"; then
    bad "未安装 $p（已知冲突）" "又装上了，会话行为会打架；用 pi remove npm:$p 移除"
  else
    ok "未安装 $p（已知冲突）"
  fi
done

# settings.json 里必须同时有 packages 和 shellCommandPrefix
if [ -f "$SETTINGS" ]; then
  ok "settings.json 存在"
  grep -qF 'shellCommandPrefix' "$SETTINGS" && ok "shellCommandPrefix 未被覆盖" \
    || bad "shellCommandPrefix 未被覆盖" "被插件安装抹掉了，重跑 pi/setup.ps1"
  # 只看 packages 数组本身，别把 extensionChangelogVersions 里的 "npm:..." 也数进来
  parsed=$(cd "$(dirname "$SETTINGS")" && node -e '
    const s = require("./settings.json");
    const want = process.argv.slice(1);
    const have = (s.packages || []).map(x => String(x).replace(/^npm:/, ""));
    console.log(want.filter(w => !have.includes(w)).join(",") + "|" + have.length);
  ' "${EXPECTED[@]}")
  missing=${parsed%%|*}; n=${parsed##*|}
  if [ -z "$missing" ] && [ "$n" -eq "${#EXPECTED[@]}" ]; then
    ok "settings.json 的 packages 与清单一致（$n 个）"
  else
    bad "settings.json 的 packages 与清单一致" "缺[$missing]，共 $n 个"
  fi
else
  bad "settings.json 存在" "找不到 $SETTINGS"
fi

# 关键依赖：node-pty 的安装脚本被 npm 拦了，但预编译产物可用
PTY="$HOME/.pi/agent/npm/node_modules/node-pty"
if [ -d "$PTY" ]; then
  if (cd "$PTY" && node -e "require('node-pty')" 2>/dev/null); then
    ok "node-pty 可加载（prebuilds 生效）"
  else
    bad "node-pty 可加载" "plannotator 的网页终端可能不可用（计划审批本身不受影响）"
  fi
else
  echo "  INFO  node-pty 未安装（不影响本清单的 4 个包）"
fi

printf '\n  PASS=%d  FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
echo "  插件校验通过。重载 pi 后可验工具增长：pi --mode json --print \"ok\" | grep -o subagent | head -1"
