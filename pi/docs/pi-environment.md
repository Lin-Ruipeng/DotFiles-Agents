# 本机 pi 环境档案

记录 2026-11 这台机器上的实际状态，用于换机对照。全部通过命令读取，不是回忆。

## 版本与路径

| 项 | 值 |
|---|---|
| pi | `1.7.0`（另有旧版 `1.6.0` 保留在 releases 下） |
| 安装路径 | `C:\Users\likes\.pi\agent\install\releases\1.7.0\node_modules\@earendil-works\pi-coding-agent` |
| agent 目录 | `C:\Users\likes\.pi\agent` |
| 启动器 | `C:\Users\likes\.pi\agent\bin\pi.cmd` → `pi-launcher.js` |
| 附带工具 | `bin\fd.exe`、`bin\rg.exe` |

## 运行时

| 组件 | 版本 |
|---|---|
| Windows | `10.0.26300.10075` |
| Git Bash / MSYS | `MINGW64_NT-10.0-26300`，`bash 5.3.15(2)`，`MSYSTEM=UCRT64` |
| Git | `2.56.1.windows.1` |
| Node | `v26.13.1` |
| Python | `3.15.2` |
| PowerShell 7 | `7.6.10` |
| 终端 | Windows Terminal 1.25（`Microsoft.WindowsTerminal_1.25.3131.0`） |

## 进程链（命令实际怎么跑起来的）

```
explorer.exe
└─ WindowsTerminal.exe
   └─ pwsh.exe 7.6.10
      └─ cmd.exe /c pi.cmd
         └─ node.exe pi-launcher.js
            └─ node.exe pi-coding-agent 1.7.0
               └─ bash.exe -c "<命令>"     ← 无 TTY，stdio = ignore/pipe/pipe
```

推论：环境里的 `WT_SESSION` 只是继承痕迹；命令并不跑在 Windows Terminal 的控制台里。

## 配置

`~/.pi/agent/settings.json`（已加 UTF-8 前缀）：

```json
{
  "lastChangelogVersion": "1.7.0",
  "defaultProvider": "deepseek",
  "defaultModel": "deepseek-flash",
  "defaultThinkingLevel": "max",
  "packages": [
    "npm:pi-subagents",
    "npm:pi-web-access",
    "npm:@plannotator/pi-extension",
    "npm:cc-safety-net"
  ],
  "shellCommandPrefix": "chcp.com 65001 >/dev/null 2>&1 || true"
}
```

- 认证：`auth.json` 中仅 `deepseek`（api_key）—— **不入库**
- 模型：`models-store.json` 中 `deepseek-flash`（`api: openai-completions`，`baseUrl: https://api.deepseek.com`，支持 text+image，`thinkingLevelMap` 含 `max`）
- 项目级 `.pi/settings.json`：无（`~/.pi` 下只有 `agent/`）

## 插件 / 扩展

| 项 | 状态 |
|---|---|
| 第三方包 `packages` | **4 个**（pi-subagents / pi-web-access / @plannotator/pi-extension / cc-safety-net），安装于 `~/.pi/agent/npm/`，见 [../plugins/README.md](../plugins/README.md) |
| 内建扩展（默认加载） | `builtin:mcp`、`builtin:llama.cpp`、`builtin:codemode`、`builtin:tool-search` |
| 内建扩展的工具 | `mcp` / `codemode` / `tool_search` 默认注册为**未激活**，需在 `defaultTools` 显式开启 |
| 已移除 | `billion-context`（上下文压缩，与其它插件冲突；改用内置 `/compact`） |
| 可用工具 | 装插件前 4 个：`read`、`bash`、`edit`、`write`；装完并重载后 **9 个**（+`subagent`、`web_search`、`source_check`、`fetch_content`、`get_search_content`） |
| 存在但未启用 | `powershell`、`grep`、`find`、`ls` |
| MCP 服务器 | 无（无 `mcp.json`） |
| 主题 / 提示模板 | 无自定义 |
| 技能 | `~/.agents/skills` 下 39 个目录；本次会话注入 15 个可自动触发 |

## 复核命令

```bash
# 版本
cat ~/.pi/agent/settings.json
ls ~/.pi/agent/install/releases
ls ~/.pi/agent/install/releases/*/node_modules/@earendil-works/pi-coding-agent/dist/extensions

# 工具与扩展是否启用
grep -n "defaultTools" ~/.pi/agent/settings.json
ls ~/.pi/agent/extensions ~/.pi/agent/packages 2>/dev/null || echo "无第三方包"

# 技能
ls ~/.agents/skills | wc -l

# 进程链：取当前 bash 的 Windows PID，再向上遍历父进程
PI_WPID=$(cat /proc/$$/winpid) pwsh -NoProfile -Command '
  $p = Get-CimInstance Win32_Process -Filter "ProcessId=$env:PI_WPID"
  for ($i=0; $i -lt 6; $i++) {
    if (-not $p) { break }
    "{0}`t{1}" -f $p.ProcessId, $p.Name
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ParentProcessId)"
  }'
# 本机输出：bash.exe → bash.exe → node.exe → node.exe → cmd.exe → pwsh.exe
```

## 备注

- `~/.pi` 目录同时是 pi 的 agent 目录（`~/.pi/agent`）—— 不要把本仓库放进 `~/.pi/`，避免混进 pi 的资源扫描路径。
- 本仓库位置：`C:\Users\likes\Documents\Code\DotFiles-Agents`。
