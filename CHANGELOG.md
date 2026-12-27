# Changelog

源流 · Shuiyuan Flow 的版本变更记录。格式遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，提交信息遵循 Conventional Commits，可由 `git cliff` 按 `cliff.toml` 生成（见 [发版流程](docs/release.md)）。

版本号取自 `pubspec.yaml`（`0.3.5-preview.8+15`），Git tag 使用 `vX.Y.Z`。

## 0.3.5-preview.8 — 2026-12-27

- 支持服务器分段返回安装包，逐段续传直到完成。
- 校验续传起点和总长度，异常响应保留已有进度。
- 从 preview.7 升级可测试重连倒计时、立即重连和暂停续传。分段处理改进将在安装本版后生效。

## 0.3.5-preview.7 — 2026-12-27

- 下载中断时按 1、2、4、8 秒间隔重试，支持倒计时期间立即重连或暂停。
- 服务器忽略续传请求时核对已有文件前缀，连接再次中断也保留原断点。
- 从 preview.6 更新时仍由旧版执行两次自动重试。四次重试和倒计时在安装 preview.7 后的下一次更新生效。

## 0.3.5-preview.6 — 2026-12-27

- 更新下载遇到短暂断网、超时、提前结束或部分服务端错误时，最多自动重连两次，从本地文件末尾继续。
- 等待重连时可暂停。已完整下载的临时文件可直接校验并安装。
- 从 preview.5 升级请打开「我的 → 应用更新」，按系统提示确认安装。新重连逻辑从安装本版后的下一次更新生效。

## 0.3.5-preview.5 — 2026-12-27

- 检查更新优先读取源流官网，失败后尝试仓库静态清单和 GitHub API。限流期间暂停重复 API 请求，离线时明确标记上次结果。
- 暂停下载后按已写入字节恢复。遇到网页响应或长度异常时保留原有断点。
- 旧版若检查受限，请下载下方同签名 APK 覆盖安装，无需卸载 preview.4。安装后打开「我的 → 应用更新」查看版本来源。

## 0.3.5-preview.4

- 暂停或异常后按磁盘进度恢复，新增续传状态和清除断点。
- 搜索框、跳楼弹窗支持粘贴站内话题链接。

## 0.3.5-preview.3

- 应用更新新增暂停、进度百分比与断点续传，改进网络和存储错误提示。
- 同帖跳转可返回来源楼层，支持分类最新列表、用户话题及连字符楼层锚点。

## 0.3.5-preview.2

- Android 新增应用内检查更新、下载、校验与系统安装入口。
- 支持跨帖、引用、分类、标签链接应用内直达。

## [Unreleased]

## [0.3.5-preview.1] - 2026-12-26

- 话题阅读支持记录楼层，在「跳楼」中继续阅读或直达首楼、末楼。修正补载后的楼层顺序。
- 收藏、浏览历史和草稿支持本机多关键词查找。收藏和浏览历史可切换排序。
- 消息页显示未读数量，支持本机全部已读和跨重启保留。
- Android 灯箱支持保存和分享图片。应用设置可导出收藏和草稿，JSON 含明文草稿，不含登录凭据。
- 本地静态分析、167 项 Flutter 测试、7 项浏览验收和 13 项 Web 测试通过。尚未完成安卓真机和真实站点验证。

## [0.3.4] - 2026-12-26

- 发现页和 Web 新增「最新发布」，从服务端按创建时间分页。全站、分类和标签的分页状态独立，关键词搜索沿用搜索结果排序。
- Flutter 列表支持末尾回到顶部、加载失败重试和话题去重。Web 修正分页重复请求和切换列表后旧响应覆盖新结果的问题。
- Flutter 图片加载按来源限制凭据，跨域跳转移除凭据，区分未登录、无权限、空响应与解码失败，清除损坏数据以便重试。
- 本地验证通过 Flutter 静态分析、163 项测试、7 项浏览验收与 13 项 Web 测试。真实站点和安卓真机尚未验证。
- 自动发版保留已经发布的同名 APK，避免官网校验值与下载内容不一致。


### 🌟 新功能

- 官网（`website/`）：参考 LinDo 官网设计体系重做首页——瓷白 / 曜暗配色与暖琥珀强调色、斜置视觉幕墙 Hero（倾斜滚动的界面截图与源流 UI 微卡）、磨砂微颗粒功能矩阵、全端体验指标栏、平台下载矩阵（Android APK / Web PWA / Windows / Linux / iOS·macOS / 源码）、隐私说明、截图画廊、常见问题与截图灯箱；支持浅深色切换、预览主题切换（浅色 / 深色截图对照）、移动端折叠菜单与无横向溢出的响应式布局。

## [0.3.3] - 2026-12-26

### 🐛 修复

- **直连模式下站内图片仍打不开（v0.3.2 的回归）**：`CommunityImageLoader` 请求 `shuiyuan.sjtu.edu.cn` 时发送了 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`，这是本仓库同源代理的自定义头；直连水源时 Discourse 只认 `User-Api-Key` / `User-Api-Client-Id`，请求等同匿名，受保护的 `/uploads/` 图片返回 404（客户端显示「图片不存在或已被删除」）。现在按请求目标自动选择头：直连用 `User-Api-*`，经 `/api/media` 代理用 `X-Shuiyuan-*`。
- **经代理加载图片漏发凭据**：`_fetch` 用 `isCommunityMediaUrl(url)` 判断是否带凭据头，代理地址（`http://<host>:<port>/api/media?url=...`）不匹配水源域名，凭据头从未发出；现在同时识别代理地址（`MediaAuth.isProxyUrl`，含局域网 IP 变化后的 `/api/media?url=` 形式）。
- 版本号升级为 `0.3.3`（应用内关于页、开源许可页、`User-Agent`）。新增测试覆盖直连 `User-Api-*`、代理 `X-Shuiyuan-*`、代理地址漏发回归与 `isProxyUrl` 边界。

## [0.3.2] - 2026-12-26

### 🐛 修复

- Android 端看不到他人帖子中的图片：水源社区 `/uploads/` 等站内图片需要登录后访问，而正文图片走 `Image.network` 时不携带 `User-Api-Key`，被站点登录墙拦下后显示空白或失败占位。新增 `lib/media_image.dart`：站内图片（`uploads` / `images` / `user_avatar` / `assets`）改走带 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`（直连时为 `User-Api-Key` / `User-Api-Client-Id`）的 `CommunityImageLoader`，并提供 48 MB / 80 条 LRU 内存缓存与同 URL 并发合并；正文 `HtmlWidget` 通过 `CommunityWidgetFactory` 接管图片生成，灯箱、头像与编辑器预览同步复用。
- 图片加载失败不再只显示「图片加载失败」：区分「需要登录后查看，请重新授权」「图片不存在或已被删除」「服务暂时不可用」等提示；正文内联占位展示原因，灯箱新增「重试」按钮（重试通过新的缓存键绕过 Flutter 失败缓存，重新发起请求）。
- 图片代理（`web/server.mjs`）：`/api/media` 缓存改为按「URL + 凭据身份」隔离，响应加 `Vary: X-Shuiyuan-Key, X-Shuiyuan-Client-Id` 与 `Cache-Control: private`，避免需登录图片被其它账号命中；区分 401（未登录）/ 403（无权）/ 404 / 429 / 非图片资源 / 空响应等错误并给出中文提示。
- 版本号统一升级为 `0.3.2`（应用内关于页、开源许可页 `applicationVersion`、网络请求 `User-Agent`）。

### ✅ 测试与工程化

- 新增 `test/media_image_test.dart` 9 条（凭据头携带、匿名不带头、401/403 文案、404 与非图片拒绝、同 URL 同凭据缓存命中与换账号重新请求、代理错误包透出、Provider 选择、失败重试渲染）；`test/lightbox_test.dart` 补充重试按钮断言；`web/test/server.test.mjs` 新增 2 条（图片缓存按凭据隔离、401/403/403 白名单错误）。
- 全量 `flutter analyze` 0 issues、`flutter test` 156/156、`flutter test qa/browsing_acceptance_test.dart` 7/7、`node --test web/test/*.test.mjs` 12/12；离线构建 arm64 Release APK（`COMMUNITY_ACCESS_ENABLED=true`）并通过 `check-apk.py --mode release --engine-abis arm64-v8a` 校验。

## [0.3.1] - 2026-12-25

### 🐛 修复

- 应用内「关于」页版本文案、开源许可页 `applicationVersion` 与网络请求 `User-Agent` 由 `0.2.0` 统一为 `0.3.1`，与 `pubspec.yaml` 版本一致。

### ✅ 测试与工程化

- 复跑全工程 `flutter analyze` 0 issues、`flutter test` 全量与 QA 验收通过；重发 `v0.3.1` Release（Android arm64，debug 签名侧载）。
## [0.3.0] - 2026-12-25

### 🌟 新功能

- Flutter：圣诞节日主题与五端前端深度融合——`lib/categories_page.dart` 在节日态将「按兴趣浏览板块」标题区改为红金/酒红渐变圆角卡并叠加灯串（`GarlandLights` 新增可选 `wireColor` / `bulbColors` 参数，浅色卡片用松绿细线与绯红/暖金/松绿/冬青灯泡色板，默认参数保持首页横幅原样），分类图标色板在节日态协调为绯红/松绿/暖金/莓果红，经典态仍用 `categoryAccent`；`lib/activity_page.dart` 顶部说明在节日态改为带雪花装饰的浅主色提示卡，「提到了你」图标色在节日态改用松绿 `scheme.secondary`（经典态保持原色）。
- Flutter：iOS 返回箭头去字体包依赖——`lib/platform_ui.dart` 的 `adaptiveBackIcon()` 与 `ThreadPage` 内嵌/非内嵌返回按钮改用 Material 内置 `Icons.arrow_back_ios_new_rounded`，不再引用项目未声明字体包的 `CupertinoIcons.back`（避免 iOS 真机显示缺字方块）；`CupertinoPageTransitionsBuilder` 以 `show` 精确导入保留 iOS/macOS 边缘滑动返回过渡。
- Flutter：圣诞节日主题（新文件 `lib/christmas.dart`）——`buildShuiyuanTheme(brightness, festive: true)` 提供节日配色（酒红主色 + 松绿辅色 + 暖金点缀：浅色 `#B91C1C` / `#1F6B4A` / `#A86E12`、暖米背景 `#FBF5EE`；深色 `#FFB4A8` / `#8FD9B0` / `#F4C764`、墨绿背景 `#0B1612`），并通过 `ThemeExtension<ShuiyuanSeason>` 暴露节日状态与 `isFestiveTheme(context)`；`AppState.festiveTheme` 默认开启，`setFestiveTheme` 写入本机偏好 `festive_theme`，应用设置新增「圣诞节日主题」开关（`Key('festive-theme-switch')`），关闭后回到源流经典墨绿主题（`test/christmas_test.dart` 覆盖浅色 / 深色配色、默认值、持久化与重建恢复）。
- Flutter：节日视觉装饰（全部为静态确定性原生绘制 `CustomPainter`，不引入循环动画与第三方依赖）——`BrandMark` 节日态改为红底金边圣诞树；发现页横幅（`Key('christmas-hero')`）带松枝灯串 `GarlandLights`、飘雪 `SnowfallBackdrop` 与右侧圣诞树 `ChristmasTree`（按横幅宽度自适应：宽度 ≥310px 且字号不超过 1.15 倍时显示，320 宽或大字号自动收起；窄屏显示短祝福语「圣诞快乐」，宽屏显示「MERRY CHRISTMAS · 圣诞快乐」）；空状态改为花环 `FestiveWreath`；宽屏上下文栏「站点概览」卡片节日渐变、松树图标与雪花 `Snowflake`；「我的」页头部渐变、头像环与统计 / 快捷入口 / 列表行配色同步节日色。
- Flutter：消息动态（通知）页与板块导览——新增 `lib/activity_page.dart`（全部 / 未读 / 提及与回复筛选、本地已读标记、点击互动条目跳转话题与楼层、无话题公告以弹窗展示）与 `lib/categories_page.dart`（分类卡片与热门标签联动发现流筛选）；`ForumNotification` 模型与 `DiscourseRepository.notifications()`（只读端点 `/notifications.json?recent=true`，兼容 Map 与 JSON 字符串负载、清洗摘要 HTML，经代理时改写路径并改用 `X-Shuiyuan-Key` 头）；演示仓库提供 4 条虚构通知（3 条带话题跳转、1 条纯公告）。
- Flutter：宽屏内嵌阅读、实时 Markdown 预览与紧凑信息流——宽屏点击话题在信息流内嵌打开阅读（`lib/platform_ui.dart` 断点 `splitReader 1180`，可用关闭按钮 / `Esc` 退出并恢复上下文栏，可切独立页面）；编辑页新增实时预览（`lib/markdown_preview.dart` 安全子集渲染标题 / 引用 / 列表 / 粗体 / 行内代码与代码块，转义原始 HTML，危险协议链接降级为纯文本；窄屏在「编辑正文 / 预览」间切换，桌面 ≥1020px 双栏并排）；发现页支持紧凑密度（持久化 `compact_feed`）与排序菜单（默认 / 浏览最多等）；iOS 平台下使用回弹滚动物理与尖括号返回图标 `Icons.arrow_back_ios_new_rounded`（Material 内置字形，不依赖 `cupertino_icons` 字体包，仍保留底部导航）。
- Flutter：发现流加载与刷新反馈——首次加载且列表为空时显示骨架占位卡（`Key('feed-skeleton')`，4 张浅色占位卡，一次 280ms 淡入，不使用循环动画）；刷新时保留已有列表并在列表顶部显示 2px 细进度条（`Key('feed-refreshing')`），不再整页清空；话题卡片统计区新增相对时间（优先 `last_posted_at`，缺失时退回 `created_at`）。
- Flutter：最近搜索——`AppState.recentSearches` 最多保留 8 条，按账号作用域保存在本机偏好（`<scope>-searches`），忽略空白、去重置前、损坏数据回退为空列表不阻塞启动；首页搜索框聚焦且尚无输入时，在列表上方显示「最近搜索」单行胶囊条（`Key('recent-searches')`），点选胶囊回填搜索词并立即搜索，支持「清除搜索记录」一键清空；有搜索词、已选分类 / 标签或离开发现页时自动收起。
- Flutter：阅读器顶栏标题随滚动切换与楼层信息——页面顶部显示「话题详情」，向下滚过 160px 后以 180ms 淡入淡出切换为话题标题；话题头部新增相对时间；楼层头部展示发布时间、「我」徽标（当前用户楼层）与「楼主」徽标；回复标记改为可点击胶囊按钮（`Tooltip('跳到第 N 楼')`），点击直接跳楼并高亮目标楼层。
- Flutter：编辑页 Markdown 快捷工具栏与字数统计——粗体、斜体、引用、行内代码、列表、链接六个按钮（`Key('md-toolbar')`），按当前选区包裹或为选中行逐行加前缀；无选区时插入占位文字并选中占位内容便于直接改写；右下角实时显示正文字符数（`Key('draft-body-count')`）。
- Flutter：时间字段与相对时间格式化（新文件 `lib/format.dart`）——`Topic` 新增 `lastPostedAt` / `createdAt`、`ForumPost` 新增 `createdAt`（缺失或非法值解析为 `null`，序列化写 UTC ISO 字符串）；`formatRelativeTime` 输出 刚刚 / N 分钟前 / N 小时前 / N 天前 / M月D日 / YYYY年M月D日，统一转换本地时区；演示数据的 6 个话题与 3 个楼层带相对时间，演示帖子第 3 楼模拟回复第 2 楼。
- Flutter：桌面体验对齐——宽屏（≥1200px）右侧上下文栏（新文件 `lib/context_pane.dart`）：站点概览（离线 / 已连接、直连或同源代理主机、浏览记录仅保存在本机）、分类与「不限分类」、热门标签（含「精品」）、最近浏览（最多 3 条 + 查看全部）与合规小字；与发现页共享筛选状态，在任意主页面点选分类 / 标签 / 历史后自动切回发现页；<1200px 不显示，侧栏与底部导航不变。
- Flutter：应用级键盘快捷键（新文件 `lib/shortcuts.dart`）——`Ctrl/⌘ + K` 聚焦搜索（非发现页先切回）、`Ctrl/⌘ + 1–4` 切换 发现 / 收藏 / 草稿 / 我的、`Ctrl/⌘ + R` 刷新发现流、`Esc` 逐级关闭弹层或返回上一页；已在首页且搜索框聚焦时 `Esc` 先清空搜索词（含防抖未触发时）并恢复完整列表，再按一次让搜索框失焦；二级页面与弹层打开时首页快捷键让位；组合键同时兼容 Ctrl 与 Meta、主键盘与小键盘；编辑页未保存时 `Esc` 走「保留这次编辑？」确认；`Esc` 绑定挂在 Navigator 之上，输入框聚焦时也先于框架默认行为生效；阅读器灯箱支持 `← / →` 首尾循环切换图片与 `Esc` 关闭。
- Flutter：阅读器阅读进度与「回到顶部」——顶栏底部新增 3px 细进度条（`Key('thread-progress')`，内容不足一屏时不显示，滚动位置贴近两端吸附为 0 / 1），向下滚过约 480px 后「回复」上方出现「回到顶部」小悬浮按钮（320ms 平滑回顶、按钮自动隐藏）；只用 `ValueNotifier` 驱动进度条与按钮局部刷新，不整页重建，进度随正文字号切换、加载更多与跳楼定位同步。
- Flutter：桌面平台提示——搜索框空态显示 `Ctrl K` 键帽，「我的 → 应用设置」新增「快捷操作」说明卡（`KeyHint`；macOS 显示 ⌘），移动端不显示；二级页面路由统一为 `appRoute`（`barrierDismissible: true`，仅用于 Esc 返回语义，页面仍不透明）。
- Flutter：Windows / Linux 桌面窗口标题与可执行文件信息统一为「源流 · Shuiyuan Flow」——`windows/runner/main.cpp` 用通用字符名（`\u` 转义，runner 未启用 `/utf-8`）、`windows/runner/Runner.rc` 的 `FileDescription` / `ProductName`、`linux/runner/my_application.cc` 的标题栏与窗口标题；二进制名与默认 1280×720 窗口尺寸不变（仅静态修改，未在桌面宿主编译验证）。
- 同源代理 v1.3.0（`web/server.mjs`）：授权握手支持并发会话（`pendingAuths` 最多保留 8 个待绑定请求，按 TTL 清理；密文与 nonce 匹配的一次性绑定，校验失败不再盲目抛错并兼容 OpenSSL 3 的 PKCS#1 隐式拒绝行为）；限流响应统一附带 `X-RateLimit-Limit` / `X-RateLimit-Remaining` / `X-RateLimit-Reset`，429 仍带 `Retry-After`。
- Flutter：阅读器全屏图片灯箱（新文件 `lib/lightbox.dart`）——点击正文图片以同帖图库打开，`PageView` 左右滑动，上一张 / 下一张按钮首尾循环，双指与双击缩放（`InteractiveViewer`，放大后可拖动、双击还原），顶部页码 `当前 / 总数` 与图片说明，加载中进度与「图片加载失败」占位；emoji / 头像 / 站点图标不进入图库。
- Flutter：媒体地址重写（`lib/forum_html.dart` 新增 `rewriteMediaUrls` / `resolveMediaUrl` / `extractImageUrls`）——`img` / `video` / `audio` / `source` 的 `src` 与 `poster` 相对地址按站点源解析，配置同源代理时站内 `/uploads|images|user_avatar|assets/` 静态资源改写为 `<代理>/api/media?url=…`，仅保留 `http` / `https` 与 `data:image/`，其余不安全协议直接移除。
- Flutter：设置页新增「内容字号」——标准 / 大 / 特大（1.0 / 1.15 / 1.3）三档 ChoiceChip，持久化到本机偏好 `content_scale`，只作用阅读器帖子正文（`HtmlWidget` 基准字号 15.5 × 档位），切换后已打开的阅读器即时生效，非法值忽略。
- Flutter：「我的」个人中心页取代原「设置」标签——账号头部（头像 / 昵称 / 等级徽标 / `@username`）、2×2 统计卡（离线为虚构演示数据并标注；联网读取 `/u/<username>/summary.json`，不可用时显示占位与重试）、快捷入口（我的话题 / 我的书签 / 我的草稿 / 浏览历史）、应用设置 / 社区连接 / 隐私与开源许可子页；联网时提供红色「退出当前账号」。
- Flutter：退出账号先 `POST /user-api-key/revoke` 撤销密钥（403 / 404 视为已失效），失败保留本机凭据并提示重试；成功后才清除系统安全存储与登录状态。
- Flutter：数据层按 [Dela 协议对齐](docs/DELA_PROTOCOL_ALIGNMENT.md) 修正——`/site.json` 分类树 / 标签 / 自定义表情与 10 分钟缓存、分类 slug 路由、`tags` 对象取 `name`、`posters[].user_id` 联查楼主、`actions_summary` 点赞、`more_topics_url` 分页、搜索 `blurb` 与分页、`post_ids[]` 重复键单批 ≤100、20 次/60 秒本地额度与 429 按 `Retry-After` 暂停。
- Flutter：发现页新增标签胶囊并接入真实 tag 流——「精品」与 `/site.json` 的 `top_tags` 走 `/tag/<标签>.json`，选择标签时清空分类与搜索词，分页游标按「分类 + 查询词 + 标签」隔离。
- Flutter：阅读器支持引用残片清理（`lib/forum_html.dart`：移除 `.quote-controls`、截断被转义的 HTML 残片并附「查看原楼层」链接）、跳楼对话框（校验 `1–highest_post_number`，缺失楼层按 `/t/<id>/<postNumber>.json` 取回目标窗口并合并高亮定位），站内楼层链接改为应用内跳楼。
- Flutter：浏览历史仅保存在本机、按账号作用域隔离、最多 50 条，可从「我的 → 浏览历史」重新打开或清空；「我的话题」联网读取 `/topics/created-by/<username>.json`（离线展示虚构演示话题）。
- `web/`：Web 客户端 v1.2.0 手机端适配（已并入 v1.3.0）——应用壳跟随 `visualViewport`（软键盘 / 地址栏 / 横竖屏），返回键按「弹层 → 阅读器 → 退出」回退，搜索只刷新列表区以保持输入焦点并跳过输入法组合期，新增下拉刷新指示、横屏紧凑顶栏，触控热区 ≥36px、输入框统一 16px，PNG PWA 图标（192 / 512 / maskable / apple-touch）与旧浏览器回退。
- `web/`：同源代理新增静态资源与可压缩 JSON 的 Brotli / gzip、弱 ETag + 304、HEAD、静态 405、CSP 响应头与静态变体缓存；移除首页第三方统计脚本；白名单新增 `/u/<name>/summary.json` 与 `/topics/created-by/<name>.json`（私有接口，永不缓存）。
- `web/`：Web 客户端 v1.3.0——设置页新增「内容字号」分段控件（标准 / 大 / 特大，写入 CSS 变量 `--content-scale` 作用于 `.cooked` 正文，持久化在本地存储）；阅读器同帖多图灯箱改为图库模式（上一张 / 下一张首尾循环、页码 `当前 / 总数`、切换时同步图片说明）；「断开连接」改为先经同源代理调用 `POST /api/discourse/user-api-key/revoke` 撤销密钥（403 / 404 视为已失效），失败时保留本机凭据并提示稍后重试，成功后才清除本地凭据并回到离线演示；Service Worker 缓存版本升至 v3。

### 🎨 界面

- Flutter：圣诞风格界面重做（`lib/christmas.dart`、`lib/app_theme.dart`、`lib/main.dart`、`lib/context_pane.dart`）——节日配色经 `ColorScheme` 作用到发现 / 收藏 / 草稿 / 我的 / 应用设置 / 板块导览 / 消息动态 / 阅读 / 编辑等全部页面（分类胶囊、头像取色、卡片描边、顶部状态胶囊与底部导航选中态随节日色联动）；发现页节日横幅（松枝灯串、飘雪、圣诞树、礼赞胶囊）；「我的」页暖粉渐变头部、金红头像环与红 / 松绿 / 暖金统计色块；宽屏上下文栏「站点概览」卡片与空状态花环；全部文案、Key / Tooltip 与经典主题路径保持不变，默认开启，可在应用设置一键切回经典主题。
- Flutter：整体视觉刷新，主题集中到新文件 `lib/app_theme.dart`（暖纸浅色 / 墨绿深色背景、深青主色 + 琥珀强调色、描边无阴影大圆角卡片、统一的按钮 / 输入框 / 标签胶囊 / 导航样式与自绘 `BrandMark` 品牌标记）——重绘品牌顶栏与状态胶囊、渐变水纹演示横幅、发现页话题卡片（头像取色首字、分类 / 置顶 / 已关闭标识、统计与标签胶囊、指针悬停描边与浅色高亮）、阅读器（话题头部、楼层层级、楼主 / 回复标识、楼层号胶囊、目标楼层高亮描边）、发布页提示横幅、应用设置分组（外观卡片新增「内容字号」三档选择）与「我的」页（渐变头部、2×2 统计块、快捷入口与列表行）、空状态；全部交互、文案、Key / Tooltip 与无障碍约束（320 宽度、200% 字体、横屏）保持不变，未改动数据层与依赖；`web/` 的视觉调整见上方 v1.3.0 功能项。
- Flutter：发现流骨架占位卡与刷新细进度条、最近搜索胶囊条、话题卡片统计区时间、阅读页「我」/「楼主」徽标与回复胶囊、编辑页 Markdown 工具栏与字数统计的配套样式，沿用 `lib/app_theme.dart` 的描边圆角卡片与主题色；不改变既有页面结构与交互路径。

### ✅ 测试与工程化

- `flutter analyze` 对 `lib/`、`test/`、`qa/` 为 0 issues（`tool_preview/preview_capture_test.dart:38` 另有 1 条 `invalid_use_of_visible_for_testing_member` 警告，属预览截图辅助脚本，不参与 `flutter test` 与构建）；`flutter test` 146/146（`api_test` 23、`auth_test` 2、`backend_client_test` 4、`christmas_test` 13、`composer_test` 1、`desktop_test` 10、`feed_test` 4、`format_test` 5、`forum_html_test` 20、`frontend_design_test` 12、`lightbox_test` 6、`profile_test` 17、`reading_test` 8、`shortcuts_test` 3、`state_test` 12、`widget_test` 6；覆盖时间字段解析与相对时间格式化、发现流骨架占位 / 刷新细进度条 / 卡片时间、最近搜索记录与作用域隔离、阅读器顶栏标题切换 / 楼层时间 / 「我」徽标 / 回复标记跳楼、编辑页 Markdown 工具栏与字数统计、圣诞节日主题配色 / 装饰 / 开关持久化与重建恢复、消息动态通知模型 / 只读接口 / 未读筛选与跳转、板块导览标签联动、宽屏内嵌阅读关闭与 Esc 恢复、实时 Markdown 预览安全子集、紧凑信息流密度与排序、iOS 平台导航与返回图标、Dela 对齐字段、标签流、引用截断与跳楼、媒体地址重写、灯箱滑动 / 循环 / 缩放 / 失败占位 / 键盘方向键与 Esc、内容字号持久化与即时生效、阅读进度条与「回到顶部」（含跳楼同步）、「我的」页、宽屏上下文栏显示阈值与筛选联动、快捷键绑定表与平台文案、Ctrl/⌘+K/1–4/R 与 Esc 逐级返回（含编辑页未保存确认与弹层关闭）、首页搜索框 Esc 先清空搜索词再失焦与防抖取消、桌面 `Ctrl K` 键帽与「快捷操作」卡、移动端不显示桌面提示）；`flutter test qa/browsing_acceptance_test.dart` 7/7；`integration_test/app_test.dart` 同步「我的 → 应用设置」路径（未在真机实跑）。本地构建 arm64 Release APK 成功，`check-apk.py --mode release` 为 `PASS`，`apksigner verify` 通过（debug 签名，正式签名待 FE-10；未在设备安装）。界面视觉刷新、前后端完善与桌面体验对齐后（2026-12-25）复跑同一组 Flutter 门禁全部通过并重新离线构建 arm64 Release APK（19.9 MB / 20,839,162 字节，SHA-256 `fb663879079a93e2a2af8513e1dc76efe21dc6bea97ea7e30a3e812b8b8c770e`，`PASS`，仍为 debug 证书 `CN=Android Debug`，未在设备安装）；前端页面完善（发现流骨架与刷新反馈、最近搜索、阅读器标题切换与楼层时间 / 徽标 / 回复标记、编辑页 Markdown 工具栏与字数统计）后（2026-12-25）复跑同一组 Flutter 门禁全部通过并再次离线构建 arm64 Release APK（19.9 MB / 20,905,382 字节，SHA-256 `3fa204a984c8fddfc721a3d9570b72f10b18ad7dfb7ba54b8f9f9cc898ccfb10`，`PASS`，仍为 debug 证书 `CN=Android Debug`，未在设备安装）；另用临时渲染截图核对主页面浅色 / 深色与桌面布局（截图与临时用例已删除，未做真机目检）。圣诞节日主题重做与页面完善后（2026-12-25）复跑同一组 Flutter 门禁全部通过（`flutter test` 146/146），并离线重新构建 arm64 Release APK（20.1 MB / 21,103,578 字节，SHA-256 `ec5e96e6cb909d9061b27b2c98a2138a11d78ffd3c1bf01c7c444691835a99a9`，`PASS`，仍为 debug 证书 `CN=Android Debug`，未在设备安装）；以测试环境渲染截图核对浅 / 深色首页、横屏、桌面、「我的」、应用设置与空状态花环的布局与配色（临时截图未入库，截图中文字为占位方块，仅核对布局与装饰）。首次以 `--no-pub` 构建与第二次构建分别因 `GeneratedPluginRegistrant.java` 保留 / 被并发写入 `integration_test`（dev 依赖）条目而失败，待并发测试结束后不带 `--no-pub` 由 Flutter 工具按 release 模式重新生成注册表后构建通过。桌面快捷键、上下文栏与悬停样式仅由 Flutter 组件测试验证（桌面平台分支用 `debugDefaultTargetPlatformOverride` 模拟），未在真实 Windows / macOS / Linux 窗口目检；`integration_test/desktop_native_test.dart` 已同步新版「我的 → 应用设置」入口、上下文栏、快捷键与 Esc 步骤（`flutter analyze` 通过，未在真实桌面宿主实跑）；Windows / Linux runner 的窗口标题与可执行文件信息改动仅做过静态核对，未在桌面宿主编译或目检。
- `node --test web/test/*.test.mjs` 10/10（在 7 条基础上新增并发授权握手、限流响应头 `X-RateLimit-*` 与 429 `Retry-After`、撤销接口经代理透传 3 条用例；含用户私有接口白名单、`x-cache: BYPASS` 与其余 `/u/<name>/*.json` 403 用例，以及压缩、ETag/304、HEAD/405、CSP、图标与代理压缩用例）；无头 Edge（CDP）实测设置页内容字号切换写入 `--content-scale` 且阅读器 `.cooked` 计算字号随档位变化、多图灯箱上一张 / 下一张循环与页码更新、无控制台报错；手机模拟视口 320–430 竖屏与横屏回归记录见 [浏览体验审计](docs/BROWSING_EXPERIENCE_AUDIT.md)。

## [0.2.0] - 2026-12-25

首个可交付的 MVP：Flutter Android 客户端 + 同源 Web 代理 / PWA + 前后端契约与自动化门禁。

### 🌟 新功能

- `web/`：Node 零依赖同源代理 v1.1.0，含白名单转发、RSA 授权握手、图片代理、20 次/60 秒限流、凭据隔离的 90 秒缓存与陈旧值回退。
- `web/`：手机优先 PWA 客户端，离线演示数据、搜索、分类、收藏、草稿、深浅色、HTML 消毒与图片灯箱，可添加到主屏幕。
- `web/`：能力发现 `/api/v1/config`、健康检查 `/api/v1/health` 与统一错误包 `{error, code, retryAfter?}`。
- Flutter：User API Key 授权页（RSA-2048 + nonce + PKCS#1 解密，密钥写入系统安全存储）与手动回填回退。
- Flutter：`BackendClient` 配置发现、代理地址构造与统一错误解析；`DiscourseRepository` 支持凭据头透传、`/site.json`、分类 slug 与批量楼层请求。
- Android 原生：Edge-to-edge 系统栏、Android 12+ 启动屏与深色启动背景、Android 13+ 预测式返回与刘海安全区资源。

### 🐛 修复

- 切换标签后返回丢失列表滚动位置（`PageStorageKey` + 常驻 `ScrollController`）。
- 搜索失败时混入上一次查询结果（generation / token 隔离，失败只影响当前查询）。
- QA 浏览验收基线由 5 通过 / 2 失败提升至 7/7 全通过。

### 📝 文档

- 新增 [MVP 规划与前后端契约](docs/MVP_PLAN.md)：MVP 边界、FE-01~07 / BE-01~07 任务拆解、手机与桌面页面原型、`/api/v1` 契约、缓存规则与验收口径。
- 同步 README、真实社区接入准备与浏览体验审计记录。

### ✅ 测试与工程化

- `flutter analyze` 0 issues；`flutter test` 34/34；`qa/browsing_acceptance_test.dart` 7/7；`node --test web/test/*.test.mjs` 5/5。
- `web/Dockerfile` + `web/docker-compose.yml` 单端口容器化；`web/test/server.test.mjs` 覆盖契约、白名单、缓存隔离、授权握手与陈旧值回退。
- 新增 `test/auth_test.dart`、`test/backend_client_test.dart`。
- 本地构建出 arm64 Release APK（`0.2.0+2`，debug 签名可侧载），未随源码入库。

## [0.1.0] - 2026-11

> 此阶段未打 Git tag，以下为按仓库初始提交整理的概要。

- Flutter / Dart 五端工程骨架与 Material 3 自适应导航（手机底部导航、桌面侧栏）。
- `ForumRepository` 演示数据层、话题列表 / 分类 / 搜索 / 阅读器 / 收藏 / 草稿。
- `docs/` 初始验证记录、五端构建说明与 `qa/` 浏览体验专项验收用例。
- 手动触发的五端构建 workflow（`.github/workflows/build.yml`）。

## 合规说明

本项目为**非官方**客户端，默认离线演示、数据均为虚构。真实社区接入需站方书面许可与用户授权；仓库不包含凭据、真实帖子或安装包。详见 [参与开发](CONTRIBUTING.md) 与 [AGENTS.md](AGENTS.md)。
