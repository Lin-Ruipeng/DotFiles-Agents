# pi 推荐插件（4 个，已在本机安装）

只装"装完立刻有感"的，不装功能重叠的。全部来自 [pi.dev/packages](https://pi.dev/packages) 按下载量排序的前 50，
安装源为 `npm:`（本机走 `registry.npmmirror.com`，单个 3–12 秒）。

| 包 | 月下载 | 版本 | 一句话理由 |
|---|---|---|---|
| `pi-subagents` | 813.7k | 0.90.0 | 把活拆给子代理并行做，长任务不占主会话上下文 |
| `pi-web-access` | 1.04M | 0.48.0 | 从"只能读本地文件"升级到"能查证 / 抓网页 / 读 PDF" |
| `@plannotator/pi-extension` | 90.2k | 0.29.8 | 计划先在浏览器里看、批注、批准，再让 Agent 动手 |
| `cc-safety-net` | 202k | 2.9.0 | 拦住 `rm -rf`、读密钥这类不可逆操作 |

## 为什么没有 billion-context（上下文压缩）

装过、已移除：**它和别的插件打架**（实测会让会话行为互相干扰）。
上下文压缩改用 pi 内置的 `/compact`，不再引入第三方压缩插件。
同理，`context-mode` 这类压缩插件也不进本清单——这一类别在本机一律不装。

## 安装

```powershell
# 在仓库根执行；幂等，已装的会跳过
powershell -NoProfile -ExecutionPolicy Bypass -File pi/plugins/install-plugins.ps1
```

等价的手工命令（顺序无关）：

```bash
pi install npm:pi-subagents
pi install npm:pi-web-access
pi install npm:@plannotator/pi-extension
pi install npm:cc-safety-net
```

装完 **重启 pi 或 `/reload`**，然后用 `pi list` 和 `bash pi/plugins/verify.sh` 确认。

## 一个生效证据：工具从 4 个变成 9 个

装之前会话里只有 `read` / `bash` / `edit` / `write`。装完（`pi --mode json --print` 实测）：

```text
read  bash  edit  write  subagent  web_search  source_check  fetch_content  get_search_content
```

- `subagent` ← `pi-subagents`
- `web_search` / `source_check` / `fetch_content` / `get_search_content` ← `pi-web-access`
- `cc-safety-net` / `@plannotator` 不新增工具，靠钩子改变行为

## 每个包要留意的点

| 包 | 要注意 |
|---|---|
| `pi-subagents` | 要求 pi ≥1.2.0（本机 1.7.0 ✓）；后台子代理是独立进程，长了记得收 |
| `pi-web-access` | **`web_search` 需要搜索后端的 key**（Brave / Tavily / OpenAI…）；免 key 只有 Jina Reader 抓取，纯搜网页能力受限。装完先试一次，失败就补 key |
| `@plannotator/pi-extension` | 计划审批会起本地网页（`localhost:5173`）；`node-pty` 的安装脚本被 npm 拦了，但包内自带 `prebuilds/win32-x64`，实测 `require('node-pty')` 正常 |
| `cc-safety-net` | 可能出现"误拦"，按提示放行或改配置；宁严勿松是它的设计意图 |

## 刻意不装的（避免功能重叠或冲突）

| 包 | 为什么 |
|---|---|
| `billion-context` | **已装过并移除**：与其它插件冲突，会话行为打架；压缩用内置 `/compact` |
| `context-mode` | 同为第三方上下文压缩，与 `billion-context` 同类问题，不进本机 |
| `@tintinweb/pi-subagents` | 与 `pi-subagents` 重叠，功能更重（并行/舰队视图） |
| `pi-simplify` | 与 subagents 的评审能力重叠 |
| `@narumitw/pi-plan-mode` | 纯终端 `/plan`，不是你要的网页审批 |
| `pi-memory` / `pi-lens` | 前者依赖 qmd 语义检索（Windows 风险），后者需要项目里配好语言服务器 |

## 回滚

```bash
pi remove npm:pi-subagents
pi remove npm:pi-web-access
pi remove npm:@plannotator/pi-extension
pi remove npm:cc-safety-net
```

完全回滚到装之前：`~/.pi/agent/settings.json` 有安装前备份
（`settings.json.bak-preinstall-*`），替换回去再 `/reload` 即可。

## 已验证

| 项 | 结果 |
|---|---|
| `pi list` | 4 个包全部列出（见 `pi/evidence/pi-list-final-4.txt`） |
| `pi --print "Reply with exactly: ok"` | 退出码 0，扩展加载无报错 |
| 会话工具 | 4 → 9（见上） |
| `settings.json` | `shellCommandPrefix` 未被覆盖，UTF-8 体检仍是 `PASS=111 FAIL=0` |
| `billion-context` 残留 | 无（node_modules、`package.json`、`settings.json` 均无引用） |
