# LecStudio iOS 与 VPS 双端重构计划

## 已确认的产品决策

- 产品显示名称：LecStudio。
- Bundle Identifier 保持 `ai.oriveo.community`，不得修改。
- 原有 URL Scheme、备份 UTI、Keychain 服务标识和多窗口活动标识保持兼容。
- 全新视觉方向：现代 AI 工作台，简洁、易读，兼容浅色和深色模式。
- App 图标方向：纯白底、黑色大写 E，简洁几何轨迹；iOS 图标由系统裁切圆角，不在源图中绘制圆角蒙版。
- 不实现跨设备云同步；保留本地数据库和手动备份/恢复。
- 原有功能必须保留，新增项目工作区与公共聊天严格隔离。

## 当前源码审查发现

### 应用与 UI

- iOS 客户端是原生 SwiftUI 应用，入口为 `ios/Oriveo/Oriveo/OriveoApp.swift`。
- 根导航在 `Features/App/AppRootView.swift`。
- 现有主页为 `Features/Home/HomeView.swift`。
- 聊天主界面为 `Features/Chat/ChatView.swift`，消息列表另有 UIKit/ChatLayout 实现；UI 重构应优先替换外层导航与页面布局，保留成熟消息渲染、流式输出、附件和工具交互。
- 当前工程已有多窗口 Scene 支持，聊天窗口身份通过 `WindowOpenRequest` 传递；重构必须保留并兼容。

### 本地数据与记忆

- 数据库使用 GRDB/SQLite，数据库文件名为 `oriveo.sqlite`，迁移集中在 `Core/Database/DatabaseSchema.swift`。
- 聊天数据通过 `ConversationStore` 访问，模型为 `ConversationSummary` / `ConversationRecord`。
- 当前已有按本地 session partition 分区的数据库与文件存储机制；不要将它误认为项目隔离。项目隔离仍需在单个工作区数据库内显式建模。
- 现有 MemoryItemStore 将记忆保存在当前 partition 的 `memory_item` 表，且现有 MemoryItemsCache 按 partition 观察；当前语义是账户/本地分区级记忆，不等同于项目级记忆。
- ChatManager 负责上下文组装和发送路径。新增项目记忆必须在请求上下文组装入口按 scope 过滤，不能仅靠 UI 隐藏。
- 现有项目没有商业版 Firebase 云同步；Community Edition 是 local-first，数据保存在本地，支持手动导出/导入备份。不要为移除云同步而删除现有本地数据能力。

## 目标数据模型（实施前需补充迁移测试）

- `workspace_project`：项目 ID、名称、仓库 URL、默认分支、GitHub 凭据引用、创建/更新时间。
- `conversation.scope`：明确区分 `project` 与 `public`，不以空 projectID 单独推断全部权限。
- `conversation.projectID`：项目聊天必填并关联项目；公共聊天必须为空。
- `memory_item.scopeType/scopeID`：至少支持全局公共聊天记忆与项目记忆；项目记忆只允许在对应 projectID 下读取。
- 聊天窗口仍是 conversation 实体；一个项目可有多个 conversation，项目共享记忆通过 project scope 检索。
- GitHub Token 仅存 Keychain；SQLite 仅保存凭据引用，不保存明文 Token。
- 删除项目前确认；提供是否同时删除项目聊天/记忆/附件的清晰策略，并避免误删公共数据。
- 删除单个聊天不得删除项目共享记忆。

## 安全与隔离不变量

1. 公共聊天请求只读取 public scope，不得读取任何项目记忆、项目提示词或仓库上下文。
2. 项目聊天只能读取当前 projectID 的记忆和仓库配置。
3. 切换聊天或模型不能改变 conversation 的 projectID/scope。
4. 所有数据库查询、记忆检索、上下文组装和 GitHub 工具调用都必须校验 scope/projectID。
5. 项目删除、导入备份和数据库迁移必须有事务与回滚/恢复测试。
6. Token 不进入日志、提示词、备份明文或普通 UserDefaults。

## 分阶段交付

1. 完成 iOS 功能清单、现有数据流和回归测试基线。
2. 设计系统与导航重构：工作台主页、项目列表、项目详情、聊天列表、公共聊天入口。
3. 数据库迁移：项目实体、conversation scope、项目记忆 scope，并提供旧数据迁移与回滚验证。
4. 多聊天与共享记忆：同项目跨聊天检索；公共空间独立。
5. 模型切换：聊天中切换 provider/model，保留同一 conversation 历史并验证不同 provider 的上下文适配。
6. GitHub：仓库绑定、Token 安全存储、文件浏览/修改、分支/提交、构建触发与结果查看。
7. 品牌与交付：应用显示名、白底黑 E 图标、构建工作流、IPA。
8. 全量回归：现有功能测试、新增隔离测试、iPhone 实机验证。

## 当前已完成

- 数据库迁移 v49：新增本地 workspace_project 表，并为 conversation 增加 public/project scope 与 projectID 外键；旧会话安全默认为 public。
- 数据库迁移 v50：为 memory_item 增加 public/project scope 与 projectID 外键；旧记忆安全默认为 public。
- MemoryItemStore 已提供显式 scope 读写、按 scope 观察；旧 all()/item()/observe() 路径仅访问 public scope。
- 公共记忆同步队列、同步状态读取和写回均限定 public scope，项目记忆不会混入旧的公共同步流程。
- 已添加项目 CRUD、项目记忆可见性及删除级联测试；测试已提交，等待 macOS CI 执行。
- 数据库 CHECK 约束拒绝不完整的 scope/projectID 组合；删除项目会级联清理该项目会话与项目记忆。
- 新增 WorkspaceProjectStore：本地项目列表、创建、更新、删除；模型不保存 GitHub Token。

- 创建并使用分支 `redesign/oriveo-studio-ios`，不直接修改 main。
- iOS `Info.plist` 已增加桌面显示名称 `LecStudio`。
- Bundle Identifier 保持 `ai.oriveo.community`。

## 尚未完成 / 不得误报

- AppIcon 三种外观资源已替换为白底黑色 E 图标（当前先共用同一版图稿）。
- 新工作台 UI 尚未实现。
- 项目实体、项目级记忆、公共聊天隔离尚未实现。
- 本地项目 CRUD 存储层和 Home 顶部入口的项目管理 Sheet 已添加：可列出、新建、编辑、删除项目，并填写可选仓库 URL 与默认分支；项目数据保存在当前 session partition。GitHub 项目集成、Keychain 凭据引用及仓库操作尚未实现。
- 已增加 iOS Simulator 构建/测试工作流；最新运行已排队，尚未取得构建结果，iOS 构建与 IPA 仍未验证。


## ONNX Runtime SwiftPM 依赖恢复（2026-12-25）

### 调查结论
- Microsoft 上游 `microsoft/onnxruntime-swift-package-manager` 的 GitHub API、1.24.2 tag 和 raw Package.swift 在当前构建检查时均返回 404；因此不能直接从上游解析。
- Microsoft 主 ONNX Runtime 仓库恢复公开，不代表 SwiftPM 专用仓库已恢复。
- 找到第三方镜像 `pinweb/onnxruntime-swift-package-manager`。其 1.24.3 tag 指向 commit `3f09d46b11c7902189fee44756efe0c18d68a5cf`，README 声明源代码基于上游 1.24.2（commit `b7fb7f7`），仅调整二进制下载 URL。
- 镜像 1.24.3 Release 的 ORT C 二进制资产 SHA-256 为 `f7100a992d2a8135168c8afd831e6a58b465349101982aa58b3e11d36e600b54`；Extensions 资产 SHA-256 为 `346522d1171d4c99cb0908fa8e4e9330a4a6aad39cd83ce36eb654437b33e6b5`。Release asset digest 与 Package.swift 声明一致；镜像 Release 说明这两个 checksum 来自 Microsoft 1.24.2 的 Package.swift。
- 该镜像是第三方维护，并非 Microsoft 官方仓库；接入前保留了版本、commit、二进制 SHA-256 和来源说明，后续需在 CI 中验证实际下载及 Xcode package resolution。

### 本轮修改
- Xcode project package URL 改为 `https://github.com/pinweb/onnxruntime-swift-package-manager.git`，最低版本固定到 `1.24.3`。
- `Package.resolved` 锁定 tag 1.24.3 对应 commit `3f09d46b11c7902189fee44756efe0c18d68a5cf`。
- 未删除 ONNX Runtime、未改动应用层 ONNX API，也未更换推理引擎。

### 验证状态
- GitHub API 已确认镜像仓库公开、tag 和 Release 资产存在。
- 尚未在 Codemagic 中实际完成 Swift Package 下载、checksum 校验和 iOS 编译；不得标记为构建通过。


## Codemagic unit-test log review (2026-12-25)
- Reviewed the full `run_ios_unit_tests 2.log`: Swift Package resolution completed, and Xcode proceeded to compile the app and test targets.
- Exactly one compiler error was reported: `OriveoTests/Core/MemoryItemRepositoryTests.swift:54:43`, malformed key-path syntax `\\.id` (double escaped).
- Fixed to valid Swift key-path syntax `\.id` in commit `65ab403318e3290bf3c3bcd492eab745be620ffb`.
- The log also contains numerous Swift concurrency/actor-isolation and minor unused-value warnings. They did not stop this run, but should be tracked and addressed before enabling Swift 6 language mode.
- The test run ended with `TEST FAILED` because the test target did not compile; test cases did not execute. A fresh Codemagic run is required to verify the fix.

## Workspace 项目管理 UI 第一轮（2026-12-26）
- 在 Home 顶部动作胶囊增加 Projects 入口，打开项目管理 Sheet。
- Sheet 支持项目列表、创建、编辑、删除；创建/编辑可填写名称、仓库 URL（选填）和默认分支。
- 项目数据通过 `WorkspaceProjectStore.forPartition(appState.sessionPartitionUID)` 读写当前本地 session partition，不跨账户混用。
- 删除操作二次确认，并沿用数据库外键级联清理项目会话和项目记忆。
- 未提供 GitHub Token 输入框，避免在 Keychain 安全存储尚未实现前诱导用户输入令牌；后续接入安全凭据存储后再开放。
- 修改文件：`ios/Oriveo/Oriveo/Features/Home/HomeView.swift`。
- 提交：`709c17f937e896c994d2d5a2c0c8a2d34f961368`。
- 验证：已通过 GitHub API 回读核对提交内容及 `sessionPartitionUID` 类型为 String；尚未执行 Xcode 编译/模拟器交互测试。

## Project/public conversation query isolation (2026-12-26)
- `WorkspaceProjectStore.fetchConversations(projectID:)` now returns only non-deleted conversations with `scope='project'` and the exact matching `projectID`.
- `WorkspaceProjectStore.fetchPublicConversations()` now returns only non-deleted public conversations with `scope='public'` and NULL `projectID`.
- The two query paths are deliberately separate; a public query cannot return project conversations and a project query cannot return public or another project's conversations.
- Commit: `94eff8737d9650d90b8a428a027e2df0d26c37eb`.
- Validation: source and migration constraints were inspected through GitHub; no Xcode build or runtime tests have been run for this change yet.
- Still outstanding: project detail UI, creating/opening conversations inside a project, shared project-memory retrieval across its chats, and dedicated isolation tests for conversation queries.

## Project detail and chat-list UI (2026-12-26)
- Project rows now navigate into a dedicated project detail screen instead of opening the edit dialog on tap.
- Project detail shows the repository URL, default branch, and a project-scoped conversation list.
- Existing project conversations open through the public `AppState.openChat(conversationID:)` navigation entry point.
- The detail screen uses the strict `fetchConversations(projectID:)` query; it does not display public conversations or conversations from other projects.
- Project editing remains available from the project row's swipe action; deletion remains available with confirmation.
- Commits: `6df2973edceaeb7da7dca7b337ce595ca82ebec1`, `4bd1070a44709323456d6ffaeb9215d90e199e37`.
- Validation: source was re-read to verify navigation uses the public AppState API. Xcode compilation and runtime testing have not been run.
- Outstanding: project-scoped conversation creation and assigning new chats to a project; this requires extending the existing conversation creation/persistence path, not calling the generic public new-chat flow.

## Project-scoped new chat flow (2026-12-26)
- Added a plus action to the project detail toolbar; it opens the existing model/provider selection and ChatView flow.
- Added `AppState.startNewChat(inProject:)`, which validates the project in the active session partition and marks only the next newly created conversation for that project.
- First-send and realtime-voice conversation creation consume the pending project ID. Their conversation projection is enqueued first, then a scope update is enqueued on the same serial persistence queue, so the SQL update follows the insert.
- `WorkspaceProjectStore.attachConversation(_:to:)` validates the project and updates only an unscoped public conversation; the database CHECK constraint and foreign key enforce valid project association.
- Project chat list continues to use the exact project ID query. Public list remains restricted to `scope='public' AND projectID IS NULL`.
- Commits: `841b9ead2698b646b8786782b7474db7d9de16d7`, `51525fa2a1a71fdcc9dbe80b60158ddd34d2b873`, `6c6ffb2ce564f60543281742d0524d6de114ee28`, `a4310596f12373936f44edc2aa958feda6a4d53f`, `8a22e0c6b25cccdd676e39b4650e1e7a4849ac40`.
- Validation: GitHub source re-read confirms project detail calls the new project-specific entry point, AppState consumes the project ID in first-send and realtime creation, and DB writes are serialized. Xcode build and runtime interaction tests have not been run.
- Known limitation: if the user opens a project chat draft and abandons it without starting a send, the pending project marker remains until another generic new-chat flow resets it. This should be hardened with explicit draft cancellation/lifecycle cleanup.
- Next: add project-scope memory to the actual memory retrieval/write pipeline (not just the repository), then implement project/public chat integration tests and draft lifecycle cleanup.


## LecStudio 产品方向调整（2026-12-26）

### 产品定位
- 产品正式名称：LecStudio。
- iOS App 是手机端统一控制器，不承担 24 小时任务执行。
- AI Agent、任务队列、模型路由、项目记忆、Git 工作区和持续执行循环均运行在用户的新加坡腾讯云 VPS。
- iPhone 关闭、断网或 App 被系统挂起时，VPS 上已经接收的任务必须继续运行。
- iOS 与 VPS 双线开发，使用版本化 HTTPS API 与 WebSocket 事件协议联调。

### 模型策略
- DeepSeek 官方 API 是第一阶段可无人值守调用的执行模型。
- GPT-6.2 与 GPT-6.3 通过用户现有 ChatGPT 官方订阅额度使用；必须先验证官方允许的授权/产品接入路径，不能将订阅额度伪装成 API Key，也不能逆向或转发内部 Token。
- 不使用 Codex 作为开发执行器。
- 不假设 VPS 能以通用 API 方式调用 ChatGPT 订阅模型；在官方可用通道验证前，GPT 能力作为可插拔的人工/受支持工作入口。

### 全新 VPS 环境
- 用户确认 VPS 已重装系统，是全新环境；旧 Gateway、旧服务、旧凭据和旧配置一律视为不存在。
- 首次部署必须先核实 OS、架构、磁盘、内存、网络和防火墙，再安装运行环境。
- VPS 资源基线：2 vCPU / 4 GB RAM（如实际规格不同，以现场检查为准）。
- 不执行破坏性重装或覆盖；先备份/检查再部署。
- 不在仓库、镜像、日志或普通配置文件中保存 API Key、GitHub Token 或 ChatGPT 授权凭据。

### 双端职责
- iOS：工作台、项目/聊天管理、任务监控、模型状态、审批、远程暂停/恢复、通知与设置。
- VPS：认证、项目与会话 API、任务调度、模型适配器、记忆隔离、Git 工作区、审查、提交、恢复和审计日志。
- 所有任务状态和项目记忆以 VPS 持久化数据为准；iOS 本地缓存可重建，不作为后台执行的唯一数据源。

### 精简原则
- 不再将原 App 定义为 BYOK 本地直连模型客户端。
- 保留成熟的聊天转录、流式渲染、Markdown/代码展示、附件 UI 和多窗口能力，逐步将数据源改为 VPS。
- 原有本地 Provider 设置、模型目录、本地推理、MCP/Skills/Notes/Backup 等功能先盘点依赖关系；未完成迁移和兼容策略前不批量删除。
- Bundle Identifier `ai.oriveo.community`、现有 URL Scheme、备份 UTI、Keychain 标识暂时保持兼容，避免登录、深链和数据迁移失效。

### 实施里程碑
1. 品牌与架构基线：显示名称 LecStudio；确定双端职责和版本化 API 契约。
2. VPS 最小可运行服务：健康检查、认证骨架、配置校验、结构化日志、容器部署。
3. DeepSeek Agent：安全密钥注入、任务队列、断点恢复、有限重试和人工停止。
4. 项目/会话/记忆服务端化：项目隔离、公共空间隔离、跨聊天共享项目记忆。
5. GitHub 工作区：每项目独立目录/分支、文件变更审计、独立审查、提交；危险操作需批准。
6. GPT 官方订阅通道：只在确认官方授权政策和可用接口后接入。
7. iOS 控制台重构：工作台、项目、任务、模型、设置；聊天视图复用成熟渲染组件。
8. 双端联调与最终构建：用户要求在功能开发阶段不触发完整 iOS 构建，全部完成后集中编译验收。

### 本轮执行
- iOS `CFBundleDisplayName` 已改为 `LecStudio`。
- Bundle Identifier、URL Scheme、数据库标识及备份格式保持不变。
- 本轮不触发 GitHub Actions 或 Codemagic，不执行 iOS 编译。
