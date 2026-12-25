# Android 真实社区联调准备

2026-11-07：用户确认尚未取得社区书面许可。尚未向真实社区执行客户端登录、读取帖子、发帖或点赞联调；默认离线构建开关保持关闭。ADB 当前无连接设备。

## 给站方确认的事项

1. 是否书面许可“源流 / Shuiyuan Flow”第三方客户端接入；许可覆盖的版本、测试账号、访问范围和测试时段。
2. 是否允许 Discourse User API 授权，以及测试账号所在组是否可以创建 User API Key。
3. 允许的 scopes：首轮仅确认读取与当前用户识别所需权限，特别核对 `read`、`session_info`；发帖、回复、点赞相关 `write` 等权限另行核对。不可假定只给 `read/write` 就覆盖所有接口。
4. 客户端标识约定、请求频率和可测试的分类/话题；是否提供测试站及指定的可写测试话题。
5. 后续浏览器授权需要允许的回调地址。当前 Flutter 端已实现 RSA-2048 密钥对、nonce 校验与密文粘贴回填（见 `lib/shuiyuan_auth.dart`），尚未实现浏览器自动回调；Web 端经后端 `/api/auth/begin` + `/api/auth/bind` 完成同一握手。不要把粘贴密文入口称为完整登录流程。

Client ID 在 Discourse 协议中是客户端唯一标识，不一定由站方发放；具体约定与站方确认。禁止使用管理员 API Key，用户密码、Cookie 和 API Key 均不应发到聊天或提交仓库。

## 取得许可后的执行顺序

1. 确认书面许可范围和站方配置，准备测试手机或模拟器。模拟器可以验证接口功能，不能用于真机 Profile 性能结论。
2. 在隔离构建目录启用 `--dart-define=COMMUNITY_ACCESS_ENABLED=true`，生成单独命名的联调 APK，不覆盖当前离线分发包。安装前检查签名与现有用户数据，避免自动卸载。
3. 用户在设备端填写站方认可的用户级密钥和对应 Client ID。先验证 `/session/current.json`，随后检查分类、标签流（`/tag/<标签>.json`）、最新列表、搜索、话题及分页楼层，以及跳楼（`/t/<id>/<postNumber>.json`）与 `aside.quote` 引用截断；再核对「我的」页用到的 `/u/<username>/summary.json`、`/topics/created-by/<username>.json` 是否可用（403/404 时页面应显示占位与重试）。
4. 验证密钥无效/撤销、401/403、限流与断网恢复，以及演示/真实账号本地数据隔离。不把响应正文或凭据写入测试报告。
5. 仅在明确授权的测试区域验证写操作，避免在普通社区话题发布测试内容。当前没有写操作测试授权。
6. 退出后确认先调用 `POST /user-api-key/revoke` 成功再清除本机凭据；若撤销失败，本机凭据应保留并提示重试（由用户在站点应用授权设置撤销测试密钥）。记录设备、构建、接口状态码与结果；只有实际执行成功后才标记通过。

## 当前代码与证据

- 开关：`lib/forum_api.dart` 的 `COMMUNITY_ACCESS_ENABLED` 默认 false。
- API：`DiscourseRepository` 使用 User API 请求头，禁止跟随 HTTP 跳转，处理授权错误、限流、超时及非 JSON 返回；数据层已按 Dela 协议对齐（`/site.json` 缓存、分类 slug 路由、`/tag/<标签>.json`、跳楼 `/t/<id>/<postNumber>.json`、`post_ids[]` 每批 ≤100、`more_topics_url` 分页、20 次/60 秒额度与 429 退避、`POST /user-api-key/revoke`），`lib/forum_html.dart` 负责 `aside.quote` 引用残片清理与站内楼层链接解析，详见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md)。
- 账号与个人中心：`currentUser()` 解析 `/session/current.json` 的 `current_user`；`userStats()` 读取 `/u/<username>/summary.json` 的 `user_summary`（403/404 返回 null，页面显示占位）；`myTopics()` 读取 `/topics/created-by/<username>.json`。后两者是 Discourse 标准路由，Dela 未使用，**尚未在真实水源验证**。
- 断开连接：`AppState.disconnect()` 先撤销密钥，403/404 视为已失效，其他失败保留本机凭据供重试；成功后才删除安全存储中的密钥并清除 `live_mode`。
- 凭据：`lib/app_state.dart` 使用系统安全存储，默认离线时不恢复真实会话。
- 代理白名单：`web/server.mjs` 放行 `/u/<name>/(bookmarks|summary).json` 与 `/topics/created-by/<name>.json`，均为私有接口，不在缓存集合内。
- `test/api_test.dart`、`test/profile_test.dart` 等使用本地 Mock HTTP；通过测试不代表真实水源接口已兼容。

参考：[水源社区协议](https://shuiyuan.sjtu.edu.cn/tos)、[Discourse User API 规范](https://meta.discourse.org/t/user-api-keys-specification/48536)。

## 参考 Dela 的真实站点实测要点

以下来自 `Chang-Yo/Dela` 的 `src/sjtu/shuiyuan` 模块，供取得许可后的联调对照；本项目尚未在真实站点完成联调，不把这些结论当作源流自身的测试结果。

1. **授权流程**：`GET /user-api-key/new?scopes=read,write&application_name=...&client_id=...&nonce=...&public_key=...`，站点展示 RSA 加密密文，客户端用内存中的 2048 位私钥（PKCS#1 v1.5）解密并校验 nonce，得到 `key` 与 `clientId`。Dela 实测不带 `auth_redirect`；解除绑定调用 `/user-api-key/revoke`。
2. **站点结构**：完整分类树（含子分类）、`top_tags` 与 `custom_emoji` 来自 `/site.json`，`categories.json` 不含子分类对象。
3. **分类与标签路由**：分类端点需要 slug，形如 `/c/<slug>/<id>.json`；「精品」是中文 tag，实测仅 `/tag/精品.json` 有效，slug 形态会 404。
4. **字段形态**：水源 topic 的 `tags` 元素是 `{id,name,slug}` 对象而非字符串；楼主信息需由 `posters[].user_id` 联查 `topic_list` 顶层 `users[]`；楼层点赞数在 `actions_summary`（`id=2`）而非顶层字段；`highest_post_number` 可能大于 `posts_count`（删楼）。
5. **分页与楼层**：下一页直接从 `more_topics_url` 取得；`/t/<id>/posts.json?post_ids[]=...` 单次最多 100 个 id（200 个会被学校网关拦截）；跳楼读取 `/t/<id>/<postNumber>.json`。
6. **额度与权限**：User API Key 实测约每 60 秒 20 次请求；429 需按 `retry-after` 退避。`DELETE /post_actions/<id>.json?post_action_type_id=2` 取消点赞被站点 403 拒绝（write scope 不含 `post_actions#destroy`），已点赞只能到网页端撤销。
7. **媒体与 HTML**：同站图片匿名访问会被登录墙拦下，需要带凭据代理；`aside.quote` 中站点生成的引用摘要可能把 HTML 转义成文字并截断，应截断残片并给出「查看原楼层」链接。

`web/` 手机客户端已按上述要点实现；Flutter 端已完成协议对齐与界面回流（2026-12-25：标签流、`aside.quote` 引用截断与跳楼，见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md)），但真实联调仍需在取得许可后按本文件前述步骤执行，真实 `aside.quote` HTML 形态与跳楼返回结构尚未在真实水源验证。
