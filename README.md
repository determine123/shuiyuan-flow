# 源流 · Shuiyuan Flow

[![CI 门禁](https://github.com/determine123/shuiyuan-flow/actions/workflows/ci.yml/badge.svg)](https://github.com/determine123/shuiyuan-flow/actions/workflows/ci.yml) [![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE) [![Release](https://img.shields.io/github/v/release/determine123/shuiyuan-flow?include_prereleases)](https://github.com/determine123/shuiyuan-flow/releases)

**上海交通大学水源社区的非官方多端客户端**：Android 已发布 arm64 安装包，iOS / Windows / macOS / Linux 工程同仓；手机与桌面共用同一套自适应界面，默认离线演示模式（内容均为虚构）。「流畅、优雅」是项目的设计目标，性能结论以实际设备和测试记录为准。

[项目官网](https://determine123.github.io/shuiyuan-flow/) · [下载安装](#下载安装) · [核心体验](#核心体验) · [隐私与安装包校验](#隐私与安装包校验) · [参与贡献](#参与贡献与反馈) · [更新日志](CHANGELOG.md) · [反馈问题](https://github.com/determine123/shuiyuan-flow/issues)

> [!IMPORTANT]
> 源流与水源社区官方及上海交通大学无直接关联，不是水源官方客户端。默认运行**离线体验模式**，数据均为虚构，不访问真实论坛；真实社区接入需站方书面许可、站方 User API 配置与用户授权，尚未完成真实站点联调。当前 Android 安装包为 **debug 签名**，仅可侧载，不是商店正式签名。

<a href="https://determine123.github.io/shuiyuan-flow/"><img src="docs/images/promo/promo_cover.png" alt="源流 · 圣诞特别主题 · Android" width="100%"></a>

| 桌面端 · 浅色节日主题 · 宽屏上下文栏 | 桌面端 · 深色 · 信息流内嵌阅读 |
| --- | --- |
| ![桌面端浅色](docs/images/promo/desktop_light.png) | ![桌面端深色](docs/images/promo/desktop_inline_dark.png) |
| **移动端 · 深色节日主题** | **话题阅读 · 干净排版** |
| ![移动端深色](docs/images/promo/mobile_dark.png) | ![话题阅读](docs/images/promo/thread_light.png) |

*以上截图均为离线演示模式下的虚构数据（`flutter_tester` 加载真实中文字体渲染），不含真实社区内容。*

## 下载安装

[下载 v0.3.5-preview.7 预览版](https://github.com/determine123/shuiyuan-flow/releases/tag/v0.3.5-preview.7) · preview.2 至 preview.4 若遇限流可下载覆盖安装，也可从「我的 → 应用更新」升级，尚未完成真机验证。

上一版 `v0.3.4` · [GitHub Releases](https://github.com/determine123/shuiyuan-flow/releases) · [更新日志](CHANGELOG.md) · [GPL-3.0 开源](LICENSE)

| 平台 | 支持格式与架构 | 状态与获取方式 |
| --- | --- | --- |
| Android | APK · arm64-v8a（Android 7.0+，minSdk 24 / targetSdk 36） | **已发布（公开测试）** · 在 [Releases](https://github.com/determine123/shuiyuan-flow/releases/tag/v0.3.4) 下载 `shuiyuan-flow-v0.3.4-arm64.apk`（约 20.3 MiB） |
| Windows | 工程源码（Flutter 桌面） | 未发布安装包；Release 编译、原生集成测试与启动曾于 2026-11-07 基线通过，新版界面与桌面对齐改动尚未在真实桌面宿主复跑 |
| macOS | 工程源码（Flutter 桌面） | 未发布安装包；未在 macOS 宿主验证 |
| Linux | 工程源码（Flutter 桌面） | 未发布安装包；WSLg 下 Release 编译与原生集成测试通过（2026-11-07 基线），不代表独立 Linux 电脑表现 |
| iOS | 工程源码（Flutter） | 未发布安装包；未在 iOS 宿主验证 |
| Web / PWA | 现代手机 / 桌面浏览器 | 过渡通道 · `cd web && node server.mjs` → `http://127.0.0.1:4173/`，或 `docker compose up --build` |

> [!IMPORTANT]
> 从 GitHub 下载的 v0.3.3 与本版签名不同，无法覆盖安装。请先备份草稿、收藏等本地数据，再卸载旧版并安装新版。卸载会清除本地数据，需要重新授权。

> Android 侧载说明：在 Releases 下载 `shuiyuan-flow-v0.3.4-arm64.apk`（arm64-v8a，21,234,710 字节，SHA-256 `c59f281cb9d498034e155fe19be3aed19d4fdaf4a9828619bd55b2c882f32907`），允许「安装未知来源应用」后安装。当前为 **debug 签名**（CN=Android Debug），不是商店正式签名，升级安装需保持同一签名；首次打开为离线演示模式，内容均为虚构。

源码包含五端工程，不代表五端安装包均已完成，公开仓库不能视为已提供所有平台安装包。请只从本仓库 Releases 下载；不要使用 fluxdo 的安装包或 AltStore 源安装源流，它们属于不同项目。

在正式 Android APK 之外，临时体验可用 `web/` 客户端：本地起服务后同一 Wi-Fi 访问，或将其发布为在线分享链接，手机浏览器打开即可「添加到主屏幕」。在线链接通过托管发布生成，不随本仓库源码固定，以实际分享到的地址为准。

## 核心体验

| 功能 | 说明 |
| --- | --- |
| 圣诞节日主题 | 默认开启，可在「我的 → 应用设置」关闭回经典墨绿主题：发现页节日横幅（松枝灯串、飘雪、圣诞树）、空状态花环、「我的」页暖粉渐变头部、站点概览卡片、板块导览灯串、消息动态雪花提示；装饰全部为静态原生绘制，无循环动画 |
| 五端自适应 | 手机底部导航；桌面侧边栏；宽度 ≥ 1200px 时右侧显示上下文栏（站点概览、分类、热门标签、最近浏览）；宽屏信息流内嵌阅读，`Esc` 或关闭按钮退出 |
| 桌面快捷键 | `Ctrl/⌘ + K` 聚焦搜索、`Ctrl/⌘ + 1–4` 切换 发现 / 收藏 / 草稿 / 我的、`Ctrl/⌘ + R` 刷新发现流、`Esc` 逐级返回；搜索框显示 `Ctrl K` 键帽，应用设置含「快捷操作」说明卡 |
| 发现 | 话题列表、分类筛选、「精品」与热门标签筛选、搜索防抖与过期响应保护、分页、下拉刷新；骨架占位卡与刷新细进度条；搜索框聚焦且无输入时展示最近搜索（仅本机、按账号作用域、最多 8 条）；话题卡片相对时间 |
| 阅读 | 楼层阅读与跳楼；全屏图片灯箱（滑动 / 循环 / 双击与双指缩放，桌面 `← / →` 切图、`Esc` 关闭）；阅读进度条与「回到顶部」；顶栏标题随滚动切换；「我 / 楼主」徽标与回复标记跳楼；内容字号三档（标准 / 大 / 特大） |
| 表达 | 发帖与回复编辑器：实时 Markdown 预览、Markdown 快捷工具栏、正文字数统计、草稿本地保存与未保存确认 |
| 本地整理 | 收藏、草稿保存 / 修改 / 删除、浏览历史（仅本机、最近 50 条）、最近搜索；按账号作用域隔离，重启恢复 |
| 消息与导览 | 消息动态（全部 / 未读 / 提及与回复，点击互动提醒直达对应楼层）；板块导览卡片与热门标签联动发现流筛选 |
| 连接与安全 | Discourse User API Key 授权：本机生成 RSA-2048 密钥对，浏览器完成 jAccount 登录后复制授权页密文回填，仅在本机内存解密、私钥不落盘；不收集 jAccount 密码；凭据存系统安全存储；退出账号前先向站方撤销密钥 |
| Web / PWA | 手机浏览器打开即可阅读并可添加到主屏幕；零第三方依赖的 Node.js 同源代理：白名单转发、限流与 429 重试提示、凭据隔离缓存与陈旧值回退、Brotli / gzip、ETag 304、CSP |
| 轻量与隐私 | 无统计上报、无广告、无内购、无个人服务器；GPL-3.0 开源 |

当前未实现：浏览器自动回调跳转（现为复制密文回填）、图片上传、投票、徽章、私信、实时推送。真实接口尚未与水源站方联调，「我的」页用到的个人统计与我的话题接口、授权撤销接口均未在真实站点验证（不可用时显示占位与重试，撤销失败时保留凭据）。

<details>
<summary>展开完整功能清单与实现细节</summary>

- 圣诞节日主题（默认开启，应用设置可关闭）：`lib/christmas.dart` 原生绘制的静态装饰（松枝灯串、飘雪、圣诞树、花环、雪花）与节日配色（酒红主色 + 松绿辅色 + 暖金点缀，浅色暖米 / 深色墨绿背景），通过 `ThemeExtension<ShuiyuanSeason>` 作用于全部页面；发现页节日横幅随宽度自适应（窄屏短祝福语、320 宽或大字号自动收起圣诞树），空状态花环，「我的」页与宽屏站点概览卡片同步节日色；板块导览带节日灯串渐变头部与绯红 / 松绿 / 暖金 / 莓果色板，消息动态带雪花提示卡与松绿提及色；关闭后回到经典墨绿主题；全部装饰无循环动画。
- 自适应手机底部导航 / 桌面侧边导航，Material 3，深浅色与系统主题；主题集中在 `lib/app_theme.dart`（暖纸浅色 / 墨绿深色、深青主色与琥珀强调色、无阴影描边圆角卡片、自绘品牌标记 BrandMark），发现页、阅读器、发布页、应用设置与「我的」页统一视觉；应用设置提供「内容字号」三档（标准 / 大 / 特大），只作用于阅读器正文并即时生效。
- 话题列表、分类筛选、「精品」与热门标签筛选、搜索、防抖与过期响应保护、分页、下拉刷新；首次加载显示骨架占位卡，刷新时保留列表并在顶部显示细进度条；话题卡片显示相对时间；搜索框聚焦且无输入时展示「最近搜索」（仅本机、按账号作用域、最多 8 条，点选回填，可一键清除）。
- HTML 帖子阅读、长话题分批加载、引用残片清理与「查看原楼层」、跳楼对话框、站内楼层链接应用内跳转、外部链接确认；正文图片走同源图片代理（`/api/media?url=…`），点击以同帖图库打开全屏灯箱（滑动 / 上一张下一张循环 / 双指与双击缩放 / 页码与说明 / 加载失败占位；桌面端支持 `← / →` 循环切换与 `Esc` 关闭）；顶栏底部细阅读进度条随滚动更新（内容不足一屏时不显示），向下滚过约一屏在「回复」上方出现「回到顶部」悬浮按钮；顶栏标题在页面顶部显示「话题详情」，向下滚过 160px 后切换为话题标题；话题头部与楼层展示相对时间，当前用户楼层标「我」、首楼标「楼主」，回复标记可点击直接跳楼。
- 桌面浏览：≥1200px 右侧上下文栏（站点概览、分类与「不限分类」、热门标签、最近浏览，与发现页共享筛选并在任意主页面点选后切回发现）；键盘快捷键 `Ctrl/⌘ + K` 聚焦搜索、`Ctrl/⌘ + 1–4` 切换 发现 / 收藏 / 草稿 / 我的、`Ctrl/⌘ + R` 刷新发现流、`Esc` 逐级关闭弹层或返回上一页，在首页搜索框内先清空搜索词、再取消焦点（二级页面与弹层打开时首页快捷键让位，未保存的编辑页走「保留这次编辑？」确认）；桌面平台搜索框空态显示 `Ctrl K` 键帽、应用设置含「快捷操作」说明卡（移动端不显示）；话题卡片支持指针悬停描边高亮；Windows / Linux 窗口标题与可执行文件信息统一为「源流 · Shuiyuan Flow」（静态修改，未在桌面宿主编译验证）。
- 本地收藏、草稿保存 / 修改 / 删除（编辑页提供 Markdown 快捷工具栏与正文字数统计）、浏览历史（仅本机、最近 50 条）、最近搜索（仅本机、按账号作用域、最多 8 条）、返回保护、重启恢复。
- 「我的」个人中心：账号信息与等级、2×2 统计卡、我的话题 / 我的书签 / 我的草稿 / 浏览历史快捷入口、应用设置、社区连接与开源许可；离线演示使用并明确标注虚构账号与虚构统计。
- 真实接口适配：按 Dela 实测协议对齐 `/site.json` 缓存、分类 slug 路由、`post_ids[]` 每批 ≤100、`more_topics_url` 分页、搜索分页与摘要、20 次/60 秒本地额度与 429 按 `Retry-After` 退避；支持 User API Key 校验、读取、创建话题、回复、点赞；退出账号先 `POST /user-api-key/revoke` 撤销密钥，失败保留本机凭据并提示重试（`web/` 端「断开连接」经同源代理执行同一撤销流程）。
- 凭据使用系统安全存储；真实账号与演示数据分开保存。
- 无分析上报、无广告、仅在打开应用更新页时查询 GitHub、无密码收集。

</details>

## 手机浏览器直接体验（Web / PWA）

参考 [Chang-Yo/Dela](https://github.com/Chang-Yo/Dela) 已跑通的水源社区协议，本仓库新增了 `web/` 移动端 Web 客户端：无需安装 Flutter 或 APK，手机浏览器打开链接即可阅读，可添加到主屏幕像 App 一样使用。

**定位说明**：项目主线仍是 Flutter 的 Android 应用，手机与桌面共用同一套自适应 UI；`web/` 是正式 APK 交付前的过渡与验证通道。站点协议（`/site.json`、分类 slug 路由、`post_ids[]` 分批、额度与密钥撤销）以及真实 tag 流、引用残片截断、跳楼和图片灯箱（`lib/lightbox.dart`）的界面接入已于 2026-12-25 回流到 Flutter，详见 [Dela 协议对齐](docs/DELA_PROTOCOL_ALIGNMENT.md)。

```bash
cd web
node server.mjs
# 手机与电脑在同一局域网时：HOST=0.0.0.0 PORT=4173 node server.mjs
# 浏览器访问 http://<电脑局域网 IP>:4173
```

- **默认离线演示**：内置虚构话题与楼层，可体验搜索、分类、收藏、草稿、深浅色、楼层阅读与滚动位置恢复。
- **连接真实水源**：使用与 Dela 一致的 Discourse User API Key 授权（RSA 密文 + nonce 校验），密钥只保存在手机浏览器本地；Node 服务仅做无状态同源代理与图片转发，不落盘保存密钥或帖子内容。
- **站点适配**：从 `/site.json` 读取分类树、热门标签与自定义表情；分类按 slug 路由，「精品」使用 `/tag/精品.json`；话题标签按对象取 `name`；楼层点赞数从 `actions_summary` 提取；分页与分批楼层请求遵循站点限制。
- **请求额度与缓存**：代理按 60 秒 20 次的实测额度限流，429 返回明确重试提示；公开 GET 响应做 90 秒有界内存缓存并在上游故障时回退陈旧值，私有接口与所有写操作永不缓存、按凭据哈希隔离；站内图片仅内存短期缓存。
- **手机适配**：应用壳高度由 `visualViewport` 驱动，软键盘弹出或地址栏伸缩时底栏、输入框与弹层始终可见；输入框在手机上统一 16px 避免 iOS 聚焦放大；触控热区 36–44px；返回键 / 浏览器后退先关弹层、再关阅读器、最后才退出；搜索只刷新列表区，输入时不丢焦点；支持下拉刷新、横屏紧凑顶栏、深浅色与安全区适配。
- **移动网络优化**：静态资源与可压缩 JSON 响应支持 Brotli / gzip（≥512 B，尊重 `q=0`），弱 ETag + 304、HEAD 与静态资源 405；CSP 仅允许同源脚本与样式（`style-src` 需 `'unsafe-inline'` 以兼容内联样式属性）；`icons/` 提供 192/512/maskable/apple-touch PNG 图标。
- **前后端契约**：提供 `/api/v1/config`（能力发现）、`/api/v1/health`（版本/缓存统计）与统一错误包 `{error, code, retryAfter?}`；Flutter 端授权页可填写同源代理地址，复用同一后端与缓存。
- **容器化**：`web/Dockerfile` 与 `web/docker-compose.yml` 支持单端口一键部署。

## 隐私与安装包校验

- **默认离线演示**：不访问真实论坛，演示账号、话题与统计均为虚构；真实社区接入需站方书面许可与站方 User API 配置，并由你本人授权（许可要求见水源站点服务条款）。
- **无个人服务器**：没有作者服务器、中转或遥测后端，社区请求直接从设备发往站点；`web/` 的 Node.js 同源代理零第三方依赖，只跑在你自己的机器上。
- **无数据收集**：无统计 SDK、无埋点、无广告、无内购；浏览记录、收藏、草稿、搜索记录只保存在本机并按账号隔离；私有接口与写操作永不缓存、不跨账号共享。
- **凭据安全**：不收集 jAccount 密码；User API Key 经 RSA-2048 + nonce + PKCS#1 在本机内存解密，私钥不落盘；凭据保存在系统安全存储；退出账号先向站方撤销密钥。
- **安装包校验**：`v0.3.4` 附件 `shuiyuan-flow-v0.3.4-arm64.apk`（21,234,710 字节，SHA-256 `c59f281cb9d498034e155fe19be3aed19d4fdaf4a9828619bd55b2c882f32907`）；`scripts/check-apk.py` 校验 ABI 白名单与引擎架构一致性；发布流程见 [发版流程](docs/release.md)。
- **合规红线**：未经许可不得联调真实站点，不得把真实帖子镜像到公开仓库或公开数据库；公开配图只使用离线演示的虚构数据。

## 参与贡献与反馈

遇到 Bug、有好点子，或者顺手想改点代码，都非常欢迎：

- **报 Bug**：通过 [Issues](https://github.com/determine123/shuiyuan-flow/issues) 提交，写清平台、系统版本、应用版本、复现步骤、预期与实际结果，并注明离线演示模式或经许可的真实模式。日志和截图请先移除密钥、Cookie、账号标识与私人内容。
- **提建议**：同样通过 Issue 聊聊平时觉得哪里不顺手。
- **提 PR 共创**：改小 Bug、修文案、调样式可以直接 fork 提 PR；大改动建议先开 Issue 确认方向。提交前请跑对应门禁：`flutter analyze`、`flutter test`、`flutter test qa/browsing_acceptance_test.dart` 与 `cd web && node --test test/*.test.mjs`。贡献流程见 [CONTRIBUTING.md](CONTRIBUTING.md)，协作约定见 [AGENTS.md](AGENTS.md)。
- **AI 辅助写的代码**：欢迎使用，只要你自己跑过、看过改动、确认没问题即可提交。

## 后续计划

1. **Android 优先**：Android arm64 Release APK 已随 `v0.3.4` 发布（离线演示 + Dela 兼容 RSA 授权配置，需 `--dart-define=COMMUNITY_ACCESS_ENABLED=true` 启用真实模式）；下一步在安卓真机复跑验收用例并做 Profile 采样。
2. 在真实桌面窗口（Windows / macOS / Linux）目检宽屏上下文栏、悬停与快捷键，补充 iOS / macOS 宿主验证与可复现构建记录。
3. 取得社区许可并确认接口配置后，完善浏览器授权回调，开展真实账号读取联调。
4. 根据接口许可与实际需求逐步评估图片上传、投票、徽章和通知；这些是规划，尚无完成时间承诺。

## 验证状态

- v0.3.5-preview.7 支持站内跳转和「我的 → 应用更新」。198 项 Flutter 测试、13 项 Node 测试通过。更新安装尚未真机验证。

- v0.3.4 全站新帖分页和图片重试已通过本地模拟请求测试。尚未联调真实站点或在安卓真机验证。

- Android：Debug APK 已在 Android 15 模拟器安装、启动及持久化验证；没有真机 Profile 性能结论。
- Windows：Release 编译、原生集成测试及启动通过（2026-11-07 基线；之后界面刷新与桌面对齐改动尚未在真实桌面宿主复跑）。
- Linux：Release 编译及原生集成测试通过，环境为 WSLg，不能代表独立 Linux 电脑性能（同为 2026-11-07 基线记录）。
- iOS / macOS：已含工程，尚未在对应宿主验证。
- 已知浏览问题已修复并复跑验收：`flutter test qa/browsing_acceptance_test.dart` 7/7 通过（滚动位置保留、搜索错误隔离、320 宽度 200% 字体、横屏长话题等）；`flutter analyze` 0 issues，`flutter test` 163/163 通过（含 Dela 协议对齐、标签流、引用截断与跳楼、媒体地址重写、图片灯箱、内容字号、阅读进度条与「回到顶部」、「我的」页、宽屏上下文栏、键盘快捷键与编辑页 Esc 确认、相对时间格式化、发现流骨架与刷新细进度条、最近搜索、阅读器标题切换与「我」徽标 / 回复标记跳楼、编辑页 Markdown 工具栏与字数统计、圣诞节日主题、消息动态、板块导览、宽屏内嵌阅读、实时 Markdown 预览、紧凑信息流与排序、iOS 平台适配用例）。详见 [浏览体验审计](docs/BROWSING_EXPERIENCE_AUDIT.md) 与 [Dela 协议对齐](docs/DELA_PROTOCOL_ALIGNMENT.md)。2026-12-25 界面视觉刷新与前后端完善（灯箱、字号、限流响应头、并发授权握手、Web 端断开撤销）后复跑同一组门禁结果不变，并离线重新构建 arm64 Release APK（19.9 MB，`check-apk.py --mode release` 为 `PASS`，debug 签名，未在设备安装）；新界面仅用测试环境渲染截图核对排版，灯箱与字号交互仅由 Flutter 测试与无头浏览器脚本验证，未在真机 / 模拟器目检。同日桌面体验对齐（宽屏上下文栏、应用级键盘快捷键、灯箱 ←/→ 与 Esc、搜索键帽与「快捷操作」说明卡）、首页搜索框 Esc 细化（先清空搜索词、再取消焦点）与阅读器阅读进度条 / 「回到顶部」后复跑同一组门禁全部通过（`flutter test` 107/107），并重新离线构建 arm64 Release APK（19.9 MB / 20,839,162 字节，SHA-256 `fb663879079a93e2a2af8513e1dc76efe21dc6bea97ea7e30a3e812b8b8c770e`，`PASS`，debug 签名，未在设备安装）；Windows / Linux 桌面窗口标题与可执行文件信息已静态统一为「源流 · Shuiyuan Flow」（未在桌面宿主编译验证）；桌面快捷键、上下文栏与悬停样式仅由 Flutter 组件测试验证（桌面平台分支用 `debugDefaultTargetPlatformOverride` 模拟），未在真实 Windows / macOS / Linux 窗口目检；`integration_test/desktop_native_test.dart` 已同步新版流程但未在真实桌面宿主实跑。同日前端页面完善（发现流骨架与刷新反馈、最近搜索、阅读器顶栏标题切换与楼层时间 / 徽标 / 回复标记、编辑页 Markdown 工具栏与字数统计）后复跑同一组门禁全部通过（`flutter test` 121/121），并再次离线构建 arm64 Release APK（19.9 MB / 20,905,382 字节，SHA-256 `3fa204a984c8fddfc721a3d9570b72f10b18ad7dfb7ba54b8f9f9cc898ccfb10`，`PASS`，仍为 debug 签名，未在设备安装）；新增交互仅由 Flutter 组件测试验证，未在真机 / 模拟器目检。随后页面继续完善（消息动态与板块导览、宽屏内嵌阅读、编辑页实时 Markdown 预览、紧凑信息流与排序、iOS 平台适配）并重做圣诞节日主题（`lib/christmas.dart` 静态装饰、节日配色与 `ThemeExtension<ShuiyuanSeason>`、应用设置「圣诞节日主题」开关默认开启并持久化 `festive_theme`、发现页节日横幅 / 空状态花环 /「我的」页与宽屏站点概览节日配色）后复跑同一组门禁全部通过（`flutter test` 163/163），并离线重新构建 arm64 Release APK（20.1 MB / 21,234,710 字节，SHA-256 `ec5e96e6cb909d9061b27b2c98a2138a11d78ffd3c1bf01c7c444691835a99a9`，`PASS`，仍为 debug 签名，未在设备安装）；圣诞主题与新增页面仅由 Flutter 组件测试与测试环境渲染截图（文字为占位方块，仅核对布局与装饰）验证，未在真机 / 模拟器或真实桌面窗口目检。随后进行圣诞与五端前端深度融合（iOS 返回图标改用不依赖 `cupertino_icons` 字体包的 Material 尖括号 `Icons.arrow_back_ios_new_rounded`；板块导览增加节日灯串渐变头部与绯红/松绿/暖金/莓果色板；消息动态增加雪花提示卡与松绿提及色），复跑门禁全部通过（全工程 `flutter analyze` 0 issues，`flutter test` 147/147，QA 7/7，`web/` `node --check` 与 `node --test` 10/10），用 `flutter_tester` 加载真实中文字体与 MaterialIcons 输出 20 张多场景截图逐张目检通过（确认 iOS `<` 返回箭头、深浅色板块灯串、设置开关、我的页及经典非圣诞对照均无溢出或缺字），并重新离线构建 arm64 Release APK（20.3 MiB / 21,234,710 字节，SHA-256 `2c9d795ad6a6ac07129306fd78660f2207e2247df1dbcda7958ac55499fa849c`，`check-apk.py` `PASS`，仍为 debug 签名，未在设备安装）；仍未在 Android / iOS / Windows / macOS / Linux 真机或真实桌面窗口目检。
- 手机 Web / PWA：`web/` 客户端（v1.3.0）与同源后端（v1.3.0）已按 `/api/v1` 契约重构。无头 Edge（Chromium）手机模拟视口 320×568、360×740、390×844、430×932、768×1024 及横屏 667×375、844×390 下实测无横向溢出、输入框统一 16px、热区均 ≥36px；旋转与视口收缩（模拟软键盘）后应用壳跟随可视高度；交互脚本验证搜索防抖保持焦点、输入法组合期间不搜索、返回键先关弹层再关阅读器、Esc 关闭、下拉刷新、深色模式，以及内容字号（标准 / 大 / 特大写入 `--content-scale`）与同帖多图灯箱（上一张 / 下一张循环、页码与说明更新）。`node --test web/test/*.test.mjs` 13/13 通过（含并发授权握手、限流响应头与 429 `Retry-After`、撤销接口经代理透传、用户私有接口 `x-cache: BYPASS`、压缩、ETag 304、HEAD/405、CSP、图标与代理压缩用例）。iOS Safari / Android 真机、真实软键盘、离线安装与真实站点撤销调用尚未实测。

详细记录：[Android 验证](docs/VERIFICATION.md) · [原生桌面验证](docs/NATIVE_VALIDATION.md) · [真机 Profile](docs/PHYSICAL_PROFILE.md) · [真实社区接入准备](docs/ANDROID_LIVE_INTEGRATION.md)。报告中提到的本机 `dist/` 与 `artifacts/` 不随 Git 源码上传；公开仓库不能视为已提供所有平台安装包。

## 仓库目录

| 目录 | 职责 |
| --- | --- |
| `lib/` | Flutter 客户端：自适应界面、数据层、主题与圣诞装饰、图片灯箱、快捷键、Markdown 预览、User API Key 授权 |
| `web/` | 零第三方依赖 Node.js 同源代理与 PWA 客户端（v1.3.0） |
| `website/` | 项目官网静态页（GitHub Pages）：瓷白 / 曜暗主题、斜置视觉幕墙 Hero、磨砂卡片功能区、平台下载矩阵与截图灯箱 |
| `qa/` | 浏览体验验收测试（`browsing_acceptance_test.dart` 等） |
| `scripts/` | APK 校验（`check-apk.py`）、发版与本地工具链脚本 |
| `docs/` | 规划、协议对齐、构建、发版、浏览体验审计与[宣传帖素材](docs/PROMO_POST.md)等长期文档 |
| `android/` `ios/` `windows/` `macos/` `linux/` | 五端宿主工程 |
| `.github/workflows/` | CI 门禁、手动构建、tag 发版与官网部署 |

## 运行与测试

需要 Flutter 3.47.9（Dart 3.13+）及对应平台原生构建工具；`web/` 仅需 Node.js。

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d <device-id>
flutter test integration_test/app_test.dart -d <android-emulator-id>
cd web && node server.mjs               # PWA 与同源代理，默认 http://127.0.0.1:4173/
cd web && node --test test/*.test.mjs   # 后端契约、白名单、缓存隔离、陈旧值回退、并发握手、限流头与撤销透传
```

Android 安装与启动复验脚本见 `scripts/verify-android.ps1`，详细说明见 `docs/BUILD.md`。测试状态只以 `docs/VERIFICATION.md` 和原始日志为准。本机已配置独立工具链时，可在 PowerShell 中运行 `. ./scripts/toolchain-local.ps1`，仅为当前终端设置路径；其他电脑请使用自己的 Flutter / Android 工具链。

<details>
<summary>展开源码结构与文档索引</summary>

`lib/forum_api.dart`：仓库接口、Discourse / 同源代理网络适配、虚构演示数据。  
`lib/forum_html.dart`：引用残片清理、`aside.quote` 预处理、站内楼层链接解析与媒体地址重写 / 内容图提取。  
`lib/format.dart`：相对时间格式化（刚刚 / 分钟 / 小时 / 天 / 日期，统一本地时区）。  
`lib/lightbox.dart`：阅读器全屏图片灯箱（滑动、循环切换、双指 / 双击缩放、失败占位、键盘 ←/→ 与 Esc）。  
`lib/shortcuts.dart`：桌面端键盘快捷键绑定、平台判定与提示文案、`appRoute` 路由与键帽 `KeyHint`。  
`lib/context_pane.dart`：宽屏右侧上下文栏（站点概览、分类、热门标签、最近浏览与合规小字）。  
`lib/christmas.dart`：圣诞节日主题的静态原生绘制装饰（松枝灯串 `GarlandLights` 支持自定义灯线与灯泡色板、飘雪背景、圣诞树、花环、雪花与节日色常量）。  
`lib/activity_page.dart`：消息动态页（全部 / 未读 / 提及与回复筛选、本地已读、话题跳转与公告弹窗）。  
`lib/categories_page.dart`：板块导览页（分类卡片与热门标签联动发现流筛选）。  
`lib/markdown_preview.dart`：编辑页实时 Markdown 预览（安全子集渲染、HTML 转义、危险协议降级）。  
`lib/platform_ui.dart`：平台与响应式辅助（宽屏 / 分栏 / 编辑器预览断点、回弹滚动行为、分组容器样式、`adaptiveBackIcon` 平台返回图标）。  
`lib/backend_client.dart`：`/api/v1` 契约解析、可选代理与统一错误包映射。  
`lib/app_state.dart`：本地状态、安全凭据、主题与内容字号偏好、可选代理地址。  
`lib/models.dart`：话题、分类、帖子、草稿模型与时间字段解析。  
`lib/main.dart`：自适应 UI、阅读与编辑流程。  
`lib/shuiyuan_auth.dart`：与 Dela 兼容的 RSA-2048 + nonce User API Key 授权解密。  
`web/server.mjs` + `web/api.js` + `web/app.js`：PWA 移动端与无状态同源代理（契约 v1.3.0）。  
`docs/MVP_PLAN.md`：MVP 边界、功能拆解、页面原型与前后端契约。  
`docs/DELA_PROTOCOL_ALIGNMENT.md`：Flutter 数据层与 Dela 实测协议的对照及未对齐项。  
`docs/ANDROID_LIVE_INTEGRATION.md`：真实社区接入准备与个人中心接口的未验证说明。  
`docs/PROMO_POST.md`：面向水源社区的宣传帖素材（标题、正文、更新日志与发布口径），配图在 `docs/images/promo/`。  
`AGENTS.md` + `cliff.toml` + `CHANGELOG.md`：AI/贡献者约定、变更日志生成与版本记录。  
`.github/workflows/`：`ci.yml` 门禁、`build.yml` 五端手动构建、`release.yml` tag 发版、`pages.yml` 官网部署。

**仓库工程化**：已补齐便于协作与审查的骨架——`AGENTS.md` 约定、`CHANGELOG.md` + `git-cliff` 配置、[开发环境](docs/development.md)与[发版流程](docs/release.md)、CI 门禁与 `v*` tag 自动发版、Release 说明模板、Issue / PR 模板与 VS Code 配置。发版前门禁由 `ci.yml` 执行（`flutter analyze`、`flutter test`、浏览体验验收、`node --test`），tag 触发 `release.yml` 构建 arm64 Release APK 并按模板创建 Release；`scripts/check-apk.py` 同时支持 debug 与 release 产物的 ABI 校验。变更日志由 Conventional Commits 经 `cliff.toml` 分组生成，人工审阅后入库。

</details>

## 设计与技术

- **跨设备阅读**：根据窗口宽度切换导航方式，保持发现、收藏、草稿和「我的」的使用路径一致（设置收进「我的 → 应用设置」）。
- **可恢复的编辑**：草稿本地保存，返回时保护未保存内容；外部链接先确认再打开。
- **分层实现**：`ForumRepository` 隔离演示数据与 Discourse 接口，`AppState` 管理账号、本地内容和主题，Flutter 页面负责呈现与交互。
- **技术栈**：Flutter / Dart、Material 3、ChangeNotifier、`http`、`flutter_widget_from_html_core`、`shared_preferences`、`flutter_secure_storage`、`url_launcher` 与 `pointycastle`（本地 RSA-2048 授权解密）。
- **Android 原生**：Edge-to-edge 系统栏配色、Android 12+ 原生启动屏与深色启动背景、Android 13+ 预测式返回与刘海安全区适配（参考 fluxdo 的原生窗口与主题组织方式）。
- **访问与隐私**：默认离线；启用真实接入需要许可与用户授权。客户端不收集 jAccount 密码，凭据保存在系统安全存储中。

## 如何理解与 fluxdo 的关系

[FluxDO](https://github.com/Lingyan000/fluxdo) 面向 Linux.do，源流面向水源社区。源流参考其跨平台产品组织与阅读体验方向，在本仓库独立实现轻量核心，使用自己的界面、数据层与演示内容。

上游 README 介绍的图片管理、通知、投票、徽章、分块渲染与代理等能力，不能据此视为源流已经具备。当前源流有 HTML 阅读和楼层分批请求，但没有移植上游的 HTML 分块渲染、专用图片缓存、MessageBus 通知或 Rust 网络代理。上游使用的 Riverpod、Dio 等技术也不是本项目当前的实现栈。

## 参考与许可证

参考 [Lingyan000/fluxdo](https://github.com/Lingyan000/fluxdo)（GPL-3.0），固定参考提交 `bc5a04b0fc09bde915415e2ab345bc24c8c8146c`。参考其 Flutter 五端工程组织、自适应界面与 Discourse 客户端分层思路，本工程独立实现轻量核心；未引入上游 Rust 代理、Linux.do 积分系统、Cloudflare 绕过逻辑或遥测服务。上游名称和图标不作为本产品身份使用。

本工程采用 GPL-3.0，参见 `LICENSE`。Flutter 与第三方包版权归各自作者，应用内提供开源许可证页。本项目不代表水源社区或上海交通大学官方。
