# encoding —— 让 Windows 上的 Agent 不再和终端打架

> 通用编码原理（代码页是什么、乱码为什么"咬人"、逐条排除后为什么只剩 BASH_ENV）：
> [docs/windows-codepage-101.md](../../docs/windows-codepage-101.md)。本文件只保留 Qoder 侧的方案、实测数据与边界。

## 问题

中文 Windows 的系统 ANSI/OEM 代码页是 **936（GBK）**。Agent 的 shell（Git Bash / Cygwin）自身是 UTF-8，
但调原生程序（`cmd` / `powershell` / `.exe`）时，它们按 CP 936 输出 GBK 字节进 UTF-8 管道 → 静默乱码。
真正的危害不是"看见乱码"，而是错配常常产出**合法但错误的字符**（实测 `中文` → `涓`），
不抛异常、延迟发作。机理详见 [docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 1 节。

## 方案：BASH_ENV 用户级钩子

`BASH_ENV` 是非交互 bash 唯一会 source 的入口；逐条排除 `.bashrc`、单次 `chcp`、IDE hook 的实测依据见
[docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2a 节，此处不再重复。

`BASH_ENV` 是用户环境变量，Agent 每次派生 bash 都会继承 → 每次启动自动执行载荷（`chcp 65001` +
UTF-8 locale + `PYTHONUTF8` 等）→ 机制级、静默、透明，不依赖任何 Agent 的记忆或自觉。

## 实测数据

配置前后（同一台机器，zh-CN Windows 10.0.26300，OS `ACP=OEMCP=936`）：

| 检查项 | 配置前 | 配置后 |
| --- | --- | --- |
| `GetConsoleOutputCP()` | 936 | **65001** |
| `GetConsoleCP()`（输入） | 936 | **65001** |
| `powershell.exe` 的 `[Console]::OutputEncoding` | `gb2312` | **`utf-8`** |
| `powershell.exe` 输出 `中文测试😀` | `Ĳ` | **`中文测试😀`** |
| `cmd.exe` 输出 `中文测试` | `ֲ` | **`中文测试`** |
| `chcp.com` 自述 | `: 936`（自身就乱码） | **`Active code page: 65001`** |
| `git status` 中文文件名 | `"344270255"` 转义 | **`中文文件名测试.txt`** |

不受影响、本来就好的一层（说明坑只在原生 Windows 程序）：
Python 3.15（`fs/stdout/pref` 全 utf-8）、Node、git for Windows（MinGW 构建）、所有 coreutils。

## 配置步骤

前提：Git Bash / Cygwin / MSYS2，且**用 Agent 自己的终端执行**（这样才验证的是真实链路）。

```bash
git clone <DotFiles-Agents 仓库地址>
cd DotFiles-Agents/qoder
bash encoding/install.sh      # 1. 安装
# 2. 完全退出并重启 Agent/IDE（环境变量在进程启动时捕获，不重启无效）
bash encoding/verify.sh       # 3. 自检，应全部 PASS
```

`install.sh` 做四件事：写 `~/.bash_env` → 注册 `HKCU\Environment\BASH_ENV` → 设 git 全局 UTF-8 → 让当前进程立即生效。
幂等，可重复执行；若 `~/.bash_env` 已被别的工具占用会先带时间戳备份再写入。
撤销：`bash encoding/uninstall.sh`（只删自己写的文件，保留他人配置）。

`verify.sh` 测的是**当前进程**的状态，而代码页和环境变量都要靠新进程才能反映，所以两个方向的滞后都存在：

- 刚安装完：注册表已写入，但当前进程没有 `BASH_ENV` → 报 `FAIL 注册表已写入...还没重启`，这是预期状态，不是失败。
- 刚撤销完：注册表已删除，但当前进程仍带着旧变量、控制台仍是 65001 → 第 2/3/4 项会继续显示 PASS，只有载荷文件一项 FAIL。

两种情况都要**完全退出并重启 Agent/IDE 后再跑一次**，以第二次结果为准。

## 配置完成后，Agent 必须知道的事

1. **不要再手动 `chcp`**：每个新 shell 开头已经执行过了，重复做只是浪费一次进程。
2. **不要再把 `iconv -f GBK -t UTF-8` 当兜底**：那是 CP=936 前提下的补救。现在数据本来就是
   UTF-8，再套一次 iconv 反而制造 `涓` 那种"合法但错误"的输出——第二个咬人现场。
3. **`cmd.exe /c "..."` 会静默失效**：cygwin 把 `/c` 改写成 Windows 路径 `C:\`，cmd 收到乱参数后
   直接进入交互模式，回显版本横幅而不是执行结果。正确写法 `cmd.exe //c "..."`，或改用
   `powershell.exe -NoProfile -Command`。
4. **判定成功要用哨兵字符串比对**，不要靠人眼看输出（理由见"问题"一节）。`verify.sh` 就是这么写的。

## 没有覆盖的边界

- **Agent 的 shell 是 PowerShell/cmd 而非 bash** 时，`BASH_ENV` 完全不生效。此时需要
  PowerShell `$PROFILE` 里设 `[Console]::OutputEncoding = [Text.Encoding]::UTF8`。此路径本仓库**尚未实测**，
  见 `qoder/README.md` 的 roadmap（待补 `powershell-shell/` 模块）。
- **子进程绕过控制台代码页**：某些程序有自己的默认编码（旧版 Java、部分 Go CLI），不受 `chcp` 影响，
  需按工具单独指定（如 `JAVA_TOOL_OPTIONS=-Dfile.encoding=UTF-8`）。
- **文件编码**：本模块只修管道/控制台，不会改写任何已存在的 GBK 文件。
- **只覆盖 bash 系进程**：pi 等 Agent 的 `shellCommandPrefix` 方案是命令级实现，两者机制不同、可共存、不冲突
  （见仓库根 `README.md` 的"两套 UTF-8 方案并存"）。

## 备选方案：把系统 ACP 改成 65001（不推荐作为默认）

控制面板 → 区域 → 管理 → 复制设置，或直接改
`HKLM\SYSTEM\CurrentControlSet\Control\Nls\CodePage` 的 `ACP`/`OEMCP`/`MACCP` = `65001`，需管理员 + 重启。

这是唯一让**任意**原生程序都原生 UTF-8 的根治办法，连 `chcp` 都不需要。但代价是全系统级：
所有依赖 GBK 的非 Unicode 老程序、老安装器、老脚本会开始乱码。所以本仓库选择只影响 bash 进程、
可一键撤销的 `BASH_ENV`，把这档留给用户自己决定。
（同一结论的决策表见 [docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2、3 节。）
