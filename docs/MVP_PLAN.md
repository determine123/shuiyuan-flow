# 源流 · Shuiyuan Flow — MVP 规划与前后端契约

> 本文件是「先规划再写代码」的落地基线：定义最小可行产品、功能拆解、页面原型、前后端接口契约与验收口径。所有实现与改动以此为准，避免返工。

> **规划基线（2026-12-25 校正）**：产品类型为**内容社区 / 资讯阅读类客户端**（非 AI 应用，产品本身不含对话、生成或 RAG 能力，AI 仅用于开发辅助）。工程位于仓库根（Flutter 客户端 `lib/` 9 个模块、`web/` PWA 与 Node 零依赖同源代理、Docker 与 CI），已有可运行原型、文档化页面原型与任务拆解，当前处于「MVP 完成、待真机验收与正式签名 / 上架准备」阶段。团队为单人 + AI 辅助；技术栈维持 Flutter/Dart（Material 3，Android 优先）与 Node.js 同源无状态代理 + Docker，测试用 `flutter test` / `node --test`，不另起技术栈。后续规划在本文件上增量更新，不另建冲突文档；新任务沿用 FE-xx / BE-xx 编号，并保留「每步可验证」口径。

## 1. 核心需求与 MVP 边界

**为谁服务**：上海交通大学水源社区（Discourse）学生用户，主要在手机上碎片化阅读，同时在桌面有连续浏览需求。

**解决什么问题**：校内论坛官方网页在窄屏上阅读体验差；需要一个非官方、阅读优先、手机与桌面一致的客户端。

**MVP 只做「读 + 轻互动」闭环**：

| 做 | 不做（v1 明确排除） |
| --- | --- |
| 最新流 / 分类 / 标签 / 精品筛选 | 私信、实时推送、徽章、投票 |
| 搜索（防抖 + 过期响应保护） | 图片上传、富文本发帖器 |
| 楼层阅读、分批加载、跳楼、图片灯箱与内容字号 | 多账号切换、账号密码登录 |
| 收藏、已读标记、本地草稿 | 服务端同步的收藏/草稿（仅本地） |
| 点赞（受站点权限约束） | 缓存真实帖子到公开数据库 |
| 站方认可的 User API Key 授权 | 任何形式保存 jAccount 密码 |

**双端定位**：Flutter Android 应用为主线（同一套自适应 UI 覆盖 iOS / Windows / macOS / Linux）；`web/` PWA 是无需安装包即可使用的过渡与验证通道。两者共用同一套后端 API 契约与站点协议细节。

## 2. 功能清单拆解（AI 可执行的小任务）

### 前端 FE

- **FE-01 自适应骨架**：手机底部 4 项导航 + 桌面侧栏（≥800px）+ 宽屏上下文栏（≥1200px，`lib/context_pane.dart`：站点概览 / 分类 / 热门标签 / 最近浏览，与发现页共享筛选）+ 应用级键盘快捷键（`lib/shortcuts.dart`：`Ctrl/⌘ + K` 聚焦搜索、`Ctrl/⌘ + 1–4` 切换主页面、`Ctrl/⌘ + R` 刷新发现流、`Esc` 逐级关闭弹层或返回，并在首页搜索框内先清空搜索词、再取消焦点；桌面平台显示 `Ctrl K` 键帽与「快捷操作」说明卡；Windows / Linux runner 窗口标题统一「源流 · Shuiyuan Flow」，仅静态修改）；安全区（刘海/手势条）、深浅色跟随系统、状态栏配色一致。
- **FE-02 发现流**：分类胶囊、标签筛选、分页/无限加载、下拉刷新、切换标签与返回时保留滚动位置；首次加载且列表为空时显示骨架占位卡（`Key('feed-skeleton')`，4 张占位卡，一次淡入、无循环动画），刷新时保留已有列表并在顶部显示 2px 细进度条（`Key('feed-refreshing')`）；话题卡片统计区展示相对时间。
- **FE-03 搜索**：输入防抖、结果按「查询词 + 分类」隔离，失败只影响当前查询并给出重试，不混入旧结果；最近搜索保存在本机（按账号作用域 `AppState.recentSearches`，最多 8 条、去重置前、损坏数据回退为空），搜索框聚焦且无输入时展示「最近搜索」胶囊条，点选回填并立即搜索，可一键清除。
- **FE-04 阅读器**：楼层卡片、引用/图片/表情安全渲染、分批加载更早/更多楼层、楼号跳转、阅读进度、收藏与点赞、回复草稿自动保存；正文图片经同源图片代理改写并点击进入全屏灯箱（`lib/lightbox.dart`，同帖多图图库、循环切换、双指与双击缩放、桌面键盘 `← / →` 循环切换与 `Esc` 关闭）；顶栏底部细阅读进度条随滚动更新（内容不足一屏不显示，两端吸附 0 / 1），向下滚过约 480px 在「回复」上方出现「回到顶部」小悬浮按钮；应用设置提供内容字号三档（标准 / 大 / 特大），只作用于正文并持久化；顶栏标题在顶部显示「话题详情」、向下滚过 160px 切换为话题标题；话题头部与楼层展示相对时间，当前用户楼层标「我」、首楼标「楼主」，「回复 #N」标记点击直接跳楼。
- **FE-05 本地数据**：收藏/草稿/已读/滚动位置/最近搜索按账号作用域隔离存放，损坏单条记录或键值不阻塞启动。
- **FE-06 授权连接**：RSA-2048 + nonce 握手 → 浏览器完成 jAccount 授权 → 粘贴密文解密 → 密钥写入系统安全存储；支持手动填入回退与断开。
- **FE-07 后端协同**：可选配置代理服务地址；通过 `/api/v1/config` 发现服务能力与限流规则；错误按统一错误码呈现。
- **FE-15 个人中心（我的）**：头像 / 昵称 / `@username` / 等级徽标 / 状态行；2×2 统计卡（访问天数、已读帖子、获赞、送赞）；快捷入口（我的话题、我的书签、我的草稿、浏览历史）；应用设置、社区连接、隐私与开源许可；联网时提供「退出当前账号」（先撤销密钥）。离线演示使用虚构账号与虚构统计并明确标注；浏览历史仅保存在本机、按账号作用域隔离、最多 50 条。
- **FE-09 站点协议对齐**：Flutter 数据层按 Dela 实测协议对齐（`/site.json`、分类 slug 路由、`tags` 对象、楼主联查、`actions_summary` 点赞、`more_topics_url` 分页、`post_ids[]` ≤100、20 次/60 秒额度与 429 退避、密钥撤销），详见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md)。
- **FE-16 编辑页辅助**：Markdown 快捷工具栏（`Key('md-toolbar')`：粗体 / 斜体 / 引用 / 行内代码 / 列表 / 链接）按选区包裹或逐行加前缀，无选区时插入占位文字并选中占位内容；正文字数统计（`Key('draft-body-count')`）实时更新；时间字段（`Topic.lastPostedAt` / `createdAt`、`ForumPost.createdAt`）与相对时间格式化集中在 `lib/format.dart`。
- **FE-17 页面完善（通知 / 导览 / 内嵌阅读 / 实时预览 / 密度）**：消息动态页（`lib/activity_page.dart`：全部 / 未读 / 提及与回复筛选、本地已读、话题跳转、公告弹窗；`DiscourseRepository.notifications()` 只读 `/notifications.json?recent=true`）；板块导览页（`lib/categories_page.dart`：分类卡片与热门标签联动发现流筛选）；宽屏内嵌阅读（≥1180px 在信息流内打开阅读，`Esc` / 关闭按钮退出并恢复上下文栏，可切独立页面）；编辑页实时 Markdown 预览（`lib/markdown_preview.dart` 安全子集、转义原始 HTML、危险协议降级；窄屏切换、≥1020px 双栏并排）；发现页紧凑密度（持久化 `compact_feed`）与排序菜单（默认 / 浏览最多等）；iOS 平台回弹滚动物理与 Material 尖括号返回图标（`Icons.arrow_back_ios_new_rounded`，不依赖 `cupertino_icons` 字体包）。
- **FE-18 圣诞节日主题**：`lib/christmas.dart` 静态原生绘制装饰（松枝灯串、飘雪背景、圣诞树、花环、雪花）与节日配色（酒红主色 + 松绿辅色 + 暖金点缀，浅色 `#FBF5EE` / 深色 `#0B1612` 背景），`buildShuiyuanTheme(brightness, festive: true)` + `ThemeExtension<ShuiyuanSeason>` 作用于全部页面；`BrandMark` 节日态、发现页节日横幅 `Key('christmas-hero')`（窄屏短祝福语、320 宽或大字号收起圣诞树）、「我的」页节日配色、宽屏「站点概览」装饰与空状态花环；`AppState.festiveTheme` 默认开启、持久化 `festive_theme`，应用设置「圣诞节日主题」开关关闭后回到经典主题；无循环动画、无新增依赖。

### 后端 BE（Node.js，零第三方依赖，同源无状态）

- **BE-01 静态与 PWA**：同源提供 `index.html` / `sw.js` / `manifest` / PNG 图标，SPA 回退，MIME、CSP 与安全响应头；静态资源与可压缩 JSON（≥512 B）按 `Accept-Encoding` 走 Brotli / gzip，弱 ETag 支持 304，支持 HEAD，非 GET/HEAD 的静态请求返回 405。
- **BE-02 水源 API 白名单代理**：仅放行已核实的公开/User API 路径；转发 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`；不落盘密钥。
- **BE-03 授权握手**：`POST /api/auth/begin` 生成 2048 位临时 RSA 密钥对与 nonce；`POST /api/auth/bind` PKCS#1 解密、校验 nonce、一次性消费；TTL 10 分钟。
- **BE-04 图片代理**：仅允许 `shuiyuan.sjtu.edu.cn` 的 `/uploads|images|user_avatar|assets/` 路径；限容内存缓存，防通用跳板。
- **BE-05 额度与缓存**：按 IP+密钥前缀分桶 20 次/60 秒，超限 429 + `Retry-After`；安全 GET 响应做有界内存缓存与「上游失败回退陈旧值」，显著降低站点额度消耗；用户私有接口不缓存、不跨账号命中。
- **BE-06 统一契约**：`/api/v1/config`、`/api/v1/health` 与统一错误包 `{error, code, retryAfter?}`；健康检查暴露版本与缓存命中统计，不泄露密钥。
- **BE-07 可测试与容器化**：服务工厂导出以便端口 0 起测试实例；`node --test` 覆盖契约、白名单、缓存隔离、授权握手；`Dockerfile` + `docker-compose.yml` 一键部署。

## 3. 页面原型与流程

### 手机（≤ 900px，底部导航）

```
┌──────────────────────────┐
│ 源流   [演示/已连接]  [搜索]│  topbar
├──────────────────────────┤
│ [最新][精品][分类▾][标签▾] │  筛选条（横向可滚）
│ ┌──────────────────────┐ │
│ │ 分类 · 校园生活  🕒   │ │  话题卡片
│ │ 标题（两行截断）       │ │
│ │ 摘要 / 标签 / 回复·浏览│ │
│ └──────────────────────┘ │
│  ... 无限加载 ...         │
├──────────────────────────┤
│ 发现  收藏  草稿  我的     │  tabbar（安全区）
└──────────────────────────┘

阅读页（全屏覆盖，返回保留列表位置）：
┌──────────────────────────┐
│ ←  话题标题         ⋯ 跳楼│
│ ┌──────────────────────┐ │
│ │ #1 头像 用户名  时间   │ │
│ │ 正文（消毒 HTML/图片）  │ │
│ │ 引用 · 点赞 · 回复     │ │
│ └──────────────────────┘ │
│ [加载更早楼层] / [更多楼层]│
│ 底部：回复 / 收藏 / 进度   │
└──────────────────────────┘

「我的」（第 4 个标签，设置收进子页）：
┌──────────────────────────┐
│ 头像  昵称 [L3]      ⚙  │
│       @username          │
│       💬 状态 / 连接说明   │
│ ┌──────────┬───────────┐ │
│ │ 访问天数   │ 已读帖子    │ │  2×2 统计卡
│ │ 获赞      │ 送赞       │ │
│ └──────────┴───────────┘ │
│ [我的话题][我的书签][我的草稿][浏览历史] │
│ 应用设置 / 社区连接 / 隐私与开源许可      │
│ 联网：退出当前账号（红色） / 离线：模式说明 │
└──────────────────────────┘
```

### 桌面（≥ 800px 侧栏；≥ 1200px 增加右侧上下文栏）

```
┌──────────┬──────────────────────────────┬─────────────┐
│ 源流      │ 搜索框         [状态] [主题]   │ 站点概览     │
│ 发现      │ 筛选条                        │ 分类/热门标签 │
│ 收藏      │ 话题卡片（宽屏两列摘要）        │ 连接说明     │
│ 草稿      │                              │             │
│ 我的      │                              │             │
└──────────┴──────────────────────────────┴─────────────┘
```

**核心流程**：
1. 冷启动 → 读本地设置与凭据 → 无凭据进演示模式，有凭据校验会话并恢复真实流。
2. 「我的」→ 应用设置 → 发起授权（后端 `/api/auth/begin`）→ 打开水源授权页 → 复制密文 → `/api/auth/bind` → 本地保存密钥 → 切回真实流。
3. 断网 / 429 / 403 → 明确中文提示与重试，不崩溃、不清空已加载列表。
4. 「我的」→ 退出当前账号 → 先 `POST /user-api-key/revoke` 撤销密钥 → 成功后清本机凭据并回到离线体验；撤销失败保留凭据并提示稍后重试。

## 4. 前后端契约（v1）

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/api/health` | 兼容旧版：`{ok:true,service}` |
| GET | `/api/v1/health` | `{ok, service, version, uptimeSeconds, cache, rateLimit}` |
| GET | `/api/v1/config` | `{service, version, communityOrigin, rateLimit, featuredTag, authEnabled, cacheEnabled}` |
| POST | `/api/auth/begin` | `{authorizeUrl, clientId, nonce, expiresAt}` |
| POST | `/api/auth/bind` | body `{cipher}` → `{key, clientId}`（一次性） |
| ALL | `/api/discourse/<path>` | 白名单转发；请求头 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id` |
| GET | `/api/media?url=<abs>` | 站内图片代理，仅内存缓存 |

**统一错误包**：`{ "error": "中文提示", "code": "RATE_LIMITED|UPSTREAM_ERROR|AUTH_REQUIRED|FORBIDDEN|NOT_FOUND|BAD_REQUEST", "retryAfter": 12 }`

**契约版本**：当前为 v1.3.0（`/api/v1/health` 与 `/api/v1/config` 返回 `version`）。v1.3.0 在不改动路由与字段的前提下新增：授权握手支持并发会话（最多 8 个待绑定请求，密文与 nonce 一一匹配且一次性消费；兼容 OpenSSL 3 的 PKCS#1 隐式拒绝，校验失败返回 `AUTH_MISMATCH` / `BAD_REQUEST` 而非内部错误）、限流响应统一附带 `X-RateLimit-Limit` / `X-RateLimit-Remaining` / `X-RateLimit-Reset`（429 仍带 `Retry-After` 与 `{error, code, retryAfter}`）、`POST /api/discourse/user-api-key/revoke` 经白名单透传供 Web 端断开时撤销（403 / 404 视为已失效）；客户端侧新增内容字号与多图灯箱。向后兼容 v1.2.0 / v1.1.0 客户端；v1.2.0 曾新增静态资源与代理 JSON 的 Brotli / gzip 压缩（`Vary: Accept-Encoding`）、弱 ETag + 304、HEAD、静态 405、CSP 响应头、PWA PNG 图标与移动端交互适配。

**缓存隔离规则**：可缓存集合仅限 `GET /site.json`、`/latest.json`、`/categories.json`、`/c/<slug>/<id>.json`、`/tag/<tag>.json`、`/t/<id>.json`、`/t/<id>/<n>.json`、`/t/<id>/posts.json`；缓存键 = `method + path + query + sha256(key|clientId)[:12]`；未授权请求与已授权请求永不共享缓存；所有写操作、`/session/current.json`、`/notifications`、`/u/*`（含 `bookmarks.json` / `summary.json`）、`/topics/created-by/*` 永不缓存。

## 5. 验收口径（小步快跑，每步可验证）

1. **静态分析**：`flutter analyze` 0 issues；`node --check` 全部通过。
2. **自动化测试**：`flutter test`（含授权往返、后端契约）、`flutter test qa/browsing_acceptance_test.dart`、`node --test web/test/*.test.mjs` 全绿。
3. **构建产物**：`flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true`，`apksigner verify` 通过。
4. **线上运行**：同源静态资源、`/api/v1/config`、`/api/v1/health`、白名单 403、限流头与缓存命中统计均可实测。
5. **合规**：无密码收集、无公开镜像真实帖子、无跨账号数据泄露；非官方声明与站方许可提示保留在设置页。
6. **手机端 Web 适配**：应用壳跟随 `visualViewport`（软键盘 / 地址栏 / 旋转）；返回键按「弹层 → 阅读器 → 退出」顺序回退；搜索框在防抖请求后保持焦点；触控热区 ≥36px、输入框 16px；具体视口与脚本记录见 [浏览体验审计](BROWSING_EXPERIENCE_AUDIT.md)。

## 6. 现状盘点（2026-12-25）

> 口径：**已运行** = 有实际执行记录；**部分** = 主体可用但关键子项缺失；**未验证** = 尚无证据。最近一次 Flutter 门禁记录（2026-12-25，圣诞与五端前端深度融合——iOS 尖括号返回图标去 `cupertino_icons` 依赖、板块导览灯串渐变头与色板、消息动态雪花提示卡与松绿提及色——后复跑）为全工程 `flutter analyze` 0 issues（临时目录 `tool_preview/` 已删除，无遗留警告）、`flutter test` 147/147（`api_test` 23、`auth_test` 2、`backend_client_test` 4、`christmas_test` 14、`composer_test` 1、`desktop_test` 10、`feed_test` 4、`format_test` 5、`forum_html_test` 20、`frontend_design_test` 12、`lightbox_test` 6、`profile_test` 17、`reading_test` 8、`shortcuts_test` 3、`state_test` 12、`widget_test` 6）、`qa/browsing_acceptance_test.dart` 7/7；Web 门禁为 `node --check` 通过、`node --test web/test/*.test.mjs` 10/10（本轮 `web/` 未改动；见 [浏览体验审计](BROWSING_EXPERIENCE_AUDIT.md) 与 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md)）。前端页面完善后重新离线构建 arm64 Release APK 通过（19.9 MB / 20,905,382 字节，SHA-256 `3fa204a984c8fddfc721a3d9570b72f10b18ad7dfb7ba54b8f9f9cc898ccfb10`，`check-apk.py --mode release` 为 `PASS`，debug 签名，未在设备安装）；2026-12-25 页面继续完善与圣诞节日主题重做后重新离线构建 arm64 Release APK 通过（20.1 MB / 21,103,578 字节，SHA-256 `ec5e96e6cb909d9061b27b2c98a2138a11d78ffd3c1bf01c7c444691835a99a9`，`PASS`，仍为 debug 签名，未在设备安装；构建时需不带 `--no-pub` 让 Flutter 工具按 release 模式重新生成插件注册表，避免 `integration_test` 条目混入）。本次最新离线构建 arm64 Release APK 通过（20.1 MiB / 21,103,578 字节，SHA-256 `2c9d795ad6a6ac07129306fd78660f2207e2247df1dbcda7958ac55499fa849c`，`check-apk.py --mode release --engine-abis arm64-v8a` 为 `PASS`，`apksigner` 通过但仍是 `CN=Android Debug` 调试证书，未在设备安装；构建期间不可并发运行 `flutter test`，以免测试上下文覆写 `GeneratedPluginRegistrant.java` 引入 `integration_test`）。另已用 `flutter_tester` 加载真实中文字体（微软雅黑）与 MaterialIcons 输出 20 张多场景截图逐张目检（iOS 返回箭头、深浅色板块灯串、消息动态、「我的」、设置开关与经典主题对照），非真机运行。真实站点联调与 Android 真机验收未执行；灯箱、内容字号、骨架 / 刷新反馈、最近搜索、编辑页工具栏、消息动态、板块导览、内嵌阅读、实时预览与圣诞节日主题仅由 Flutter 组件测试（Web 端内容字号与灯箱另有无头浏览器脚本；圣诞主题另用测试环境渲染截图核对布局与配色，截图中文字为占位方块）验证，未在真机目检；桌面快捷键、上下文栏与悬停样式仅由 Flutter 组件测试验证（桌面平台分支用 `debugDefaultTargetPlatformOverride` 模拟），未在真实 Windows / macOS / Linux 窗口目检；Windows / Linux runner 窗口标题改动仅静态核对，未在桌面宿主编译。

| 编号 | 状态 | 说明与证据 |
| --- | --- | --- |
| FE-01 自适应骨架 | 已运行（真实桌面窗口未目检） | 手机底部导航（发现 / 收藏 / 草稿 / 我的）/ 桌面侧栏（≥800px）+ 宽屏上下文栏（≥1200px，`lib/context_pane.dart`：站点概览 / 分类 / 热门标签 / 最近浏览，与发现页共享筛选，任意主页面点选后切回发现）；应用级键盘快捷键（`lib/shortcuts.dart`：`Ctrl/⌘ + K` 聚焦搜索、`Ctrl/⌘ + 1–4` 切换主页面、`Ctrl/⌘ + R` 刷新发现流、`Esc` 逐级关闭弹层 / 返回，首页搜索框聚焦时先清空搜索词（含防抖取消）、再取消焦点，编辑页未保存时走确认对话框），桌面平台搜索框 `Ctrl K` 键帽与「快捷操作」说明卡（`desktop_test` 10 条、`shortcuts_test` 3 条，桌面平台分支由 `debugDefaultTargetPlatformOverride` 模拟）；Windows / Linux runner 窗口标题与可执行文件信息统一「源流 · Shuiyuan Flow」（静态修改，未在桌面宿主编译）；设置收进「我的 → 应用设置」子页；320 宽 200% 字体与横屏用例通过；2026-12-25 视觉刷新（集中主题 `lib/app_theme.dart`、BrandMark、顶栏状态胶囊、卡片 / 阅读器 / 「我的」/ 应用设置重绘、话题卡片悬停高亮），行为与无障碍用例不回归，真机与真实桌面窗口观感未验证；2026-12-25 圣诞节日主题默认开启（`lib/christmas.dart` 静态装饰 + 节日配色 + `ShuiyuanSeason` 扩展），应用设置「圣诞节日主题」开关关闭后回到经典墨绿主题并持久化 `festive_theme`，全部装饰无循环动画（`christmas_test` 13 条） |
| FE-02 发现流 | 已运行 | 滚动位置保留、长话题横屏验收通过；发现页标签胶囊（「精品」+ `/site.json` `top_tags`）接入 `/tag/<标签>.json` 流，与分类胶囊同排滚动（`reading_test`）；2026-12-25 前端完善：骨架占位卡（`Key('feed-skeleton')`，空列表加载时显示、一次 280ms 淡入）、刷新保留列表并显示顶部 2px 细进度条（`Key('feed-refreshing')`）、卡片相对时间（`feed_test` 4 条、`format_test` 5 条）；Web 端另有下拉刷新与分类胶囊同步 |
| FE-03 搜索 | 已运行 | Flutter 搜索错误隔离与搜索分页用例通过，输入搜索词会清除已选标签；2026-12-25 前端完善：最近搜索（`AppState.recentSearches`，仅本机、按账号作用域 `$_scope-searches`、最多 8 条、去重置前、损坏数据回退为空；搜索框聚焦且无输入时展示胶囊条，点选回填并立即搜索，「清除搜索记录」一键清空；`feed_test`、`state_test`）；Web 端防抖、输入法组合、清空与分类切换已用无头浏览器脚本验证 |
| FE-04 阅读器 | 已运行 | 楼层阅读、分批加载（`post_ids[]` 每批 ≤100）、HTML 阅读；`aside.quote` 残片清理与「查看原楼层」、跳楼对话框（`1–highest_post_number` 校验，缺失楼层按 `/t/<id>/<postNumber>.json` 取回窗口并合并高亮）、站内楼层链接应用内跳楼（`forum_html_test`、`reading_test`）；正文媒体地址经 `rewriteMediaUrls` 改写为同源图片代理，点击以同帖图库打开全屏灯箱（`lib/lightbox.dart`：滑动、上一张 / 下一张循环、双指与双击缩放、页码与说明、失败占位、桌面键盘 `← / →` 循环切换与 `Esc` 关闭；`lightbox_test` 6 条、`reading_test`）；应用设置内容字号三档（1.0 / 1.15 / 1.3，持久化 `content_scale`，即时作用于阅读器；`profile_test`、`reading_test`）；阅读器顶栏底部 3px 阅读进度条（不足一屏不显示，两端吸附 0 / 1）与向下滚过约 480px 出现的「回到顶部」小悬浮按钮（位于「回复」上方，平滑回顶；`reading_test` 7 条覆盖进度更新、回顶与跳楼同步）；2026-12-25 前端完善：顶栏标题滚过 160px 切换为话题标题、话题头部与楼层相对时间、「我」/「楼主」徽标、可点击回复标记（`Tooltip('跳到第 N 楼')`）跳楼（`reading_test` 8 条、`format_test` 5 条）；灯箱在真机上的图片加载与缩放手感未目检 |
| FE-05 本地数据 | 已运行 | 模拟器跨进程持久化检查通过；损坏记录容错；演示 / 真实作用域隔离；浏览历史仅本机、最多 50 条、按账号作用域隔离（`profile_test`）；最近搜索仅本机、最多 8 条、按账号作用域隔离、损坏数据回退为空（`state_test`） |
| FE-06 授权连接 | 部分 | RSA-2048 + nonce + PKCS#1 解密与手动回填有单测；断开时先调用 `/user-api-key/revoke`，失败保留本机凭据供重试（`api_test` / `profile_test`）；浏览器自动回调仍缺（FE-13） |
| FE-07 后端协同 | 已运行 | `BackendClient` 解析 `/api/v1/config` 与统一错误包，有单测 |
| FE-09 站点协议对齐 | 已运行（真实站点未验证） | `/site.json` 缓存、分类 slug 路由、`tags` 对象取 `name`、`posters` 联查楼主、`actions_summary` 点赞、`more_topics_url` 分页、搜索 `blurb` 与分页、`post_ids[]` ≤100、20 次/60 秒额度与 429 退避、密钥撤销；界面回流：标签胶囊走 `/tag/<标签>.json`、引用残片清理与「查看原楼层」、跳楼与站内楼层链接、媒体地址重写（`rewriteMediaUrls` / `resolveMediaUrl` / `extractImageUrls`）；`api_test` 23 条（含 `last_posted_at` / `created_at` 解析与缺失 / 非法值回退 `null`）、`forum_html_test` 20 条、`reading_test` 8 条；详见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md) |
| FE-15 个人中心（我的） | 已运行（真实统计接口未验证） | 「我的」标签页：账号头部、2×2 统计卡、我的话题 / 我的书签 / 我的草稿 / 浏览历史、应用设置（含主题与内容字号）/ 社区连接 / 隐私与开源许可、联网退出；离线演示明确标注虚构数据；`profile_test` 17 条；`/u/<name>/summary.json` 与 `/topics/created-by/<name>.json` 为 Discourse 标准路由，尚未在真实水源验证，不可用时显示占位与重试 |
| FE-16 编辑页辅助 | 已运行 | Markdown 快捷工具栏（`Key('md-toolbar')`：粗体 / 斜体 / 引用 / 行内代码 / 列表 / 链接）按选区包裹或逐行加前缀，无选区时插入占位文字并选中占位内容；正文字数统计（`Key('draft-body-count')`）实时更新；`composer_test` 1 条 |
| FE-17 页面完善（通知 / 导览 / 内嵌阅读 / 实时预览 / 密度） | 已运行（真实通知接口未验证） | 消息动态页（`lib/activity_page.dart`：全部 / 未读 / 提及与回复筛选、本地已读、话题跳转、公告弹窗；`DiscourseRepository.notifications()` 请求只读 `/notifications.json?recent=true`，代理时改写路径与 `X-Shuiyuan-Key` 头；演示仓库 4 条虚构通知）；板块导览（`lib/categories_page.dart`：分类卡片与热门标签联动发现流筛选）；宽屏内嵌阅读（≥1180px 在信息流内打开阅读，关闭按钮 / `Esc` 退出并恢复上下文栏，可切独立页面）；编辑页实时 Markdown 预览（`lib/markdown_preview.dart` 安全子集、转义原始 HTML、危险协议降级；窄屏切换、≥1020px 双栏并排）；发现页紧凑密度（持久化 `compact_feed`）与排序菜单（浏览最多等）；iOS 回弹滚动物理与 Material 尖括号返回图标；`frontend_design_test` 12 条（3 条通知模型 / 接口、2 条预览渲染、7 条组件交互）；通知接口尚未在真实水源验证 |
| FE-18 圣诞节日主题 | 已运行（真机未目检） | `lib/christmas.dart` 静态确定性 `CustomPainter` 装饰（`GarlandLights` 灯串、`SnowfallBackdrop` 飘雪、`ChristmasTree` 圣诞树、`FestiveWreath` 花环、`Snowflake` 雪花）与节日配色（浅色 `#B91C1C` / `#1F6B4A` / `#A86E12` / 背景 `#FBF5EE`；深色 `#FFB4A8` / `#8FD9B0` / `#F4C764` / 背景 `#0B1612`），`buildShuiyuanTheme(brightness, festive: true)` + `ThemeExtension<ShuiyuanSeason>`；`BrandMark` 节日态、发现页横幅 `Key('christmas-hero')`（宽度 ≥310px 且字号 ≤1.15 倍显示圣诞树，窄屏短祝福语，320 宽 / 200% 字号自动收起）、「我的」页节日配色、宽屏「站点概览」渐变与雪花、空状态花环；板块导览节日灯串渐变头（`GarlandLights` 支持自定义灯线/灯泡色板）与红/绿/金/莓果图标色板、消息动态雪花提示卡与松绿提及色；应用设置「圣诞节日主题」开关（`Key('festive-theme-switch')`）持久化 `festive_theme`，关闭后回到经典主题；全部装饰无循环动画、无新依赖；`christmas_test` 14 条（配色单元测试、持久化、宽 / 窄 / 横屏 / 200% 字号、深色、花环空状态、开关往返与重建恢复、板块导览与消息动态节日装饰切换）；界面已用真实中文字形无头渲染截图目检，未在真机 / 真实桌面窗口运行目检 |
| BE-01 静态与 PWA | 已运行（真机未验证） | v1.3.0：br/gzip、弱 ETag 304、HEAD、静态 405、CSP、PNG 图标；无头 Edge 320–430 竖屏与横屏回归通过，另以 CDP 实测内容字号与多图灯箱交互；iOS/Android 真机与 Service Worker 离线未实测 |
| BE-02~04 代理 / 握手 / 图片 | 已运行 | `node --test` 10/10：白名单（含 `/u/<name>/summary.json`、`/topics/created-by/<name>.json`、`/user-api-key/revoke` 撤销透传）、RSA 握手一次性消费与并发会话（`pendingAuths` ≤8）、图片主机与路径限制 |
| BE-05 额度与缓存 | 已运行 | 20 次/60 秒限流、429 带 `Retry-After`、响应附带 `X-RateLimit-Limit/Remaining/Reset`、凭据哈希隔离、陈旧值回退、用户私有接口 `BYPASS` 不缓存；代理 JSON 压缩用例含在 10/10 |
| BE-06 统一契约 | 已运行 | `/api/v1/health` 与 `/api/v1/config` 返回 `version: 1.3.0`，统一错误包 |
| BE-07 可测试与容器化 | 部分 | 服务工厂 + 测试 + `Dockerfile` / `docker-compose.yml` + CI 镜像预检已具备；本机未执行 `docker build` / `docker compose up`（未验证） |

## 7. 下一阶段任务拆解（MVP 之后）

> 原则：P0 不依赖站方许可，先补齐可交付质量；P1 必须先取得站方书面许可与独立授权；P2 只登记评估项，不做承诺。每条任务都带可执行验收，未实际执行前保持「未验证」。

### 7.1 P0 · 发布收尾（不依赖站方许可，建议顺序 FE-08 → FE-10 → BE-08 → FE-11；FE-09 剩余项已完成）

| 编号 | 任务 | 范围与交付 | 验收（可验证） | 依赖 / 合规 |
| --- | --- | --- | --- | --- |
| FE-09 | Flutter 站点适配回流（已完成；真实站点未验证） | 对齐 `web/` 已跑通的水源协议：`/site.json` 分类树 / 标签 / 自定义表情、分类 slug 路由、「精品」中文 tag、`tags` 对象取 `name`、楼主 `posters[].user_id` 联查 `users[]`、`actions_summary` 点赞、`more_topics_url` 分页、`post_ids[]` 单批 ≤100、429 按 `Retry-After` 退避，以及界面回流：标签胶囊走 `/tag/<标签>.json`、`aside.quote` 引用残片清理与「查看原楼层」、跳楼对话框（取回 `/t/<id>/<postNumber>.json` 窗口并合并高亮）、站内楼层链接应用内跳楼（见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md)） | 已达成：`flutter test` 146/146（`api_test` 23 条、`forum_html_test` 20 条、`reading_test` 8 条；图片灯箱与内容字号已回流）；`qa` 7/7 不回归；全部本地 Mock | 不联调真实站点 |
| FE-08 | 真机验收与 Profile 采样 | ARM64 真机安装 Release APK，走查发现 / 搜索 / 阅读 / 收藏 / 草稿 / 主题 / 旋转；用 `scripts/run-physical-profile.ps1` 按 500 话题 + 40 楼合成数据重复 3 轮 Profile | `artifacts/physical-profile/` 产出 `metrics.json` + `timeline.json`，记录机型、刷新率、温度、电量；`scripts/verify-android.ps1` 输出 `Status: ok`，日志无 `FATAL EXCEPTION` / `RenderFlex overflowed`；跨进程持久化检查通过 | 需一台安卓真机（脚本拒绝模拟器与已装主应用的设备）；合成数据结论不代表真实社区网络与图片 |
| FE-10 | 正式签名与分发准备 | release keystore + `signingConfigs.release`（keystore 与口令不入库，走本地 `key.properties` 或 CI secrets）；演示包与联调包分开命名；核对应用内隐私说明与开源许可页 | `apksigner verify --print-certs` 显示非 debug 证书；`python scripts/check-apk.py --mode release --engine-abis arm64-v8a` 通过；同签名覆盖升级验证；Release 说明含非官方声明、签名性质、架构、最低 API 与未验证项 | 签名资产由维护者本地保管，丢失后无法覆盖升级；同步更新 [发版流程](release.md) |
| BE-08 | 容器部署与运维说明 | 用 `web/Dockerfile` + `web/docker-compose.yml` 起单端口 4173；补充 HTTPS 反代（Caddy / Nginx）示例、`/api/v1/health` 健康检查、压缩与 CSP 在反代后的透传注意点；说明访问日志不落凭据与正文 | `docker compose up --build` 后 `/api/v1/health` 返回 `version: 1.3.0`、`/app.js` 带 `Content-Encoding: br`、POST 静态 405；`node --test` 10/10；文档含回滚步骤 | 公开仓库与镜像是纯演示配置，不含任何密钥或真实帖子；无分析上报 |
| FE-11 | Apple 与桌面宿主验证 | macOS 宿主执行 `flutter build ios --release --no-codesign`、`flutter build macos --release` 与桌面集成测试；Windows / Linux 已有记录只做回归；并在真实桌面窗口目检宽屏上下文栏、悬停与快捷键（2026-12-25 仅由组件测试验证；同日起 Windows / Linux runner 窗口标题已静态修改，合入后需一并回归） | 对应宿主原始日志与截图；通过项更新 [原生桌面验证](NATIVE_VALIDATION.md)，未通过项如实记为未验证 | 需 macOS 宿主；无 Apple 开发者账号时只做无签名构建 |

### 7.2 P1 · 取得书面许可后（真实社区接入）

| 编号 | 任务 | 范围与交付 | 验收（可验证） | 依赖 / 合规 |
| --- | --- | --- | --- | --- |
| FE-12 | 真实社区只读联调 | 按 [Android 真实社区联调准备](ANDROID_LIVE_INTEGRATION.md) 执行：隔离构建 `--dart-define=COMMUNITY_ACCESS_ENABLED=true`，用测试账号验证 `/session/current.json`、分类、最新列表、搜索、话题与分页楼层；覆盖 401 / 403 / 429 / 断网恢复；验证演示与真实作用域隔离 | 联调记录表（设备、构建号、接口、状态码、结果），不含响应正文与凭据；四类异常逐项通过；撤销密钥后本机凭据清除 | 需站方书面许可与测试账号 / 指定测试区；未经授权不执行写操作 |
| FE-13 | 浏览器授权回调 | 系统浏览器（Custom Tabs）完成 `/user-api-key/new` 授权，经回调（App Link / 自定义 scheme / 回环地址）回传密文，本地 PKCS#1 解密并校验 nonce，替代码复制粘贴；保留手动回填回退 | 单测：nonce 不匹配、过期、重复使用均拒绝；真机：授权 → 绑定 → `/session/current.json` 成功；回退手动粘贴仍可用 | 回调地址需站方确认；私钥仅驻内存；不收集 jAccount 密码 |
| FE-14 | 写操作专项联调（独立授权） | 仅在站方指定测试话题验证回复、点赞、发帖；记录取消点赞受站点 403 限制时的提示与降级 | 指定测试区操作记录与清理结果；非测试区零写入；失败有中文提示且不丢草稿 | 需独立明确授权与指定测试区域 |
| BE-10 | Web 端真实账号联调 | 用测试账号通过本机 `web/` 走通授权绑定、只读浏览与图片代理；复核 20 次/60 秒限流、429 退避、凭据隔离缓存与私有接口不缓存 | 脱敏服务端记录显示缓存命中 / 未命中且无私有路径缓存；`node --test` 10/10 不回归；联调记录附状态码 | 同 FE-12；不记录真实帖子内容 |
| BE-09 | 断开连接时撤销密钥 | Flutter 端与 Web 端均已实现：`AppState.disconnect()` 和 Web「断开连接」先调用 `/user-api-key/revoke`（Web 经同源代理 `/api/discourse/user-api-key/revoke` 透传），403/404 视为已失效，其他失败保留本机凭据并提示重试（`api_test` / `profile_test` 与 `web/test/server.test.mjs` 撤销透传用例覆盖）。剩余：在真实水源上复核 `/user-api-key/revoke` 的可用性与错误形态 | 本地 Mock 测试：撤销成功、403/404、失败保留三条路径在 Flutter 与 Web 均有覆盖；真实站点验证归入 P1 联调 | 依赖站方接口确认；撤销失败不得显示为成功 |

### 7.3 P2 · 许可后按需评估（不承诺排期）

- 图片上传、通知与未读、投票、徽章、私信、实时推送：每项在许可后单独评估范围、额度消耗与合规边界，再决定是否立项。
- 不做：缓存真实帖子到公开数据库、遥测 / 分析上报、公开镜像；`web/` 保持零第三方依赖；Flutter 不引入 Riverpod / Bloc / Dio 等新框架。

### 7.4 每步可验证的执行约定

- 每个任务完成时同步更新本文件第 6 节、[CHANGELOG.md](../CHANGELOG.md) 与对应验证记录，写明「实际运行 / 静态检查 / 未验证」三类证据。
- Flutter 门禁：`flutter analyze`、`flutter test`、`flutter test qa/browsing_acceptance_test.dart`；Web 门禁：`cd web && node --check server.mjs app.js api.js sw.js && node --test test/*.test.mjs`。
- 真实社区相关任务在许可与授权落地前只允许本地 Mock 与虚构数据；任何写操作需独立授权并在指定测试区域执行。
