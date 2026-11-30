# qoder

Qoder Agent 在 Windows 上的机制级配置集。原为独立仓库 `windows-agent-kit`，已收编为本集合仓库（DotFiles-Agents）的子目录。

设计原则：**用 shell / OS 层的强制机制解决，而不是靠 Agent 的记忆、自觉或提示词。**
新机器上 `git clone` 集合仓库下来，对 Agent 说一句"按里面的步骤配置一下"，它自己跑脚本、自己验证。

## 模块

| 模块 | 解决什么 | 机制 | 影响范围 |
| --- | --- | --- | --- |
| [`encoding/`](encoding/README.md) | Agent 的终端在中文 Windows 上是 CP936，调原生程序（`cmd`/`powershell`/`.exe`）时输出 GBK 字节进 UTF-8 管道 → 静默乱码 | `BASH_ENV` → `~/.bash_env`（每个新 bash 自动 `chcp 65001` + UTF-8 locale） | 用户级，仅 bash 系进程 |
| _待补：`path/`_ | cygwin 把 `/c` 之类参数自动改写成 Windows 路径，导致 `cmd.exe /c` 静默进入交互模式 | 未实现（当前只在 `encoding/README.md` 里作为约定记录） | — |
| _待补：`powershell-shell/`_ | Agent 的 shell 是 PowerShell 而非 bash 时，上面的 `BASH_ENV` 完全不生效 | `$PROFILE` 设 `[Console]::OutputEncoding` —— **未实测** | — |

## 快速开始

用 Agent 自己的终端执行（这样验证的才是真实链路）：

```bash
git clone <DotFiles-Agents 仓库地址> && cd DotFiles-Agents/qoder
bash encoding/install.sh
# 完全退出并重启 Agent/IDE —— 环境变量在进程启动时捕获
bash encoding/verify.sh
```

预期输出：`全部通过（N pass, 0 skip）`，退出码 0。

撤销：

```bash
bash encoding/uninstall.sh
```

## 为什么这些脚本可信

`encoding/` 的每一项结论都来自同一台机器上的实测，而不是推测：`~/.bashrc` 在 `bash -c` 下不执行、
单次 `chcp` 不跨调用存活、IDE 插件 hook 无法注入子进程环境、`BASH_ENV` 有效——
排查链和前后数据都写在 [encoding/README.md](encoding/README.md)；
通用编码原理（代码页是什么、为什么是 BASH_ENV）见仓库根的
[docs/windows-codepage-101.md](../docs/windows-codepage-101.md)。

## 贡献

操作契约（被要求配置时该怎么做、硬性约束、新增模块的目录约定）见仓库根 [../AGENTS.md](../AGENTS.md)。
核心要求是**必须带 `verify.sh`**：在没有记忆的新机器上，脚本化哨兵比对是唯一可信的判断依据。
