# Changelog

## v2.2.0 (2026-12-10 · 工作区/项目/用途分层与跨工具接手)

- **新空工作区建首项目**：`init` 只建一层项目目录，第二个项目用 `project-new` 并排；`repos/`、`diagnostic-logs/`、`runtime/`、`verification/`、`temp-tests/` 等用途目录按需创建。单仓识别 `repos/.git` 与 `repos/<仓名>/`。
- **项目与实际检出解耦**：`project-bind` 显式绑定外部代码仓，绑定只写工作区私有库；普通 `resume/mark` 不自动写绑定，未绑定项目只接受项目目录或 `repos/` 内的检出（含其 Git 工作树），并拒绝另一个项目的检出。
- **统一根入口**：`resume/mark/note/close/check` 支持 `--workspace/--project/--checkout`；Git 校验选错仓、断链与检出目录冲突；不向外部工具工作树复制 `AGENTS.local.md`。项目档案名读取根索引「档案」列，兼容 `liam-fork.md` 这类旧档案。
- **项目私有库转接**：根 `AGENTS.local.md` 支持精确键 `project_data.<项目相对路径>: <原 data_dir>`，任务改用该库的 checkpoints/kb（校验 `.skein-scope`），项目索引与认领仍在根库；无键时沿用旧数据。
- **临时对象生命周期**：`temp-add/list/drop` 登记分支、工作树、测试与产物；`temp-list` 只读给出保留/可清理原因，目录内嵌脏 Git 仓、被任务引用或未确认的 `temp-artifacts` 一律 KEEP；`close` 列任务临时对象，实体未移除时拒绝销账，全程不自动删除。临时登记去重包含项目。
- **其他修复**：单项目已有认领在 `projects list` 中仍显示 `OWNED/CLAIMED`；`project-new`、`project-bind`、`--project` 与 `--workspace` 补入帮助和冒烟测试。`--project` 指向无检出项目时根入口不再因 `WS_TREES` 未初始化中断；旧索引表头「库 / 档案」及「本库 `xxx.md`」这类带前缀的档案单元格能正确解析出文件名。

## v2.1.1 (2026-12-06 · 修复多仓容器工作区接手与体检 7 项问题)

- **修复 P1（子仓 `ai-memory` 为空时提示工作区根捕获）**：在子项目执行 `resume` 若 `ai-memory recent` 为空/404，自动探测工作区根（容器目录）的捕获页并输出 `[HINT_WORKSPACE_CAPTURE]` 摘要。
- **修复 P2（透明化作用域过滤）**：`resume` 按当前项目/作用域过滤任务时，若工作区另有其它作用域活跃任务，明确输出 `scope_filter` 计数与查看提示。
- **修复 P3（`check` 与 `resume` 印证 + `cass` 索引时效提示）**：`check` 改用 `recent --json` 区分“有命中页 (`[OK]`)”与“在线但当前项目为空 (`[INFO]`)”；`cass` 回退输出精简摘要并提示最新索引日期是否早于今日。
- **修复 P4 & P7（非 Git 容器根 `check` 误报 `MISSING`）**：容器根已有子项目档案时，`check` 与 `resume` 统一识别为 `WORKSPACE_ROOT` 并放行，不再误报缺根档案。
- **修复 P5（`MULTIPLE` 候选清单含时间戳与 `[STALE]` 标记）**：多任务候选行直接展示 `updated_at` 距今时长与 `[STALE]` 标记。
- **修复 P6（`close --help` 与 `mark` 多任务提示）**：`close --help` 正常输出帮助而非当成任务 ID；`mark --help` 与报错明确说明传新 `--id` 即可新建任务。

## v2.1.0 (2026-12-03 · 多项目接手登记、工作区整理清单与接管体验优化)

- **多项目工作区接手管理（`projects`）**：新增 `skein-cli projects list/claim/release` 与 `resume --project <路径>`；单项目工作区返回 `SINGLE` 直接跳过认领锁；多项目显示认领时长并支持 `claim --takeover` 在核实无后台写入后直接接管，消除永久锁阻断换手的问题。
- **工作区整理清单（`init --plan` / `organize`）**：支持预览项目候选、旧交接入口与待分类文件，按 JSON 清单迁移实体、清理旧链接并登记本地项目。应用前会整体核对路径，执行阶段失败时逆序回滚。修复了 Windows Git Bash 下的清单路径转换。
- **兼容性与边界修复**：`project_index_rows` 改为按表头动态定位「状态」列（兼容旧版 v1 带 `基线 HEAD` 末列的 6 列索引）；`projects list` 显露被标为 `EXCLUDED` 后的残留占用并允许清理。

## v2.0.9 (2026-11-29)

- 接手自动补送改为工作区可选并限时。按 `recent --json` 的数组判空，补送未完成时提示记录可能滞后。
- 多仓根目录支持跨登记子仓和 linked worktree 的候选选择与接手。归档 ID 防覆盖，锚点时效优先读取 `updated_at`。
- 已建工作区沿用路由数据目录，显式目录冲突时在写入前停止。

## v2.0.8 (2026-11-29 · resume 前自动冲刷 hook spool)

- `cmd_resume` 在读取 `ai-memory recent` 之前执行一次 `ai-memory recover`（失败静默），把客户端 hook 积压的本地 spool 刷进 server。
- 背景：ai-memory 3.6.3 在 Windows 上 `hook-drain` 报 `breakaway spawn failed with access denied` 且不带认证，事件只落 spool；`recover` 可正常送达。

## v2.0.7 (2026-11-29 · 接手包补全区 + 项目探针 + cass 降级)

- 修复非 Git 多仓工作区根 `resume` 盲区：自动汇总 `INDEX.md` 子仓与 `worktrees/` 的分支/HEAD/脏净，并列出已有子项目档案清单。
- 修复 `init --adopt-existing` 不传 `--data` 时无视已有 `AGENTS.local.md` 另建默认双库的 Bug。
- `resume` 输出锚点 `updated_at` 距今时长、保留 `note` 时间戳，超过 30 分钟自动标 `[STALE_ANCHOR]`。
- 新增可选项目探针 `probe_cmd`（`AGENTS.local.md`），且 `ai-memory recent` 为空或 404 时自动降级调用 `cass sessions --workspace ... --json --limit 3`。

## v2.0.6 (2026-11-28 · 接手简报精炼 + mark 语义保留 + 短任务免维护)

- 重复 `mark` 保留语义记录，linked worktree 单独绑定任务并复用原项目档案。默认接手简报展示最新目标，可用 `resume --full` 展开。
- 接手检查使用当前工作树的真实索引锁和短间隔变化证据，取消整树 mtime 扫描。统一短任务免维护规则。
- 修正知识库提交范围、并行认领示例、Windows 强制升级和仓外冒烟测试目录。

## v2.0.5 (2026-11-28 · 隔离「接手」与「继续」触发词 + 修复悬空引用)

- **词面隔离接手触发词**：将 `agent-handoff` 触发词从「继续」改为「接手」，彻底避免同会话断流/暂停后说「继续」误触发 `skein-cli resume`（同步更新 `SKILL.md`、`bin/skein-cli`、`docs/requirements.md`、`docs/design.md`、`README.md`）。
- **修复悬空文件引用**：移除 `skills/kb-retrieval/SKILL.md` 中对不存在的 `references/curate.md` 的引用（整理阈值已在 `references/search.md` 内），并在 `tests/smoke-test.sh` 新增第 13 项引用完整性自动校验。

## v2.0.4 (2026-11-28 · 修复 v2.0.3 验收新增问题 4 & 5)

- **修复问题 4（新项目 `ai-memory recent` 404 误报 FAIL）**：`skein-cli check`（含 `--strict`）与 `resume` 识别 `404 Not Found` / `not found in workspace`，将其作为新项目正常 `[INFO]` 放行；仅对真正服务故障报 `[FAIL]` / `[WARN_EXTERNAL_CAPTURE]`，且精准提取真实 `Error:` 行而非 `INFO starting` 横幅。
- **修复问题 5（`init --adopt-existing` 静默覆盖 `AGENTS.md` 规则块）**：`skein-cli init` 遇到已存在 `<!-- skein-rules -->` 块时默认**原样保留并提示**；仅在显式传 `--update-rules` 时替换，且修改已有 `AGENTS.md` 前一律自动备份至 `<data_dir>/backups/AGENTS.md.<时间戳>.bak` 并打印备份路径。

## v2.0.3 (2026-11-28 · 修复接手问题单全部 3 项问题)

- **修复问题 1（`ai-memory` 参数错误与静默吞错）**：`bin/skein-cli` 的 `resume` 改为在项目目录执行经核验的 `ai-memory recent`（移除不存在的 `status --project`）；不再用 `2>/dev/null` 掩盖错误，命令失败时明确输出 `[WARN_EXTERNAL_CAPTURE]` 与真实退出码/报错。
- **修复问题 2（v1 老库迁移/补档）**：`skein-cli init` 新增 `--adopt-existing` 参数，可在不移动、不覆盖旧数据的前提下就地补齐 `.skein-scope`、`board/`、`checkpoints/done/`、`kb/facts/projects/` 与 `INDEX.md`，并在 `skein-init` 与 `README.md` 补全老库迁移补档步骤。
- **修复问题 3（`check` 与冒烟测试覆盖接手包完整性）**：`skein-cli check` 新增 `.skein-scope`、当前子项目最小档案（`READY` 状态）及 `ai-memory recent` 连通性体检，并新增 `--strict` 模式将缺档等 `[WARN]` 升级为失败；`tests/smoke-test.sh` 扩展至 12 项，覆盖老库收编、`check --strict` 与 `ai-memory` 正常/失败显错回归。

## v2.0.2 (2026-11-27 · 修复 PowerShell 5.1 编码与未装客户端目录污染)

- `install/install.ps1` 改为 UTF-8 带 BOM + CRLF，新增 BOM 回归校验。
- `all` 模式仅安装到本机已存在配置目录的客户端，新增 `-CliOnly` / `--cli-only`。

## v2.0.1 (2026-11-27 · 基于 Windows 本地实测与复测修复)

- 修复 E5 后台写入检测（新增工作树 10 秒内文件 mtime 活跃写入兜底）。
- 新增 TRAE CN 适配（`--trae` 生成 `.trae/rules/project_rules.md` + 纯 ASCII CRLF `skein-cli.cmd` shim）与 QoderCN 安装目标。

## v2.0.0 (2026-11-27)

- 新增 `bin/skein-cli` 单命令外部封装层，原 4 Skill 拆分为 5 个严格解耦的极薄 Skill。
