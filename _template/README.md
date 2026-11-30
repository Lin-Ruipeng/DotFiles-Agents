# <agent-name>

> 复制 `_template/` → `<agent-name>/`，然后把每个 `<...>` 填掉、删掉不适用的行。
> 顶层只放真实在用的 Agent，不要留空壳。

## 装在哪

| 项 | 值 |
|---|---|
| 版本 | `<version>` |
| 安装路径 | `<install path>` |
| 用户配置 | `<e.g. ~/.agent/config.json>` |
| 运行平台 | `<Windows 11 / macOS / Linux>` |

## 配置了什么

`<config path>` → `settings/settings.snippet.json`（把片段放进来）

| 键 | 值 | 作用 |
|---|---|---|
| `<key>` | `<value>` | `<why>` |

安装/修补：`<一条可直接执行的命令>`

## 已知问题

| 问题 | 记录 |
|---|---|
| `<症状>` | `<topic>/README.md`（一个问题一个子目录） |

## 验收

```bash
<一条能跑出 PASS/FAIL 计数的命令>
```
