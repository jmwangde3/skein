#!/usr/bin/env bash
# Skein 自动化冒烟测试（覆盖接手包完整性、老库收编、ai-memory 正常/失败显错与 BOM 校验）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/skein-cli"
chmod +x "$CLI"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/skein-smoke.XXXXXX")"
TMP="$(cd "$TMP" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

# Use local fixtures even when the workstation has a running capture service.
mkdir -p "$TMP/mockbin"
printf '#!/usr/bin/env bash\nprintf "[]\\n"\n' > "$TMP/mockbin/ai-memory"
printf '#!/usr/bin/env bash\nprintf "[]\\n"\n' > "$TMP/mockbin/cass"
chmod +x "$TMP/mockbin/ai-memory" "$TMP/mockbin/cass"
export PATH="$TMP/mockbin:$PATH"

PASS=0
ok() { PASS=$((PASS + 1)); printf '[PASS %02d] %s\n' "$PASS" "$1"; }
fail() { printf '[FAIL] %s\n' "$1" >&2; exit 1; }

WS="$TMP/测试工作区"
DATA="$TMP/skein-data"
mkdir -p "$WS/sub-alpha" "$WS/sub-beta" "$WS/docs-only"
git -C "$WS/sub-alpha" init -q
git -C "$WS/sub-alpha" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "init alpha"
git -C "$WS/sub-beta" init -q
git -C "$WS/sub-beta" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "init beta"

# 1. init 建库（带 --trae）
"$CLI" init --workspace "$WS" --data "$DATA" --trae >/dev/null
[ -f "$WS/AGENTS.local.md" ] || fail "未生成 AGENTS.local.md"
[ -f "$WS/.trae/rules/project_rules.md" ] || fail "未生成 TRAE 规则"
[ -f "$DATA/测试工作区/kb/facts/projects/INDEX.md" ] || fail "未生成项目档案索引"
[ -f "$DATA/测试工作区/kb/facts/workspace-map.md" ] || fail "未生成工作区地图"
ok "中文路径建库、路由、地图、索引与 TRAE 规则生成成功"

ORGANIZE_WS="$TMP/整理工作区"
mkdir -p "$ORGANIZE_WS/旧资料" "$ORGANIZE_WS/网络项目"
printf '保留资料\n' > "$ORGANIZE_WS/旧资料/说明.md"
printf '旧文件\n' > "$ORGANIZE_WS/散落笔记.md"
py="$(command -v python3 || command -v python)"
"$py" -X utf8 - "$ORGANIZE_WS" <<'PY'
import sys
from pathlib import Path
root = Path(sys.argv[1])
(root / "网络项目/资料").symlink_to(root / "旧资料", target_is_directory=True)
(root / "旧入口.md").symlink_to(root / "散落笔记.md")
PY
organize_plan="$TMP/organize.json"
cat > "$organize_plan" <<'JSON'
{
  "moves": [{"from":"旧资料","to":"网络项目/资料"}],
  "remove_links": [{"path":"旧入口.md","target":"散落笔记.md"}],
  "projects": ["网络项目"]
}
JSON
preview="$("$CLI" init --workspace "$ORGANIZE_WS" --plan --organize "$organize_plan")"
grep -qF 'ORGANIZE: PREVIEW' <<< "$preview" || fail "建库预览未显示整理清单"
[ -L "$ORGANIZE_WS/网络项目/资料" ] && [ ! -e "$ORGANIZE_WS/AGENTS.local.md" ] || fail "整理预览写入了工作区"
"$CLI" init --workspace "$ORGANIZE_WS" --data "$DATA" --organize "$organize_plan" >/dev/null
[ -f "$ORGANIZE_WS/网络项目/资料/说明.md" ] && [ ! -L "$ORGANIZE_WS/网络项目/资料" ] && [ ! -e "$ORGANIZE_WS/旧资料" ] || fail "建库未用实际资料取代旧链接"
[ -f "$ORGANIZE_WS/散落笔记.md" ] && [ ! -L "$ORGANIZE_WS/旧入口.md" ] || fail "移除旧入口影响了实际文件"
org_index="$DATA/整理工作区/kb/facts/projects/INDEX.md"
grep -qF '网络项目.md | TODO' "$org_index" || fail "整理后的项目未进建库索引"
cat > "$organize_plan" <<'JSON'
{"moves":[{"from":"散落笔记.md","to":"另一个项目/笔记.md"}],"projects":["另一个项目"]}
JSON
"$CLI" organize --workspace "$ORGANIZE_WS" --apply "$organize_plan" >/dev/null
grep -qF '另一个项目.md | TODO' "$org_index" || fail "独立整理未刷新已有库项目索引"
[ -f "$ORGANIZE_WS/另一个项目/笔记.md" ] && [ ! -e "$ORGANIZE_WS/散落笔记.md" ] || fail "独立整理未移动文件实体"
cat > "$organize_plan" <<'JSON'
{"moves":[{"from":"另一个项目/笔记.md","to":"待整理.md"},{"from":"网络项目/资料/说明.md","to":"另一个项目/笔记.md"}]}
JSON
if "$CLI" organize --workspace "$ORGANIZE_WS" --apply "$organize_plan" >/dev/null 2>&1; then fail "整理接受了重叠和已占用的路径"; fi
[ -f "$ORGANIZE_WS/另一个项目/笔记.md" ] && [ ! -e "$ORGANIZE_WS/待整理.md" ] || fail "非法清单导致部分移动"
cat > "$organize_plan" <<'JSON'
{"moves":[{"from":"网络项目","to":"重命名的项目"}]}
JSON
if "$CLI" organize --workspace "$ORGANIZE_WS" --apply "$organize_plan" >/dev/null 2>&1; then fail "整理搬动了已关联索引的项目"; fi
[ -d "$ORGANIZE_WS/网络项目/.git" ] && [ ! -e "$ORGANIZE_WS/重命名的项目" ] || fail "已有项目路径受到无效清单影响"
ok "建库与独立整理共用预览、实体迁移、旧链接清理和项目登记"

# An existing independent project belongs in the parent catalogue without sharing its notes.
HANDOFF_WS="$TMP/交接工作区"
mkdir -p "$HANDOFF_WS/子 项目" "$HANDOFF_WS/_tmp/弃用副本"
git -C "$HANDOFF_WS" init -q
git -C "$HANDOFF_WS/子 项目" init -q
git -C "$HANDOFF_WS/_tmp/弃用副本" init -q
printf '待分类\n' > "$HANDOFF_WS/待分类.md"
"$CLI" init --workspace "$HANDOFF_WS/子 项目" --data "$DATA" >/dev/null
preview="$("$CLI" init --workspace "$HANDOFF_WS" --plan)"
grep -qF '子 项目 | 独立库' <<< "$preview" || fail "预览遗漏独立子项目"
grep -qF '待分类.md' <<< "$preview" || fail "预览遗漏待确认归属的文件"
if grep -qF '弃用副本' <<< "$preview" || [ -e "$HANDOFF_WS/AGENTS.local.md" ]; then fail "预览纳入临时仓或修改了工作区"; fi
"$CLI" init --workspace "$HANDOFF_WS" --data "$DATA" >/dev/null
handoff_index="$DATA/交接工作区/kb/facts/projects/INDEX.md"
printf '\n## 待确认的项目归属\n\n- 外部服务：见旧库交接入口。\n\n## 其他\n\n- 其他说明\n' >> "$handoff_index"
mkdir -p "$DATA/交接工作区/kb/archive/legacy-kb"
printf '正文不会出现在预览\n' > "$DATA/交接工作区/kb/archive/legacy-kb/外部服务交接.md"
preview="$("$CLI" init --workspace "$HANDOFF_WS" --plan)"
grep -qF '外部服务：见旧库交接入口。' <<< "$preview" || fail "建库预览遗漏已记录的外部项目线索"
grep -qF 'archive/legacy-kb/外部服务交接.md' <<< "$preview" || fail "建库预览遗漏旧库交接入口"
if grep -qE '其他说明|正文不会出现在预览' <<< "$preview"; then fail "预览输出了无关小节或档案正文"; fi
sed 's/| TODO |/| READY |/' "$handoff_index" > "$handoff_index.test"
mv "$handoff_index.test" "$handoff_index"
printf '\n> 人工确认的说明\n' >> "$handoff_index"
git -C "$HANDOFF_WS/_tmp/弃用副本" status -sb >/dev/null
git init -q "$HANDOFF_WS/待确认仓"
"$CLI" init --workspace "$HANDOFF_WS" --data "$DATA" >/dev/null
grep -qF '待确认仓.md | TODO' "$handoff_index" || fail "刷新未补登记候选"
grep -qF '人工确认的说明' "$handoff_index" || fail "刷新覆盖人工登记说明"
(
  cd "$HANDOFF_WS/子 项目"
  if "$CLI" projects list >/dev/null 2>&1; then fail "独立子项目绕过父工作区的接手登记"; fi
  "$CLI" mark --id child-task --goal '恢复子项目独立锚点' --next '核对' >/dev/null
)
(
  cd "$HANDOFF_WS"
  context="$("$CLI" resume --project '子 项目')"
  grep -qF 'TASK_ANCHOR: SINGLE (child-task)' <<< "$context" || fail "所选独立项目锚点未恢复"
  initial="$("$CLI" projects list --session a)"
  grep -qF 'OPEN (0/2)' <<< "$initial" || fail "只有已确认的两个项目应可接手"
  [ ! -e "$DATA/交接工作区/project-handoff.sqlite3" ] || fail "预览接手列表不应创建会话数据"
  "$CLI" projects claim . --session a > "$TMP/handoff-a.out" 2>&1 & a=$!
  "$CLI" projects claim . --session b > "$TMP/handoff-b.out" 2>&1 & b=$!
  if wait "$a"; then
    if wait "$b"; then fail "并发重复接手同一项目"; fi
    winner=a loser=b
  elif wait "$b"; then winner=b loser=a
  else fail "两个并发会话均未成功"; fi
  owned="$("$CLI" projects list --session "$winner")"
  grep -q $'^OWNED\t\.\t' <<< "$owned" || fail "当前会话无法找回自己的项目"
  remaining="$("$CLI" projects list --session "$loser")"
  grep -qx $'AVAILABLE\t子 项目' <<< "$remaining" || fail "另一个会话未看到剩余项目"
  if "$CLI" projects claim '子 项目' --session "$winner" >/dev/null 2>&1; then fail "同一会话重复占用项目"; fi
  "$CLI" projects claim '子 项目' --session "$loser" >/dev/null
  all="$("$CLI" projects list --session c)"
  grep -qF 'ALL_CLAIMED (2/2)' <<< "$all" || fail "全部接手没有报告完成"
  receipt="$(awk -F'\t' '$2=="." { print $3 }' <<< "$all")"
  if "$CLI" projects release . --session c >/dev/null 2>&1; then fail "外部会话可无凭据释放项目"; fi
  "$CLI" projects release . --session c --stopped "$receipt" >/dev/null
  "$CLI" projects claim . --session c >/dev/null
  if "$CLI" projects release . --session "$winner" --stopped "$receipt" >/dev/null 2>&1; then fail "过期凭据释放了新会话的项目"; fi
)
ok "独立子项目发现、只读预览、会话过滤和并发接手互斥通过"

# 2. 归属冲突拦截
WS2="$TMP/other/测试工作区"
mkdir -p "$WS2"
if "$CLI" init --workspace "$WS2" --data "$DATA" >/dev/null 2>&1; then
  fail "同名不同工作区未被 .skein-scope 拦截"
fi
ok "同名工作区归属冲突被正确拦截"

# 3. 老库收编（--adopt-existing）：无 .skein-scope 且无 facts/projects/ 的非空目录
LEGACY_WS="$TMP/老项目"
LEGACY_DATA="$TMP/legacy-data"
mkdir -p "$LEGACY_WS" "$LEGACY_DATA/老项目/kb/facts"
git -C "$LEGACY_WS" init -q
git -C "$LEGACY_WS" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "legacy"
echo "# 旧事实" > "$LEGACY_DATA/老项目/kb/facts/old.md"
cat > "$LEGACY_WS/AGENTS.md" <<'LEG'
# 老项目规则
<!-- skein-rules -->
## 自定义收尾纪律
- 保留我自己的自定义规则
<!-- /skein-rules -->
LEG
if "$CLI" init --workspace "$LEGACY_WS" --data "$LEGACY_DATA" >/dev/null 2>&1; then
  fail "未加 --adopt-existing 时不应接管无标记非空目录"
fi
"$CLI" init --workspace "$LEGACY_WS" --data "$LEGACY_DATA" --adopt-existing >/dev/null
[ -f "$LEGACY_DATA/老项目/.skein-scope" ] || fail "收编后未补 .skein-scope"
[ -f "$LEGACY_DATA/老项目/kb/facts/old.md" ] || fail "收编误删了旧知识库文件"
[ -f "$LEGACY_DATA/老项目/kb/facts/projects/INDEX.md" ] || fail "收编未补齐 projects/INDEX.md"
grep -q "保留我自己的自定义规则" "$LEGACY_WS/AGENTS.md" || fail "--adopt-existing 静默覆盖了自定义 skein-rules 块"
"$CLI" init --workspace "$LEGACY_WS" --data "$LEGACY_DATA" --adopt-existing --update-rules >/dev/null
grep -q "Skein v2 工作纪律" "$LEGACY_WS/AGENTS.md" || fail "--update-rules 未更新规则块"
ls "$LEGACY_DATA/老项目/backups"/AGENTS.md.*.bak >/dev/null 2>&1 || fail "--update-rules 更新前未自动备份 AGENTS.md"
ok "老库 --adopt-existing 默认保留自定义规则，--update-rules 自动备份后更新"

# A generated-file refresh must preserve unrelated work and staging state.
kb="$DATA/测试工作区/kb"
echo "草稿" > "$kb/facts/draft.md"
git -C "$kb" add -- facts/draft.md
echo "新草稿" > "$kb/facts/pending.md"
echo "地图变化" > "$WS/extra.txt"
"$CLI" init --workspace "$WS" --data "$DATA" >/dev/null
git -C "$kb" diff --cached --name-only | grep -qx 'facts/draft.md' || fail "刷新吞掉已暂存草稿"
if git -C "$kb" ls-files --error-unmatch facts/pending.md >/dev/null 2>&1; then fail "刷新提交无关文件"; fi
ok "刷新知识库仅提交工具生成的文件"

# 4. check --strict 拦截缺档案，补齐 READY 档案后通过
if (cd "$WS/sub-alpha" && "$CLI" check --strict >/dev/null 2>&1); then
  fail "缺最小档案时 check --strict 不应通过"
fi
cat > "$DATA/测试工作区/kb/facts/projects/sub-alpha.md" <<'EOF'
# sub-alpha
- 状态：READY
- 仓库：sub-alpha
## 定位
测试子仓 [源码]
EOF
(cd "$WS/sub-alpha" && "$CLI" check --strict >/dev/null)
ok "check --strict 正确拦截缺档案并在补齐 READY 档案后通过"

# With no task selected yet, retain the workspace inventory without opening all briefs.
overview="$(cd "$WS" && "$CLI" resume)"
grep -qF 'PROJECT_BRIEF: WORKSPACE_ROOT' <<< "$overview" && grep -qF 'sub-alpha | ' <<< "$overview" || fail "空工作区遗漏已登记子仓"
grep -qF 'TASK_ANCHOR: NONE' <<< "$overview" || fail "空工作区应无锚点"

# 5. 写前最小留痕 mark + 语义锚点 note + resume 含完整 PROJECT_BRIEF
(cd "$WS/sub-alpha" && "$CLI" mark --id "t-001" --goal "实现登录校验" --constraint "不引入新依赖" --next "写单测") >/dev/null
(cd "$WS/sub-alpha" && "$CLI" note --id "t-001" --type excluded "排除 JWT 方案：本地 CLI 无需无状态令牌") >/dev/null
(cd "$WS/sub-alpha" && "$CLI" note --id "t-001" --type hypothesis "假设本地配置均为 UTF-8") >/dev/null
res="$(cd "$WS/sub-alpha" && "$CLI" resume)"
echo "$res" | grep -q "PROJECT_BRIEF (" || fail "resume 未输出最小档案"
echo "$res" | grep -q "TASK_ANCHOR: SINGLE (t-001)" || fail "单任务自动定位失败"
echo "$res" | grep -q "排除 JWT 方案" || fail "语义锚点未出现在 resume 输出中"
ok "写前留痕、语义锚点追加与完整接手包（含最小档案）通过"

(cd "$WS/sub-alpha" && "$CLI" mark --goal "实现登录校验" --next "另一第一步") >/dev/null
again="$(cd "$WS/sub-alpha" && "$CLI" resume --full)"
grep -q '排除 JWT 方案' <<< "$again" && grep -q '本地配置均为 UTF-8' <<< "$again" || fail "重复 mark 丢失语义记录"
(cd "$WS/sub-alpha" && "$CLI" note --type goal "只检查登录校验") >/dev/null
(cd "$WS/sub-alpha" && "$CLI" note --type next "审查入口") >/dev/null
compact="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -q '只检查登录校验' <<< "$compact" && grep -q '审查入口' <<< "$compact" || fail "摘要漏掉最新目标或下一步"
if grep -q '实现登录校验' <<< "$compact"; then fail "摘要返回旧目标"; fi
ok "重复 mark 保留历史，简报选择最新目标与下一步"

# 6. ai-memory recent 正常调用与失败显错（禁止静默吞错）
MOCKBIN="$TMP/mockbin"
mkdir -p "$MOCKBIN"
cat > "$MOCKBIN/ai-memory" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "recent" ]; then
  [ "${2:-}" != "--json" ] || echo '[{"path":"sessions/mock-001.md","title":"sample","snippet":"done","updated_at":"2026-11-28T01:00:00Z"}]'
  exit 0
fi
echo "unexpected args: $*" >&2
exit 2
EOF
chmod +x "$MOCKBIN/ai-memory"
res_am="$(cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" resume)"
echo "$res_am" | grep -q "sessions/mock-001.md" || fail "resume 未正确调用 ai-memory recent"
(cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" check --strict >/dev/null)

cat > "$MOCKBIN/ai-memory" <<'EOF'
#!/usr/bin/env bash
echo 'INFO ai_memory_cli: ai-memory starting version="3.6.3"' >&2
echo 'Error: GET /admin/recent: server returned 404 Not Found: {"error":"project '''sub-alpha''' not found in workspace '''default'''"}' >&2
exit 1
EOF
chmod +x "$MOCKBIN/ai-memory"
res_am_404="$(cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" resume)"
echo "$res_am_404" | grep -q "尚未产生首次捕获记录" || fail "新项目 ai-memory 404 未优雅提示"
(cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" check --strict >/dev/null)

cat > "$MOCKBIN/ai-memory" <<'EOF'
#!/usr/bin/env bash
echo 'INFO ai_memory_cli: ai-memory starting version="3.6.3"' >&2
echo "Error: connection refused" >&2
exit 2
EOF
chmod +x "$MOCKBIN/ai-memory"
res_am_err="$(cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" resume)"
echo "$res_am_err" | grep -q "\[WARN_EXTERNAL_CAPTURE\]" || fail "ai-memory 真报错被静默吞掉"
echo "$res_am_err" | grep -q "connection refused" || fail "ai-memory 未提取真实 Error 行"
if (cd "$WS/sub-alpha" && PATH="$MOCKBIN:$PATH" "$CLI" check >/dev/null 2>&1); then
  fail "ai-memory 真报错时 check 不应全绿"
fi
ok "ai-memory 三态（正常 / 新项目404放行 / 真报错显错）均通过"

# Ensure long-running anchors stay short, while full history remains recoverable.
for n in 1 2 3 4 5; do
  (cd "$WS/sub-alpha" && "$CLI" note --type decision "历史判断-$n") >/dev/null
done
compact="$(cd "$WS/sub-alpha" && "$CLI" resume)"
full="$(cd "$WS/sub-alpha" && "$CLI" resume --full)"
grep -q '历史判断-1' <<< "$full" && grep -q '历史判断-5' <<< "$compact" || fail "历史或新判断缺失"
if grep -q '历史判断-1' <<< "$compact"; then fail "简报超出每类记录上限"; fi
grep -q 'resume --full' <<< "$compact" || fail "摘要未提示截断"

# 7. 多任务歧义拦截
(cd "$WS/sub-alpha" && "$CLI" mark --id "t-002" --goal "重构日志格式" --next "核对现有字段") >/dev/null
res2="$(cd "$WS/sub-alpha" && "$CLI" resume)"
echo "$res2" | grep -q "TASK_ANCHOR: MULTIPLE (2" || fail "多任务歧义未触发提示"
grep -qE 't-001 \| .*只检查登录校验' <<< "$res2" || fail "候选列表使用了旧目标"
if grep -qE 'PROJECT_BRIEF \(|EXTERNAL_CAPTURE' <<< "$res2"; then fail "多任务未选择时加载了正文"; fi
ok "多任务歧义拦截通过"

# 8. 关闭任务后回到单任务
(cd "$WS/sub-alpha" && "$CLI" close "t-002") >/dev/null
res3="$(cd "$WS/sub-alpha" && "$CLI" resume)"
echo "$res3" | grep -q "TASK_ANCHOR: SINGLE (t-001)" || fail "关闭任务后未回归单任务"
archived="$DATA/测试工作区/checkpoints/done/t-002.md"
active="$DATA/测试工作区/checkpoints/t-002.md"
cp "$archived" "$TMP/original-archive"
if (cd "$WS/sub-alpha" && "$CLI" mark --id t-002 --goal "新任务" >/dev/null 2>&1); then fail "复用了已归档 ID"; fi
[ ! -e "$active" ] || fail "创建失败却留下了活跃锚点"
# Model an old installation that already has both records.
sed -e 's/^status: CLOSED/status: ACTIVE/' -e 's/重构日志格式/另一目标/' "$archived" > "$active"
cp "$active" "$TMP/original-active"
if (cd "$WS/sub-alpha" && "$CLI" close t-002 >/dev/null 2>&1); then fail "close 覆盖了旧归档"; fi
cmp "$archived" "$TMP/original-archive" && cmp "$active" "$TMP/original-active" || fail "冲突时内容改变"
rm "$active"
ok "归档 ID 禁止复用，冲突时保留两份原文"

# A finished write must not trigger the "wait or terminate" gate.
echo "finished" > "$WS/sub-alpha/bg_test.log"
res_bg="$(cd "$WS/sub-alpha" && "$CLI" resume)"
if grep -qF '[WARN_BG_ACTIVE]' <<< "$res_bg"; then fail "一次保存误报正在写入"; fi
if ! grep -q 'write_probe: unavailable' <<< "$res_bg"; then
  # Stop the fixture even if a probe fails; it never writes outside TMP.
  (
    while [ -e "$WS/sub-alpha/bg_test.log" ]; do
      printf 'x' >> "$WS/sub-alpha/bg_test.log"
      sleep 0.05
    done
  ) &
  writer_pid=$!
  active="$(cd "$WS/sub-alpha" && "$CLI" resume)" || { kill "$writer_pid" 2>/dev/null || true; fail "写入采样失败"; }
  kill "$writer_pid" 2>/dev/null || true
  wait "$writer_pid" 2>/dev/null || true
  grep -qF '[WARN_BG_ACTIVE]' <<< "$active" || fail "漏检连续写入"
fi
rm -f "$WS/sub-alpha/bg_test.log"
ok "区分已完成的保存与采样期间的持续写入"

# 10. 并行 worktree 隔离与脏树防误删
wt_out="$(cd "$WS/sub-alpha" && "$CLI" wt-add "mod-a")"
wt_dir="${wt_out#*WT_READY dir=}"; wt_dir="${wt_dir% branch=*}"
[ -d "$wt_dir" ] && [ -f "$wt_dir/AGENTS.local.md" ] || fail "worktree 创建或路由复制失败"
wt_out2="$(cd "$WS/sub-alpha" && "$CLI" wt-add "mod-b")"
wt_dir2="${wt_out2#*WT_READY dir=}"; wt_dir2="${wt_dir2% branch=*}"
(cd "$wt_dir" && "$CLI" mark --goal "模块 A" --next "A1") >/dev/null
(cd "$wt_dir2" && "$CLI" mark --goal "模块 B" --next "B1") >/dev/null
wa="$(cd "$wt_dir" && "$CLI" resume)"
wb="$(cd "$wt_dir2" && "$CLI" resume)"
for packet in "$wa" "$wb"; do
  grep -q 'PROJECT_BRIEF (' <<< "$packet" || fail "worktree 未找到原项目档案"
  grep -q 'TASK_ANCHOR: SINGLE' <<< "$packet" || fail "worktree 未匹配唯一任务"
done
grep -q '模块 A' <<< "$wa" && grep -q '模块 B' <<< "$wb" || fail "worktree 任务不匹配"
if grep -q '模块 B' <<< "$wa" || grep -q '模块 A' <<< "$wb"; then fail "worktree 串任务"; fi
root_tasks="$(cd "$WS" && "$CLI" resume)"
grep -q 'TASK_ANCHOR: MULTIPLE' <<< "$root_tasks" || fail "根目录未发现多任务"
grep -qF '模块 A' <<< "$root_tasks" && grep -qF '模块 B' <<< "$root_tasks" || fail "候选遗漏外部 worktree"
if grep -qE 'PROJECT_BRIEF \(|EXTERNAL_CAPTURE' <<< "$root_tasks"; then fail "选任务前载入了其他正文"; fi
wt_id="${wt_out##* task_id=}"
picked="$(cd "$WS" && "$CLI" resume --id "$wt_id" --full)"
grep -qF "TASK_ANCHOR: SINGLE ($wt_id)" <<< "$picked" && grep -qF 'branch: feat/mod-a' <<< "$picked" || fail "选中任务后未恢复正确工作树"
ok "多仓根按 Git 注册的 worktree 列候选和按 ID 接手"
lock="$(git -C "$wt_dir" rev-parse --path-format=absolute --git-path index.lock)"
touch "$lock"
locked="$(cd "$wt_dir" && "$CLI" resume)"
other="$(cd "$wt_dir2" && "$CLI" resume)"
rm -f "$lock"
grep -q 'GIT_INDEX_LOCK:' <<< "$locked" || fail "漏检 linked worktree 的锁"
if grep -q 'GIT_INDEX_LOCK:' <<< "$other"; then fail "误报其他工作树的锁"; fi
(cd "$wt_dir2" && "$CLI" close "${wt_out2##* task_id=}") >/dev/null
(cd "$WS/sub-alpha" && "$CLI" wt-clean "mod-b") >/dev/null
git -C "$WS/sub-alpha" branch -d feat/mod-b >/dev/null
if (cd "$WS/sub-alpha" && "$CLI" wt-add mod-b >/dev/null 2>&1); then fail "归档任务名创建了无法打结的工作树"; fi
[ ! -d "$wt_dir2" ] || fail "归档 ID 冲突留下了工作树"
ok "独立 worktree 各自恢复，读取原项目档案并区分真实索引锁"
echo "dirty" > "$wt_dir/uncommitted.txt"
if (cd "$WS/sub-alpha" && "$CLI" wt-clean "mod-a" >/dev/null 2>&1); then
  fail "脏 worktree 被误删"
fi
rm -f "$wt_dir/uncommitted.txt"
(cd "$WS/sub-alpha" && "$CLI" wt-clean "mod-a" >/dev/null)
[ ! -d "$wt_dir" ] || fail "干净 worktree 未清理"
ok "并行 worktree 隔离、脏树防误删与安全清理通过"

# 11. install.ps1 UTF-8 BOM 回归校验
bom="$(head -c 3 "$ROOT/install/install.ps1" | od -An -tx1 | tr -d ' \n')"
[ "$bom" = "efbbbf" ] || fail "install/install.ps1 缺少 UTF-8 BOM（当前前 3 字节：$bom）"
ok "install/install.ps1 为 UTF-8 带 BOM（兼容 PowerShell 5.1）"

# 12. 硬编码扫描
if grep -rnE "H:\\\\AI工作区|sync-agent-memory\.ps1|--agent codex|60%–75%|60%-75%" "$ROOT/bin" "$ROOT/skills" "$ROOT/templates" 2>/dev/null; then
  fail "检测到残留个人硬编码或过时规则"
fi
ok "无个人硬编码路径与过时规则残留"

# 17. 已有 AGENTS.local.md 且不传 --data 时，init --adopt-existing 沿用原 data_dir 不另建双库
OLD_HOME="$HOME"
export HOME="$TMP/fake_home"
mkdir -p "$HOME"
(cd "$WS" && SKEIN_DATA_HOME="$TMP/wrong-default" "$CLI" init --adopt-existing >/dev/null)
[ ! -e "$TMP/wrong-default" ] || fail "环境变量覆盖已有路由"
if (cd "$WS" && "$CLI" init --adopt-existing --data "$TMP/explicit-conflict" >/dev/null 2>&1); then
  fail "显式冲突没有报错"
fi
[ ! -e "$TMP/explicit-conflict" ] || fail "冲突检查前已经写入"
(cd "$WS" && "$CLI" init --adopt-existing --data "$DATA" >/dev/null)
if [ -d "$HOME/skein-data" ]; then fail "init --adopt-existing 无视路由另建了默认库"; fi
export HOME="$OLD_HOME"
ok "已有路由不传 --data 时 init --adopt-existing 沿用原 data_dir 不建双库"

# 18. 非 Git 多仓工作区根自动汇总子仓状态并列出已有子项目档案
res_root="$(cd "$WS" && "$CLI" resume)"
grep -q 'TASK_ANCHOR: SINGLE (t-001)' <<< "$res_root" || fail "根目录未直接恢复唯一任务"
grep -q 'PROJECT_BRIEF (' <<< "$res_root" && grep -q 'sub-alpha.md' <<< "$res_root" || fail "未加载选中子仓的档案"
if grep -q 'PROJECT_BRIEF: WORKSPACE_ROOT' <<< "$res_root"; then fail "接手停在根目录"; fi
(cd "$WS" && "$CLI" mark --id root-task --goal "工作区级任务" --next "核对路由") >/dev/null
root_choice="$(cd "$WS" && "$CLI" resume)"
grep -qF '工作区级任务' <<< "$root_choice" && grep -qF 't-001' <<< "$root_choice" || fail "工作区与子仓任务没有共同列出"
picked_root="$(cd "$WS" && "$CLI" resume --id root-task)"
grep -qF 'TASK_ANCHOR: SINGLE (root-task)' <<< "$picked_root" || fail "不能选择工作区自身的任务"
(cd "$WS" && "$CLI" close root-task) >/dev/null
ok "非 Git 多仓根目录直接进入唯一任务"

# An old semantic timestamp survives a fresh copy and a fresh timestamp survives an old mtime.
anchor="$DATA/测试工作区/checkpoints/t-001.md"
cp "$anchor" "$TMP/anchor-before-age"
sed 's/^updated_at:.*/updated_at: 2000-01-01T10:00:00+0900/' "$TMP/anchor-before-age" > "$anchor"
res_stale="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -q 'updated_at:' <<< "$res_stale" || fail "resume 未输出 updated_at"
grep -q '\[STALE_ANCHOR\]' <<< "$res_stale" || fail "超 30 分钟锚点未输出 [STALE_ANCHOR]"
grep -qE '\[[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}\]' <<< "$res_stale" || fail "简报丢弃了 note 时间戳"
cp "$TMP/anchor-before-age" "$anchor"
touch -t 200001010000 "$anchor"
fresh="$(cd "$WS/sub-alpha" && "$CLI" resume)"
if grep -qF '[STALE_ANCHOR]' <<< "$fresh"; then fail "新锚点被旧 mtime 误判"; fi
sed 's/^updated_at:.*/updated_at: legacy-unknown/' "$TMP/anchor-before-age" > "$anchor"
touch -t 200001010000 "$anchor"
legacy_age="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -qF '[STALE_ANCHOR]' <<< "$legacy_age" || fail "旧格式未回退到 mtime"
cp "$TMP/anchor-before-age" "$anchor"
ok "锚点按 updated_at 判断时效，旧格式回退到 mtime"

# 20. 可选 probe_cmd 与 ai-memory 404 时自动降级 cass sessions
printf '\nprobe_cmd: echo "PROBE_OK chrome=0"\n' >> "$WS/AGENTS.local.md"
cat > "$TMP/mockbin/ai-memory" <<'EOF'
#!/usr/bin/env bash
echo 'Error: GET /admin/recent: server returned 404 Not Found' >&2
exit 1
EOF
cat > "$TMP/mockbin/cass" <<'EOF'
#!/usr/bin/env bash
echo '{"sessions":[{"id":"cass-001","agent":"codex"}]}'
exit 0
EOF
chmod +x "$TMP/mockbin/ai-memory" "$TMP/mockbin/cass"
res_fb="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -q 'PROBE_OK chrome=0' <<< "$res_fb" || fail "probe_cmd 未执行或未输出"
grep -q 'EXTERNAL_CAPTURE_FALLBACK: cass' <<< "$res_fb" || fail "ai-memory 404 未降级 cass"
grep -q 'cass-001' <<< "$res_fb" || fail "cass sessions 输出缺失"
ok "可选项目探针 probe_cmd 与 ai-memory 404 自动降级 cass 通过"

# Successful calls may emit logs on stderr, including when the JSON array is empty.
cat > "$TMP/mockbin/ai-memory" <<'EOF'
#!/usr/bin/env bash
set -eu
case "$1" in
  recent)
    [ "$2" = --json ] || exit 7
    echo 'INFO fixture log' >&2
    printf '%s\n' "$FIXTURE_RECENT" ;;
  recover)
    [ "$2" = --json ] || exit 8
    echo called >> "$FIXTURE_CALLS"
    case "$FIXTURE_RECOVER" in
      slow) sleep 12; touch "$FIXTURE_CALLS.finished"; echo '{}' ;;
      fail) exit 9 ;;
      offline) echo '{"reachable":false}' ;;
      ok) echo '{"reachable":true,"spool_lock_busy":false,"spool_incomplete":false,"spool":{"remaining":0,"dropped":0},"journal_remaining":0}' ;;
    esac ;;
esac
EOF
export FIXTURE_CALLS="$TMP/recover-calls" FIXTURE_RECENT='[]' FIXTURE_RECOVER=ok
empty="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -qF 'cass-001' <<< "$empty" || fail "空 JSON 数组未降级"
[ ! -e "$FIXTURE_CALLS" ] || fail "默认调用了全局 recover"
export FIXTURE_RECENT='[{"path":"fresh.md","title":"最新","snippet":"证据","updated_at":"2026-11-28"}]'
hit="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -qF 'fresh.md' <<< "$hit" || fail "真实命中未显示"
if grep -qE 'cass-001|INFO fixture log' <<< "$hit"; then fail "命中后误降级或日志混入正文"; fi
ok "按 recent JSON 数组判空，stderr 不污染结果"

printf '\nrecover_on_resume: true\n' >> "$WS/AGENTS.local.md"
recovered="$(cd "$WS/sub-alpha" && "$CLI" resume)"
if grep -q '缺少 GNU timeout' <<< "$recovered"; then
  [ ! -e "$FIXTURE_CALLS" ] || fail "无限时工具时不应运行 recover"
else
  [ -s "$FIXTURE_CALLS" ] && ! grep -qF '[WARN_RECOVER]' <<< "$recovered" || fail "开启后补送未成功"
  for outcome in fail offline slow; do
    export FIXTURE_RECOVER="$outcome"
    pkt="$(cd "$WS/sub-alpha" && "$CLI" resume)"
    grep -qF '[WARN_RECOVER]' <<< "$pkt" && grep -qF 'fresh.md' <<< "$pkt" || fail "补送 $outcome 未报告滞后或丢失现场"
    if [ "$outcome" = slow ] && [ -e "$FIXTURE_CALLS.finished" ]; then fail "接手等到慢 recover 结束"; fi
  done
fi
ok "补送按工作区启用，失败/超时保留接手包"
# 26. v2.1.0 回归：单项目跳过锁（SINGLE）、--takeover 直接接管、EXCLUDED 幽灵占用清理与 v1 六列索引兼容
V21_WS="$TMP/v21-ws"
V21_DATA="$TMP/v21-data"
mkdir -p "$V21_WS/p1" "$V21_WS/p2"
git -C "$V21_WS/p1" init -q && git -C "$V21_WS/p1" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "p1"
git -C "$V21_WS/p2" init -q && git -C "$V21_WS/p2" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "p2"
"$CLI" init --workspace "$V21_WS" --data "$V21_DATA" >/dev/null
V21_IDX="$V21_DATA/v21-ws/kb/facts/projects/INDEX.md"
# 模拟旧版 v1 带「基线 HEAD」末列的 6 列索引，且仅有 1 个 READY 项目
cat > "$V21_IDX" <<'V1EOF'
# 项目档案索引

| 仓 | 相对路径 | 档案 | 状态 | 基线 HEAD |
|---|---|---|---|---|
| `p1` | `p1` | `p1.md` | READY | abc1234 |
| `p2` | `p2` | `p2.md` | TODO | - |
V1EOF
single_list="$(cd "$V21_WS" && "$CLI" projects list)"
grep -qF 'PROJECT_HANDOFF: SINGLE (p1)' <<< "$single_list" || fail "单项目或 v1 六列索引识别失败：$single_list"
# 开启第 2 个 READY 项目，验证 --takeover 直接接管与时长展示
sed -i.bak 's/| `p2` | `p2` | `p2.md` | TODO | - |/| `p2` | `p2` | `p2.md` | READY | def5678 |/' "$V21_IDX" && rm -f "$V21_IDX.bak"
(cd "$V21_WS" && "$CLI" projects claim p1 --session sess-a >/dev/null)
list_two="$(cd "$V21_WS" && "$CLI" projects list --session sess-b)"
grep -qE '^CLAIMED	p1	[0-9a-f]+	' <<< "$list_two" || fail "多项目列表未展示认领状态与时长"
if (cd "$V21_WS" && "$CLI" projects claim p1 --session sess-b >/dev/null 2>&1); then fail "未加 --takeover 不应抢占"; fi
(cd "$V21_WS" && "$CLI" projects claim p1 --session sess-b --takeover >/dev/null)
list_after="$(cd "$V21_WS" && "$CLI" projects list --session sess-b)"
grep -qE '^OWNED	p1	' <<< "$list_after" || fail "--takeover 接管未生效"
# 把 p1 标为 EXCLUDED 后验证幽灵占用可见且可释放
sed -i.bak 's/| `p1` | `p1` | `p1.md` | READY | abc1234 |/| `p1` | `p1` | `p1.md` | EXCLUDED | abc1234 |/' "$V21_IDX" && rm -f "$V21_IDX.bak"
# 项目退到单项目模式后，仍能找回并释放旧记录。
ghost_list="$(cd "$V21_WS" && "$CLI" projects list --session sess-c)"
grep -qF 'PROJECT_HANDOFF: SINGLE (p2)' <<< "$ghost_list" || fail "剩余的单项目未走直接接手"
grep -qE $'^CLAIMED_EXCLUDED\tp1\t' <<< "$ghost_list" || fail "单项目模式隐藏了 EXCLUDED 残留占用"
ghost_receipt="$(awk -F'\t' '$1=="CLAIMED_EXCLUDED" && $2=="p1" {print $3}' <<< "$ghost_list")"
(cd "$V21_WS" && "$CLI" projects release p1 --session sess-c --stopped "$ghost_receipt" >/dev/null)
# 新增项目写回旧表时，状态列和末尾的基线列都应保留。
mkdir -p "$V21_WS/p3"
git -C "$V21_WS/p3" init -q && git -C "$V21_WS/p3" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "p3"
"$CLI" init --workspace "$V21_WS" --data "$V21_DATA" >/dev/null
grep -qF '| `p3` | `p3` | p3.md | TODO | - |' "$V21_IDX" || fail "刷新旧索引时状态列错位"
ok "单项目跳过锁、--takeover 直接接管、EXCLUDED 幽灵占用清理与 v1 六列索引兼容通过"

# 27. v2.1.1 回归：P1-P7（子仓ai-memory回退根捕获、scope_filter提示、check对齐非Git根、MULTIPLE含时间与[STALE]、close --help）
help_close="$("$CLI" close --help)"
grep -qF '用法：skein-cli close <task_id>' <<< "$help_close" || fail "close --help 被当成任务 ID"

# 容器根非 Git 仓但已有 sub-alpha.md，check --strict 应放行且不误报 PROJECT_BRIEF: MISSING
chk_root="$(cd "$WS" && "$CLI" check --strict)"
if grep -qF 'PROJECT_BRIEF: MISSING' <<< "$chk_root"; then fail "容器根已有子仓档案却误报 MISSING"; fi
grep -qF '已有' <<< "$chk_root" || fail "容器根 check 未识别子项目档案"

# P1: 子仓 ai-memory 为空但容器根有捕获页 -> 自动提示并展示根捕获页
cat > "$TMP/mockbin/ai-memory" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "recent" ] && [ "${2:-}" = "--json" ]; then
  case "$PWD" in
    *sub-alpha) printf '[]\n' ;;
    *) printf '[{"path":"sessions/root-001.md","title":"根会话","snippet":"根捕获证据","updated_at":"2026-12-06"}]\n' ;;
  esac
  exit 0
fi
exit 0
EOF
chmod +x "$TMP/mockbin/ai-memory"
res_p1="$(cd "$WS/sub-alpha" && "$CLI" resume)"
grep -qF '[HINT_WORKSPACE_CAPTURE]' <<< "$res_p1" || fail "子仓无捕获时未探测工作区根捕获页"
grep -qF '根捕获证据' <<< "$res_p1" || fail "未输出工作区根捕获摘要"

# P2 & P5: 子仓有 2 个任务、根有 1 个任务 -> 子仓 resume --project 提示另有 1 条其它作用域任务，且 MULTIPLE 含时间与 [STALE]
(cd "$WS" && "$CLI" mark --id "root-only-1" --goal "根任务" --next "R1") >/dev/null
(cd "$WS/sub-alpha" && "$CLI" mark --id "sub-a2" --goal "子任务2" --next "S2") >/dev/null
sed 's/^updated_at:.*/updated_at: 2000-01-01T10:00:00+0900/' "$DATA/测试工作区/checkpoints/t-001.md" > "$TMP/t1.stale" && mv -f "$TMP/t1.stale" "$DATA/测试工作区/checkpoints/t-001.md"
sed -i.bak "s/| \`sub-alpha\` | \`sub-alpha\` | sub-alpha.md | TODO |/| \`sub-alpha\` | \`sub-alpha\` | sub-alpha.md | READY |/" "$DATA/测试工作区/kb/facts/projects/INDEX.md" && rm -f "$DATA/测试工作区/kb/facts/projects/INDEX.md.bak"
res_sub_multi="$(cd "$WS" && "$CLI" resume --project sub-alpha)"
grep -qF 'scope_filter:' <<< "$res_sub_multi" || fail "子仓过滤未提示其它作用域任务数"
grep -qF '[STALE]' <<< "$res_sub_multi" || fail "MULTIPLE 候选清单未标出 [STALE]"
(cd "$WS" && "$CLI" close "root-only-1" && "$CLI" close "sub-a2") >/dev/null
ok "P1-P7 回归（close --help / 容器根 check / 根捕获回退 / scope_filter / MULTIPLE 时效标记）通过"

# 28. v2.2.0 布局、显式工作区入口、Git 绑定与临时对象预览
LAYOUT_WS="$TMP/布局工作区"
mkdir -p "$LAYOUT_WS"
"$CLI" init --workspace "$LAYOUT_WS" --data "$DATA" >/dev/null
LAYOUT_PROJECT="$LAYOUT_WS/布局工作区"
[ -d "$LAYOUT_PROJECT" ] || fail "首项目目录未建立"
for purpose in repos docs deliverables diagnostic-logs runtime verification temp-tests temp-artifacts; do
  [ ! -d "$LAYOUT_PROJECT/$purpose" ] || fail "建库预建了用途目录：$purpose"
done
LAYOUT_INDEX="$DATA/布局工作区/kb/facts/projects/INDEX.md"
grep -qF '| `布局工作区` | `布局工作区` | 布局工作区.md | PARTIAL |' "$LAYOUT_INDEX" || fail "首项目未登记为 PARTIAL"
"$CLI" project-new SecondApp --workspace "$LAYOUT_WS" >/dev/null
[ -d "$LAYOUT_WS/SecondApp" ] && [ ! -d "$LAYOUT_PROJECT/SecondApp" ] || fail "第二项目未并排建立"
[ ! -d "$LAYOUT_WS/SecondApp/repos" ] || fail "project-new 预建了 repos/"
[ -d "$LAYOUT_WS/shared" ] || fail "多项目工作区未保留 shared"
grep -qF '| `SecondApp` | `SecondApp` | SecondApp.md | PARTIAL |' "$LAYOUT_INDEX" || fail "第二项目未登记"
"$CLI" init --workspace "$LAYOUT_WS" --data "$DATA" >/dev/null
[ ! -d "$LAYOUT_PROJECT/布局工作区" ] || fail "重复建库套了第二层项目目录"
ok "新空工作区首项目、并排第二项目与按需用途目录通过"

# 单仓 repos/.git 与 repos/<仓名> 都要被识别，读取不写绑定。
mkdir -p "$LAYOUT_PROJECT/repos"
git -C "$LAYOUT_PROJECT/repos" init -q
git -C "$LAYOUT_PROJECT/repos" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "direct-repos"
direct_ctx="$("$CLI" resume --workspace "$LAYOUT_WS" --project 布局工作区)"
grep -qF "checkout: " <<< "$direct_ctx" && grep -qF "布局工作区/repos" <<< "$direct_ctx" || fail "未识别 repos/.git 单仓"
mkdir -p "$LAYOUT_WS/SecondApp/repos/app"
git -C "$LAYOUT_WS/SecondApp/repos/app" init -q
git -C "$LAYOUT_WS/SecondApp/repos/app" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "named-repos"
named_ctx="$("$CLI" resume --workspace "$LAYOUT_WS" --project SecondApp)"
grep -qF "checkout: " <<< "$named_ctx" && grep -qF "SecondApp/repos/app" <<< "$named_ctx" || fail "未识别 repos/<仓名>"
if [ -d "$DATA/布局工作区/kb/facts/projects/bindings" ] &&
   grep -RqF 'project_path: 布局工作区' "$DATA/布局工作区/kb/facts/projects/bindings"; then
  fail "只读 resume 给未绑定项目写了持久绑定"
fi
sed -i.bak 's/| 布局工作区.md |/| liam-fork.md |/' "$LAYOUT_INDEX" && rm -f "$LAYOUT_INDEX.bak"
printf '# 主项目旧档案\n- 状态：READY\n' > "$DATA/布局工作区/kb/facts/projects/liam-fork.md"
brief_ctx="$("$CLI" resume --workspace "$LAYOUT_WS" --project 布局工作区)"
grep -qF 'PROJECT_BRIEF (' <<< "$brief_ctx" && grep -qF 'liam-fork.md' <<< "$brief_ctx" || fail "未按索引档案列读取 liam-fork.md"
ok "repos/.git 与 repos/<仓名> 识别通过，读取未写持久绑定，档案列 liam-fork.md 可读"

# v1 老库的实际写法：表头是「库 / 档案」，单元格前还带「本库 / 宿主工作区档案」字样。
sed -i.bak 's/| 仓 | 相对路径 | 档案 | 状态 |/| 项目 | 相对路径 | 库 \/ 档案 | 状态 |/' "$LAYOUT_INDEX" && rm -f "$LAYOUT_INDEX.bak"
sed -i.bak 's/| liam-fork.md |/| 本库 `liam-fork.md` |/' "$LAYOUT_INDEX" && rm -f "$LAYOUT_INDEX.bak"
legacy_ctx="$("$CLI" resume --workspace "$LAYOUT_WS" --project 布局工作区)"
grep -qF 'liam-fork.md' <<< "$legacy_ctx" || fail "旧表头「库 / 档案」加前缀单元格未解析出档案名"
ok "旧表头「库 / 档案」与带前缀的档案单元格仍解析出文件名"

EXT_REPO="$TMP/ext-repo"
OTHER_REPO="$TMP/other-repo"
BROKEN_WT="$TMP/broken-wt"
mkdir -p "$EXT_REPO" "$OTHER_REPO"
git -C "$EXT_REPO" init -q
git -C "$EXT_REPO" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "ext"
git -C "$OTHER_REPO" init -q
git -C "$OTHER_REPO" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "other"
"$CLI" project-bind SecondApp --workspace "$LAYOUT_WS" --checkout "$EXT_REPO" >/dev/null
[ ! -e "$EXT_REPO/AGENTS.local.md" ] || fail "绑定向代码仓复制了私有路由"
layout_ctx="$(cd "$TMP" && "$CLI" resume --workspace "$LAYOUT_WS" --project SecondApp)"
grep -qF 'project: SecondApp' <<< "$layout_ctx" || fail "显式工作区未带出项目"
grep -qF "ext-repo" <<< "$layout_ctx" || fail "未绑定实际检出"
(cd "$TMP" && "$CLI" mark --workspace "$LAYOUT_WS" --project SecondApp --id "ex-1" --goal "外部仓任务" --next "核对") >/dev/null
picked_ctx="$(cd "$TMP" && "$CLI" resume --workspace "$LAYOUT_WS" --project SecondApp --id ex-1)"
grep -qF 'TASK_ANCHOR: SINGLE (ex-1)' <<< "$picked_ctx" || fail "显式入口未恢复项目任务"
[ ! -e "$EXT_REPO/AGENTS.local.md" ] || fail "接手向外部检出复制了私有路由"
if (cd "$TMP" && "$CLI" resume --workspace "$LAYOUT_WS" --project SecondApp --checkout "$OTHER_REPO" >/dev/null 2>&1); then
  fail "选错仓未被 Git 关联校验拦截"
fi
mkdir -p "$BROKEN_WT"
printf 'gitdir: %s\n' "$TMP/not-a-git-dir" > "$BROKEN_WT/.git"
if (cd "$TMP" && "$CLI" resume --workspace "$LAYOUT_WS" --project SecondApp --checkout "$BROKEN_WT" >/dev/null 2>&1); then
  fail "工作树断链未被拦截"
fi
"$CLI" project-new ThirdApp --workspace "$LAYOUT_WS" >/dev/null
if "$CLI" project-bind ThirdApp --workspace "$LAYOUT_WS" --checkout "$EXT_REPO" >/dev/null 2>&1; then
  fail "两个项目被允许绑定同一检出目录"
fi
claim_out="$("$CLI" projects claim SecondApp --workspace "$LAYOUT_WS" --session layout-s1 --checkout "$EXT_REPO")"
receipt="$(awk -F'\t' '$1=="OWNED" { print $3 }' <<< "$claim_out")"
[ -n "$receipt" ] || fail "认领未返回凭据"
if "$CLI" projects claim ThirdApp --workspace "$LAYOUT_WS" --session layout-s2 --checkout "$EXT_REPO" >/dev/null 2>&1; then
  fail "两个写会话被允许指向同一检出目录"
fi
"$CLI" projects release SecondApp --workspace "$LAYOUT_WS" --session layout-s1 --stopped "$receipt" >/dev/null
ok "显式工作区按项目/任务绑定实际检出，Git 选错仓、断链与检出冲突均被拦截"

"$CLI" temp-add --workspace "$LAYOUT_WS" --project SecondApp --task ex-1 --kind tests \
  --purpose "online regression" --until "结果已归档" >/dev/null
TEMP_DIR="$LAYOUT_WS/SecondApp/temp-tests/online-regression-ex-1"
[ -d "$TEMP_DIR" ] || fail "测试临时目录未按用途和任务创建"
printf 'result\n' > "$TEMP_DIR/result.log"
(cd "$TMP" && "$CLI" note --workspace "$LAYOUT_WS" --project SecondApp --id ex-1 \
  --type next "核对 SecondApp/temp-tests/online-regression-ex-1") >/dev/null
temp_claim="$("$CLI" projects claim SecondApp --workspace "$LAYOUT_WS" --session layout-temp --checkout "$EXT_REPO")"
temp_receipt="$(awk -F'\t' '$1=="OWNED" { print $3 }' <<< "$temp_claim")"
[ -n "$temp_receipt" ] || fail "临时对象核验前认领未返回凭据"
grep -qE $'TEMP\tKEEP\ttests\t.*online-regression-ex-1\tex-1\t.*项目仍有会话占用' \
  <<< "$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task ex-1)" ||
  fail "项目仍被认领时临时材料未保持 KEEP"
"$CLI" projects release SecondApp --workspace "$LAYOUT_WS" --session layout-temp --stopped "$temp_receipt" >/dev/null
temp_list="$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task ex-1)"
grep -qE $'TEMP\tKEEP\ttests\t.*online-regression-ex-1\tex-1\t.*任务仍在进行' <<< "$temp_list" ||
  fail "任务仍在进行时临时材料被列入可清理"
if grep -qE $'TEMP\tCANDIDATE\ttests\t.*online-regression-ex-1' <<< "$temp_list"; then
  fail "任务仍在进行时临时材料出现在待确认列表"
fi
if "$CLI" temp-drop --workspace "$LAYOUT_WS" --project SecondApp --task ex-1 --path "$TEMP_DIR" >/dev/null 2>&1; then
  fail "实体仍在时被允许销账"
fi
mkdir -p "$LAYOUT_WS/SecondApp/temp-tests/leftover-xyz"
grep -qF 'UNREGISTERED' <<< "$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp)" || fail "未登记临时目录未提示"
if "$CLI" temp-add --workspace "$LAYOUT_WS" --project SecondApp --task ex-1 --kind tests \
  --purpose "联机回归" --until "x" >/dev/null 2>&1; then
  fail "非英文用途目录未被拒绝"
fi
close_out="$(cd "$TMP" && "$CLI" close ex-1 --workspace "$LAYOUT_WS" --project SecondApp)"
grep -qF 'TEMP_OBJECTS (task ex-1)' <<< "$close_out" || fail "任务收尾未列出临时对象"
[ -d "$TEMP_DIR" ] || fail "close 自动删除了临时材料"
closed_list="$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task ex-1)"
grep -qE $'TEMP\tCANDIDATE\ttests\t.*online-regression-ex-1\tex-1\t.*人工确认' <<< "$closed_list" ||
  fail "任务结束并核对后临时材料未进入待确认清单"
rm -rf "$TEMP_DIR" "$LAYOUT_WS/SecondApp/temp-tests/leftover-xyz"
"$CLI" temp-drop --workspace "$LAYOUT_WS" --project SecondApp --task ex-1 --path "$TEMP_DIR" >/dev/null
if grep -qF 'online-regression-ex-1' <<< "$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp)"; then
  fail "实体移除后销账未生效"
fi
ok "临时对象登记、只读清理预览、close 提示与人工销账通过（无自动删除）"

# 目录内嵌脏 Git 仓/未确认材料必须 KEEP，不能列入可删。
ART_DIR="$LAYOUT_WS/SecondApp/temp-artifacts/liam-snapshot-1"
mkdir -p "$ART_DIR/liam-fork"
git -C "$ART_DIR/liam-fork" init -q
git -C "$ART_DIR/liam-fork" -c user.name=t -c user.email=t@local commit --allow-empty -q -m "nested"
printf 'wip\n' > "$ART_DIR/liam-fork/wip.txt"
"$CLI" temp-add --workspace "$LAYOUT_WS" --project SecondApp --task artifact-1 --kind artifacts \
  --path "$ART_DIR" --purpose "snapshot" --until "确认后处理" >/dev/null
art_list="$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task artifact-1)"
grep -qE $'TEMP\tKEEP\tartifacts\t.*liam-snapshot-1\tartifact-1\t.*内嵌 Git 仓' <<< "$art_list" ||
  fail "内嵌脏 Git 仓未被 KEEP"
REF_DIR="$LAYOUT_WS/SecondApp/temp-artifacts/referenced-1"
mkdir -p "$REF_DIR"
printf 'keep\n' > "$REF_DIR/payload.bin"
(cd "$TMP" && "$CLI" mark --workspace "$LAYOUT_WS" --project SecondApp --id ref-1 \
  --goal "保留 SecondApp/temp-artifacts/referenced-1" --next "复核") >/dev/null
"$CLI" temp-add --workspace "$LAYOUT_WS" --project SecondApp --task ref-1 --kind artifacts \
  --path "$REF_DIR" --purpose "referenced" --until "确认后处理" >/dev/null
ref_list="$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task ref-1)"
grep -qE $'TEMP\tKEEP\tartifacts\t.*referenced-1\tref-1\t' <<< "$ref_list" || fail "被任务引用的未确认材料未 KEEP"
(cd "$TMP" && "$CLI" close ref-1 --workspace "$LAYOUT_WS" --project SecondApp) >/dev/null
grep -qE $'TEMP\tKEEP\tartifacts\t.*referenced-1\tref-1\t.*未确认材料' \
  <<< "$("$CLI" temp-list --workspace "$LAYOUT_WS" --project SecondApp --task ref-1)" ||
  fail "未确认 artifacts 被列为可删"
ok "内嵌脏 Git 仓、被引用内容和未确认 artifacts 均保持 KEEP"

# 单项目已有认领仍显示 OWNED/CLAIMED。
SINGLE_WS="$TMP/single-ws"
mkdir -p "$SINGLE_WS"
"$CLI" init --workspace "$SINGLE_WS" --data "$DATA" >/dev/null
single_claim="$("$CLI" projects claim single-ws --workspace "$SINGLE_WS" --session single-s)"
single_receipt="$(awk -F'\t' '$1=="OWNED" { print $3 }' <<< "$single_claim")"
[ -n "$single_receipt" ] || fail "单项目认领失败"
single_list="$("$CLI" projects list --workspace "$SINGLE_WS" --session single-s)"
grep -qE $'^OWNED\tsingle-ws\t' <<< "$single_list" || fail "单项目已有认领仍显示 AVAILABLE"
"$CLI" projects release single-ws --workspace "$SINGLE_WS" --session single-s --stopped "$single_receipt" >/dev/null
ok "单项目已有认领在 list 中显示 OWNED"

# 根路由精确键 project_data.<项目>：任务使用项目私有 checkpoints/kb，认领与索引留在根库。
SAVE_WS="$TMP/save-ws"
mkdir -p "$SAVE_WS"
"$CLI" init --workspace "$SAVE_WS" --data "$DATA" >/dev/null
"$CLI" project-new SaveTool --workspace "$SAVE_WS" >/dev/null
SAVE_PROJ="$SAVE_WS/SaveTool"
SAVE_DATA="$TMP/save-data"
mkdir -p "$SAVE_DATA/checkpoints/done" "$SAVE_DATA/kb/facts/projects" "$SAVE_DATA/board"
SAVE_OWNER="$(cd "$SAVE_PROJ" && pwd -P)"
printf '%s\n' "$SAVE_OWNER" > "$SAVE_DATA/.skein-scope"
printf '# SaveTool\n- 状态：READY\n' > "$SAVE_DATA/kb/facts/projects/SaveTool.md"
printf '\nproject_data.SaveTool: %s\n' "$(cd "$SAVE_DATA" && pwd -P)" >> "$SAVE_WS/AGENTS.local.md"
(cd "$TMP" && "$CLI" mark --workspace "$SAVE_WS" --project SaveTool --id save-1 --goal "SaveTool 任务" --next "核对") >/dev/null
[ -f "$SAVE_DATA/checkpoints/save-1.md" ] || fail "项目任务未写入项目私有 checkpoints"
[ ! -f "$DATA/save-ws/checkpoints/save-1.md" ] || fail "项目任务误写根 checkpoints"
(cd "$TMP" && "$CLI" note --workspace "$SAVE_WS" --project SaveTool --id save-1 --type next "使用项目私有库") >/dev/null
grep -qF '使用项目私有库' "$SAVE_DATA/checkpoints/save-1.md" || fail "note 未写入项目私有库"
save_ctx="$(cd "$TMP" && "$CLI" resume --workspace "$SAVE_WS" --project SaveTool --id save-1)"
grep -qF 'TASK_ANCHOR: SINGLE (save-1)' <<< "$save_ctx" || fail "项目私有库任务无法恢复"
grep -qF 'SaveTool' <<< "$save_ctx" || fail "项目私有档案未加载"
(cd "$TMP" && "$CLI" close save-1 --workspace "$SAVE_WS" --project SaveTool) >/dev/null
[ -f "$SAVE_DATA/checkpoints/done/save-1.md" ] || fail "close 未归档到项目私有库"
check_save="$("$CLI" check --workspace "$SAVE_WS" --project SaveTool)"
grep -qF '当前子项目最小档案就绪' <<< "$check_save" || fail "check 未使用项目私有档案"
"$CLI" projects claim SaveTool --workspace "$SAVE_WS" --session save-s >/dev/null
[ -f "$DATA/save-ws/project-handoff.sqlite3" ] || fail "项目认领未留在根库"
[ ! -f "$SAVE_DATA/project-handoff.sqlite3" ] || fail "项目认领误写项目私有库"
"$CLI" projects list --workspace "$SAVE_WS" --session save-s | grep -qE $'^OWNED\tSaveTool\t' || fail "根项目索引未显示项目认领"
ok "project_data 精确键切换项目私有 checkpoints/kb，认领与索引仍在根库"

# 临时对象去重包含项目，防同名任务跨项目误判。
"$CLI" temp-add --workspace "$LAYOUT_WS" --project SecondApp --task shared-1 --kind worktree \
  --path "$EXT_REPO" --purpose "shared worktree" --until "核对完成" >/dev/null
"$CLI" temp-add --workspace "$LAYOUT_WS" --project ThirdApp --task shared-1 --kind worktree \
  --path "$EXT_REPO" --purpose "shared worktree" --until "核对完成" >/dev/null
[ "$(grep -c $'shared-1\tworktree\t' "$DATA/布局工作区/temp-objects.tsv")" -eq 2 ] ||
  fail "同名任务跨项目的临时对象被错误去重"
ok "临时对象去重包含项目字段"

# 13. 技能 references 引用完整性校验（防止悬空引用）
for sk in "$ROOT"/skills/*/SKILL.md; do
  dir="$(dirname "$sk")"
  for ref in $(grep -oE 'references/[A-Za-z0-9_.-]+\.md' "$sk" 2>/dev/null | sort -u); do
    [ -f "$dir/$ref" ] || fail "悬空引用：$sk -> $ref 不存在"
  done
done
ok "全部 Skill 的 references 引用均真实存在"

printf '\n全部 %d 项冒烟测试通过！\n' "$PASS"
