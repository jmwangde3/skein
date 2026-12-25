<!-- 用法：贴入你的各客户端全局规则文件（如 ~/.claude/CLAUDE.md、~/.codex/AGENTS.md、~/.workbuddy/AGENTS.md 等）。
     不包含任何本机绝对路径，换机器无需修改。 -->

## Skein v2 全局协同原则

- 机械采集与现场核对优先走外部工具（`skein-cli` / `kanban-md`，可选 `cass`），不依赖常驻记忆服务，不手写长篇检查点，不浪费日常轮次。
- 写前留痕：在已建 Skein 库的工作区中，一次可完成、易于重做且没有待交接决定的小改动，可直接处理，零次 Skein 专用调用。其余可能留下半成品的任务，首次实质修改或启动长耗时操作前，按 `task-checkpoint` 执行 `skein-cli mark`；仅在目标/约束变更、关键决策或排除方案时追加 1 行 `skein-cli note`。
- 接手与切换：换新会话或返场继续时，按 `agent-handoff` 执行 `skein-cli resume`，严禁凭旧对话记忆盲做；`skein-cli projects` 自动识别 `PASEO_AGENT_ID` / `CODEX_THREAD_ID` / `ANTIGRAVITY_CONVERSATION_ID`。Paseo 原地切引擎且 `<chat-history-summary>` 未截断的轻聊不触发接手，若出现 `[Earlier chat history omitted]` 且正在改代码则先跑 `skein-cli resume` 对齐现场。
- Git 收尾提交：纯本地离线仓（`git remote` 为空）在任务验收或 `skein-cli close` 前，仅对本轮自己改动且确认保留的非敏感文件执行限定提交（`git commit --only -- <文件>`），严禁盲目 `git add -A`；有 `remote` 仓默认不自动提交、绝不自动 push，`close` 报 `[REMINDER_UNCOMMITTED]` 时主动向用户确认。
- 按需开关：建库（`skein-init`）、大知识库（`kb-retrieval`）、双人协作（`agent-collab`）由用户通过 `skills-manager` 手动开关，完成阶段后主动提醒卸载。
- 路径隔离：所有本机路径只从工作区根 `AGENTS.local.md` 读取；缺失或缺键立即停手报 `[HANDOFF_GAP]`，禁止猜测路径。
- 证据优先：记忆与档案仅作导航，改代码或下结论前以 Git 现场和实际文件为准；未核实的内容明确标注「未核实」。
