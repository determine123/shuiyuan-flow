# Flutter 端 Dela 协议对齐记录（FE-09）

> 记录日期：2026-12-25。对照对象为 [Chang-Yo/Dela](https://github.com/Chang-Yo/Dela) 的 `src/sjtu/shuiyuan/main/api.ts` 与 `budget.ts`（GPL-3.0-or-later），仅对照其已跑通的水源协议行为，未复制代码。**本项目尚未取得站方许可，未在真实水源站点执行任何联调**；以下结论来自 Dela 实测记录与本地 Mock 测试，不代表源流自身的真实站点验证结果。

## 1. 对齐项一览

| 协议点 | Dela 实测行为 | Flutter 实现（`lib/forum_api.dart` / `lib/models.dart` / `lib/forum_html.dart` / `lib/main.dart`） | 本地验证 |
| --- | --- | --- | --- |
| 授权头 | `User-Api-Key` + `User-Api-Client-Id` | 直连时发送同名请求头；配置同源代理时改发 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`，由代理转发。`followRedirects = false`，3xx 直接报错提示重新授权 | `test/api_test.dart`、`test/backend_client_test.dart` |
| 站点结构 | 完整分类树、`top_tags`、`custom_emoji` 来自 `/site.json`；`categories.json` 不含子分类对象 | `_loadSiteStructure()` 读取三者，过滤 `slug == 'uncategorized'`，10 分钟 TTL；站点未开放时回退 `/categories.json`；`topTags` 供发现页标签胶囊使用 | 分类路由与标签流用例 |
| 分类 / 标签路由 | 分类端点为 `/c/<slug>/<id>.json`；「精品」是中文 tag，仅 `/tag/精品.json` 可过滤 | 先按 `/site.json`（或回退）缓存 id→slug，再请求 `/c/<slug>/<id>.json`，slug 未知时回退数字 id；`featuredTag = '精品'`。发现页标签胶囊（「精品」+ `top_tags`）走 `/tag/<URL 编码名称>.json`，选标签时清空分类与搜索词，分页游标按「分类 + 查询词 + 标签」隔离 | 分类路由用例、标签流用例、`test/reading_test.dart` |
| 话题 `tags` 字段 | 元素是 `{id, name, slug}` 对象而非字符串 | `Topic.fromJson` 对对象取 `name`，同时兼容字符串 | 首条 API 用例 |
| 楼主 | `posters[].user_id` 联查 `topic_list` 顶层 `users[]` | `_mapTopics` 优先取 `description` 含 `Original Poster` 的 poster，否则取第一个，写入 `author_username` | 首条 API 用例 |
| 楼层点赞 | `actions_summary` 中 `id = 2` 的 `count` / `acted` | `ForumPost.fromJson` 提取 `likes` / `liked`；已点赞按钮禁用（Dela 实测 `DELETE /post_actions/<id>` 被站点 403 拒绝） | 话题详情用例 |
| 列表分页 | 下一页直接回传 `more_topics_url`；`latest.json?page=N` 无效 | `_normalizeMoreUrl` 只接受同源相对路径，去掉重复 `.json` 后缀并保留查询串；按「分类 + 查询词 + 标签」缓存下一页路径，无 more 时返回空列表且不再发请求 | 翻页与标签流用例（含拒绝跨站地址） |
| 搜索 | `/search.json?q=...&page=N`（从 1 开始）；`grouped_search_result.more_full_page_results` 决定是否还有下一页 | 第 1 页发 `page=1`，`q` 追加 `category:<slug>`；命中摘要取 `posts[].blurb` 写入 `excerpt`；翻页带 `page=N+1` | 搜索分页用例 |
| 批量楼层 | `/t/<id>/posts.json?post_ids[]=...` 用重复键，单次 ≤100 个 id（200 个会被学校网关拦截） | `morePosts` 按 100 个一批发送 `post_ids%5B%5D=<id>` 重复键 | 批量楼层用例（150 个 id → 2 次请求 100 + 50） |
| 楼号上限 | `highest_post_number` 可能大于 `posts_count`（删楼） | `TopicThread.highestPostNumber` 优先取 `highest_post_number`，缺失时回退 `posts_count`；阅读器「跳楼」对话框按该上限校验输入 | 话题详情用例、跳楼用例 |
| 引用摘要 | 站点生成的 `aside.quote` 引用可能把 HTML 转义成文字并截断 | `prepareCooked()` 渲染前移除 `.quote-controls`，在 `<code>` / `<pre>` 之外找到第一个被转义的标签残片并截断，附「引用内容未完整显示，查看原楼层」链接（`/t/<topic>/<post>`）；`parseFloorLink()` 只接受同源 `/t/<id>/<postNumber>` 及 slug 形态链接 | `test/forum_html_test.dart`、`test/reading_test.dart` |
| 跳楼 | 读取 `/t/<id>/<postNumber>.json` 返回目标楼层附近的窗口，`post_stream.stream` 仍是完整楼层流 | `thread(topicId, postNumber:)` 请求该路由；阅读器跳楼时先查已加载楼层，缺失则取回目标窗口按楼号合并、滚动定位并高亮；「查看原楼层」等站内楼层链接应用内跳楼，不再弹外链确认 | `test/api_test.dart`、`test/reading_test.dart` |
| 请求额度 | User API Key 约每 60 秒 20 次；429 按 `retry-after` 退避 | 本地 60 秒滑窗上限 20 次，超限不发请求直接中文提示；收到 429 后按 `Retry-After`（缺省 60 秒）暂停，暂停期内不再发出请求 | 额度与 429 两条用例 |
| 密钥撤销 | `POST /user-api-key/revoke`；失败时保留本地凭据供重试，避免留下无法撤销的休眠密钥；403 / 404 视为已失效 | `DiscourseRepository.revoke()`：`POST`，容忍 403 / 404，其余错误抛出；`AppState.disconnect()` 先撤销、成功后才清安全存储与 `live_mode`，失败由界面提示「本机凭据已保留，可稍后重试」。`web/api.js` 的 `revokeCredential(key, clientId)` 经同源代理 `POST /api/discourse/user-api-key/revoke` 执行同一流程（403 / 404 视为已失效，失败保留浏览器本地凭据并提示重试） | `test/api_test.dart`、`test/profile_test.dart`、`web/test/server.test.mjs`（撤销透传与 403 语义） |
| 站内媒体地址 | 帖子正文中的图片、视频、音频等资源可来自站点相对路径或同源绝对地址；直接加载受跨域与 Referer 约束 | `lib/forum_html.dart` 新增 `rewriteMediaUrls` / `resolveMediaUrl` / `extractImageUrls`：按站点源解析 `img` / `video` / `audio` / `source` 的 `src` 与 `poster`，配置同源代理时把 `/uploads\|images\|user_avatar\|assets/` 改写为 `<代理>/api/media?url=…`（与 `web/` 的 `mediaUrl` 一致），仅保留 `http` / `https` / `data:image/`，其余协议移除；正文图片点击进入 `lib/lightbox.dart` 全屏灯箱，同帖图片组成图库（`web/` 端同样为图库模式，上一张 / 下一张循环） | `test/forum_html_test.dart`、`test/lightbox_test.dart`、`test/reading_test.dart` |

## 2. 「我的」页新增的用户接口（尚未在真实水源验证）

个人中心（`lib/main.dart` 的 `ProfilePage`）需要账号信息、统计与「我的话题」，对应实现如下：

| 用途 | 接口 | 当前状态 |
| --- | --- | --- |
| 账号信息 | `GET /session/current.json` → `current_user.{username, name, trust_level, avatar_template}` | 与 Dela 绑定流程一致；仅本地 Mock 验证 |
| 个人统计 | `GET /u/<username>/summary.json` → `user_summary.{days_visited, posts_read_count, likes_received, likes_given}` | Discourse 标准路由，**Dela 未使用**；403 / 404 时返回 `null`，页面显示「—」与「暂未获取到社区统计 · 重试」 |
| 我的话题 | `GET /topics/created-by/<username>.json` → `topic_list.topics` | Discourse 标准路由，**Dela 未使用**；失败时显示错误与重试 |
| 我的书签 | 复用本机收藏（`demo-bookmarks` / `live-<username>-bookmarks`） | 仅本机，不读取站点书签接口 |
| 我的草稿 / 浏览历史 | 仅本机存储（`*-drafts` / `*-history`，历史最多 50 条、按账号作用域隔离） | 不联网 |

对应变更：`web/server.mjs` 白名单新增 `/u/<name>/summary.json` 与 `/topics/created-by/<name>.json`，两者属于私有接口，不在 `CACHEABLE_GET` 中（代理层永不缓存）。Dela 实际使用的 `/u/<name>/bookmarks.json` 与 `/notifications.json` 仍在白名单内，但 Flutter 端暂未接入（MVP 排除通知与私信）。

## 3. 明确未对齐 / 未实现

- 正文图片在 Flutter 端经 `lib/media_image.dart` 的 `CommunityImageLoader` 加载：站内图片（`uploads` / `images` / `user_avatar` / `assets` 及 `<代理>/api/media`）携带凭据头（直连 `User-Api-Key` / `User-Api-Client-Id`，经代理 `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`），48 MB / 80 条 LRU 内存缓存与同 URL 并发合并；外站图片仍委托 `NetworkImage`。`HtmlWidget` 通过 `CommunityWidgetFactory` 接管图片生成，灯箱、头像与编辑器预览同步复用，失败时区分「需要登录」「不存在」「服务暂时不可用」并可重试；`web/` 端同样仅内存短期缓存，`/api/media` 缓存按「URL + 凭据身份」隔离。
- `/notifications` 未读计数、私信、徽章、投票、图片上传：属 MVP 之外，见 [MVP 规划](MVP_PLAN.md) 第 1 节。
- 浏览器自动授权回调（FE-13）：仍为复制密文回填。
- 真实站点联调（FE-12）：需站方书面许可，当前未执行；其中 `/user-api-key/revoke` 与媒体地址在真实响应中的具体形态同样未验证。

## 4. 验证记录（2026-12-25，含前后端完善后复跑）

- **实际运行**：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 92/92（`api_test` 22、`auth_test` 2、`backend_client_test` 4、`forum_html_test` 20、`lightbox_test` 5、`profile_test` 17、`reading_test` 6、`state_test` 10、`widget_test` 6；其中 `forum_html_test` 新增媒体地址重写 / 解析 8 条与 `extractImageUrls` 2 条，`lightbox_test` 覆盖页码 / 说明 / 失败占位、上一张下一张首尾循环、滑动翻页、单图无导航、越界索引收敛、空列表、双击缩放与放大后可拖动，`reading_test` 新增正文图片改写与点击进入灯箱、内容字号 1.0 / 1.15 / 1.3 生效与持久化 2 条，`profile_test` 应用设置覆盖内容字号 ChoiceChip 与非法值忽略）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7（qa fixture 适配标签与跳楼参数）；`cd web && node --check server.mjs app.js api.js sw.js` 通过；`node --test test/*.test.mjs` 10/10（新增并发授权握手、`X-RateLimit-*` 与 429 `Retry-After`、撤销接口经代理透传 3 条）。另用无头 Edge（CDP）实测 Web 端内容字号切换写入 `--content-scale` 且阅读器正文计算字号变化、同帖多图灯箱上一张 / 下一张循环与页码更新、无控制台错误。全部使用本地 Mock 与虚构演示数据；离线构建 arm64 Release APK（19.9 MB，`check-apk.py --mode release` 为 `PASS`，debug 签名，未在设备安装）。
- **静态检查**：`DiscourseRepository` 的请求构造经 `MockClient` 断言 URL、查询串、方法与请求头；`prepareCooked` / `parseFloorLink` / `rewriteMediaUrls` / `resolveMediaUrl` / `extractImageUrls` 为纯 Dart 逻辑，由 `test/forum_html_test.dart` 单独覆盖；灯箱页面由 `test/lightbox_test.dart` 以组件测试覆盖（网络图片在测试环境走失败占位分支）；未发现编译错误或分析告警。
- **未验证**：真实水源站点上的 `/site.json`、`/c/<slug>/<id>.json`、`/tag/<标签>.json`、`/t/<id>/<postNumber>.json`、`/search.json`、`post_ids[]`、`/user-api-key/revoke`、`/u/<name>/summary.json`、`/topics/created-by/<name>.json` 及真实 `aside.quote` HTML 形态；真实站点正文中媒体地址的路径形态、灯箱在真机上的图片加载与双指缩放手感（测试环境图片加载失败仅验证占位分支）、Android 真机与集成测试（`integration_test/app_test.dart` 已同步「我的 → 应用设置」路径，但本机未连接设备运行）。
