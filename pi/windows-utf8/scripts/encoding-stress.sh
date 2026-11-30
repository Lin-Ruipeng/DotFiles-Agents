#!/usr/bin/env bash
# 对抗性压力测试：专攻 GBK 时代最容易咬人的字符，以及 pi 的 50KB 截断边界。
set -u
PASS=0; FAIL=0; FAILS=()
TMP=$(mktemp -d "${TMPDIR:-/tmp}/enc-stress.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
cd "$TMP" || exit 1

# 已知 UTF-8 字节（手工核对过的常量）
EMOJI='😀';        EMOJI_HEX='f09f9880'      # U+1F600
CJKB='𠀀';        CJKB_HEX='f0a08080'       # U+20000（GBK 无法表示）
ACCENT=$'e\u0301'                            # e + combining acute
ACCENT_HEX='65cc81'
AR='العربية'
FULL='Ａ，。「」'

hr()   { printf '\n=== %s ===\n' "$*"; }
note() { printf '  INFO  %s\n' "$*"; }
hex()  { tr -d '\r\n' | xxd -p | tr -d '\n'; }
o()    { "$@" 2>&1; }

assert() {
  local name="$1" want="$2" got="$3" why=""
  printf '%s' "$got" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || why="非法 UTF-8 字节"
  [ -z "$why" ] && [[ "$got" == *$'\ufffd'* ]] && why="含 U+FFFD"
  [ -z "$why" ] && [ -n "$want" ] && [[ "$got" != *"$want"* ]] && why="不含期望内容"
  if [ -z "$why" ]; then PASS=$((PASS+1)); printf '  PASS  %s\n' "$name"
  else FAIL=$((FAIL+1)); FAILS+=("$name :: $why :: $(printf '%q' "$got" | cut -c1-90)")
       printf '  FAIL  %s  <-- %s\n' "$name" "$why"; fi
}
assert_hex() {
  local name="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then PASS=$((PASS+1)); printf '  PASS  %s  [%s]\n' "$name" "$got"
  else FAIL=$((FAIL+1)); FAILS+=("$name :: hex 不符 期望 $want 实际 $got")
       printf '  FAIL  %s  <-- hex %s != %s\n' "$name" "$got" "$want"; fi
}

# ---------------------------------------------------------------- A. 4 字节 & 组合字符
hr "A · 4 字节字符 / 代理对 / 组合字符（GBK 时代必炸）"
assert_hex "bash echo 😀"          "$EMOJI_HEX"  "$(o echo "$EMOJI" | hex)"
assert_hex "bash 字面量 𠀀"        "$CJKB_HEX"   "$(o printf '%s' "$CJKB" | hex)"
assert_hex "bash 组合字符 e+ ́"     "$ACCENT_HEX" "$(o printf '%s' "$ACCENT" | hex)"
assert_hex "cmd echo 😀"           "$EMOJI_HEX"  "$(o cmd //c "echo $EMOJI" | hex)"
assert_hex "cmd echo 𠀀"           "$CJKB_HEX"   "$(o cmd //c "echo $CJKB" | hex)"
assert_hex "ps51 '😀'"             "$EMOJI_HEX"  "$(o powershell -NoProfile -NonInteractive -Command "'$EMOJI'" | hex)"
assert_hex "ps51 '𠀀'（代理对）"     "$CJKB_HEX"   "$(o powershell -NoProfile -NonInteractive -Command "'$CJKB'" | hex)"
assert_hex "pwsh '😀'"             "$EMOJI_HEX"  "$(o pwsh -NoProfile -NonInteractive -Command "'$EMOJI'" | hex)"
assert_hex "python '😀'"           "$EMOJI_HEX"  "$(o python -c "print('$EMOJI')" | hex)"
assert_hex "node '😀'"             "$EMOJI_HEX"  "$(o node -e "console.log('$EMOJI')" | hex)"
assert "阿拉伯语输出"                "$AR"        "$(o echo "$AR")"
assert "全角标点"                    "$FULL"      "$(o echo "$FULL")"
assert "ZWJ 家庭 emoji 👨‍👩‍👧‍👦"        "👨‍👩‍👧‍👦"     "$(o echo '👨‍👩‍👧‍👦')"
assert "RTL 不插控制符（无 U+202E）" ""           "$(o echo "$AR" | grep -c $'\u202e' || true)"

# ---------------------------------------------------------------- B. 跨层三角往返
hr "B · 跨层三角往返（bash ⇄ node ⇄ python ⇄ cmd ⇄ ps51）"
printf '%s' "${EMOJI}${CJKB}${AR}中文" > tri_src.txt
assert_hex "源文件字节" "${EMOJI_HEX}${CJKB_HEX}d8a7d984d8b9d8b1d8a8d98ad8a9e4b8ade69687" "$(hex < tri_src.txt)"
assert_hex "node 读源 → 写" "$(hex < tri_src.txt)" "$(o node -e "const fs=require('fs');fs.writeFileSync('tri_node.txt',fs.readFileSync('tri_src.txt','utf8'))"; hex < tri_node.txt)"
assert_hex "python 读源 → 写" "$(hex < tri_src.txt)" "$(o python -c "open('tri_py.txt','w',encoding='utf-8').write(open('tri_src.txt',encoding='utf-8').read())"; hex < tri_py.txt)"
assert_hex "ps51 WriteAllText 往返" "$(hex < tri_src.txt)" "$(o powershell -NoProfile -NonInteractive -Command "[IO.File]::WriteAllText('tri_ps.txt',[IO.File]::ReadAllText('tri_src.txt',[Text.UTF8Encoding]::new(\$false)),[Text.UTF8Encoding]::new(\$false))"; hex < tri_ps.txt)"
assert_hex "cmd type 透传" "${EMOJI_HEX}${CJKB_HEX}" "$(o cmd //c 'type tri_src.txt' | head -c 8 | hex)"
assert "三层嵌套 bash→cmd→bash" "$EMOJI" "$(o bash -c "cmd //c 'echo $EMOJI'")"

# ---------------------------------------------------------------- C. 文件名/路径
hr "C · 文件名含 emoji / 生僻字"
D="dir_${EMOJI}_${CJKB}"
mkdir -p "$D"; printf '%s\n' "中文" > "$D/f_中文.txt"
assert "bash ls 文件名"      "$EMOJI" "$(o ls -1)"
assert "find 定位"           "$CJKB"  "$(o find "$D" -name '*中*')"
assert "cmd dir /b 可列举"   "$EMOJI" "$(o cmd //c 'dir /b')"
assert "ps51 Get-ChildItem"  "$EMOJI" "$(o powershell -NoProfile -NonInteractive -Command "(Get-ChildItem -Name) -join ','")"
assert "node fs.readdir"     "$EMOJI" "$(o node -e "console.log(require('fs').readdirSync('.').join(','))")"
assert "python os.listdir"   "$EMOJI" "$(o python -c "import os;print(','.join(os.listdir('.')))")"
assert "cat 路径含 emoji"     "中文"  "$(o cat "$D/f_中文.txt")"

# ---------------------------------------------------------------- D. 参数 / 环境变量 / .bat
hr "D · argv / 环境变量 / 批处理"
export PI_CJK_VAR="变量${EMOJI}"
assert "环境变量 → cmd %VAR%" "$EMOJI" "$(o cmd //c 'echo %PI_CJK_VAR%')"
assert "argv → node"         "$EMOJI" "$(o node -e 'console.log(process.argv[1])' "arg_$EMOJI")"
assert "argv → python"       "$EMOJI" "$(o python -c 'import sys;print(sys.argv[1])' "arg_$EMOJI")"
printf '@echo off\r\necho 批处理😀中文\r\n' > t.bat
assert "bat 文件内 CJK+emoji" "$EMOJI" "$(o cmd //c t.bat)"
assert "bat 内 %VAR%"         "$EMOJI" "$(o cmd //c 'echo %PI_CJK_VAR%')"

# ---------------------------------------------------------------- E. 原生工具
hr "E · Windows 原生工具输出"
for t in "where cmd" "whoami" "ver" "tasklist /fo csv /nh" "ipconfig" "systeminfo"; do
  out=$(o cmd //c "$t" | head -c 400 | head -3)
  assert "cmd //c $t" "" "$out"
done
assert "wmic os get caption" "" "$(o cmd //c 'wmic os get caption' | head -3)"
assert "tasklist 无乱码字符" "" "$(o cmd //c 'tasklist' | head -5)"
assert "chcp 本身可读"       "65001" "$(o cmd //c chcp)"

# ---------------------------------------------------------------- F. Git 高级
hr "F · Git 里的 emoji / 生僻字"
git init -q r; git -C r config core.quotepath false
printf '%s\n' "${EMOJI}${CJKB}中文" > "r/${EMOJI}${CJKB}.txt"
git -C r add -A
git -C r -c user.name=t -c user.email=t@t commit -qm "feat: ${EMOJI} ${CJKB} 中文提交" 2>/dev/null
git -C r -c user.name=t -c user.email=t@t branch "分支${EMOJI}" 2>/dev/null
printf '%s\n' "脏工作区" >> "r/${EMOJI}${CJKB}.txt"
assert "git log emoji"      "$EMOJI" "$(o git -C r log --oneline -1)"
assert "git show 内容"      "$CJKB"  "$(o git -C r show HEAD --unified=0)"
assert "git branch emoji"   "$EMOJI" "$(o git -C r branch --list)"
assert "git status 文件名"  "$EMOJI" "$(o git -C r status --short)"
assert "git diff 内容"     "脏工作区" "$(o git -C r diff)"

# ---------------------------------------------------------------- G. 排序/管道/重定向
hr "G · 文本处理与重定向"
assert "sort 不破坏字节"  "e4b8ad" "$(o bash -c 'printf "中\n文\n" | sort | head -1' | hex | cut -c1-6)"
assert "uniq -c"          "2" "$(o bash -c 'printf "中\n中\n" | uniq -c' | awk '{print $1}')"
assert "awk 处理 emoji"   "$EMOJI" "$(o bash -c "printf '%s\n' '$EMOJI' | awk '{print \$0}'")"
assert "重定向写读"        "中文"  "$(o bash -c 'echo 中文 > red.txt'; o cat red.txt)"
assert "2>&1 合并"         "中文"  "$(o bash -c 'echo 中文 >&2' 2>&1)"
# cut -c 在 MSYS coreutils 上是字节模式（实测 e4），会切碎多字节字符 -> 残留风险
CUT1=$(o bash -c 'printf 中文 | cut -c1' | hex)
if [ "$CUT1" = "e4b8ad" ]; then
  note "cut -c 按字符工作（GNU 正常行为）"
else
  note "残留风险：cut -c 在 MSYS 上是字节模式，cut -c1 得到半个字符 [$CUT1]；中文请改用 \${s:0:1} 或 awk substr"
fi
assert "bash \${s:0:1} 按字符" "e4b8ad" "$(o bash -c 's=中文; printf %s "${s:0:1}"' | hex)"
assert "awk substr 按字符"     "e4b8ad" "$(o bash -c 'printf 中文 | awk "{printf \"%s\", substr(\$0,1,1)}"' | hex)"
assert "wc -c 字节数正确"      "10"    "$(o bash -c 'printf 中😀文 | wc -c' | tr -d ' ')"
assert "wc -m 对 3 字节字符正确" "2"   "$(o bash -c 'printf 中文 | wc -m' | tr -d ' ')"
WCM=$(o bash -c 'printf 中😀文 | wc -m' | tr -d ' ')
[ "$WCM" = "3" ] && note "wc -m 对 4 字节字符正确" || note "残留风险：wc -m 把 😀 数成 2（得到 $WCM 而非 3），emoji 长度统计请用 python/node"

# ---------------------------------------------------------------- H. 截断边界（50KB）
hr "H · 50KB 截断边界（多字节安全）"
python - <<'PY' > big.txt
import sys
sys.stdout.write("中" * 20000 + "\nTAIL_MARKER_中文😀\n")
PY
note "生成 60000+ 字节，pi 会按整行截断到约 50KB；最后一行必须是完整字符。"
printf '  尾部预览: '; tail -n 1 big.txt; printf '\n'
assert "文件本身完整"  "TAIL_MARKER_中文😀" "$(o tail -1 big.txt)"
note "↑ 真实截断发生在我收到的输出里，需人工看末尾是否为 U+FFFD。"

# ---------------------------------------------------------------- 汇总
hr "汇总"
printf '  PASS=%d  FAIL=%d\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then printf '\n  失败:\n'; for f in "${FAILS[@]}"; do printf '   - %s\n' "$f"; done; exit 1; fi
printf '\n  压力测试全部通过。\n'
