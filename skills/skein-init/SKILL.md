---
name: skein-init
description: 给新工作区建库、就地收编 v1 老库、为纳入范围的活跃子项目写最小档案。仅建库、老库补档或新增子项目时通过 skills-manager 挂载，建完即卸载。触发：建库、初始化工作区、老库迁移、补档、新项目接入。
---

# skein-init

## 只做这一件事

完成工作区建库（或老库收编），并为**用户确认纳入范围的活跃子项目**各写一份 ≤2 KB 的最小项目档案。**建完立刻提醒用户通过 `skills-manager` 卸载本技能。**

**不做**：日常进度记录（`task-checkpoint`）、接手恢复（`agent-handoff`）、大知识库检索（`kb-retrieval`）、并行协作（`agent-collab`）。

## 三步流程

1. **预览候选并建骨架（或收编老库）**：
   - `skein-cli init --workspace "<工作区根>" --plan` 只读扫描 Git 项目和待确认归属的顶层文件。已有归属标记的独立项目保留其库。目录混放时，先列出项目、目标目录与每项拟移动内容，等用户一次确认后再迁移，保留 Git 历史、路由和检查点。
   - 新空工作区直接建首项目目录（默认与工作区同名，只建一层）；第二个项目用 `project-new` 并排建立。用途目录 `repos/`、`diagnostic-logs/`、`runtime/`、`verification/`、`temp-tests/` 等**按需创建**，不预建。单仓可以是 `repos/.git`，多仓用 `repos/<仓名>/`。
   - 已有代码仓只登记绑定，不搬动：`skein-cli project-bind "<项目>" --workspace "<根>" --checkout "<实际检出>"`。普通 `resume/mark` 不会为未绑定项目自动写绑定；外部仓必须先显式绑定。
   - 把确认的归属写进 JSON 清单，包含 `moves`（`from` / `to`）、`remove_links`（`path` / `target`）和 `projects`（普通目录可创建本地 Git 入口）。用 `skein-cli organize --manifest <清单>` 校验预览。新建库传 `init --organize <清单>`，已建库用 `organize --apply <清单>`，整理后刷新项目索引。资料实体归入对应项目；目标如果是指向原资料的链接，将用实体替换该链接。依赖旧路径的入口先核对和更新。
   - 盘点旧库时，`init --plan` 会列出旧库顶层的交接文件名。核对相关交接入口、源码位置与明确的项目边界后，将外部仓库、服务或文档项目的归属线索写入 `facts/projects/INDEX.md` 的 `## 待确认的项目归属` 小节，每项一条列表，标出入口和待确认事项。后续预览会显示这些线索。确认归属和接手方式后再登记为可接手项目。
   - 新工作区：
     ```bash
     skein-cli init --workspace "<工作区根>" --data "<数据家，默认 ~/skein-data>"
     skein-cli project-new "<第二项目>" --workspace "<工作区根>"
     skein-cli project-bind "<项目>" --workspace "<工作区根>" --checkout "<代码检出>"
     ```
     纯文档非 Git 目录加 `--git-init`；需要 TRAE CN 规则加 `--trae`。
   - **v1 老库就地迁移/补档**（已有非空数据目录且缺 `.skein-scope` 或 `facts/projects/`）：
     ```bash
     skein-cli init --workspace "<工作区根>" --data "<数据家>" --adopt-existing
     ```
     保留全部旧知识库与检查点，只补齐 `.skein-scope` 与 `facts/projects/INDEX.md`。
   - **项目保留独立私有库**时，撤掉项目内子路由后，在根 `AGENTS.local.md` 写 `project_data.<项目相对路径>: <原 data_dir>`；从根执行任务时只切换该项目的 checkpoints/kb，项目索引与认领仍在根库。
2. **确认活跃子项目范围**：
   读 `<kb>/facts/projects/INDEX.md`。
   - 仅 1 个仓 → 直接建档。
   - 多个子仓 → 列清单问用户**哪些纳入活跃范围**；归档、临时 checkout 或仅作入口的根仓标为 `EXCLUDED`。已纳入的项目写 `READY` 或带缺口的 `PARTIAL`，这些状态才会进入接手列表。独立项目的档案写入各自的库，并在工作区项目索引登记相对路径和状态。
   - 档案文件名以索引「档案」列为准；主项目目录下的旧档案可能是 `liam-fork.md`，不要求与目录同名。
3. **写最小档案（每仓 ≤2 KB / 40 行）**：
   详细契约与内容哈希巡检规则见 `references/brief.md`。每份档案只写 5 块并标来源（`[源码]` / `[文档]` / `[推断]`）：
   - 头部：状态（`READY`/`PARTIAL`）、相对路径、基线 HEAD、巡检文件哈希（`git hash-object` 前 8 位）、建档时间
   - 定位（1 句）
   - 入口（最多 3 条真实路径）
   - 运行/验证命令（标明是否实测）
   - 关键文档指针（如 `AGENTS.md`）与缺口

## 完成标志

- 在目标子仓内运行 `skein-cli check --strict` 全绿（含 `.skein-scope`、最小档案 `READY` 与 `ai-memory recent` 连通性）；从根目录可用 `skein-cli check --workspace "<根>" --project "<项目>" --strict`。
- 所有纳入范围的子项目在 `INDEX.md` 中均为 `READY`（或带明确缺口的 `PARTIAL`）且已提交进 `<kb>`
- 回复末尾提醒用户：**通过 `skills-manager` 卸载 `skein-init`**
