# 源流 · Shuiyuan Flow — MVP 规划与前后端契约

> 本文件是「先规划再写代码」的落地基线：定义最小可行产品、功能拆解、页面原型、前后端接口契约与验收口径。所有实现与改动以此为准，避免返工。

## 1. 核心需求与 MVP 边界

**为谁服务**：上海交通大学水源社区（Discourse）学生用户，主要在手机上碎片化阅读，同时在桌面有连续浏览需求。

**解决什么问题**：校内论坛官方网页在窄屏上阅读体验差；需要一个非官方、阅读优先、手机与桌面一致的客户端。

**MVP 只做「读 + 轻互动」闭环**：

| 做 | 不做（v1 明确排除） |
| --- | --- |
| 最新流 / 分类 / 标签 / 精品筛选 | 私信、实时推送、徽章、投票 |
| 搜索（防抖 + 过期响应保护） | 图片上传、富文本发帖器 |
| 楼层阅读、分批加载、跳楼 | 多账号切换、账号密码登录 |
| 收藏、已读标记、本地草稿 | 服务端同步的收藏/草稿（仅本地） |
| 点赞（受站点权限约束） | 缓存真实帖子到公开数据库 |
| 站方认可的 User API Key 授权 | 任何形式保存 jAccount 密码 |

**双端定位**：Flutter Android 应用为主线（同一套自适应 UI 覆盖 iOS / Windows / macOS / Linux）；`web/` PWA 是无需安装包即可使用的过渡与验证通道。两者共用同一套后端 API 契约与站点协议细节。

## 2. 功能清单拆解（AI 可执行的小任务）

### 前端 FE

- **FE-01 自适应骨架**：手机底部 4 项导航 + 桌面侧栏 + 宽屏上下文栏；安全区（刘海/手势条）、深浅色跟随系统、状态栏配色一致。
- **FE-02 发现流**：分类胶囊、标签筛选、分页/无限加载、下拉刷新、切换标签与返回时保留滚动位置。
- **FE-03 搜索**：输入防抖、结果按「查询词 + 分类」隔离，失败只影响当前查询并给出重试，不混入旧结果。
- **FE-04 阅读器**：楼层卡片、引用/图片/表情安全渲染、分批加载更早/更多楼层、楼号跳转、阅读进度、收藏与点赞、回复草稿自动保存。
- **FE-05 本地数据**：收藏/草稿/已读/滚动位置按账号作用域隔离存放，损坏单条记录不阻塞启动。
- **FE-06 授权连接**：RSA-2048 + nonce 握手 → 浏览器完成 jAccount 授权 → 粘贴密文解密 → 密钥写入系统安全存储；支持手动填入回退与断开。
- **FE-07 后端协同**：可选配置代理服务地址；通过 `/api/v1/config` 发现服务能力与限流规则；错误按统一错误码呈现。

### 后端 BE（Node.js，零第三方依赖，同源无状态）

- **BE-01 静态与 PWA**：同源提供 `index.html` / `sw.js` / `manifest`，SPA 回退，MIME 与安全响应头。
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
│ 发现  收藏  草稿  设置     │  tabbar（安全区）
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
```

### 桌面（> 900px，侧栏 + 上下文栏）

```
┌──────────┬──────────────────────────────┬─────────────┐
│ 源流      │ 搜索框         [状态] [主题]   │ 站点概览     │
│ 发现      │ 筛选条                        │ 分类/热门标签 │
│ 收藏      │ 话题卡片（宽屏两列摘要）        │ 连接说明     │
│ 草稿      │                              │             │
│ 设置      │                              │             │
└──────────┴──────────────────────────────┴─────────────┘
```

**核心流程**：
1. 冷启动 → 读本地设置与凭据 → 无凭据进演示模式，有凭据校验会话并恢复真实流。
2. 设置 → 发起授权（后端 `/api/auth/begin`）→ 打开水源授权页 → 复制密文 → `/api/auth/bind` → 本地保存密钥 → 切回真实流。
3. 断网 / 429 / 403 → 明确中文提示与重试，不崩溃、不清空已加载列表。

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

**缓存隔离规则**：可缓存集合仅限 `GET /site.json`、`/latest.json`、`/categories.json`、`/c/<slug>/<id>.json`、`/tag/<tag>.json`、`/t/<id>.json`、`/t/<id>/<n>.json`、`/t/<id>/posts.json`；缓存键 = `method + path + query + sha256(key|clientId)[:12]`；未授权请求与已授权请求永不共享缓存；所有写操作、`/session/current.json`、`/notifications`、`/u/*` 永不缓存。

## 5. 验收口径（小步快跑，每步可验证）

1. **静态分析**：`flutter analyze` 0 issues；`node --check` 全部通过。
2. **自动化测试**：`flutter test`（含授权往返、后端契约）、`flutter test qa/browsing_acceptance_test.dart`、`node --test web/test/*.test.mjs` 全绿。
3. **构建产物**：`flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true`，`apksigner verify` 通过。
4. **线上运行**：同源静态资源、`/api/v1/config`、`/api/v1/health`、白名单 403、限流头与缓存命中统计均可实测。
5. **合规**：无密码收集、无公开镜像真实帖子、无跨账号数据泄露；非官方声明与站方许可提示保留在设置页。
