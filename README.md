# 源流 · Shuiyuan Flow

[![CI 门禁](https://github.com/determine123/shuiyuan-flow/actions/workflows/ci.yml/badge.svg)](https://github.com/determine123/shuiyuan-flow/actions/workflows/ci.yml) [![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE) [![Release](https://img.shields.io/github/v/release/determine123/shuiyuan-flow?include_prereleases)](https://github.com/determine123/shuiyuan-flow/releases)

面向上海交通大学水源社区的非官方现代化移动与桌面客户端，基于 Flutter 开发，目标覆盖 Android、iOS、Windows、macOS、Linux，让手机阅读与桌面浏览拥有一致、自然的体验。

“流畅、优雅”是项目的设计目标。当前以离线 MVP 验证阅读、内容整理与跨平台交互，性能结论以实际设备和测试记录为准。

[项目介绍](https://determine123.github.io/note/writing/2026-11-07-shuiyuan-flow/) · [MVP 规划与前后端契约](docs/MVP_PLAN.md) · [开发环境](docs/development.md) · [发版流程](docs/release.md) · [变更日志](CHANGELOG.md) · [构建指南](docs/BUILD.md) · [AGENTS.md](AGENTS.md) · [反馈问题](https://github.com/determine123/shuiyuan-flow/issues) · [参与开发](CONTRIBUTING.md)

默认运行**离线体验模式**，数据均为虚构，不访问真实论坛。真实社区需要书面许可、站方 User API 配置和用户授权。

> 当前是开发中的离线 MVP，不是水源官方客户端，也不是 fluxdo 的完整移植。尚未取得真实社区接入许可，未完成真实站点联调。

## 验证状态

- Android：Debug APK 已在 Android 15 模拟器安装、启动及持久化验证；没有真机 Profile 性能结论。
- Windows：Release 编译、原生集成测试及启动通过。
- Linux：Release 编译及原生集成测试通过，环境为 WSLg，不能代表独立 Linux 电脑性能。
- iOS / macOS：已含工程，尚未在对应宿主验证。
- 已知浏览问题已修复并复跑验收：`flutter test qa/browsing_acceptance_test.dart` 7/7 通过（滚动位置保留、搜索错误隔离、320 宽度 200% 字体、横屏长话题等）；`flutter analyze` 0 issues，`flutter test` 34/34 通过。详见 [浏览体验审计](docs/BROWSING_EXPERIENCE_AUDIT.md)。
- 手机 Web / PWA：`web/` 客户端与同源后端已按 `/api/v1` 契约重构，桌面浏览器手机视口下已验证首页、阅读器、收藏、设置与主题交互；后端契约与缓存测试 `node --test web/test/*.test.mjs` 5/5 通过。

详细记录：[Android 验证](docs/VERIFICATION.md) · [原生桌面验证](docs/NATIVE_VALIDATION.md) · [真机 Profile](docs/PHYSICAL_PROFILE.md) · [真实社区接入准备](docs/ANDROID_LIVE_INTEGRATION.md)。报告中提到的本机 `dist/` 与 `artifacts/` 不随 Git 源码上传；公开仓库不能视为已提供所有平台安装包。

## 功能

- 自适应手机底部导航 / 桌面侧边导航，Material 3，深浅色与系统主题。
- 话题列表、分类筛选、搜索、防抖与过期响应保护、分页、下拉刷新。
- HTML 帖子阅读、长话题分批加载、外部链接确认。
- 本地收藏、草稿保存 / 修改 / 删除、返回保护、重启恢复。
- 真实接口适配：User API Key 校验、读取、创建话题、回复、点赞。
- 凭据使用系统安全存储；真实账号与演示数据分开保存。
- 无分析上报、无广告、无上游自动更新、无密码收集。

当前未实现：浏览器自动回调跳转（现为复制密文回填）、图片上传、投票、徽章、私信、实时推送。真实接口尚未与水源站方联调。

## 设计与技术

- **跨设备阅读**：根据窗口宽度切换导航方式，保持发现、收藏、草稿和设置的使用路径一致。
- **可恢复的编辑**：草稿本地保存，返回时保护未保存内容；外部链接先确认再打开。
- **分层实现**：`ForumRepository` 隔离演示数据与 Discourse 接口，`AppState` 管理账号、本地内容和主题，Flutter 页面负责呈现与交互。
- **技术栈**：Flutter / Dart、Material 3、ChangeNotifier、`http`、`flutter_widget_from_html_core`、`shared_preferences`、`flutter_secure_storage`、`url_launcher` 与 `pointycastle`（本地 RSA-2048 授权解密）。
- **Android 原生**：Edge-to-edge 系统栏配色、Android 12+ 原生启动屏与深色启动背景、Android 13+ 预测式返回与刘海安全区适配（参考 fluxdo 的原生窗口与主题组织方式）。
- **访问与隐私**：默认离线；启用真实接入需要许可与用户授权。客户端不收集 jAccount 密码，凭据保存在系统安全存储中。

## 如何理解与 fluxdo 的关系

[FluxDO](https://github.com/Lingyan000/fluxdo) 面向 Linux.do，源流面向水源社区。源流参考其跨平台产品组织与阅读体验方向，在本仓库独立实现轻量核心，使用自己的界面、数据层与演示内容。

上游 README 介绍的图片管理、通知、投票、徽章、分块渲染与代理等能力，不能据此视为源流已经具备。当前源流有 HTML 阅读和楼层分批请求，但没有移植上游的 HTML 分块渲染、专用图片缓存、MessageBus 通知或 Rust 网络代理。上游使用的 Riverpod、Dio 等技术也不是本项目当前的实现栈。

## 手机浏览器直接体验（Web / PWA）

参考 [Chang-Yo/Dela](https://github.com/Chang-Yo/Dela) 已跑通的水源社区协议，本仓库新增了 `web/` 移动端 Web 客户端：无需安装 Flutter 或 APK，手机浏览器打开链接即可阅读，可添加到主屏幕像 App 一样使用。

**定位说明**：项目主线仍是 Flutter 的 Android 应用，手机与桌面共用同一套自适应 UI；`web/` 是正式 APK 交付前的过渡与验证通道。这里已跑通的站点适配、楼层分批、HTML 消毒、滚动位置恢复与搜索错误隔离等阅读体验，需要回流到 Flutter 端，才能让五端体验一致。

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
- **前后端契约**：提供 `/api/v1/config`（能力发现）、`/api/v1/health`（版本/缓存统计）与统一错误包 `{error, code, retryAfter?}`；Flutter 端授权页可填写同源代理地址，复用同一后端与缓存。
- **容器化**：`web/Dockerfile` 与 `web/docker-compose.yml` 支持单端口一键部署。

## 获取与体验

当前 GitHub 交付为源码，尚未发布 GitHub Release 安装附件。可以按下方命令运行离线演示；源码包含五端工程，不代表五端安装包均已完成。不要使用 fluxdo 的安装包或 AltStore 源安装源流，它们属于不同项目。

在正式 Android APK 交付前，临时体验可用 `web/` 客户端：本地起服务后同一 Wi-Fi 访问，或将其发布为在线分享链接，手机浏览器打开即可「添加到主屏幕」。在线链接通过托管发布生成，不随本仓库源码固定，以实际分享到的地址为准。

## 后续计划

1. **Android 优先**：已在本机 D 盘构建可安装的 Release APK（离线演示 + Dela 兼容 RSA 授权配置，需 `--dart-define=COMMUNITY_ACCESS_ENABLED=true` 启用真实模式）；下一步复跑验收用例并在安卓真机验证。
2. 在具备安卓真机后执行 Profile 采样，完善桌面输入、焦点与窗口交互验证，补充 iOS / macOS 宿主验证与可复现构建记录。
3. 取得社区许可并确认接口配置后，完善浏览器授权回调，开展真实账号读取联调。
4. 根据接口许可与实际需求逐步评估图片上传、投票、徽章和通知；这些是规划，尚无完成时间承诺。

## 运行与测试

需要 Flutter 3.47.9（Dart 3.13+），以及对应平台原生构建工具。

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d <device-id>
flutter test integration_test/app_test.dart -d <android-emulator-id>
cd web && node --test test/*.test.mjs   # 后端契约、白名单、缓存隔离与陈旧值回退
```

Android 安装与启动复验脚本见 `scripts/verify-android.ps1`，详细说明见 `docs/BUILD.md`。测试状态只以 `docs/VERIFICATION.md` 和原始日志为准。

本机已配置独立工具链时，可在 PowerShell 中运行 `. ./scripts/toolchain-local.ps1`，仅为当前终端设置路径。该脚本路径对应本次工作电脑，其他电脑请使用自己的 Flutter / Android 工具链。

## 源码结构

`lib/forum_api.dart`：仓库接口、Discourse / 同源代理网络适配、虚构演示数据。  
`lib/backend_client.dart`：`/api/v1` 契约解析、可选代理与统一错误包映射。  
`lib/app_state.dart`：本地状态、安全凭据与可选代理地址。  
`lib/models.dart`：话题、分类、帖子、草稿模型。  
`lib/main.dart`：自适应 UI、阅读与编辑流程。  
`lib/shuiyuan_auth.dart`：与 Dela 兼容的 RSA-2048 + nonce User API Key 授权解密。  
`web/server.mjs` + `web/api.js` + `web/app.js`：PWA 移动端与无状态同源代理（契约 v1.1.0）。  
`docs/MVP_PLAN.md`：MVP 边界、功能拆解、页面原型与前后端契约。  
`AGENTS.md` + `cliff.toml` + `CHANGELOG.md`：AI/贡献者约定、变更日志生成与版本记录。  
`.github/workflows/`：`ci.yml` 门禁、`build.yml` 五端手动构建、`release.yml` tag 发版。

## 仓库工程化

参考 [Lingyan000/fluxdo](https://github.com/Lingyan000/fluxdo) 的仓库组织方式，补齐了便于协作与审查的骨架：`AGENTS.md` 约定、`CHANGELOG.md` + `git-cliff` 配置、拆分后的[开发环境](docs/development.md)与[发版流程](docs/release.md)、CI 门禁与 `v*` tag 自动发版、Release 说明模板、Issue / PR 模板与 VS Code 配置。

发版前门禁由 `ci.yml` 执行（`flutter analyze`、`flutter test`、浏览体验验收、`node --test`），tag 触发 `release.yml` 构建 arm64 Release APK 并按模板创建 Release；`scripts/check-apk.py` 同时支持 debug 与 release 产物的 ABI 校验。变更日志由 Conventional Commits 经 `cliff.toml` 分组生成，人工审阅后入库。

这一层只借鉴工程化做法，不引入上游的 mise / melos / Riverpod / Dio / Rust 等工具链；根 README 保留最短体验路径，工程细节放在 `docs/`。

## 参考与许可证

参考 [Lingyan000/fluxdo](https://github.com/Lingyan000/fluxdo)（GPL-3.0），固定参考提交 `bc5a04b0fc09bde915415e2ab345bc24c8c8146c`。参考其 Flutter 五端工程组织、自适应界面与 Discourse 客户端分层思路，本工程独立实现轻量核心；未引入上游 Rust 代理、Linux.do 积分系统、Cloudflare 绕过逻辑或遥测服务。上游名称和图标不作为本产品身份使用。

本工程采用 GPL-3.0，参见 `LICENSE`。Flutter 与第三方包版权归各自作者，应用内提供开源许可证页。本项目不代表水源社区或上海交通大学官方。

## 问题反馈

欢迎通过 [Issues](https://github.com/determine123/shuiyuan-flow/issues) 提交问题。请说明平台、系统版本、应用版本、复现步骤、预期与实际结果，并注明演示模式或经许可的真实模式。日志和截图请先移除密钥、Cookie、账号标识与私人内容。贡献流程见 [CONTRIBUTING.md](CONTRIBUTING.md)。
