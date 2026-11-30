# 根因证据链

从"中文变 `�`"追到"pi 每次 spawn 的控制台代码页是 936"。每一步都有可复现的命令。

环境：Windows 11 `10.0.26300.10075`，Git Bash（MSYS）`bash 5.3.15`，Node `v26.13.1`，pi `1.7.0`。

---

## 1. 现象与字节对照

`中文` 的两种编码是唯一的判别依据：

| 来源 | 输出字节 | 判定 |
|---|---|---|
| `echo 中文`（MSYS 内建） | `e4 b8 ad e6 96 87` | UTF-8 ✅ |
| `cmd //c "echo 中文"` | `d6 d0 ce c4` | GBK ❌ |
| `powershell -Command "'中文'"` | `d6 d0 ce c4` | GBK ❌ |
| `pwsh -Command "'中文'"`（PowerShell 7！） | `d6 d0 ce c4` | GBK ❌ |

> **重点**：PowerShell 7 也中招。所以这不是"PS 5.1 老版本问题"，而是系统级代码页问题。

pi 读到 GBK 字节后按 UTF-8 解码 → 非法序列 → U+FFFD（`�`）。
在英文系统（ACP 1252）上更糟：中文先被编成 `?`（`3f 3f`），**信息已丢失，无法救回**。

---

## 2. 代码页实测

```
[Console]::OutputEncoding.WebName = gb2312
[Text.Encoding]::Default.WebName  = gb2312
HKLM:\...\Nls\CodePage\ACP        = 936
cmd //c chcp                      = 活动代码页: 936
MSYS locale                       = LC_CTYPE=C.UTF-8   （bash 侧本来就是 UTF-8）
```

结论：**MSYS 侧一直是 UTF-8，病灶只在 Windows 原生程序那一层。**

---

## 3. 我的 bash 到底连在哪

```
fd0 → /dev/null
fd1 → pipe:[0]
fd2 → pipe:[0]
ps -p $$ -o tty  →  (空，无控制终端)
GetConsoleWindow() → 0        （没有可见控制台窗口）
```

进程树（Windows 视角）：

```
explorer.exe
└─ WindowsTerminal.exe
   └─ pwsh.exe (7.6.10)
      └─ cmd.exe /c "C:\Users\likes\.pi\agent\bin\pi.cmd"
         └─ node.exe  pi-launcher.js
            └─ node.exe  @earendil-works/pi-coding-agent 1.7.0
               └─ bash.exe -c "..."     ← pi spawn，stdio 全是管道
                  └─ bash.exe -c "..."  ← 具体命令
```

要点：
- 环境里有 `WT_SESSION`，但那是**从 Windows Terminal 继承下来的**，不代表命令跑在它里面。
- `GetConsoleWindow() = 0` 说明没有可见窗口，但进程仍挂在一个（ConPTY 或无窗口的）控制台上 ——
  这正是 `chcp` 能生效的原因：**代码页属于控制台对象，不属于窗口**。

pi 的 spawn 参数（`dist/core/tools/bash.js`）：

```js
spawn(shell, [...args, command], {
  cwd,
  detached: process.platform !== "win32",
  stdio: ["ignore", "pipe", "pipe"],   // ← stdin 是 ignore，所以 fd0 = /dev/null
  windowsHide: true,
})
```

---

## 4. 为什么 `chcp` 只在当前命令内有效

```
调用 1: chcp.com 65001; powershell -Command "'中文'"   → e4b8ad…  ✅
调用 2（新的 bash 进程）: chcp.com → 936；powershell → d6d0cec4  ❌
```

每次命令都是新的 shell 进程 + 新的控制台对象，代码页回到系统默认。
⇒ **必须每条命令都设**，这正是 `shellCommandPrefix` 的用途。

> 原理归纳见 [../../docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2a 节。

---

## 5. 为什么 `.bashrc` 不行

pi 用 `bash -c` 非交互执行，非交互 shell 不读 `.bashrc`：

```bash
$ echo 'export PROBE=1' > .bashrc
$ HOME=$PWD bash -c 'echo "PROBE=$PROBE"'     # PROBE=   ← 没读
$ BASH_ENV=$PWD/.bashrc bash -c 'echo "PROBE=$PROBE"'  # PROBE=1  ← 读了
```

而 `shellCommandPrefix` 是 pi 官方钩子（`dist/core/settings-schema.js:197`），
在 `dist/core/tools/bash.js:198` 处拼成：

```js
const resolvedCommand = commandPrefix ? `${commandPrefix}\n${command}` : command;
```

用换行分隔，所以前缀失败**不会**影响后续命令（除非 shell 处于 `set -e`，见下）。

> 原理归纳见 [../../docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2a 节。

---

## 6. 为什么要 `|| true`

```bash
# 模拟没有 chcp.com 的环境（如 WSL）
PATH=/usr/bin:/bin bash -e -c $'chcp.com 65001 >/dev/null 2>&1\n echo 命令执行了'
# → 无输出（整条命令被 -e 中止）

PATH=/usr/bin:/bin bash -e -c $'chcp.com 65001 >/dev/null 2>&1 || true\n echo 命令执行了'
# → 命令执行了
```

---

## 7. 为什么同一个 Agent 里 PowerShell 不乱

pi 的 `powershell` 工具有内置修复（`dist/core/tools/powershell.js:5`）：

```js
const UTF8_OUTPUT_PREFIX = "try { [Console]::OutputEncoding=[System.Text.Encoding]::UTF8 } catch {}\n";
// ...
exec(`${UTF8_OUTPUT_PREFIX}${command}${suffix}`, cwd, options)
```

`bash` 工具没有这层保护 —— 差异只有这一行。

---

## 8. 为什么 `chcp 65001` 就够了

控制台代码页决定 ConPTY 在"程序把 UTF-16 转成字节"时使用的编码。
设为 65001 后：

- `cmd.exe` 的 `echo` 走 UTF-8
- PowerShell 的 `[Console]::OutputEncoding` 变成 `utf-8`（实测 `WebName = utf-8`）
- Python / Node / Java 等检测控制台代码页的运行时默认选 UTF-8
- MSYS 工具本来就是 UTF-8，不受影响（`git --version` 等一切正常）

实测前后对比：

```
改动前: cmd → d6d0cec4 ; ps51 → d6d0cec4 ; pwsh → d6d0cec4 ; [Console]::OutputEncoding → gb2312
改动后: cmd → e4b8ade69687 ; ps51 → e4b8ade69687 ; pwsh → e4b8ade69687 ; [Console]::OutputEncoding → utf-8
```

---

## 9. 还发现的两个"原生"咬点（与本次改动无关）

| 工具 | 行为 | 证据 |
|---|---|---|
| `cut -c` | 按**字节**切，`printf 中文 \| cut -c1` → `e4`（非法 UTF-8） | 即使 `LC_ALL=C.UTF-8` 也一样 |
| `wc -m` | 4 字节字符数错：`中😀文` → 4（应为 3） | 3 字节字符正确，仅 4 字节出错 |

安全替代（已验证）：`${s:0:1}`、`awk substr`、`wc -c`、python/node 的字符串 API。

---

## 10. 截断安全性

pi 的输出截断是**按整行**的：

```
$ python -c "print('\n'.join(['中'*200]*100))"     # 60000+ 字节
→ [Showing lines 16-101 of 101 (50.0KB limit)]
   首行以完整汉字开头，末尾无 U+FFFD
```

⇒ 多字节字符不会被截成两半。若单行本身超过 50 KB，该行会被整行丢弃（内容损失，但不会损坏编码）。
