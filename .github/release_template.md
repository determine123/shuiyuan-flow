## 源流 · Shuiyuan Flow vVERSION

面向上海交通大学水源社区的**非官方**现代化移动与桌面客户端（Flutter）。本版本主线为 Android，手机阅读与桌面浏览共用同一套自适应界面。

> 本项目与水源社区官方无直接关联。默认运行离线演示模式，数据均为虚构；真实社区接入需站方书面许可、Discourse User API 配置与用户授权。许可要求见 https://shuiyuan.sjtu.edu.cn/tos 。

### 下载

| 平台 | 附件 | 说明 |
| --- | --- | --- |
| Android | `shuiyuan-flow-vVERSION-arm64.apk` | arm64-v8a，minSdk 24 / targetSdk 36 |

- 当前 APK 为 **debug 签名**，可侧载安装，不是商店发行签名；升级安装需保持同一签名。
- 安装包不随 Git 源码入库，仅通过 Release 附件分发；源码仓库不代表已提供五个平台的安装包。
- Web / PWA 过渡通道：`cd web && node server.mjs` 或 `docker compose up --build`，同源服务默认 `http://127.0.0.1:4173/`。

### 本版本包含

- Flutter 客户端：自适应导航、话题流 / 分类 / 标签 / 搜索 / 楼层阅读与跳楼、全屏图片灯箱、内容字号三档、收藏与草稿、「我的」个人中心、深浅色主题。
- User API Key 授权（RSA-2048 + nonce + PKCS#1），凭据存系统安全存储，断开时先撤销密钥；`/api/v1/config` 能力发现与统一错误包。
- Web 同源代理与 PWA 客户端 v1.3.0：白名单转发、并发授权握手、图片代理、20 次/60 秒限流与 `X-RateLimit-*` / 429 `Retry-After` 响应头、凭据隔离缓存与陈旧值回退、静态资源与 JSON 压缩、内容字号、多图灯箱与断开撤销。
- Android 原生启动屏、Edge-to-edge 系统栏、预测式返回与安全区适配。

### 快速体验

1. 在 Release 附件下载 `shuiyuan-flow-vVERSION-arm64.apk`（arm64-v8a，Android 7.0+，minSdk 24 / targetSdk 36）。
2. 允许安装未知来源应用后侧载安装；当前为离线演示模式，内容均为虚构数据。
3. 如需真实社区账号登录，需站方书面许可与 User API 配置（默认不在离线演示中启用）。
4. 本版本为 **debug 签名**，不是商店正式发行签名；升级安装需保持同一签名。

完整变更见 [CHANGELOG.md](https://github.com/determine123/shuiyuan-flow/blob/main/CHANGELOG.md)，契约见 [MVP 规划](https://github.com/determine123/shuiyuan-flow/blob/main/docs/MVP_PLAN.md)。

### 验证状态

- `flutter analyze` 0 issues；`flutter test`；`qa/browsing_acceptance_test.dart`；`node --test web/test/*.test.mjs` 由 CI 门禁执行。
- 尚未完成：安卓真机 Profile 性能采样、iOS / macOS 宿主验证、正式 release keystore 签名、真实站点联调。
- 性能与体验结论以实际设备与测试记录为准，见 [浏览体验审计](https://github.com/determine123/shuiyuan-flow/blob/main/docs/BROWSING_EXPERIENCE_AUDIT.md)。

### 反馈

问题与建议请提交 [Issue](https://github.com/determine123/shuiyuan-flow/issues)。请勿在 Issue 中粘贴凭据、Cookie 或真实社区帖子。

基于 [GPL-3.0](https://github.com/determine123/shuiyuan-flow/blob/main/LICENSE) 开源。
