---
name: agent-handoff
description: 跨 Agent 接手、返场（A→B→A）或冷启动上手时加载。项目级常驻可发现（未触发仅占极少元数据），用户在 B 说「接手」即触发；同会话说「继续」不触发本技能。触发：接手、交接、换助手、返场、冷启动、HANDOFF_GAP。
---

# agent-handoff

## 只做这一件事

在**转出方 A 零准备**的前提下，拉齐所选项目的现场、核对 6 项可验收状态并接管。**返场方（A→B→A）严禁沿用旧对话记忆，必须重跑本流程。**

**不做**：同会话断流/暂停后说「继续」的常规续写、同一宿主会话内（如 Paseo）原地切换引擎且上下文未截断的轻聊续写、日常写前留痕（`task-checkpoint`）、双人并发协作（`agent-collab`）、大知识库整理（`kb-retrieval`）。若原地切换的摘要已出现截断标记（如 `[Earlier chat history omitted]`）且正在改代码，仍应先跑 `skein-cli resume` 核对锚点与 Git 现场。

## 接手三步（单命令优先）

**在工作区根接手，在选定项目的实际检出里工作。** 先读根 `AGENTS.local.md`，再跑 `skein-cli projects list`。工具（Orca/T3/Multica）给了明确根时，用 `--workspace` 指定，不要从代码目录向上猜；外部工作树**不复制** `AGENTS.local.md`。

```bash
skein-cli projects list --workspace "<工作区根>"
skein-cli resume --workspace "<工作区根>" --project "<项目>" [--checkout "<实际检出>"]
```

- `NO_REGISTERED` 时直接执行 `skein-cli resume`。`SINGLE` 时从工作区根执行 `skein-cli resume --project <列出的相对路径>`，跳过项目认领。
- 多项目工作区（≥2 个已登记项目）：
  - 若有 `OWNED`，沿用本会话项目。否则列出 `AVAILABLE` 供用户选择。用户明确要换人时，再核对对应的 `CLAIMED` 项目及其认领时长。
  - 选定 `AVAILABLE` 项目 → `skein-cli resume --workspace "<根>" --project <相对路径> [--checkout "<检出>"]` 通过闸门后执行 `skein-cli projects claim <相对路径> --workspace "<根>" [--checkout "<检出>"]` 开工。
  - 用户明确要接手某个 `CLAIMED` 项目，且已确认原会话停止写入时，先用 `resume` 核对现场，通过下方两项闸门后执行 `projects claim <路径> --takeover`。
  - 仅在需手动归还项目时跑 `skein-cli projects release <路径>`（原会话不可用且只想释放不接管时用 `--stopped <凭据>`）。
- 同一个会话连续使用同一个稳定会话标识。CLI 自动按 `SKEIN_SESSION_ID` → `PASEO_AGENT_ID` → `CODEX_THREAD_ID` → `ANTIGRAVITY_CONVERSATION_ID` 取值（同一 Paseo 对话内切换引擎可保持 `OWNED`）。其他客户端可传 `--session <标识>`；没有客户端标识时，本次会话生成一次 UUID 并在后续 `projects` 调用中复用。在已登记的子项目目录发起接手时，从所属工作区根执行同一流程，只处理该子项目。

1. **运行 1 条汇总命令**（禁止手动拼一串 git/目录查询）：
   ```bash
   skein-cli resume --workspace "<工作区根>" --project "<项目>" --checkout "<实际检出>"
   ```
   它会自动输出：后台写入冲突检测、**仅当前项目**的最小档案、Git 实时现场、活跃任务锚点（若本机安装了 `cass` 等本地日志索引工具，也会附带近期会话摘要）。项目档案名以根索引「档案」列为准（主项目可能是 `liam-fork.md`，不要求与目录同名）。

2. **执行两项硬闸门判定**：
   - **工作目录判定**：`--checkout` 只接受已确认绑定，或项目目录 / `repos/` 内（含其 Git 工作树）的检出。选错仓、链路断开或两个写会话指向同一检出时，Skein 会报具体原因并停止。普通 `resume`/`mark` **不会**自动写绑定；外部仓先由用户确认并执行 `project-bind`。
   - **现场占用判定（区分“窗口开着已停写”与“后台命令正在写”）**：
     - 若有 `[WARN_BG_ACTIVE]`、已知仍在写的后台命令或未解释的产物变化，先核查进程与产物。仅在确认持续写入或锁归属仍有疑问时暂停写入，必要时询问用户是否等待或终止。单次保存无需确认。（这是单任务中断冲突，不属于双 Agent 实时协作。）
     - 若仅是 A 的窗口开着但无后台写入 → **直接接手**，不要求用户关闭 A。
   - **任务定位判定**：
     - `TASK_ANCHOR: SINGLE`（唯一未完任务）→ **直接恢复**，不要多问一句。
     - `TASK_ANCHOR: MULTIPLE`（多个未完任务）→ **列出清单请用户选择**，选定后执行 `skein-cli resume --id <ID>`。
     - `TASK_ANCHOR: NONE`（A 未留锚点即中断）→ 结合当前项目最小档案 + Git 现场（以及可选的本地日志摘要，必要时仅重查中断前一小段未成结论的探索）重建现状。

若简报提示 `[WARN_TASK_CHECKOUT]`，说明任务记录的实际检出与本次目录不同；不要静默切回主仓，先与用户确认实际写入目录。

若简报提示约束、决定、排除项或假设被省略，且可能影响下一步，按任务运行 `skein-cli resume --id <ID> --full`。

3. **按 6 项可验收清单简要复述并开工**：
   接手开干前，用不超过 6 行确认已找回：
   1. 用户最后确认的目标
   2. 变更过的约束
   3. 关键决定及理由
   4. 已排除的方案（严禁重复试错）
   5. 当前待验证假设
   6. 可直接执行的下一步

## 独立私有库

若根 `AGENTS.local.md` 有 `project_data.<项目相对路径>: <原 data_dir>`，从根执行的 `resume/mark/note/close/check --project` 会切换到该项目的 checkpoints 与 kb（`.skein-scope` 必须指向项目目录）。项目索引和认领仍在根库；不要为切换再复制子路由。

## 收尾

`close` 归档后会列出该任务登记的临时分支/工作树/测试材料及保留原因。Skein 不自动删除；确认清单、核对未提交与未合并内容后，再由 Git 或创建工具移除，并用 `temp-drop` 销账。

## 保护底线

- 严禁读取其他无关子项目的档案，严禁为了“熟悉项目”通读源码。
- 发现未记录的脏文件时**绝不执行 `git clean` 或丢弃改动**，先查来源或询问用户。
- 遇到异常冲突（档案与现场矛盾、工作树损坏等）查 `references/recovery.md`；仍无法解释则停手报 `[HANDOFF_GAP]`。
