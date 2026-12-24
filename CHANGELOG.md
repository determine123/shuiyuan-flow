# Changelog

源流 · Shuiyuan Flow 的版本变更记录。格式遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，提交信息遵循 Conventional Commits，可由 `git cliff` 按 `cliff.toml` 生成（见 [发版流程](docs/release.md)）。

版本号取自 `pubspec.yaml`（`0.2.0+2`），Git tag 使用 `vX.Y.Z`。

## [Unreleased]

暂无待发布变更。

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
