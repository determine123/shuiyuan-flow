# 开发环境与日常命令

根 README 只保留最短体验路径；本文集中说明工程化细节。约定与合规红线见 [AGENTS.md](../AGENTS.md)，参与流程见 [CONTRIBUTING.md](../CONTRIBUTING.md)。

## 分层约定

| 层 | 位置 | 职责 |
| --- | --- | --- |
| 客户端 | `lib/` | Flutter 页面、`AppState` 状态、`ForumRepository` 数据层、授权与后端客户端 |
| 原生 | `android/` `ios/` `windows/` `macos/` `linux/` | 平台工程与启动屏、主题、窗口适配；生成文件随依赖变更同步提交 |
| 代理与 PWA | `web/` | Node 零依赖同源服务 + 手机 Web 客户端，共用 `/api/v1` 契约 |
| 测试 | `test/` `qa/` `integration_test/` `web/test/` | 单元/组件、浏览体验验收、原生集成采样、服务端契约 |
| 工具 | `scripts/` `.github/workflows/` | 构建检查、CI 门禁、五端构建与 tag 发版 |
| 文档 | `docs/` | 长期参考：规划、契约、验证记录、开发与发版 |

不引入 mise / melos / Riverpod / Dio / Rust 等上游项目使用的重型工具链；保持 Flutter 主线 + Node 零依赖后端。

## 工具链

- Flutter 3.47.9 / Dart 3.13.7（`.fvmrc` 与 CI 固定版本），Android 需 JDK 17、Android SDK 36 与 build-tools 36.0.0。
- Node >= 18，`web/` 无任何第三方依赖，不需要 `npm install`。
- 桌面依赖见 [构建说明](BUILD.md)：Windows 需 VS C++ 工作负载；Linux 需 clang / cmake / ninja / GTK / libsecret。
- 国内网络可用 `PUB_HOSTED_URL=https://pub.flutter-io.cn flutter pub get` 加速依赖解析。

## 快速开始

```bash
# 1. Flutter 客户端
flutter pub get
flutter analyze
flutter test
flutter run                       # 默认离线演示模式

# 2. Web 服务（另开终端）
cd web
node server.mjs                   # http://127.0.0.1:4173/
# 同一局域网手机访问：HOST=0.0.0.0 PORT=4173 node server.mjs

# 3. 容器化（可选）
cd web && docker compose up --build
```

Web 服务与 Flutter 客户端通过 `/api/v1/config` 发现能力：在 Flutter 设置页填写同源代理地址，或在启动时传入 `BACKEND_URL`，即可复用同一套白名单、限流与缓存规则。

## 日常检查（提交前最小集合）

```bash
flutter analyze
flutter test
flutter test qa/browsing_acceptance_test.dart
cd web && node --check server.mjs && node --test test/*.test.mjs
```

选择能覆盖改动的最小检查：改 `lib/` 跑相关 Dart 测试 + `flutter analyze`；改 `web/` 跑 `node --test`；改自适应骨架补跑 `qa/browsing_acceptance_test.dart`。全量五端构建由手动 workflow 承担，本地不必默认执行。

CI 门禁（`.github/workflows/ci.yml`）在 push 与 PR 上执行同一组检查；`.github/workflows/build.yml` 仍为手动触发的五端构建矩阵，不会自动发布或推送仓库。

## 真实社区联调

默认离线，演示数据均为虚构。取得站方书面许可后：

```bash
flutter run --dart-define=COMMUNITY_ACCESS_ENABLED=true
flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true
```

在「我的 → 应用设置 → 社区连接」填入 Discourse User API Key 与 Client ID（RSA 授权或手动回填），密钥仅存系统安全存储。协议细节（`/site.json`、分类 slug、`post_ids[]` 重复键每批 ≤100、20 次/60 秒额度、429 退避、密钥撤销）见 [MVP 规划](MVP_PLAN.md)、[Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md) 与 [真实社区接入准备](ANDROID_LIVE_INTEGRATION.md)。许可要求参考 https://shuiyuan.sjtu.edu.cn/tos 。

## 常见注意点

- `analysis_options.yaml` 排除 `web/` 与原生工程目录，Web 侧语法由 `node --check` 覆盖。
- Windows 检出可能出现 LF → CRLF 提示，属 Git 换行转换，不影响内容；不要因此批量重写文件。
- `qa/` 只放重现与验收用例，不修改生产实现；`integration_test/` 采样结束可能卸载应用，请使用测试专用模拟器并备份数据。
- APK 为测试签名时，升级安装需保持同一签名；旧版签名冲突需先导出数据，不自动卸载用户应用。
