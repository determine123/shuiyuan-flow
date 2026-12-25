# AGENTS.md

源流 · Shuiyuan Flow 是面向上海交通大学水源社区（Discourse）的**非官方** Flutter 客户端，主线为 Android，同时保留 iOS / Windows / macOS / Linux 工程；`web/` 是同源代理 + PWA 过渡通道，共用 `/api/v1` 契约。

给 AI 助手与贡献者的最短约定。完整背景见 [README](README.md)、[MVP 规划](docs/MVP_PLAN.md)、[开发环境](docs/development.md)、[参与开发](CONTRIBUTING.md)。

## 仓库结构

```
lib/
  main.dart              页面、导航、自适应骨架与交互
  app_theme.dart         主题配色、字体层级、组件样式与自绘品牌标记 BrandMark
  shortcuts.dart         桌面端键盘快捷键绑定、平台判定、appRoute 与键帽 KeyHint
  context_pane.dart      宽屏右侧上下文栏（站点概览 / 分类 / 热门标签 / 最近浏览）
  app_state.dart         ChangeNotifier 状态、账号作用域与本地数据
  models.dart            话题 / 楼层 / 分类 / 账号与个人统计等数据模型
  forum_api.dart         ForumRepository / DiscourseRepository，隔离演示与真实接口
  forum_html.dart        引用残片清理、aside.quote 预处理、站内楼层链接解析与媒体地址重写
  lightbox.dart          阅读器全屏图片灯箱（滑动、循环切换、缩放、失败占位）
  shuiyuan_auth.dart     RSA-2048 + nonce + PKCS#1 授权解密（私钥仅内存）
  backend_client.dart    /api/v1/config 能力发现、代理 URL 与统一错误解析
web/
  server.mjs             Node 零依赖同源代理（白名单、限流、缓存、授权握手）
  app.js api.js data.js  PWA 前端与离线演示数据
  index.html styles.css sw.js manifest.webmanifest icon.svg
  icons/                 PWA PNG 图标（192 / 512 / maskable / apple-touch）
  Dockerfile docker-compose.yml
  test/server.test.mjs   服务端契约与缓存隔离测试
android/app/src/main/    原生启动屏、深浅色主题、预测式返回与安全区资源
docs/                    长期参考文档（规划、契约、验证记录、开发与发版）
test/                    Dart 单元与组件测试
qa/                      浏览体验专项验收用例（不修改生产实现）
integration_test/        原生与真机采样入口
scripts/                 构建 / APK 检查 / 图标 / 本地工具链脚本
.github/workflows/       CI 门禁、五端构建与 tag 发版
```

## 命令

```sh
# Flutter（3.47.9 / Dart 3.13.7）
flutter pub get
flutter analyze
flutter test
flutter test qa/browsing_acceptance_test.dart
flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true

# Web 服务（Node >= 18，零第三方依赖）
cd web
node server.mjs                       # http://127.0.0.1:4173/
node --test test/*.test.mjs
docker compose up --build             # 单端口 4173

# 发版与变更日志（见 docs/release.md）
git cliff --tag v0.2.0 --output CHANGELOG.md
```

`flutter analyze` 排除 `web/` 与原生工程目录（见 `analysis_options.yaml`），Web 侧由 `node --test` 与 `node --check` 覆盖。

## 约定

- **提交信息**：Conventional Commits（`feat:` / `fix:` / `docs:` / `test:` / `chore:` / `refactor:` / `perf:` / `ci:`），可带范围如 `feat(web):`。`cliff.toml` 按此分组生成 [CHANGELOG.md](CHANGELOG.md)。
- **文档**：`docs/` 只放长期参考（规划、契约、验证记录、入口文档）；会话过程、诊断输出、方案草稿不入库。功能与测试记录必须区分「实际运行 / 静态检查 / 未验证」，不把未验证写成已通过。
- **文档与注释语言**：中文；描述功能本身，不写「仿 XX」「XX 式」等特指其他产品的说法。
- **状态管理**：`AppState` + ChangeNotifier；不要引入 Riverpod / Bloc 等新框架。`web/` 保持零第三方依赖。
- **凭据**：User API Key 只存系统安全存储（Flutter）/ 浏览器本地（Web）；Node 代理不落盘密钥、不缓存私有接口；私钥仅内存。禁止收集 jAccount 密码。
- **站点协议**：Discourse User API Key 协议细节（`/site.json`、分类 slug、`post_ids[]` 重复键每批 ≤100、20 次/60 秒额度、密钥撤销）参考 [Chang-Yo/Dela](https://github.com/Chang-Yo/Dela) 已跑通的实现，对照记录见 `docs/DELA_PROTOCOL_ALIGNMENT.md`，以 `docs/MVP_PLAN.md` 契约为准；新增接口先确认是否在代理白名单内，错误统一为 `{error, code, retryAfter?}`。
- **缓存**：缓存键必须包含凭据哈希，未授权与已授权请求不得共享缓存；写操作、`/session/current.json`、`/notifications`、`/u/*`、`/topics/created-by/*` 永不缓存。
- **跨平台**：改动自适应骨架时同时评估手机（底部导航、安全区）与桌面（侧栏 + 上下文栏）；真实视觉变化需维护者确认。
- **依赖**：新增或升级依赖先确认稳定版，不得擅自修改 SDK 约束；同步提交 `pubspec.lock` 与受影响的平台 `generated_plugin_*` 文件。

## 测试与验证

- 选择能覆盖改动的最小检查：相关测试文件 + `flutter analyze`；改动 `web/` 时加 `node --test web/test/*.test.mjs`。
- 提交前门禁由 `.github/workflows/ci.yml` 执行：`flutter analyze`、`flutter test`、`qa/browsing_acceptance_test.dart`、`node --test`、`node --check`。
- 验收口径见 `docs/MVP_PLAN.md` 第 5 节；历史验证记录见 `docs/VERIFICATION.md`、`docs/NATIVE_VALIDATION.md`、`docs/BROWSING_EXPERIENCE_AUDIT.md`、`docs/DELA_PROTOCOL_ALIGNMENT.md`。
- 不要隐藏失败的验收用例来换取「全绿」；预期失败需在 QA 文档中列出基线。

## 合规红线

- 本项目与水源社区官方无直接关联；默认离线演示，数据均为虚构。
- 真实社区接入需站方书面许可与用户授权，未经许可不得联调真实站点，不得把真实帖子镜像到公开仓库或公开数据库。
- 不提交凭据、Cookie、签名私钥、真实社区帖子或个人测试数据；测试用虚构数据或本地 Mock。任何真实写操作需独立明确授权与指定测试区域。
- 贡献代码按仓库 GPL-3.0 许可提供，保留第三方来源与版权说明。
