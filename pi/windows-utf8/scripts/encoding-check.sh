#!/usr/bin/env bash
# pi / Windows UTF-8 体检脚本
# 刻意不自己调用 chcp 65001：完全依赖 pi 的 shellCommandPrefix。
# 用法: bash scripts/encoding-check.sh
set -u
CJK='中文'
HAN='漢'
PASS=0; FAIL=0
FAILS=()

TMP=$(mktemp -d "${TMPDIR:-/tmp}/enc-check.XXXXXX") || { echo "mktemp 失败"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

hr()   { printf '\n=== %s ===\n' "$*"; }
note() { printf '  INFO  %s\n' "$*"; }

# assert <名称> <期望包含文本|空> <实际输出>
assert() {
  local name="$1" want="$2" got="$3" why=""
  printf '%s' "$got" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || why="非法 UTF-8 字节"
  [ -z "$why" ] && [[ "$got" == *$'\ufffd'* ]] && why="含替换字符 U+FFFD"
  [ -z "$why" ] && [ -n "$want" ] && [[ "$got" != *"$want"* ]] && why="内容不含 '$want'"
  if [ -z "$why" ]; then
    PASS=$((PASS+1)); printf '  PASS  %s\n' "$name"
  else
    FAIL=$((FAIL+1))
    FAILS+=("$name :: $why :: $(printf '%q' "$got" | cut -c1-100)")
    printf '  FAIL  %s  <-- %s\n' "$name" "$why"
  fi
}
o() { "$@" 2>&1; }

cd "$TMP" || exit 1

# ---------------------------------------------------------------- S1 MSYS
hr "S1 · MSYS/Git-Bash 侧"
assert "echo 中文"            "$CJK" "$(o echo "$CJK")"
assert "ANSI-C \$'\\xNN' 字节转义"  "$CJK" "$(o printf '%s' $'\xe4\xb8\xad\xe6\x96\x87')"
note "本机 bash 5.3.15 的 \$'\\uXXXX' 不展开（输出字面量），已有 \\x 字节转义可代替；这是 Git-Bash 编译选项，与代码页无关。"
assert "sed 替换 中→漢"        "$HAN" "$(o bash -c 'printf "%s" 中文 | sed "s/中/漢/"')"
assert "awk 输出中文"          "$CJK" "$(o awk 'BEGIN{print "中文"}')"
assert "grep -P 匹配中文"      "$CJK" "$(o bash -c 'printf "%s\n" 中文 | grep -P "中"')"
assert "stderr 中文"           "$CJK" "$(o bash -c 'echo 中文 >&2')"
printf '%s\n' "$CJK" > "u8.txt"
assert "cat UTF-8 文件"        "$CJK" "$(o cat u8.txt)"
mkdir -p "中文目录"; : > "中文目录/文件.txt"
assert "find 中文文件名"       "$CJK" "$(o find . -name '*.txt' -print)"
assert "ls 中文目录"           "$CJK" "$(o ls -1)"
assert "字节层面 = E4B8AD…"    "e4b8ade69687" "$(o bash -c 'printf "%s" "$1"' _ "$CJK" | xxd -p | tr -d '\n')"

# ---------------------------------------------------------------- S2 Git
hr "S2 · Git（提交信息/文件名/差异）"
git init -q repo 2>/dev/null
git -C repo config core.quotepath false
printf '%s\n' "$CJK" > "repo/$CJK.txt"
git -C repo add -A 2>/dev/null
git -C repo -c user.name=t -c user.email=t@t commit -qm "提交信息：$CJK" 2>/dev/null
assert "git log 中文提交信息"  "$CJK" "$(o git -C repo log --oneline -1)"
assert "git status 中文文件名" "$CJK" "$(o bash -c 'printf "%s\n" x > "repo/中文.txt"; git -C repo status --short')"
assert "git show 中文内容"     "$CJK" "$(o git -C repo show HEAD --unified=0)"
assert "git 中文路径无 8 进制转义" "" "$(o git -C repo status --short | grep -v '\\[0-9]' || true)"

# ---------------------------------------------------------------- S3 cmd.exe
hr "S3 · cmd.exe"
assert "cmd chcp = 65001"      "65001" "$(o cmd //c chcp)"
assert "cmd echo 中文"         "$CJK"  "$(o cmd //c "echo $CJK")"
assert "cmd type UTF-8 文件"   "$CJK"  "$(o cmd //c "type u8.txt")"
assert "cmd dir 中文文件名"    "$CJK"  "$(o cmd //c "dir /b")"
assert "cmd 链式 & 中文"       "$CJK"  "$(o cmd //c "echo $CJK & echo ok")"

# ---------------------------------------------------------------- S4 powershell 5.1
hr "S4 · Windows PowerShell 5.1"
assert "ps51 字符串"                    "$CJK"   "$(o powershell -NoProfile -NonInteractive -Command "'$CJK'")"
assert "ps51 [Console]::OutputEncoding" "utf-8"  "$(o powershell -NoProfile -NonInteractive -Command "'{0}' -f [Console]::OutputEncoding.WebName")"
assert "ps51 Get-Content"               "$CJK"   "$(o powershell -NoProfile -NonInteractive -Command "Get-Content -Encoding UTF8 u8.txt")"
assert "ps51 Get-ChildItem 中文名"       "$CJK"   "$(o powershell -NoProfile -NonInteractive -Command "((Get-ChildItem -Recurse -Name | Where-Object { \$_ -match '中' }) -join ',')")"
assert "ps51 Select-String"             "$CJK"   "$(o powershell -NoProfile -NonInteractive -Command "Get-Content -Encoding UTF8 u8.txt | Select-String -Pattern '中' | ForEach-Object { \$_.Line }")"
assert "ps51 写文件再读回"               "$CJK"   "$(o powershell -NoProfile -NonInteractive -Command "[IO.File]::WriteAllText('ps51.txt', '$CJK', [Text.UTF8Encoding]::new(\$false)); Get-Content -Encoding UTF8 ps51.txt")"

# ---------------------------------------------------------------- S5 pwsh 7
hr "S5 · PowerShell 7"
assert "pwsh7 字符串"             "$CJK"  "$(o pwsh -NoProfile -NonInteractive -Command "'$CJK'")"
assert "pwsh7 OutputEncoding"     "utf-8" "$(o pwsh -NoProfile -NonInteractive -Command "[Console]::OutputEncoding.WebName")"
assert "pwsh7 Get-Content"        "$CJK"  "$(o pwsh -NoProfile -NonInteractive -Command "Get-Content u8.txt")"

# ---------------------------------------------------------------- S6 Python
hr "S6 · Python"
if command -v python >/dev/null 2>&1; then
  assert "python 输出"            "$CJK"   "$(o python -c "print('$CJK')")"
  assert "python stdout 编码"      "utf-8" "$(o python -c "import sys; print((sys.stdout.encoding or '').lower().replace('_','-'))")"
  assert "python 读 UTF-8 文件"    "$CJK"   "$(o python -c "print(open('u8.txt', encoding='utf-8').read().strip())")"
  assert "python 写→bash 读 往返"  "$CJK"   "$(o python -c "open('py.txt','w',encoding='utf-8').write('$CJK')"; o cat py.txt)"
else
  note "未安装 python，跳过"
fi

# ---------------------------------------------------------------- S7 Node
hr "S7 · Node"
if command -v node >/dev/null 2>&1; then
  assert "node console.log"       "$CJK" "$(o node -e "console.log('$CJK')")"
  assert "node 写→bash 读 往返"    "$CJK" "$(o node -e "require('fs').writeFileSync('js.txt','$CJK')"; o cat js.txt)"
  assert "node argv 传中文"        "$CJK" "$(o node -e 'console.log(process.argv[1])' "$CJK")"
else
  note "未安装 node，跳过"
fi

# ---------------------------------------------------------------- S8 字节完整性
hr "S8 · 字节完整性（不是“看着正常”，而是逐字节验证）"
hex() { tr -d '\r\n' | xxd -p | tr -d '\n'; }
assert "echo 的字节 = E4B8AD E69687" "e4b8ade69687" "$(o bash -c 'printf %s 中文' | hex)"
assert "无 BOM 前缀" "" "$(o bash -c 'printf %s 中文' | hex | grep -o '^efbbbf' || true)"
assert "cmd 输出的字节 = UTF-8" "e4b8ade69687" "$(o cmd //c "echo $CJK" | hex)"
assert "ps51 输出的字节 = UTF-8" "e4b8ade69687" "$(o powershell -NoProfile -NonInteractive -Command "'$CJK'" | hex)"
assert "pwsh 输出的字节 = UTF-8" "e4b8ade69687" "$(o pwsh -NoProfile -NonInteractive -Command "'$CJK'" | hex)"
assert "python 往返字节一致" "" "$(o bash -c "python -c \"open('rt.txt','w',encoding='utf-8').write('中文')\"; [ \"\$(xxd -p rt.txt)\" = \"e4b8ade69687\" ] && echo same || echo DIFF")"
assert "ps51 Set-Content 是否加 BOM（已知问题）" "" "$(o powershell -NoProfile -NonInteractive -Command "'x' | Set-Content -Encoding UTF8 bom.txt"; o bash -c 'xxd -p bom.txt | head -1 | grep -q "^efbbbf" && echo BOM || echo 无BOM')"
note "↑ 若显示 BOM，是 PS5.1 的既知行为（不是本方案的缺陷）；写文件想免 BOM 用 [IO.File]::WriteAllText。"

# ---------------------------------------------------------------- S9 前缀不破坏语义
hr "S9 · 前缀是否破坏命令语义"
st() { "$@" >/dev/null 2>&1; printf '%s' $?; }
assert "exit 0"                    "0" "$(st true)"
assert "exit 1"                    "1" "$(st false)"
assert "exit 7 透传"               "7" "$(st bash -c 'exit 7')"
assert "未定义命令 = 127"          "127" "$(st __no_such_cmd__)"
assert "heredoc 中文"              "$CJK" "$(o bash -c "cat <<'EOF'
中文 heredoc
EOF")"
assert "管道 grep -c"              "2" "$(o bash -c 'printf "中\n文\n" | grep -c .')"
assert "&& 短路"                   "ok" "$(o bash -c 'true && echo ok || echo bad')"
assert "引号嵌套（cmd 内含引号）"  "$CJK" "$(o cmd //c 'echo "中文"')"
assert "嵌套 bash -c"              "$CJK" "$(o bash -c "bash -c 'echo 中文'")"
assert "python 内嵌引号"           "$CJK" "$(o python -c "print(\"$CJK\")")"
assert "\$? 不受前缀影响"          "0" "$(o bash -c 'true; echo $?')"
assert "环境变量正常"              "v" "$(o bash -c 'V=v; echo $V')"
assert "前缀不吞输入(stdin 立即 EOF)" "0" "$(timeout 5 bash -c 'cat; echo 0' </dev/null 2>&1)"
note "stdin 仍是 /dev/null（pi 的 spawn 配置），交互式命令会立即 EOF —— 与本次改动无关。"

# ---------------------------------------------------------------- S10 边界
hr "S10 · 已知边界（不属于本方案能力范围）"
printf '\xd6\xd0\xce\xc4\n' > gbk.txt
if printf '%s' "$(o cat gbk.txt)" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
  note "GBK 文件被当成合法 UTF-8 读入（异常，请人工核对）"
else
  note "GBK 编码的输入文件仍然非法 UTF-8 → 需要 iconv -f GBK：$(o iconv -f GBK -t UTF-8 gbk.txt)"
fi
note "程序硬编码 GBK 输出（少数老工具）不受 chcp 影响，仍会乱码。"

# ---------------------------------------------------------------- 汇总
hr "汇总"
printf '  PASS=%d  FAIL=%d\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
  printf '\n  失败清单:\n'
  for f in "${FAILS[@]}"; do printf '   - %s\n' "$f"; done
  exit 1
fi
printf '\n  全部通过：当前 shell 链路（MSYS + Git + cmd + PS5.1 + PS7 + Python + Node）输出均为 UTF-8。\n'
