# DotFiles-Agents

存放我使用的各种 AI Agent（CLI 编码助手）的配置、踩坑记录与验收脚本。
**顶层按 Agent 划分**，一个 Agent 一个目录；跨 Agent 的通用知识放 `docs/`。

## 索引

| Agent | 平台 | 机器上的配置位置 | 本仓库内容 | 状态 |
|---|---|---|---|---|
| [`pi`](pi/README.md) | Windows 11 | `~/.pi/agent/settings.json` | 安装信息 · 配置片段 · 4 个推荐插件 · Windows UTF-8 修复（111 项验收） | ✅ 已配置 |
| [`qoder`](qoder/README.md) | Windows 11 | 用户级环境（`HKCU\Environment\BASH_ENV`、`~/.bash_env`） | BASH_ENV 编码修复（install/verify/uninstall 三脚本） | ✅ 已实现；`path/`、`powershell-shell/` 为 roadmap |
| _（下一个 Agent）_ | | | 复制 [`_template/`](_template/README.md) 开始 | ⬜ |

> 表格按"我实际在用的 Agent"逐行增加，没配置过的不要占位。

> **两套 UTF-8 方案并存**：`pi` 用 `shellCommandPrefix`（每条 bash 命令前拼 `chcp 65001`，作用域=该 Agent 的命令）；
> `qoder/encoding` 用 `BASH_ENV` 注册表钩子（每个新 bash 进程 source `~/.bash_env`，作用域=用户级全部 bash 进程）。
> 两者机制不同、层级不同，**可共存、幂等、不冲突**。通用原理见 [docs/windows-codepage-101.md](docs/windows-codepage-101.md)。

## 结构

```
DotFiles-Agents/
├── README.md                        本文件（索引 + 约定，给人看）
├── AGENTS.md                        操作契约（给 Agent 看：被要求"按步骤配置"时怎么做）
├── .gitignore / .gitattributes
├── docs/                            跨 Agent 的通用知识
│   └── windows-codepage-101.md      Windows 代码页/编码总纲（任何 Agent 都适用）
├── _template/                       新增 Agent 时照抄
│   ├── README.md
│   └── settings.snippet.json
├── pi/                              一个 Agent 一个目录
│   ├── README.md                    pi 总览：装在哪、配了什么、怎么验收
│   ├── setup.ps1                    安装器（写入 UTF-8 前缀）
│   ├── plugins/                     推荐插件：清单 + 幂等安装器 + 校验脚本
│   ├── evidence/                    安装前后的真实输出
│   ├── settings/
│   │   └── settings.snippet.json    可直接合并的最小配置片段
│   ├── docs/
│   │   └── pi-environment.md        本机 pi 环境档案
│   └── windows-utf8/                单一问题的完整记录
│       ├── README.md                问题 → 方案 → 验证 → 边界
│       ├── root-cause.md            根因证据链（字节、进程树、源码行号）
│       ├── scripts/                 可重复运行的验收脚本
│       └── evidence/                改动前后的原始输出
└── qoder/                           Qoder Agent（收编自原独立仓库 windows-agent-kit）
    ├── README.md                    qoder 总览：模块表 + roadmap（path/、powershell-shell/ 待补）
    └── encoding/                    BASH_ENV 编码修复（机制级模块四件套 + 载荷）
        ├── README.md                方案、实测前后数据、步骤、边界
        ├── bash_env                 载荷（安装到 ~/.bash_env）
        ├── install.sh               幂等安装 + 备份
        ├── verify.sh                哨兵字符串自检（机器可判定）
        └── uninstall.sh             定向撤销
```

## 约定

1. **顶层只放 Agent 目录**（`pi/`、`claude-code/`、……）。属于某个 Agent 的内容一律放进它的目录；只有真正的通用知识才进 `docs/`。
2. **每个 Agent 目录必须有 `README.md`**，至少回答四件事：装在哪、配置放哪、改了什么、怎么验收。
3. **一个问题一个子目录**（如 `pi/windows-utf8/`），内部固定 `README.md` + `scripts/` + `evidence/`。
4. **结论必须带证据**：每条断言对应实测字节或输出，原始日志存 `evidence/`，乱码原样保留。
5. **脚本可重复运行**：`mktemp`、`cd "$(dirname "$0")"`、不留垃圾。
6. **边界要写清**：每个问题文档都有"治得了 / 治不了"两张表。
7. **只提交片段，不提交真配置**：`settings.snippet.*` 入库，`settings.json` 留在机器上。
8. **根 `AGENTS.md` 是给 Agent 看的操作契约**（被要求"按步骤配置"时怎么做、硬性约束、新增模块约定）；
   本 README 是给人看的索引，两者互补、不重复。

## 新增一个 Agent

```bash
cp -r _template <agent-name>/
```

然后填 `README.md`、把配置写进 `settings.snippet.json`、加一个能跑出 PASS/FAIL 的验收脚本。

## 不放进仓库

`auth.json`、API key、session 记录、模型缓存、任何 `.env`。见 `.gitignore`。

> 说明：文档与 evidence 中含本机绝对路径（`C:\Users\likes`），属环境档案，照原样公开，不做脱敏。

## 克隆使用

```bash
git clone https://github.com/Lin-Ruipeng/DotFiles-Agents
cd DotFiles-Agents
# 然后告诉 Agent："按 AGENTS.md 里面的步骤配置一下"
```
