#!/usr/bin/env bash
# windows-agent-kit :: UTF-8 安装器
# 用法：bash encoding/install.sh
# 幂等，可重复执行。需要 Git Bash / Cygwin / MSYS2 环境。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${HOME}/.bash_env"
CHCP="/c/Windows/System32/chcp.com"
MARKER="# windows-agent-kit :: encoding payload"

step() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
ok()   { printf '  [ok]   %s\n' "$*"; }
warn() { printf '  [warn] %s\n' "$*"; }
bad()  { printf '  [FAIL] %s\n' "$*"; }

rc=0

if [ ! -f "$ROOT/bash_env" ]; then
  bad "找不到载荷文件 $ROOT/bash_env，请在仓库根目录下执行。"
  exit 1
fi

step "1/4 写入 shell 载荷 -> $TARGET"
if [ -f "$TARGET" ] && ! grep -qF "$MARKER" "$TARGET"; then
  bak="${TARGET}.bak-$(date +%Y%m%d-%H%M%S)"
  if cp "$TARGET" "$bak"; then
    warn "目标已存在且不是本仓库管理的文件，已备份为 $bak"
  else
    bad "备份失败，中止以免覆盖你的配置。"
    exit 1
  fi
fi
if cp "$ROOT/bash_env" "$TARGET"; then
  ok "已写入 $TARGET"
else
  bad "写入失败"
  rc=1
fi

step "2/4 注册用户环境变量 BASH_ENV"
# cygpath -m => "C:/Users/you/.bash_env"（盘符 + 正斜杠）。
# 必须是正斜杠：反斜杠在 bash 里是转义符，source 会失败。
if command -v cygpath >/dev/null 2>&1; then
  WIN_TARGET="$(cygpath -m "$TARGET")"
else
  WIN_TARGET="$(printf '%s' "$TARGET" | sed -E 's|^/([a-zA-Z])/|\1:/|')"
fi
if printf '%s' "$WIN_TARGET" | grep -q "'"; then
  bad "路径含单引号，拒绝写入以避免 PowerShell 注入：$WIN_TARGET"
  rc=1
else
  # 经环境变量传值给 PowerShell，不把路径拼进命令字符串。
  export _KIT_TARGET="$WIN_TARGET"
  if powershell.exe -NoProfile -NonInteractive -Command \
      "[Environment]::SetEnvironmentVariable('BASH_ENV', \$env:_KIT_TARGET, 'User')"; then
    got="$(powershell.exe -NoProfile -NonInteractive -Command \
      "[Environment]::GetEnvironmentVariable('BASH_ENV','User')" 2>/dev/null | tr -d '\r\n')"
    if [ "$got" = "$WIN_TARGET" ]; then
      ok "HKCU\\Environment\\BASH_ENV = $got"
    else
      bad "回读不一致：期望 $WIN_TARGET，实际 '$got'"
      rc=1
    fi
  else
    bad "写入注册表失败"
    rc=1
  fi
fi

step "3/4 git 全局 UTF-8 配置"
if command -v git >/dev/null 2>&1; then
  git config --global core.quotepath false           && ok "core.quotepath=false（中文文件名不再被转义）"
  git config --global i18n.commitEncoding utf-8      && ok "i18n.commitEncoding=utf-8"
  git config --global i18n.logOutputEncoding utf-8   && ok "i18n.logOutputEncoding=utf-8"
else
  warn "未检测到 git，跳过。"
fi

step "4/4 让当前进程立刻生效"
if [ -x "$CHCP" ]; then
  "$CHCP" 65001 >/dev/null 2>&1 && ok "当前 bash 已切到 65001" || warn "chcp 失败"
else
  warn "找不到 $CHCP"
fi
# shellcheck disable=SC1090
. "$TARGET" 2>/dev/null && ok "已 source 载荷（LANG/LC_ALL/PYTHONUTF8）"

printf '\n'
if [ "$rc" -eq 0 ]; then
  printf '\033[1;32m安装完成。\033[0m 但环境变量在进程启动时捕获，\033[1m必须完全退出并重启 Agent/IDE\033[0m 才会对新 shell 生效。\n'
  printf '重启后运行 \033[1mbash encoding/verify.sh\033[0m 自检。\n'
else
  printf '\033[1;31m安装存在失败项\033[0m，请查看上面的 [FAIL] 行。\n'
fi
exit "$rc"
