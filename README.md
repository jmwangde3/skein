# Skein v2 · 一绞线

> **给 AI 助手用的工作规程 + 轻量小工具：记进度、换人接手、查资料、双人协作不打架。**
> 你不需要懂底层架构。会打开终端复制粘贴、会看文件夹，就能用。

Skein（读作"斯肯"）在英文里是"一绞线"的意思。你让 AI 干一个任务，就像理一绞线：干到一半打个结记住做到哪，换另一个 AI 助手时直接接上，两个助手同时干活时各走各的线不缠在一起。

## 1. 这是什么？解决什么痛点？

用 AI 助手（Codex、WorkBuddy、QoderCN、TRAE、Claude Code 等）干稍大一点的活，几乎人人都会遇到这 4 个头疼事：

* **干到一半断了**：窗口关了、限流了、明天继续，AI 忘了昨天做到哪、试过什么错路，从头再来一遍。

* **想换另一个 AI 接手**：A 写了一半卡住了，想换 B 来接着干，结果要把背景、改过的文件、排除的方案重新讲 10 分钟。

* **项目资料太多**：文档、历史决策越攒越多，全丢给 AI 太费 token，不给它又反复犯老错。

* **想让两个 AI 同时干活**：两个人改同一个文件夹，互相把对方的代码覆盖掉。

现实里怎么解决这些事？很简单：**交接班小纸条 + 项目档案卡 + 档案柜 + 排班表。**

Skein v2 就是把这四样东西做成了 **1 个极轻的本地命令行小工具（`skein-cli`）+ 5 份写给 AI 看的短规程（Skill）**。机械记账、查 Git、查后台进程全交给工具自动跑，**不让 AI 浪费时间和 token 写长篇日记**；数据全部留在你自己的电脑里，纯本地离线。

### 5 个技能，各管一件事（互不重叠）

每个技能挂着都会占 AI 的一点注意力，所以 Skein v2 故意拆成 5 个小块，**用谁开谁，用完就关**：

| 技能名 | 用一句人话说 | 什么时候开 | 平时占 token 吗 | 
| ----- | ----- | ----- | ----- | 
| `skein-init` | 给新项目建库、写项目档案卡 | 只在**第一次建库**或新增子项目时开，建完就关 | 关掉后 **0** | 
| `task-checkpoint` | 干活前留一张 3 行小纸条，踩坑/定方案补 1 行 | **全局常驻**（唯一一直开着的） | 极少（正文不到 40 行） | 
| `agent-handoff` | 换人接手或新开窗口时，一键拉齐现场 | 放项目里常驻可发现，你在新助手里只说“接手”就会自动触发 | 未触发约 **50 tokens** | 
| `kb-retrieval` | 从大档案柜里只抽需要的那一页 | **只有大型复杂项目才开**，小项目完全不用挂 | 小项目 **0** | 
| `agent-collab` | 两个助手同时干活，怎么隔离不打架 | **只有真的双人协作时才开**，干完合并就关 | 非协作期 **0** | 

## 2. 能做到什么，做不到什么

### 能做到

* **A 不用提前整理，B 说一句“接手”就能接手**：A 干到一半停写（就算窗口还开着）或突然限流，打开 B 只说“接手”，B 跑一条 `skein-cli resume` 就能拿齐 6 样东西：最后确认的目标、变更过的约束、关键决定及理由、已经排除的方案、待验证假设、下一步。

* **新助手冷启动不乱翻代码**：每个活跃子项目有一份不超过 2 KB 的“项目档案卡”（干什么、从哪进、怎么跑），新助手只读当前这一份，不会把整个目录通读一遍。

* **防误覆盖**：如果 A 还有后台命令正在往目录里写文件，B 接手前会自动报警停手，先问你“等它跑完还是停掉”。

* **双人协作分清两种模式**：各自改不同模块时自动开独立目录和分支（`git worktree`）；一个人写、另一个人实时审查/跑测试时走“单写者 + 只读观察者”。

* **纯本地离线、低 CPU**：所有私有记录和知识库放在代码仓之外的独立本地文件夹，不传云端。

### 做不到（先说清楚，避免误会）

* **小改动可直接做**：改一处错字等一次可完成、易重做且没有待交接决定的小改动，零次 Skein 专用调用。

* **不跨电脑自动云同步**：设计目标就是单机纯离线、数据不上传。

* **不能自动解决“两人改同一行代码”的冲突**：Git 遇到同段冲突仍需要你人工确认保留哪边。

* **不替代 Git**：版本回滚和分支管理依然靠 Git（文档/调研类项目也可以 1 秒 `git init` 纳入管理）。

## 3. 安装准备（分 3 档，按需装）

### 档一：必装（约 3 分钟）

1. **安装 Git**：Windows 装 [Git for Windows](https://git-scm.com/download/win)（提供 Git Bash），macOS/Linux 自带。

2. **安装 `skein-cli` 和技能**：

   * **如果你用 [skills-manager](https://github.com/xingkongliang/skills-manager) 管技能（强烈推荐）**：
     把本仓库里的 `skills/` 放进你的 `skills-manager` 中心源，按第 1 节的表按需开关；然后只跑安装脚本的“仅装命令行工具”模式：

     * Windows PowerShell：

```
powershell -ExecutionPolicy Bypass -File install\install.ps1 -CliOnly

```

```
 - macOS / Linux / Git Bash：

```

```
bash install/install.sh --cli-only

```

* **如果你不用 `skills-manager`**：
  去掉 `-CliOnly` / `--cli-only` 直接跑上面的命令。脚本只会给**你电脑上已经装了的客户端**复制全局技能，不会乱建你没装的客户端目录。

3. **把命令行工具加入 `PATH`**（让终端和 TRAE 能直接敲 `skein-cli`）：

   * Windows：把 `%USERPROFILE%\.local\bin` 加入用户环境变量 `PATH`（脚本已自动生成兼容中文路径的 `skein-cli.cmd`）。

   * macOS / Linux：确保 `~/.local/bin` 在 `PATH` 中。

### 档二：强烈推荐（让“突然断掉也能接上”更稳）

* [**ai-memory**](https://github.com/akitaonrails/ai-memory)（Rust 单文件本地离线服务，默认不调外部 LLM、空闲 CPU 为 0%）：
  它通过客户端 Hook 在后台静默记下你和 AI 刚聊过的排错过程，哪怕 A 还没来得及记小纸条就崩了，B 接手时 `skein-cli resume` 也能顺带拉出近期会话记录。

  * **Codex 注意**：装完后进入交互式 `codex`，输入 `/hooks` 信任一次 `ai-memory` 的 8 条 hook 才会开始捕获。

  * **QoderCN 注意**：国内版 QoderCN 读的是 `~/.qoder-cn/settings.json`（不是国际版 `~/.qoder/settings.json`），把 hook 配置合并进 `~/.qoder-cn/settings.json` 即可正常捕获。

  * **TRAE CN 注意**：TRAE 不支持 CLI Hook，靠项目里的 `.trae/rules/project_rules.md` + `skein-cli` 正常读写同一套任务锚点与档案。

若某工作区在 Windows 上遇到 hook 事件积压，可在其 `AGENTS.local.md` 中添加 `recover_on_resume: true`。默认只查询近期记录。开启后，每次接手会尝试一次 ai-memory 的全局补送，等待 3 秒，另留 1 秒强制停止宽限。GNU `timeout`（macOS 可用 `gtimeout`）缺失时跳过补送并提示。恢复不完整时仍可读取本地锚点和 Git 现场。`recent --json` 返回零条时自动尝试已安装的 `cass`。

在非 Git 多仓根目录运行 `skein-cli resume` 会从登记子仓和 Git 注册的 worktree 中定位活跃任务。匹配一项时进入对应现场，匹配多项时仅列候选，选择后用 `skein-cli resume --id <ID>` 接手。已关闭的 ID 保留给原归档，新任务使用新 ID。

项目接手从工作区根开始。建库前可用 `skein-cli init --plan` 预览已有仓库和待确认归属的文件。`skein-cli projects list` 显示 `SINGLE` 时，直接用 `skein-cli resume --project <列出的路径>` 恢复该项目。多项目列表显示可用项目及认领时长。选定可用项目后，先用 `resume --project <路径>` 核对现场，再用 `projects claim <路径>` 接手。需要换人时，确认原会话已停写并核对现场后，使用 `projects claim <路径> --takeover`。

项目接手需要带 `sqlite3` 的 Python 3。登记留在工作区的私有数据目录，按会话标识去重；可传 `--session`，也可使用 `SKEIN_SESSION_ID` 或 Codex 的 `CODEX_THREAD_ID`。项目释放只变更接手归属，已有任务锚点照常保留。

认领满 24 小时后，其他会话运行 `projects list` 会在标准错误中看到 `[REVIEW_CLAIM]`。认领时间无法说明最后一次写入时间，Skein 不会自动解锁。原会话可用 `skein-cli projects release <项目>` 归还项目。若原会话已结束且确认没有后台写入，可用 `skein-cli projects release <项目> --stopped <列表中的认领凭据>` 归还，或按接手流程核对现场后用 `--takeover` 接管。

### 整理工作区

首次建库会列出项目候选、旧交接入口和待归类文件。已有工作区运行 `skein-cli organize` 可查看同样的清单。先确认项目边界，再用本机 JSON 清单写明文件实体的目标位置、需要清理的旧链接、需要建立的本地项目入口。

```json
{
  "moves": [{"from": "旧资料", "to": "网络项目/资料"}],
  "remove_links": [{"path": "旧入口.md", "target": "网络项目/已有文档.md"}],
  "projects": ["网络项目"]
}
```

```bash
skein-cli organize --manifest layout.json
skein-cli init --plan --organize layout.json
skein-cli init --organize layout.json
skein-cli organize --apply layout.json
```

前两条只预览。新库用 `init --organize`，已有库用 `organize --apply`，两者均在整理后更新项目索引和地图。每个路径都相对于工作区根，项目入口放在前两层目录。`moves` 会搬动实体；如果目标是指向该实体的链接，原地换成实体。`remove_links` 校验目标后只移除旧入口。`projects` 会为普通目录创建本地 Git 项目，新项目档案仍需确认后登记为 `READY` 或 `PARTIAL`。

整理清单在写入前整体校验。迁移已登记的仓库根、独立路由或关联工作树时，需要先处理其路由与锚点。清单中的具体移动依赖 Python 3，同一批次使用同一个工作区内的文件系统。

### 工作区、项目与用途目录

新工作区按“工作区／项目／用途”分层。即使只有一个项目，也先建项目目录；第二个项目与它并排，不再套一层。用途目录统一使用小写英文名和连字符，**首次使用时按需创建**，不预建：

| 用途目录 | 放什么 |
|---|---|
| `repos/` | 源码、自动化测试和 Git 历史；单仓可直接是 `repos/.git`，多仓用 `repos/<仓名>/` |
| `diagnostic-logs/` | 项目独有的历史日志 |
| `runtime/` | 用于运行的程序或运行目录 |
| `verification/` | 需长期保留的验证结论 |
| `temp-tests/` / `temp-artifacts/` | 任务临时测试与产物，任务结束时可回收 |
| `docs/` / `deliverables/` | 无源码项目的文档与交付物 |

```bash
# 新空工作区：默认用工作区目录名建首项目
skein-cli init --workspace "<工作区根>"

# 第二项目与首项目并排；--repo 只登记已有代码仓，不复制或移动它
skein-cli project-new "SecondApp" --workspace "<工作区根>"

# 显式绑定项目与已有代码检出（普通 resume/mark 不会自动写绑定）
skein-cli project-bind "SecondApp" --workspace "<工作区根>" --checkout "<已有检出>"
```

项目目录与代码仓可以分离：项目目录放日志、运行文件、验证结论，代码仓在 `repos/` 内或由 `project-bind` 指向外部。绑定记录写在工作区私有库，工程仓不需要提交 Skein 标识。

### 跨工具从同一个根接手

人或工具启动任务时显式给出 Skein 工作区根，从根选择项目、恢复或认领任务，再绑定本次实际写代码的检出。外部工具的工作树不需要复制 `AGENTS.local.md`：

```bash
skein-cli resume --workspace "<工作区根>" --project "<项目>" --checkout "<实际检出>"
skein-cli mark   --workspace "<工作区根>" --project "<项目>" --id "<任务>" --goal "<目标>" --next "<下一步>"
skein-cli note   --workspace "<工作区根>" --project "<项目>" --id "<任务>" --type decision "<结论>"
skein-cli close  "<任务>" --workspace "<工作区根>" --project "<项目>"
skein-cli check  --workspace "<工作区根>" --project "<项目>" --strict
```

Git 只核对所选检出与项目代码仓的关联。选错仓、工作树断链、两个写会话指向同一检出目录，或未绑定项目传入项目目录/repos 之外的仓时，Skein 报出具体原因并停下，不会静默改用主仓。独立子库可由根入口转入其原库恢复。

如果某个项目保留独立私有库，可在根 `AGENTS.local.md` 写精确键；从根执行 `resume/mark/note/close/check --project` 时，任务检查点与知识库使用该库，项目索引与认领仍留在根库。键不存在时沿用根库：

```text
project_data.<项目相对路径>: <该项目原 data_dir>
```

### 临时对象与收尾

创建临时分支、工作树或测试材料时，用一条命令登记用途、任务号和结束条件：

```bash
skein-cli temp-add --workspace "<工作区根>" --project "<项目>" --task "<任务>" \
  --kind tests --purpose "online regression" --until "结果已归档"
```

`temp-list` 只读列出临时对象，并给出“保留/可清理”的具体原因（未提交、未合并、仍被引用、会话占用等）；目录内嵌脏 Git 仓、被任务引用或未确认的 `temp-artifacts` 一律保持 KEEP。`close` 会在归档后列出该任务的临时对象。Skein **不自动删除**任何实体。用户确认并由 Git 或创建工具移除后，再用 `temp-drop` 销账；实体仍存在时 `temp-drop` 拒绝执行。

### 档三：按需选装（用不到就别装）

* [**kanban-md**](https://github.com/antopolskiy/kanban-md)：只有需要**两个 AI 并行认领任务**时才装，单文件纯 Markdown 看板，输出极省 token。

* [**qmd**](https://github.com/tobi/qmd)：只有单个项目的知识库文档**超过 50 篇**、关键词搜不到时才装，做本地离线语义检索。

## 4. 给项目建库（每个工作区只做一次）

### 情况 A：新项目 / 新工作区

1. 用 `skills-manager` 临时打开 `skein-init`（建完就关）。

2. 在工作区根目录跑建库命令（数据家建议放在代码仓外面的独立目录，比如 `D:/skein-data`）：

   ```
   # 普通代码项目
   skein-cli init --workspace "D:/work/我的项目" --data "D:/skein-data"
   
   # 如果是纯文档/调研目录（还没有 Git），加上 --git-init
   skein-cli init --workspace "D:/work/我的调研" --data "D:/skein-data" --git-init
   
   # 如果会用 TRAE CN 打开，加上 --trae 自动生成 .trae/rules/project_rules.md
   skein-cli init --workspace "D:/work/我的项目" --data "D:/skein-data" --trae
   
   ```

3. 让 AI 读建库索引，给**你确认纳入范围的活跃子项目**各写一份 ≤2 KB 的最小项目档案。

4. 跑验收体检：

   ```
   skein-cli check --strict
   
   ```

   全绿后，用 `skills-manager` **卸载 `skein-init`**。

### 情况 B：已有 v1 老库升级到 v2

老库已有数据目录、不想搬文件，只需加 `--adopt-existing` 就地收编：

```
skein-cli init --workspace "D:/work/老项目" --data "D:/skein-data" --adopt-existing

```

* 会完整保留你原有的知识库、检查点和 `AGENTS.md` 里的自定义规则（不会静默覆盖；只有显式加 `--update-rules` 才会更新规则块，且改前自动备份到 `backups/`）。

* 收编后用 `skein-init` 给活跃子仓补写一份 ≤2 KB 的最小档案，再跑 `skein-cli check --strict` 验收即可。

## 5. 日常怎么用？（你只需要说这几句话）

装好建完库之后，你平时**不用记命令**，直接跟 AI 说人话就行：

| 场景 | 你对 AI 说什么 | 背后会自动发生什么 | 
| ----- | ----- | ----- | 
| 日常干活 | 正常提需求 | AI 动第一笔代码前跑 1 条 `skein-cli mark` 留 3 行小纸条；推翻方案或排除死路时补 1 行 `note`，不写长篇日记 | 
| 换个 AI 接着干 | 打开另一个 AI，只说“接手” | `skein-cli resume` 给出当前项目档案、Git 现场及任务简报。唯一任务直接恢复，多任务先选。`resume --full` 可展开完整锚点。 |
| 原 AI 返场（A→B→A） | 回到 A，说：**“接手”** | A 同样重跑 `skein-cli resume`，不凭旧记忆盲做 | 
| 查大项目历史资料 | 先打开 `kb-retrieval`，问：**“以前为什么定这个方案？”** | 按 索引 → 关键词 → `ai-memory` → `qmd` 顺序抽页，命中即停 | 
| 两个 AI 同时干活 | 先打开 `agent-collab`，说：**“分成两个并行任务”** 或 **“你只读审查，A 负责改代码”** | 独立并行自动开独立目录/分支；实时配合锁定单写者 + 只读观察者；干完合并后提醒你关掉 `agent-collab` | 
| 阶段结束 | 说：**“先到这，收尾”** 或 **“任务做完了，关掉”** | 更新下一步或跑 `skein-cli close` 归档任务 | 

### 一天的真实样子

* **上午（在 WorkBuddy 干活）**：直接提需求，AI 改代码前自己留最小锚点，排除一个错误方案时顺手记 1 行。

* **中午（额度满了或想换工具）**：不用让 WorkBuddy 写总结，直接停写（窗口开着都行）。

* **下午（打开 Codex / QoderCN / TRAE）**：只发两个字 **“接手”**，新助手 10 秒内复述出目标、约束、排除项和下一步，直接接着改。

* **傍晚（需要双人冲刺）**：在 `skills-manager` 里打开 `agent-collab`，让两个助手在各自 worktree 分头写两个模块，合完测试通过后关掉 `agent-collab`。

## 6. 常见问题怎么解决

### Codex 装了 `ai-memory` 却不捕获？

Codex 默认跳过未信任的非托管 hook。在已信任的项目目录打开交互式 `codex`，输入 `/hooks`，确认信任 `ai-memory` 的 8 条 hook 即可（每次改写 `hooks.json` 后需重新信任一次）。

### QoderCN 不捕获？

`ai-memory` 默认写的是国际版目录 `~/.qoder/settings.json`，而国内版 QoderCN 读的是 `~/.qoder-cn/settings.json`。把 hook 配置合并到 `~/.qoder-cn/settings.json` 即可。

### TRAE 终端提示找不到 `skein-cli`？

确认已运行 `install\install.ps1 -CliOnly`（会在 `%USERPROFILE%\.local\bin` 生成纯 ASCII 的 `skein-cli.cmd`），并把 `%USERPROFILE%\.local\bin` 加入系统用户 `PATH`，然后重启 TRAE。

### AI 报 `[HANDOFF_GAP]` 停下来了？

这是保护机制，不是崩了——意思是缺少必要路径或现场对不上，AI 拒绝瞎猜。跑一下 `skein-cli check` 就能看到具体缺哪一项。

### 接手时看到 `[WARN_BG_ACTIVE]`？

Git 报告当前工作树有索引锁，或两次采样之间文件仍在变化。先核查锁归属、进程和产物，冲突仍在时再决定是否等待。可选 Python 采样只检查 Git 状态前 30 项中的近期改动，忽略项和间歇写入仍需结合已知后台命令核对。

### 新项目跑 `skein-cli check --strict` 会因为 `ai-memory` 没记录报错吗？

不会。v2.0.4 已把新项目 `ai-memory` 返回 404 识别为正常的 `[INFO]`（尚未产生首次捕获记录），只有服务真正挂掉才会报 `[FAIL]`。

## 7. 文件都在哪 & 许可

```
skein/
├── bin/skein-cli          单命令本地小工具（把多步机械操作压成 1 条命令）
├── skills/                5 份短规程（skein-init / task-checkpoint / agent-handoff / kb-retrieval / agent-collab）
├── install/               Windows（PowerShell）与 macOS/Linux（Bash）安装脚本
├── templates/             全局规则模板（贴进客户端全局规则用）
├── docs/                  requirements.md（纯净需求稿）与 design.md（设计推导）
├── tests/smoke-test.sh    自动化冒烟测试（bash tests/smoke-test.sh）
└── LICENSE                MIT License

```

快速自检：`bash tests/smoke-test.sh`，看到脚本汇报所有冒烟项通过 即表示本机脚本运行完全正常。
