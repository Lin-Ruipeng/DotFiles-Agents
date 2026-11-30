# pi

`@earendil-works/pi-coding-agent` 的配置与问题记录。

## 装在哪

| 项 | 值 |
|---|---|
| 版本 | `1.7.0`（旧版 `1.6.0` 保留在 releases 下） |
| 安装路径 | `C:\Users\likes\.pi\agent\install\releases\1.7.0\node_modules\@earendil-works\pi-coding-agent` |
| agent 目录 | `C:\Users\likes\.pi\agent` |
| 启动器 | `C:\Users\likes\.pi\agent\bin\pi.cmd` → `pi-launcher.js` |
| 运行方式 | 原生 Windows 进程；终端 Windows Terminal + pwsh 7；命令由 Git Bash 执行 |

## 配置了什么

`~/.pi/agent/settings.json` → [settings/settings.snippet.json](settings/settings.snippet.json)

| 键 | 值 | 作用 |
|---|---|---|
| `defaultProvider` / `defaultModel` | `deepseek` / `deepseek-flash` | 默认模型 |
| `defaultThinkingLevel` | `max` | 默认思考等级 |
| `packages` | 4 个（见下表） | 已装推荐插件 |
| `shellCommandPrefix` | `chcp.com 65001 >/dev/null 2>&1 \|\| true` | **每条命令前把控制台代码页设为 UTF-8**，见 [windows-utf8/](windows-utf8/README.md) |

安装/修补：`powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1`（在 `pi/` 目录下运行；幂等，先备份；`-DryRun` 只检查）。

## 推荐插件（4 个，已在本机安装）

只装“装完立刻有感”的，不装功能重叠的。详见 [plugins/README.md](plugins/README.md)。

| 包 | 一句话理由 |
|---|---|
| `pi-subagents` | 把活拆给子代理并行做，长任务不占主会话上下文 |
| `pi-web-access` | 从“只能读本地文件”升级到“能查证 / 抓网页 / 读 PDF” |
| `@plannotator/pi-extension` | 计划先在浏览器里看、批注、批准，再让 Agent 动手 |
| `cc-safety-net` | 拦住 `rm -rf`、读密钥这类不可逆操作 |

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File pi/plugins/install-plugins.ps1   # 幂等安装
bash pi/plugins/verify.sh                                                            # 期望 PASS=9 FAIL=0
```

有意不装的（重叠或冲突）：`billion-context`（装过已移除，与其它插件打架；压缩用内置 `/compact`）、`context-mode`、`@tintinweb/pi-subagents`、`pi-simplify`、`@narumitw/pi-plan-mode`、`pi-memory`、`pi-lens`。

## 工具与扩展现状

| 项 | 状态 |
|---|---|
| 可用工具 | 装插件前 4 个：`read`、`bash`、`edit`、`write`；装完并重载后 **9 个**（+`subagent`、`web_search`、`source_check`、`fetch_content`、`get_search_content`） |
| 第三方包 | 4 个（见上表），由 `pi list` 校验 |
| 内建但未启用 | `powershell`、`grep`、`find`、`ls`、`codemode`、`tool_search` |
| 内建扩展（默认加载） | `builtin:mcp`、`builtin:llama.cpp`、`builtin:codemode`、`builtin:tool-search` |
| MCP 服务器 | 无（无 `mcp.json`） |
| 技能 | `~/.agents/skills` 下 39 个目录，本次注入 15 个 |

想让模型直接用 PowerShell：`"defaultTools": ["read", "bash", "edit", "write", "+powershell"]`。

## 已知问题

| 问题 | 记录 |
|---|---|
| Windows 上 `bash` 工具输出中文/emoji 乱码（代码页 936） | [windows-utf8/](windows-utf8/README.md) — 一行修复 + 111 项断言 |
| `cut -c` 按字节切、`wc -m` 数错 4 字节字符 | [../docs/windows-codepage-101.md](../docs/windows-codepage-101.md) 第 5 节 |
| 无 TTY、stdin 为 `/dev/null`，交互式命令立即 EOF | 设计如此；需要交互请另开真终端 |

## 验收

```bash
cd pi/windows-utf8 && bash scripts/run-all.sh   # 期望 PASS=111 FAIL=0
bash pi/plugins/verify.sh                       # 期望 PASS=9 FAIL=0
```

## 环境档案与细节

- [docs/pi-environment.md](docs/pi-environment.md) — 版本、进程链、模型、扩展、复核命令
- [windows-utf8/root-cause.md](windows-utf8/root-cause.md) — 为什么会在 936 上翻车
