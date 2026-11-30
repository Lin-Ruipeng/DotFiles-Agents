#!/usr/bin/env bash
# windows-agent-kit :: UTF-8 自检
# 用法：bash encoding/verify.sh
# 设计原则：全部用「哨兵字符串比对」判定，不靠人眼看输出。
# 编码问题的特征是静默产出合法但错误的字符，人眼会漏，字符串比对不会。
set -uo pipefail

TARGET="${HOME}/.bash_env"
MARKER="# windows-agent-kit :: encoding payload"
SENT="中文哨兵文本"
pass=0; fail=0; skip=0

ok()   { printf '  \033[32m[PASS]\033[0m %s\n' "$*"; pass=$((pass+1)); }
bad()  { printf '  \033[31m[FAIL]\033[0m %s\n' "$*"; fail=$((fail+1)); }
sk()   { printf '  \033[33m[SKIP]\033[0m %s\n' "$*"; skip=$((skip+1)); }
head() { printf '\n\033[1m%s\033[0m\n' "$*"; }

printf '\033[1;36mwindows-agent-kit / encoding 自检\033[0m\n'

head "1. 载荷文件"
if [ -f "$TARGET" ]; then
  if grep -qF "$MARKER" "$TARGET"; then ok "$TARGET 存在且由本仓库管理"
  else bad "$TARGET 存在但不是本仓库写入的版本（内容不含标记）"; fi
else
  bad "$TARGET 不存在 —— 需要先运行 bash encoding/install.sh"
fi

head "2. BASH_ENV"
reg="$(powershell.exe -NoProfile -NonInteractive -Command \
  "[Environment]::GetEnvironmentVariable('BASH_ENV','User')" 2>/dev/null | tr -d '\r\n')"
if [ -n "${BASH_ENV:-}" ]; then
  ok "当前进程内 BASH_ENV=$BASH_ENV"
elif [ -n "$reg" ]; then
  bad "注册表已写入（$reg）但当前进程没有 —— Agent/IDE 还没重启，新 shell 不会自动切 UTF-8"
else
  bad "BASH_ENV 未注册"
fi

head "3. 控制台代码页"
if command -v python >/dev/null 2>&1; then
  cp_out="$(python -c "import ctypes;print(ctypes.windll.kernel32.GetConsoleOutputCP())" 2>/dev/null | tr -d '\r')"
  case "$cp_out" in
    65001) ok "GetConsoleOutputCP = 65001" ;;
    936)   bad "GetConsoleOutputCP = 936（GBK）—— 载荷未生效" ;;
    *)     bad "GetConsoleOutputCP = ${cp_out:-无}" ;;
  esac
else
  sk "无 python，跳过 kernel32 探测（下面的哨兵测试仍然有效）"
fi

head "4. 原生子进程哨兵（真正的判定标准）"
ps_out="$(powershell.exe -NoProfile -NonInteractive -Command "Write-Output '$SENT'" 2>&1 | tr -d '\r\n')"
if printf '%s' "$ps_out" | grep -qF "$SENT"; then
  ok "powershell.exe -> $ps_out"
else
  bad "powershell.exe 输出损坏 -> '$ps_out'"
fi

# 注意 //c：cygwin 会把 /c 自动改写成 Windows 路径 C:\，导致 cmd 进入交互模式而不是执行命令。
if [ -x /c/Windows/System32/cmd.exe ]; then
  cmd_out="$(cmd.exe //c "echo $SENT" 2>&1 | tr -d '\r\n')"
  if printf '%s' "$cmd_out" | grep -qF "$SENT"; then
    ok "cmd.exe //c -> $cmd_out"
  else
    bad "cmd.exe 输出损坏 -> '$cmd_out'"
  fi
else
  sk "找不到 cmd.exe"
fi

head "5. 新启子 bash 是否也自动生效（验证机制而非手动）"
if [ -f "$TARGET" ] && [ -n "$reg" ]; then
  sub="$(BASH_ENV="$reg" bash -c "powershell.exe -NoProfile -NonInteractive -Command \"Write-Output '$SENT'\"" 2>&1 | tr -d '\r\n')"
  if printf '%s' "$sub" | grep -qF "$SENT"; then
    ok "冷启动 bash -> $sub"
  else
    bad "冷启动 bash 输出损坏 -> '$sub'"
  fi
else
  sk "载荷或 BASH_ENV 缺失，跳过"
fi

head "6. git 中文文件名"
if command -v git >/dev/null 2>&1; then
  qp="$(git config --global --get core.quotepath 2>/dev/null)"
  [ "$qp" = "false" ] && ok "core.quotepath=false" || bad "core.quotepath 未设为 false（当前：'${qp:-未设置}'）"
else
  sk "无 git"
fi

printf '\n'
if [ "$fail" -eq 0 ]; then
  printf '\033[1;32m全部通过\033[0m（%d pass, %d skip）\n' "$pass" "$skip"
  exit 0
else
  printf '\033[1;31m%d 项失败\033[0m（%d pass, %d skip）\n' "$fail" "$pass" "$skip"
  exit 1
fi
