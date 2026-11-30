# Agent 操作指令

本仓库存放各个 AI Agent（CLI 编码助手）的个性化配置与机制级优化。**顶层按 Agent 划分**（`pi/`、`qoder/`、……），每个 Agent 目录内可有多个"问题/机制模块"，模块自带安装、自检、撤销。
本文件是给 Agent 看的操作契约；根 `README.md` 是给人看的索引。

## 被要求"按里面的步骤配置一下"时

按顺序执行，不要跳步：

1. 列出可用配置：读根 `README.md` 的索引表，确定目标 Agent 及其模块。若用户没指定 Agent，**默认全部应用**，并在最后报告哪些做了、哪些跳过了。
2. 先跑一次**配置前**自检，留下基线：

   ```bash
   bash <agent>/<module>/verify.sh || true     # 例：bash qoder/encoding/verify.sh || true
   ```

3. 对每个模块执行其安装器：

   ```bash
   bash <agent>/<module>/install.sh            # 例：bash qoder/encoding/install.sh
   ```

   有的 Agent 用自带安装脚本代替（如 `pi/setup.ps1`），以该 Agent 目录的 README 为准。
4. **必须**跑验证脚本（如 `bash qoder/encoding/verify.sh`、`bash pi/windows-utf8/scripts/run-all.sh`）并把它作为结果贴给用户。判定以脚本输出为准，不要靠自己看命令回显来断言"正常了"。
5. 若验证脚本报"注册表已写入但当前进程没有"，这是**预期状态**：告诉用户需要完全退出并重启 Agent/IDE，重启后再跑一次，第二次应全 PASS。不要把这种现象说成配置失败。
6. 报告格式：改了哪些文件、写了哪些注册表项、跑过哪些命令、验证结果、需要重启与否、如何撤销。

## 硬性约束

- **不要**改动 `HKLM`、系统 ACP 或需要管理员权限的设置，除非用户明确要求。`qoder/encoding/README.md` 里记录了为什么默认不走那条路。
- **不要**覆盖非本仓库管理的 `~/.bash_env`。`install.sh` 会备份并保留，若它报 `[FAIL]` 就停下来问用户。
- 所有"成功"必须是脚本化的哨兵比对结果，不接受人眼判断。
- 只提交配置片段（`settings.snippet.*`），不提交真实配置；不提交任何凭据（`auth.json`、`.env`、API key、session 记录）。

## 已知的终端约定（应用 UTF-8 配置后成立）

以下约定在应用了 `qoder/encoding`（BASH_ENV 方案）或 `pi` 的 UTF-8 前缀（shellCommandPrefix 方案）之后成立：

- 每个新 bash 已自动 `chcp 65001`，**不要**再手动执行一次。
- **不要**再用 `iconv -f GBK -t UTF-8` 修管道输出——现在数据已是 UTF-8，套上去会产出合法但错误的字符。
- `cmd.exe /c "..."` 在 cygwin/bash 下会**静默失效**（`/c` 被改写成 `C:\`，cmd 转入交互模式）。
  用 `cmd.exe //c "..."` 或 `powershell.exe -NoProfile -Command`。
- 需要跨编码链验证时，用哨兵字符串 + `grep -F` 比对，参考 `qoder/encoding/verify.sh` 第 4 步。

## 新增内容时

两层约定，让 Agent 无需阅读代码即可操作：

**新增一个 Agent**：复制 `_template/` 为新目录，填 `README.md`（至少回答四件事：装在哪、配置放哪、改了什么、怎么验收）、`settings.snippet.json`，并加一个能跑出 PASS/FAIL 的验收脚本。

**Agent 目录内新增机制模块**：沿用四件套约定：

```
<topic>/
├── README.md      # 问题、原理、实测前后数据、步骤、未覆盖边界
├── install.sh     # 幂等；非本仓库管理的目标文件先备份；失败即中止
├── verify.sh      # 机器可判定，[PASS]/[FAIL]/[SKIP] + 退出码
└── uninstall.sh   # 只清理自己写入的东西
```

`verify.sh` 是契约的核心：新机器、新 Agent、没有记忆的场景下，它是唯一可信的判断依据。
