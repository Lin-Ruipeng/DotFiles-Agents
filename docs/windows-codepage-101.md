# Windows 代码页 101（通用，不限 pi）

这份文档与具体 Agent 无关，讲清 Windows 上"中文为什么会乱、怎么治、治到哪一层"。
换成 Claude Code、Cursor、自写脚本，原理与修法都适用。

---

## 1. 四个容易混淆的"代码页"

| 名称 | 注册表 / 设置 | 中文系统默认 | 英文系统默认 | 谁在用 |
|---|---|---|---|---|
| ANSI 代码页（ACP） | `HKLM\SYSTEM\CurrentControlSet\Control\Nls\CodePage\ACP` | 936（GBK） | 1252 | 老 Win32 程序把 `char` 转字节、"ANSI" 版本 API |
| OEM 代码页（OEMCP） | 同上 `OEMCP` | 936 | 437 | 控制台程序的默认输出 |
| 控制台代码页 | 每个控制台的运行时状态（`chcp`） | 继承 OEMCP | 继承 OEMCP | cmd / PowerShell / 任何 console 程序 |
| UTF-8 系统开关 | "Beta: 使用 Unicode UTF-8…" | 关闭 | 关闭 | 打开后 ACP=OEMCP=65001 |

**记住一句话**：Node / Python 的 Unicode 字符串 → 交给控制台 → 控制台按「控制台代码页」编成字节。
代码页不是 UTF-8，就一定乱。

---

## 2. 三层修法，作用域完全不同

### 第 1 层：单条命令（最小、最安全）

```bash
# 在同一个 cmd 进程里先改代码页，再跑目标程序
cmd //c "chcp 65001 >nul & echo 中文"

# 或者对 PowerShell 设置输出编码
powershell -NoProfile -Command "[Console]::OutputEncoding=[Text.Encoding]::UTF8; '中文'"

# MSYS 侧设置（对 Git Bash 自己的工具有效）
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
```

### 第 2 层：每次命令自动加前缀（Agent 场景的最佳点）

| Agent / 工具 | 钩子 |
|---|---|
| pi | `settings.json` → `shellCommandPrefix` |
| 自写 Node/Python 脚本 | spawn 时把 `chcp 65001 && <cmd>` 作为命令拼进去 |
| 任意 bash | `BASH_ENV=<含 chcp 的脚本>`（非交互 shell 也读） |

**注意**：`.bashrc` / `.bash_profile` **不会**被 `bash -c` 读取，放那里是无效的。

### 第 3 层：系统开关（一劳永逸，但有兼容风险）

设置 → 时间和语言 → 语言和区域 → 管理语言设置 → 更改系统区域设置 → 勾选
**"Beta: 使用 Unicode UTF-8 提供全球语言支持"** → 重启。

等价的注册表改动（需管理员 + 重启）：

```
HKLM\SYSTEM\CurrentControlSet\Control\Nls\CodePage
  ACP    = 65001
  OEMCP  = 65001
  MACCP  = 10000
```

- 好处：所有程序（含 VS Code 终端、双击的 `.bat`、GUI 程序）默认 UTF-8，零命令开销。
- 风险：只认 GBK 的老软件、老安装器、GBK 文本文件可能乱码；可逆（取消勾选重启）。

---

## 3. 决策表

| 你的场景 | 选哪层 |
|---|---|
| 只是 Agent 的 bash 工具乱 | 第 2 层（`shellCommandPrefix`） |
| VS Code 终端、双击 `.bat` 也乱 | 第 3 层 |
| 只有某一条命令乱 | 第 1 层 |
| 机器要交付给别人、不能改系统设置 | 第 2 层 + 在第 1 层处理个别程序 |
| WSL / Linux | 都不需要，设 `LANG=C.UTF-8` 即可 |

---

## 4. 各运行时的顺带设置

| 运行时 | 环境变量 / 参数 |
|---|---|
| Python | `PYTHONUTF8=1`、`PYTHONIOENCODING=utf-8` |
| Java | `JAVA_TOOL_OPTIONS=-Dfile.encoding=UTF-8` |
| Node | 无（Node 内部始终 UTF-8，只受控制台代码页影响） |
| Git | `core.quotepath=false`（让中文路径不被转成 `\344\270\255`） |
| .NET / PS | `[Console]::OutputEncoding = [Text.Encoding]::UTF8` |

---

## 5. MSYS / Git-Bash 自己的坑（与代码页无关）

即使全线 UTF-8，MSYS coreutils 仍有几处多字节缺陷（本机 bash 5.3.15 实测）：

| 命令 | 问题 | 安全替代 |
|---|---|---|
| `cut -c` | 按字节切，`cut -c1` 得到半个汉字 | `${s:0:1}`、`awk substr` |
| `wc -m` | 4 字节字符数错（`中😀文` → 4） | `wc -c` 数字节；字符数用 python |
| `$'\u4e2d'` | 本机 bash 不展开 `\u`，输出字面量 | `$'\xe4\xb8\xad'` |
| `head -c` / `tail -c` | 本就按字节，会切断字符 | 用 `head -n` / `tail -n` |

---

## 6. BOM 问题

- PowerShell 5.1 的 `Set-Content -Encoding UTF8`、`Out-File -Encoding UTF8` **会写 BOM**（`EF BB BF`）。
- 免 BOM 写法：`[IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))`
- PowerShell 7 默认 `utf8NoBOM`。
- BOM 会让 `#!/usr/bin/env` 脚本、某些 JSON/YAML 解析器、`grep '^x'` 出问题。

---

## 7. 检查清单（复制粘贴即用）

```bash
# 1) 系统 ANSI 代码页
reg query "HKLM\SYSTEM\CurrentControlSet\Control\Nls\CodePage" /v ACP

# 2) 当前控制台代码页
cmd //c chcp

# 3) PowerShell 视角
powershell -NoProfile -Command "[Console]::OutputEncoding.WebName; [Text.Encoding]::Default.WebName"

# 4) MSYS 视角
locale charmap

# 5) 字节真值（最可靠，别靠眼睛）
echo 中文 | xxd -p        # 期望 e4b8ade69687
```

---

## 8. 三个常见误区

1. **"我把 chcp 65001 写进 .bashrc 了"** —— `bash -c` 不读它，白写。
2. **"PowerShell 7 默认 UTF-8，所以不用管"** —— 它输出到管道时仍看控制台代码页；本机实测 `gb2312`。
3. **"改 chcp 就够了，什么都能治"** —— 只管输出侧。GBK 输入文件、硬编码 GBK 的程序、BOM，都不管。
