# DotFiles-Agents

存放我使用的各种 AI Agent（CLI 编码助手）的配置、踩坑记录与验收脚本。
**顶层按 Agent 划分**，一个 Agent 一个目录；跨 Agent 的通用知识放 `docs/`。

## 索引

| Agent | 平台 | 机器上的配置位置 | 本仓库内容 | 状态 |
|---|---|---|---|---|
| [`pi`](pi/README.md) | Windows 11 | `~/.pi/agent/settings.json` | 安装信息 · 配置片段 · 4 个推荐插件 · Windows UTF-8 修复（111 项验收） | ✅ 已配置 |
| _（下一个 Agent）_ | | | 复制 [`_template/`](_template/README.md) 开始 | ⬜ |

> 表格按"我实际在用的 Agent"逐行增加，没配置过的不要占位。

## 结构

```
DotFiles-Agents/
├── README.md                        本文件（索引 + 约定）
├── .gitignore / .gitattributes
├── docs/                            跨 Agent 的通用知识
│   └── windows-codepage-101.md      Windows 代码页/编码总纲（任何 Agent 都适用）
├── _template/                       新增 Agent 时照抄
│   ├── README.md
│   └── settings.snippet.json
└── pi/                              一个 Agent 一个目录
    ├── README.md                    pi 总览：装在哪、配了什么、怎么验收
    ├── setup.ps1                    安装器（写入 UTF-8 前缀）
    ├── plugins/                     推荐插件：清单 + 幂等安装器 + 校验脚本
    ├── evidence/                    安装前后的真实输出
    ├── settings/
    │   └── settings.snippet.json    可直接合并的最小配置片段
    ├── docs/
    │   └── pi-environment.md        本机 pi 环境档案
    └── windows-utf8/                单一问题的完整记录
        ├── README.md                问题 → 方案 → 验证 → 边界
        ├── root-cause.md            根因证据链（字节、进程树、源码行号）
        ├── scripts/                 可重复运行的验收脚本
        └── evidence/                改动前后的原始输出
```

## 约定

1. **顶层只放 Agent 目录**（`pi/`、`claude-code/`、……）。属于某个 Agent 的内容一律放进它的目录；只有真正的通用知识才进 `docs/`。
2. **每个 Agent 目录必须有 `README.md`**，至少回答四件事：装在哪、配置放哪、改了什么、怎么验收。
3. **一个问题一个子目录**（如 `pi/windows-utf8/`），内部固定 `README.md` + `scripts/` + `evidence/`。
4. **结论必须带证据**：每条断言对应实测字节或输出，原始日志存 `evidence/`，乱码原样保留。
5. **脚本可重复运行**：`mktemp`、`cd "$(dirname "$0")"`、不留垃圾。
6. **边界要写清**：每个问题文档都有"治得了 / 治不了"两张表。
7. **只提交片段，不提交真配置**：`settings.snippet.*` 入库，`settings.json` 留在机器上。

## 新增一个 Agent

```bash
cp -r _template <agent-name>/
```

然后填 `README.md`、把配置写进 `settings.snippet.json`、加一个能跑出 PASS/FAIL 的验收脚本。

## 不放进仓库

`auth.json`、API key、session 记录、模型缓存、任何 `.env`。见 `.gitignore`。

## 首次使用

```bash
cd "$USERPROFILE/Documents/Code/DotFiles-Agents"
git init
git add .
git commit -m "chore: init agent configs archive"
```
