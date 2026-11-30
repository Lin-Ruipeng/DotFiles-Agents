#!/usr/bin/env bash
# windows-agent-kit :: UTF-8 撤销
# 用法：bash encoding/uninstall.sh
# 只清理本仓库写入的内容；若 ~/.bash_env 是别人的文件则原样保留。
set -uo pipefail

TARGET="${HOME}/.bash_env"
MARKER="# windows-agent-kit :: encoding payload"

ok()   { printf '  [ok]   %s\n' "$*"; }
warn() { printf '  [warn] %s\n' "$*"; }

printf '\n== 1/3 移除用户环境变量 BASH_ENV\n'
export _KIT_EMPTY=""
powershell.exe -NoProfile -NonInteractive -Command \
  "[Environment]::SetEnvironmentVariable('BASH_ENV', \$null, 'User')" \
  && ok "已从 HKCU\\Environment 删除" || warn "删除失败（可能本就没设）"

printf '\n== 2/3 处理 %s\n' "$TARGET"
if [ -f "$TARGET" ] && grep -qF "$MARKER" "$TARGET"; then
  latest="$(ls -1t "${TARGET}.bak-"* 2>/dev/null | head -1)"
  rm -f "$TARGET" && ok "已删除（本仓库写入的文件）"
  if [ -n "${latest:-}" ]; then
    printf '  发现安装前备份 %s，如需恢复：cp "%s" "%s"\n' "$latest" "$latest" "$TARGET"
  fi
elif [ -f "$TARGET" ]; then
  warn "文件存在但不是本仓库写入的，保留不动。"
else
  ok "文件不存在，无需处理。"
fi

printf '\n== 3/3 git 全局配置（保留，这些是无害的正确设置）\n'
printf '  如需一并回滚：\n'
printf '    git config --global --unset core.quotepath\n'
printf '    git config --global --unset i18n.commitEncoding\n'
printf '    git config --global --unset i18n.logOutputEncoding\n'

printf '\n完全退出并重启 Agent/IDE 后，代码页回到系统默认（zh-CN 为 936）。\n'
