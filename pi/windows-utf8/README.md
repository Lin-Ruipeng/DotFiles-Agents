# Windows 上让 Agent 的 bash 工具全线 UTF-8

解决了什么问题：**pi 的 `bash` 工具调用 `cmd` / `powershell` / `python` / `.bat` 时，中文与 emoji 变成 `�` 或问号。**
一行配置修好，并用 111 项断言证明修好了、以及证明它治不了什么。

---

## 30 秒版

在 `~/.pi/agent/settings.json` 里加一个键：

```json
{
  "shellCommandPrefix": "chcp.com 65001 >/dev/null 2>&1 || true"
}
```

重启或 `/reload`，然后验收：

```bash
cmd //c chcp                                                  # 期望 Active code page: 65001
powershell -NoProfile -Command "[Console]::OutputEncoding.WebName"   # 期望 utf-8
echo '中文 😀 𠀀' | xxd -p                                     # 期望 e4b8ad e69687 f09f9880 f0a08080
```

一键安装（幂等、自动备份）：`powershell -NoProfile -ExecutionPolicy Bypass -File pi/setup.ps1`（在仓库根执行）
加 `-DryRun` 只检查不写入。

---

## 症状

| 现象 | 实际字节 | 说明 |
|---|---|---|
| 中文变 `??` | `3f 3f` | 英文系统（ACP 1252）下**不可逆丢失** |
| 中文变 `�` | `ef bf bd` | 中文系统（ACP 936）下 GBK 字节被当作 UTF-8 解码 |
| emoji 变 `??` / 报错 | — | 4 字节字符在 GBK 里根本不存在 |
| 有时正常、有时乱 | — | MSYS 自带命令正常，只有 Windows 原生程序乱 |

关键判别：**`echo 中文` 正常，但 `cmd //c echo 中文` 乱** → 就是本文档这个病。

---

## 根因（一句话版）

Windows 有一个「ANSI 代码页」（中文系统 = 936 / GBK，英文系统 = 1252）。
**原生控制台程序往管道写输出时按这个代码页编码，而 Node.js 按 UTF-8 解码。**
`chcp 65001` 把当前控制台代码页改成 UTF-8，问题即消失。

完整证据链（含进程树、字节对比、源码行号）：[root-cause.md](root-cause.md)
通用原理与决策表：[../../docs/windows-codepage-101.md](../../docs/windows-codepage-101.md)

---

## 三个方案

| | 方案 | 作用域 | 代价 | 何时用 |
|---|---|---|---|---|
| **A** | `shellCommandPrefix: "chcp.com 65001 … \|\| true"` | 每条 bash 命令及其全部子进程 | 约 56 ms/命令 | **默认选这个** |
| **B** | 系统区域设置勾选"使用 Unicode UTF-8" | 全系统所有程序 | 重启；老 GBK 软件可能乱 | 想一劳永逸、且能接受兼容性风险 |
| **C** | `defaultTools` 里加 `+powershell` | pi 的 `powershell` 工具 | 多一个工具位 | 常跑原生命令、想用 PS 语法 |

> **C 为什么有效**：pi 的 `powershell` 工具在源码里**已经内置**了 UTF-8 前缀
> `try { [Console]::OutputEncoding=[System.Text.Encoding]::UTF8 } catch {}`
> （`dist/core/tools/powershell.js:5`）。而 `bash` 工具没有这层保护 —— 这就是为什么同一个 Agent 里
> PowerShell 不乱、bash 乱。

### 为什么 A 要带 `|| true`

实测：在没有 `chcp.com` 的环境（例如哪天改用 WSL 版 pi），若命令受 `set -e` 影响，
原版前缀失败会让**整条命令静默不执行**；加 `|| true` 后才优雅降级。

```
无 chcp + bash -e，原版前缀   → 什么都没打印   ❌
无 chcp + bash -e，加 || true → "命令执行了"   ✅
```

### 为什么改 `.bashrc` 没用

pi 用 `bash -c "<命令>"` **非交互**执行，非交互 shell 不读 `.bashrc`（实测 `PROBE` 为空）。
只有 `BASH_ENV=<file>` 才会被非交互 shell 读取。
`shellCommandPrefix` 正是 pi 官方为这类需求提供的钩子，实现是 `${prefix}\n${command}`。

> 更完整的排除链（单次 `chcp` 不存活、IDE hook 无效、`BASH_ENV` 是唯一入口）见
> [../../docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2a 节。

### 为什么不能只改一次 `chcp`

每次命令都是新的 shell + 新的控制台，代码页随之重置（实测：同一条命令内有效，下一条命令又回到 936）。
所以必须**每条命令都设**。原理归纳见 [../../docs/windows-codepage-101.md](../../docs/windows-codepage-101.md) 第 2a 节。

---

## 覆盖矩阵

### 治得了

| 场景 | 证据 |
|---|---|
| `cmd.exe`（echo / type / dir / `&` 链式） | `evidence/02-after-reload.txt` S3 全绿 |
| Windows PowerShell 5.1（字符串 / Get-Content / Select-String / 写读） | S4 全绿 |
| PowerShell 7（`pwsh`） | S5 全绿（注意：**不修也会乱**，它同样继承 ACP） |
| Git（中文提交信息、文件名、diff、`core.quotepath`） | S2 全绿 |
| Python / Node（输出、argv、环境变量、文件往返） | S6/S7 全绿 |
| `.bat` 内部的中文与 emoji | `evidence/03-stress-after-reload.txt` D 组 |
| 4 字节字符 `😀`、`𠀀`、ZWJ 序列 👨‍👩‍👧‍👦、阿拉伯语、全角标点 | A 组，逐字节核对 |
| 文件名含 emoji / 生僻字（ls / dir / readdir / os.listdir） | C 组 |
| `where` / `tasklist` / `ipconfig` / `systeminfo` / `wmic` | E 组 |
| 输出超过 50 KB 被 pi 截断 | H 组：pi 按**整行**裁剪，不会切碎多字节字符 |

### 治不了（必须知道的边界）

| 边界 | 原因 | 替代方案 |
|---|---|---|
| **GBK 编码的输入文件** | `chcp` 只管输出侧 | `iconv -f GBK -t UTF-8 file` |
| **`cut -c`** | MSYS coreutils 是字节模式，`cut -c1` 得到半个汉字（`e4`） | `${s:0:1}`、`awk substr`（已验证） |
| **`wc -m`** | 把 4 字节字符数成 2（`中😀文` → 4） | `wc -c` 数字节；字符数用 python / node |
| **PS 5.1 的 `Set-Content -Encoding UTF8`** | 会写 BOM（EF BB BF） | `[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))` |
| 硬编码 GBK 输出的老程序 | 不吃 `chcp` | 只能绕开或 `iconv` |
| VS Code 终端、双击的 `.bat`、其他 GUI 程序 | 不受 pi 配置影响 | 方案 B（系统级） |
| 交互式命令（vim / ssh / git rebase -i） | pi 的 stdin 是 `/dev/null`，且无 TTY | 与本主题无关，需另开真终端 |

---

## 仓库自身也踩了同一个坑（值得记一笔）

第一版 `setup.ps1` 里写了中文提示，结果 **PowerShell 5.1 把无 BOM 的 `.ps1` 按 ANSI（936）读取**：
UTF-8 的中文字节被错误解码，连字符串的引号都对不上了，脚本直接语法报错。

修法：**所有 `.ps1` 一律纯 ASCII**（英文提示），中文只放在 `.md` 文档里。
若确实要在 `.ps1` 里写中文，必须把文件存成 **UTF-8 with BOM**。

配套约定写在 `.gitattributes`：`*.sh` 强制 LF（否则报 `$'\r': command not found`）、
`*.ps1` 用 CRLF、`evidence/*.txt` 禁止转码（里面是原始乱码字节，是证据）。

顺带一条：`setup.ps1` 刻意**不用** `ConvertTo-Json` 重写整个配置 ——
PS 5.1 会把 `>` 转成 `\u003e`、`&` 转成 `\u0026`，并把别人的格式全打散。
改成**正则定点替换**，写完前先 `ConvertFrom-Json` 校验，校验不过就拒绝写盘。

---

## 验证

```bash
cd pi/windows-utf8 && bash scripts/run-all.sh   # 两套全跑（在仓库根执行）
bash scripts/encoding-check.sh   # 55 项：基础覆盖
bash scripts/encoding-stress.sh  # 56 项：对抗性（4 字节/代理对/文件名/截断）
```

判据是**字节级**，不是"看起来正常"：
`iconv -f UTF-8 -t UTF-8` 校验合法性 → 查 U+FFFD → 比对 `e4b8ade69687` 等已知常量。

### 本机实测结果

| 阶段 | 断言总数 | PASS | FAIL |
|---|---|---|---|
| 改动前（基线） | 55 | 38 | 17（全部在 cmd / PS5.1 / PS7） |
| 改动后 | 55 | **55** | **0** |
| 对抗性压测 | 56 | **56** | **0** |

原始日志见 `evidence/`：`01-baseline-before-reload.txt`、`02-after-reload.txt`、`03-stress-after-reload.txt`。

---

## 新机器落地清单

1. 装 pi + Git for Windows（pi 官方 Windows 路径）。
2. 跑 `pi/setup.ps1`，或手工把 [`../settings/settings.snippet.json`](../settings/settings.snippet.json) 的内容合进 `~/.pi/agent/settings.json`。
3. 重启 pi / `/reload`。
4. 跑三条验收命令（见上文"30 秒版"）。
5. 跑 `scripts/run-all.sh`，要看到 `PASS=111 FAIL=0`。
6. 如果还需要"系统里任何程序都 UTF-8"（含 VS Code 终端、独立 .bat），再上方案 B。

> 配置写在 **agent 目录**（`~/.pi/agent/settings.json`）才对所有项目生效。
> 项目级 `.pi/settings.json` 同名键会覆盖它（需项目信任），合并逻辑见
> `dist/core/settings-manager.js:220`（`deepMergeSettings(global, project)`）。

---

## 排错

| 症状 | 检查 |
|---|---|
| 配置没生效 | 是否 `/reload`？`shellCommandPrefix` 在会话构造时读取 |
| `cmd //c chcp` 仍是 936 | 前缀是否被项目级 settings 覆盖？`grep shellCommandPrefix` 两个文件 |
| bash 正常但 powershell 乱 | 用的 `powershell` 工具（内置修复）还是 `bash -c powershell`（靠本文前缀） |
| 中文好了但偶发 U+FFFD | 该程序自己写 GBK；用 `xxd` 看真实字节再判断 |
| 命令突然不执行 | 前缀里 `chcp.com` 不存在且命令处于 `set -e`；确认有 `\|\| true` |
| 每条命令慢 50 ms+ | `chcp.com` 进程开销，属预期；在意的话只在需要的命令里手动加 |

---

## 参考

- pi 文档：`docs/windows.md`（原生 Windows vs WSL、Shell 解析顺序、终端选择）
- pi 源码：
  - `dist/core/tools/bash.js:198` — `commandPrefix` 拼成 `${prefix}\n${command}`
  - `dist/core/tools/bash.js` — `spawn(..., { stdio: ["ignore","pipe","pipe"], windowsHide: true })`
  - `dist/core/tools/powershell.js:5` — 内置 `UTF8_OUTPUT_PREFIX`
  - `dist/core/settings-schema.js:197` — `shellCommandPrefix` 定义
  - `dist/core/settings-manager.js:220` — 用户级 + 项目级深合并
- 微软：`chcp`、代码页、ConPTY 文档；"Beta: Use Unicode UTF-8 for worldwide language support"
