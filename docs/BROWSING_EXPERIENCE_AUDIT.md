# 水源客户端浏览体验审计

日期：2026-11-07（Asia/Shanghai）。对象：源流 0.2.0+2，生产源码基线 `0c1114b0ec7c6830726c61e317bb08c16a33ffdc`。

结论：基础浏览可用，当前体验验收未全部通过；不能据此宣称已经提供稳定流畅、完善的移动和桌面论坛体验。本次只增加测试与报告，没有修改生产实现，也没有替换交付 APK。

## 与 fluxdo 的关系

当前源流是参考 fluxdo 架构独立实现的轻量 MVP。它不是完整移植的 fluxdo，也未继承上游的全部渲染、图片缓存和实时通知能力。上游 README 中的性能目标不能作为本客户端的测试结果。[参考项目说明](https://github.com/Lingyan000/fluxdo/blob/main/README.md)

## 体验验收：7 项中 5 项通过，2 项失败

已通过：

- 500 条合成话题可滚动；打开话题再返回，列表位置保留。
- 320×720 逻辑尺寸、系统字体 200% 下，首页未出现布局溢出。
- 1280×800 逻辑尺寸下侧栏出现，40 楼合成长话题可阅读和滚动。
- 初次网络加载失败显示错误，并可通过重试恢复。
- 搜索请求乱序返回时，仅显示最后一个关键词对应的结果。

已复现的问题：

1. **切换标签丢失浏览位置。** 将发现页滚动到 1000 px，切至收藏再回发现，偏移变为 0 px。切换标签会重新挂载列表，未设置独立的滚动位置保存机制。相关位置：`lib/main.dart:305`、`lib/main.dart:422`。建议为各页增加稳定的 PageStorageKey 或独立控制器，并分别保存位置。
2. **新搜索失败后混入旧结果。** 输入一个新关键词并模拟接口失败，旧话题“合成测试话题 0000”仍显示在页面中。错误分支仅设置错误文字；列表不为空时继续渲染原有数据，未标示其所属查询。相关位置：`lib/main.dart:151`、`lib/main.dart:190`、`lib/main.dart:412`。建议按查询隔离结果：新查询失败时显示专属错误与重试；普通刷新失败时可保留旧数据，但应明确提示来源与状态。

这些是当前交付版本的可重复失败，不是已经修复的项目。`qa/browsing_acceptance_test.dart` 保留对应断言；执行该审计测试预期会得到非零退出码。原有 28 项回归测试通过并不覆盖这两项体验要求。

## Android 滚动诊断采样

环境：Android 15 / API 35 / x86_64、WHPX、SwiftShader 软件渲染、720×1560 / 280 dpi、Debug 模式。测试期间释放了本次任务的后台 Java 构建进程；记录的宿主机可用物理内存约 1.5 GiB。未进行宿主资源的严格隔离。

数据全部为离线合成内容，不访问真实水源。每个阶段执行 4 次向上 fling，采样前段滚动；并非完整遍历全部条目。通过 `SchedulerBinding.addTimingsCallback` 收集 FrameTiming。

- **500 话题数据集**：209 帧；build P50 3.298 ms、build P95 36.528 ms、raster P95 88.824 ms；197 个样本的 build 或 raster 大于 16.67 ms。
- **40 楼长话题数据集**：210 帧；build P50 2.375 ms、build P95 25.144 ms、raster P95 56.201 ms；185 个样本的 build 或 raster 大于 16.67 ms。
- 合成首页从 pumpWidget 到首次 pumpAndSettle 结束约 3434 ms。这是测试应用内部加载与布局耗时，不是 Android 冷启动时间。

以上结果提示该 Debug 软件渲染环境中存在明显的帧预算超限，不能据此计算真实掉帧率或认定真机发布版同样卡顿。采样用例“通过”只表示成功完成操作并取得非空样本，不代表性能达标。Flutter 官方建议在真实设备的 profile 模式下分析性能；模拟器行为不能代表真机。[Flutter 性能分析说明](https://docs.flutter.dev/perf/ui-performance)

## 正常 APK 复测

采样测试结束后，已重新安装原有正常 APK，并逐字节恢复测试前的 SharedPreferences XML；测试前后交付 APK 的 SHA-256 保持一致：

`08fe31cee79f4ac4740d7c18603ba92b6e61b14abf51034efd99e4156ad7c7e4`

在系统与磁盘缓存已预热、保留本地数据的条件下，执行 3 次强制结束进程后启动：5419 ms、5195 ms、5024 ms，均为 `Status: ok` / `LaunchState: COLD`。这不是首次安装启动或 Release 真机性能测试。最后一次进程日志未发现应用致命异常或 RenderFlex 溢出，首页截图已目视确认。

## 尚不能覆盖的体验

- 真实水源登录、网络延迟、权限差异和生产数据尚未联调；当前构建默认离线。
- 演示模式不加载外部图片、音视频，因此尚未验证图片密集话题、网络图片缓存与失败恢复的体验。
- 桌面检查是 Flutter 组件尺寸模拟，不是 Windows/macOS/Linux 原生安装、键鼠、HiDPI 或多显示器实测。
- iOS 尚未在模拟器或真机验证。
- “优雅”包含视觉一致性、易用性和用户偏好。当前主题、信息层级和自适应导航具备基础，但两项复现问题会打断阅读连续性，不能只凭界面截图判定整体体验成熟。

## 复现与证据

```sh
flutter test qa/browsing_acceptance_test.dart --no-pub --reporter expanded
flutter test integration_test/browsing_metrics_test.dart -d <android-emulator-id> --no-pub --reporter expanded -v
```

原始文件：`artifacts/ux/acceptance.txt`、`native-metrics.txt`、`metrics.json`、`cold-start.json`、`cold-start-*.txt`、`restored-runtime.txt`、`restored-home.png`。采样集成测试框架结束时会卸载测试应用；本次已备份并恢复测试模拟器的原始数据。复跑时请使用专用测试模拟器，不要直接用于个人设备。

建议处理顺序：先修复两项阅读连续性问题，再用真实 Android/iOS 设备执行 profile 性能测试，覆盖真实图片和长会话；最后补齐各桌面系统的原生交互验收。完成这些之前，对外描述宜为“支持基础浏览的 Flutter 跨平台 MVP，持续优化阅读体验”。

## 后续修复记录（2026-12-24）

针对上述两项复现问题已修改 `lib/main.dart`：

1. **列表位置恢复**：首页 `ListView` 增加 `PageStorageKey` 与常驻 `_HomePageState` 的 `ScrollController`；切换标签时保存偏移，回到发现页后在下一帧恢复并 clamp 到当前最大滚动范围。
2. **搜索错误隔离**：记录最近一次成功加载对应的查询词与分类；当搜索词或分类发生变化时清空旧结果，新查询失败只显示该查询的错误与重试，普通刷新失败保留旧数据并提示来源。

同期新增 `web/` 手机浏览器客户端（PWA + 无状态代理），已在桌面浏览器 800×600 视口下验证首页、阅读器、设置与主题交互。

**2026-12-25 复验**：在 D 盘 Flutter 3.47.9 / Dart 3.13.7 工具链下执行 `flutter analyze`（0 issues）、`flutter test`（34/34 通过）与 `flutter test qa/browsing_acceptance_test.dart`（7/7 通过），两项浏览连续性修复及窄屏/大字体/横屏/搜索乱序场景均验收通过；并构建出 Release APK（`COMMUNITY_ACCESS_ENABLED=true`）。同期 Web 后端按 `/api/v1` 契约重构，`node --test web/test/*.test.mjs` 5/5 通过。真机 Profile 性能采样仍待在安卓设备上完成。

## 手机端 Web / PWA 适配记录（2026-12-25，v1.2.0）

**实际运行**

- `cd web && node --check app.js server.mjs && node --test test/*.test.mjs`：7/7 通过；本地 `node server.mjs` 实测 `/api/v1/health` 返回 `version: 1.2.0`，首页与 `app.js` 支持 `br` / `gzip` 压缩、弱 ETag 命中 304、HEAD 200、POST 静态 405，CSP 与全部 PNG 图标返回正常。
- 无头 Edge（Chromium，`--headless=new` + CDP 设备模拟）在 320×568、360×740、390×844、430×932、768×1024 竖屏与 667×375、844×390 横屏下截图并采集布局数据：无横向溢出、`.tabbar` 始终贴底、`#searchInput` 计算字号 16px、可见按钮/输入热区最小 36px（横屏顶部栏压缩到 55px，`.brand-sub` 隐藏）。
- 交互脚本（合成事件）：搜索输入 320ms 防抖后 `#pageHost > .page` 与输入框元素均未重建、`document.activeElement` 仍为搜索框；`compositionstart` 期间不发请求，`compositionend` 后出结果；回车失焦并立即搜索；清空与分类胶囊同步；阅读器/弹层压入历史，`history.back()` 先关弹层再关阅读器，关闭按钮与 Esc 不残留状态，从收藏标签进入阅读器返回后仍停留在收藏；下拉超过阈值出现「松开刷新 → 已刷新」提示，列表不在顶部时不触发；窗口从 390×844 缩至 390×420（模拟软键盘）以及旋转至 844×390 后 `--app-height` 跟随可视高度，底栏与输入区域仍在可视范围内；深色模式切换正常；全程无页面脚本错误或 CSP 拦截报错。
- `web/index.html` 中原有的第三方统计脚本已移除，CSP 仅允许同源脚本。

**静态检查**：`node --check` 覆盖 `server.mjs` / `app.js` / `api.js` / `sw.js` / `data.js`。

**未验证**：iOS Safari 与 Android 真机（含真实软键盘弹起、地址栏收起、安全区刘海、系统返回手势、PWA 添加到主屏幕与 Service Worker 离线二次访问）；合成触摸事件不能完全代表真实手势与浏览器滚动回弹。Flutter 端本轮未改动。

## Flutter 端「我的」页与协议对齐记录（2026-12-25，FE-09 / FE-15）

**实际运行**：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 58/58（新增 `test/profile_test.dart` 17 条，重写 `test/api_test.dart` 19 条，其余 `auth_test` 2、`backend_client_test` 4、`state_test` 10、`widget_test` 6）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7；`cd web && node --check server.mjs app.js api.js sw.js && node --test test/*.test.mjs` 7/7（白名单新增 `/u/<name>/summary.json`、`/topics/created-by/<name>.json`，用例断言私有接口 `x-cache: BYPASS` 且其余 `/u/<name>/*.json` 仍返回 403）。

**静态检查**：`flutter analyze` 无告警；`node --check` 通过。

**未验证**：真实水源站点接口（个人统计、我的话题、密钥撤销等仅用本地 Mock 与虚构数据）、Android 真机构建与 `integration_test/app_test.dart` 实跑（已把原「设置」步骤改为「我的 → 应用设置」，本机未连接设备）。详见 [Dela 协议对齐](DELA_PROTOCOL_ALIGNMENT.md) 与 [MVP 规划](MVP_PLAN.md) 第 6 节。

## Flutter 端标签流、引用截断与跳楼记录（2026-12-25，FE-09 剩余项）

**实际运行**：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 75/75（新增 `test/forum_html_test.dart` 10 条：引用残片清理 / 代码块豁免 / 「查看原楼层」链接生成 / 同源楼层链接解析；新增 `test/reading_test.dart` 4 条：发现页「精品」与热门标签筛选并清空分类与搜索词、引用残片清理 + 跳楼定位 + 输入校验、跳楼按 `/t/<id>/<postNumber>.json` 取回窗口并合并高亮、站内楼层链接应用内跳楼；`test/api_test.dart` 新增 3 条至 22 条：`/tag/<编码名称>.json` 分页游标按标签隔离、跳楼路由与 `highest_post_number`、演示数据标签与跳楼）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7（`qa/browsing_fixture.dart` 适配 `tag` 过滤与 `postNumber` 窗口，`RaceFixture` 签名同步）；`cd web && node --check server.mjs app.js api.js sw.js && node --test test/*.test.mjs` 7/7（Web 端本轮未改动）。使用本地工具链离线构建 `flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true` 成功（`app-release.apk` 19.7 MB）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过，证书为 Android Debug（正式签名见 FE-10）。

**静态检查**：`prepareCooked` / `parseFloorLink` 为纯 Dart 函数，无新增依赖（未引入 `html` 包）；`flutter analyze` 无告警；`node --check` 通过。

**未验证**：真实水源站点的 `/tag/<标签>.json`、`/t/<id>/<postNumber>.json` 返回形态与真实 `aside.quote` HTML（全部用本地 Mock 与虚构演示数据）；跳楼高亮定位在真机大列表上的滚动手感、Android 真机与集成测试（本机未连接设备，APK 未安装运行）。

## Flutter 端界面视觉刷新记录（2026-12-25）

**实际运行**：主题集中到新文件 `lib/app_theme.dart`（`buildShuiyuanTheme`、`categoryAccent`、`BrandMark` 自绘品牌标记），`lib/main.dart` 重绘品牌顶栏与状态胶囊、渐变水纹演示横幅、发现页话题卡片（头像取色首字、分类 / 置顶 / 已关闭标识、统计与标签胶囊）、阅读器（话题头部、楼层卡片、楼主 / 回复标识、楼层号胶囊、目标楼层高亮描边）、发布页提示横幅、应用设置分组与「我的」页（渐变头部、2×2 统计块、快捷入口与列表行）、空状态。改动期间修正两处布局回归：`_statItem` 在 320 宽度 200% 字体下右侧溢出 4.9 px（`Text` 改用 `Flexible` 包裹）；「我的」页高度超出 400×850 首屏导致「退出当前账号」按钮被底部导航遮挡、离线提示文本不被构建（压缩头部、统计块、快捷入口与区块间距后首屏完整可见，且仍可滚动）。`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 75/75；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7；`cd web && node --check server.mjs app.js api.js sw.js && node --test test/*.test.mjs` 7/7（`web/` 本轮未改动，仅回归）。离线重新构建 `flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true` 成功（`app-release.apk` 19.7 MB）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书，正式签名见 FE-10）。另用临时 golden 渲染（加载本机中文字体与 Material 图标字体，测试后已删除）截取浅色 / 深色下的发现页、阅读器、「我的」页、应用设置、发布页与 1280×800 桌面布局共 9 张截图并人工核对排版。

**静态检查**：`flutter analyze` 无告警；未新增依赖，未改动数据层、测试断言与 Web 端。

**未验证**：真机 / 模拟器上的实际观感（系统字体字重、状态栏与安全区、真实头像网络图、滚动动效）、真实社区数据下的卡片与楼层样式、桌面原生窗口实机呈现；测试环境渲染截图不等同真机目检。

## 前后端完善记录（2026-12-25，后端 / Web v1.3.0 + Flutter 灯箱与内容字号）

**实际运行**

- Flutter：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 92/92（`api_test` 22、`auth_test` 2、`backend_client_test` 4、`forum_html_test` 20、`lightbox_test` 5、`profile_test` 17、`reading_test` 6、`state_test` 10、`widget_test` 6）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。新增覆盖：媒体地址重写 / `resolveMediaUrl` 相对与绝对地址、代理改写与不安全协议移除（`forum_html_test` 8 条）、`extractImageUrls` 跳过 emoji / avatar 与去重（2 条）；灯箱页码与说明、图片加载失败占位、上一张 / 下一张首尾循环、滑动翻页、单图无导航、越界索引收敛、空列表不打开、双击缩放切换与放大后可拖动（`lightbox_test` 5 条）；阅读器正文图片走代理改写并点击进入同帖图库、内容字号三档作用于正文且持久化（`reading_test` 2 条）；应用设置内容字号 ChoiceChip 切换、持久化与非法值忽略（`profile_test`）。
- Web：`cd web && node --check server.mjs app.js api.js sw.js` 通过；`node --test test/*.test.mjs` 10/10（新增 3 条：并发授权握手、`X-RateLimit-Limit/Remaining/Reset` 与 429 `Retry-After`、`POST /api/discourse/user-api-key/revoke` 白名单透传）。
- 无头 Edge（Chromium，`--headless=new` + CDP `Runtime.evaluate`，本地 `node server.mjs`）：设置页出现内容字号「标准 / 大 / 特大」分段按钮，点击「特大」后 `document.documentElement` 计算样式 `--content-scale` 为 `1.3`，本地存储写入 `"contentScale":"xlarge"`，阅读器 `.cooked` 计算字号由 15px 变为 19.5px；向阅读器正文注入同帖两张图片后点击打开多图灯箱，页码依次为 `1 / 2 → 2 / 2 → 1 / 2`（下一张循环）与 `2 / 2`（上一张循环），切换时说明文字同步更新，弹层压入 `history.state`，关闭后恢复；全程无控制台错误。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 19.9 MB；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书，正式签名见 FE-10；未在设备安装）。

**静态检查**：`rewriteMediaUrls` / `resolveMediaUrl` / `extractImageUrls` 为纯 Dart 函数，无新增依赖；`flutter analyze` 无告警；`node --check` 通过。

**未验证**：真实水源站点上灯箱图片（网络加载成功分支仅在测试与无头脚本注入的图片中验证）、双指缩放真机手感、内容字号在真机系统字体缩放叠加下的观感；Web 端「断开连接」按钮仅在联网模式渲染，客户端调用 `revokeCredential` 的界面流程未在无头脚本中实跑（仅由服务端撤销透传用例与代码走查覆盖），真实站点撤销可用性未验证；Android 真机未运行。

## 桌面体验对齐记录（2026-12-25，宽屏上下文栏与键盘快捷键）

**实际运行**

- Flutter：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 105/105（`api_test` 22、`auth_test` 2、`backend_client_test` 4、`desktop_test` 9、`forum_html_test` 20、`lightbox_test` 6、`profile_test` 17、`reading_test` 6、`shortcuts_test` 3、`state_test` 10、`widget_test` 6）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。新增覆盖：
  - `test/desktop_test.dart` 9 条：1280×800 显示右侧上下文栏（站点概览、离线演示标注、直连说明、「不限分类」、分类 / 标签键与最近浏览空态）；1100 宽仅侧栏不显示上下文栏；400 宽使用底部导航；从上下文栏按分类筛选（仅保留分类 2 的两条演示话题）、切换标签（仅保留 Flutter 话题且清空分类检查标记）、在「我的」页点选分类后自动切回发现并过滤、选回「不限分类」、点击最近浏览打开话题详情；`Ctrl + 2/3/4` 切到收藏 / 草稿 / 我的、非发现页 `Ctrl + R` 不触发刷新、`Ctrl + K` 回到发现并聚焦搜索框、`Ctrl + R` 触发刷新（仓库调用计数 1→2）、`Meta + K` 同样生效；话题详情页打开时 `Ctrl + 4` 被忽略、`Esc` 返回发现；删除草稿确认框打开时 `Ctrl + 2` 被忽略、`Esc` 只关闭弹层；发布页 400×850 下未修改时 `Esc` 直接返回，输入标题后 `Esc` 弹出「保留这次编辑？」（再按 `Esc` 只关闭对话框），选择「保存草稿」后草稿写入且返回发现；模拟 Windows 平台（`debugDefaultTargetPlatformOverride = TargetPlatform.windows`，`finally` 中复位）时搜索框空态出现 `Ctrl K` 键帽、应用设置出现「快捷操作」卡（聚焦搜索 / `Ctrl 1–4` / `Ctrl R` / `Esc` / `← / →` 五项），`Esc` 从设置页返回；Android 默认平台不显示键帽与「快捷操作」卡。
  - `test/shortcuts_test.dart` 3 条：平台判定与文案（Windows / Linux 为 `Ctrl K`、macOS 为 `⌘K`、Android / iOS 不启用桌面提示）；`appShortcutBindings` 共 21 个绑定（Esc→关闭、Ctrl/Meta+K→搜索、Ctrl/Meta+R→刷新、Ctrl/Meta+主键盘与小键盘 1–4→四个标签）；「快捷操作」条目与 `appRoute` 的 `barrierDismissible` 为 true。
  - `test/lightbox_test.dart` 新增 1 条至 6 条：`←` / `→` 首尾循环切换并同步页码与说明文字，`Esc` 关闭灯箱回到宿主页面。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 19.9 MB（20,839,106 字节，SHA-256 `aeb11fb5f8028b0724bd6ec0e8ad525142f165c2fbffa4197f491c0ef6329389`）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过（Android Debug 证书 `CN=Android Debug`，证书 SHA-256 `73e538afc238e267c85e7aa16ea39ba2d39cba8008bc796f8e5efdd84fd6332b`；正式签名见 FE-10；未在设备安装）。
- Web：本轮未改动，`cd web && node --check server.mjs app.js api.js sw.js` 通过、`node --test test/*.test.mjs` 10/10 回归通过。

**静态检查**：新增 `lib/shortcuts.dart`（平台判定、快捷键绑定表、`appRoute`、键帽 `KeyHint`）与 `lib/context_pane.dart`（`DesktopContextPane`），未新增依赖、未改动数据层与 `web/`；`Esc` 绑定经 `MaterialApp.builder` 挂在 Navigator 之上，输入框聚焦时仍先于框架默认 `DismissIntent` 生效，`maybePop` 保留编辑页 `PopScope` 的未保存确认；`flutter analyze` 无告警；`node --check` 通过。

**未验证**：真实 Windows / macOS / Linux 桌面窗口中的快捷键响应（含系统保留组合键冲突）、鼠标悬停高亮观感、上下文栏滚动与窗口缩放行为、`⌘` 在真实 macOS 上的按键映射（平台分支仅由 `debugDefaultTargetPlatformOverride` 模拟）；`integration_test/desktop_native_test.dart` 已同步新版「我的 → 应用设置」入口、上下文栏、快捷键与 Esc 步骤（`flutter analyze` 通过，并在 Windows 宿主组件测试环境以 Mock 偏好按同一步骤走查 1280×800 / 800×600 / 640×720 通过，临时用例未入库，不替代原生后端），真实桌面宿主未实跑；Android 真机与模拟器未运行新 APK。

## 首页搜索 Esc 与桌面窗口标题记录（2026-12-25）

**实际运行**

- Flutter：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 106/106（`desktop_test` 增至 10 条，其余分项同上一节）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。新增 `test/desktop_test.dart` 1 条：停留在发现页但搜索框未聚焦时 `Esc` 不改变列表；输入 `Flutter` 触发搜索后按 `Esc`，搜索词被清空、完整列表恢复（演示横幅重新出现、`清空搜索` 按钮消失）、焦点保留在搜索框且搜索结果文案不再出现；搜索词为空时再按 `Esc` 取消焦点且列表不变，第三次 `Esc` 无动作；在 350ms 防抖窗口内按 `Esc` 同样会取消计时并清空（延迟 400ms 后不会补发旧查询）。「快捷操作」卡中 `Esc` 的说明同步改为「关闭弹层、返回上一页或退出搜索」；原有阅读页、删除草稿确认框、编辑页未保存、设置页返回的 `Esc` 用例保持通过（`desktop_test` / `shortcuts_test` / `lightbox_test` 共 19 条）。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 19.9 MB（20,839,106 字节，SHA-256 `17debaacae21b55b1f223ba6435c6b7433ed8dc49491e15243333c80d7d9a789`，取代上一节的 `aeb11fb5…` 构建）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书 `CN=Android Debug`，证书 SHA-256 `73e538afc238e267c85e7aa16ea39ba2d39cba8008bc796f8e5efdd84fd6332b`；正式签名见 FE-10；未在设备安装）。
- Web：本轮未改动，`cd web && node --check server.mjs app.js api.js sw.js` 通过、`node --test test/*.test.mjs` 10/10 回归通过。

**静态检查**

- `lib/main.dart`：`_ShuiyuanAppState._dismiss` 在 `Navigator.canPop()` 为 false 时转交 `_HomePageState.handleEscape()`；`handleEscape` 仅在「发现」页且搜索框聚焦时生效——搜索词或输入框文本非空则调用 `_clearSearch()`（取消防抖、清空输入框与查询词、重新加载），否则让搜索框失焦；搜索框「清空搜索」按钮与 `Esc` 共用 `_clearSearch()`。
- `windows/runner/main.cpp`：窗口标题改为 `L"\u6e90\u6d41 \u00b7 Shuiyuan Flow"`（Windows runner 未启用 `/utf-8`，用通用字符名避免依赖源码 / 执行字符集）；`windows/runner/Runner.rc`（文件已有 `#pragma code_page(65001)`，UTF-8）的 `FileDescription` / `ProductName` 改为「源流 · Shuiyuan Flow」；`linux/runner/my_application.cc` 的标题栏与窗口标题改为 UTF-8 字面量「源流 · Shuiyuan Flow」。`BINARY_NAME` / `InternalName` / `OriginalFilename` 保持 `shuiyuan_flow`，默认窗口尺寸保持 1280×720；macOS 的 `PRODUCT_NAME` 未改。
- `flutter analyze` 无告警；未新增依赖、未改动数据层与 `web/`；已核对三份 runner 文件为有效 UTF-8、换行保持 CRLF，`Runner.rc` 的中文字符串位于 `#pragma code_page(65001)` 之后。

**未验证**：Windows / Linux / macOS 原生 runner 未重新编译，窗口标题、任务栏 / 可执行文件描述及默认尺寸未在真实桌面窗口或非中文系统语言环境下目检（本机缺 Visual Studio C++ 工作负载与 Linux 宿主）；新 APK 未在 Android 真机或模拟器安装验证。

## 阅读进度与回到顶部记录（2026-12-25）

**实际运行**

- Flutter：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 107/107（`reading_test` 增至 7 条，其余分项同上一节）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。新增 `test/reading_test.dart` 1 条（40 楼合成话题 `_LongThreadRepo`，400×850）：进入长话题时进度条初始为 0、不显示「回到顶部」、「回复」按钮在位；向上拖动 900px 后进度值介于 0 与 1 之间、「回到顶部」出现且位于「回复」上方互不遮挡；点击「回到顶部」后进度归 0、按钮隐藏、1 楼正文回到视口且「回复」仍在；跳楼到第 35 楼取回远端窗口后进度大于此前滚动值且「回到顶部」可见。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 19.9 MB（20,839,162 字节，SHA-256 `fb663879079a93e2a2af8513e1dc76efe21dc6bea97ea7e30a3e812b8b8c770e`，取代上一节的 `17debaac…` 构建）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书 `CN=Android Debug`，证书 SHA-256 `73e538afc238e267c85e7aa16ea39ba2d39cba8008bc796f8e5efdd84fd6332b`；正式签名见 FE-10；未在设备安装）。
- Web：本轮未改动，`cd web && node --check server.mjs app.js api.js sw.js` 通过、`node --test test/*.test.mjs` 10/10 回归通过。

**静态检查**

- `lib/main.dart` `_ThreadPageState`：新增 `ValueNotifier<double> _progress`（`-1` 表示内容不足一屏、不渲染进度条；`0–1` 为滚动比例，贴近两端 0.05% 内吸附为 0 / 1）与 `ValueNotifier<bool> _showTop`（`maxScrollExtent > 0 && pixels > 480`）；`ScrollController` 监听、`load()` 成功、加载更多、正文字号变化与窗口尺寸变化后都在帧后调用 `_updateProgress()`，访问 `maxScrollExtent` 前先检查 `position.hasContentDimensions`，只在值变化时通知，避免整页重建。
- 顶栏 `AppBar.bottom` 为 3px 高的 `LinearProgressIndicator`（`Key('thread-progress')`，`semanticsLabel: '阅读进度'`，透明背景）；「回到顶部」为 `FloatingActionButton.small(heroTag: null, tooltip: '回到顶部')`，通过 `ValueListenableBuilder` 与扩展型「回复」按钮同处 `floatingActionButton` 列（小按钮在上、间距 12px）；`_scrollToTop` 用 `animateTo(0, 320ms, Curves.easeOutCubic)` 平滑回顶。
- `flutter analyze` 无告警；未新增依赖、未改动数据层与 `web/`。

**未验证**：真机 / 模拟器上滚动时进度条与「回到顶部」出现的实际手感（含系统字体 200% 与横屏）、桌面端窗口缩放下的进度刷新、真机系统栏底色与 3px 进度条的观感；新 APK 未在 Android 真机或模拟器安装验证。

## 前端页面完善记录（2026-12-25）

**实际运行**

- Flutter：`flutter analyze --no-pub` 0 issues；`flutter test --no-pub` 121/121（`api_test` 23、`auth_test` 2、`backend_client_test` 4、`composer_test` 1、`desktop_test` 10、`feed_test` 4、`format_test` 5、`forum_html_test` 20、`lightbox_test` 6、`profile_test` 17、`reading_test` 8、`shortcuts_test` 3、`state_test` 12、`widget_test` 6）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。新增用例：`test/format_test.dart` 5 条（空值、刚刚含未来时间、分钟 / 小时 / 天边界、超过 7 天与跨年日期、UTC 转本地）；`test/feed_test.dart` 4 条（加载中骨架占位与完成后替换、`Ctrl+R` 刷新保留列表并出现 `feed-refreshing`、卡片相对时间、最近搜索完整流程：搜索 → 清空后出现胶囊条 → 再搜索去重置前 → 重建 `AppState` 仍保留 → 点选胶囊回填并立即搜索 → 清除搜索记录）；`test/composer_test.dart` 1 条（工具栏按钮、无选区插入占位并选中、包裹选区、链接与引用、多行列表前缀、字数统计）；`test/reading_test.dart` 新增 1 条（顶栏标题随滚动切换、楼层相对时间、「我」徽标、回复标记点击跳楼、回顶后恢复通用标题）；`test/state_test.dart` 新增 2 条（最近搜索去重置前 / 最多 8 条 / 清除持久化、按作用域隔离与损坏数据不阻塞启动）；`test/api_test.dart` 新增 1 条（时间字段缺失或非法解析为 `null`）并扩展话题 / 楼层时间断言。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 19.9 MB（20,905,382 字节，SHA-256 `3fa204a984c8fddfc721a3d9570b72f10b18ad7dfb7ba54b8f9f9cc898ccfb10`，取代上一节的 `fb663879…` 构建）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书 `CN=Android Debug`，证书 SHA-256 `73e538afc238e267c85e7aa16ea39ba2d39cba8008bc796f8e5efdd84fd6332b`；正式签名见 FE-10；未在设备安装）。
- Web：本轮未改动，`cd web && node --check server.mjs app.js api.js sw.js` 通过、`node --test test/*.test.mjs` 10/10 回归通过。

**静态检查**

- 新增 `lib/format.dart` `formatRelativeTime`（空值返回空串；小于 60 秒含未来时间返回「刚刚」；分钟 / 小时 / 天 / 7 天内；同年 `M月D日`，跨年 `YYYY年M月D日`；统一 `toLocal()`）；`lib/models.dart` 的 `Topic` 新增 `lastPostedAt` / `createdAt`、`ForumPost` 新增 `createdAt`，非法或缺失值解析为 `null`，`Topic.toJson` 仅在非空时写入 UTC ISO 字符串。
- `lib/forum_api.dart`：演示话题与演示楼层带相对时间（相对 `DateTime.now()` 生成，第 3 楼 `replyToPostNumber: 2`）；`lib/app_state.dart`：最近搜索按 `$_scope-searches` 键存本机偏好，最多 8 条、去重置前、读取时过滤非字符串与空串、`jsonDecode` 失败回退为空列表。
- `lib/main.dart`：发现流 `_FeedSkeleton` 为一次 280ms 淡入且使用 `NeverScrollableScrollPhysics`（无循环动画，`pumpAndSettle` 可结束）；刷新时用 `Stack` 在 `RefreshIndicator` 上方叠加 2px `feed-refreshing` 进度条；最近搜索条由 `ValueNotifier<bool> _historyOpen` 驱动（搜索框聚焦、无输入、无查询词、无分类 / 标签、存在记录时显示）；阅读器 `_showTitle` 在 `pixels > 160` 时切换顶栏标题；`_postCard` 的「回复 #N」为 `StadiumBorder` + `InkWell` 并带 `Tooltip('跳到第 N 楼')`；编辑页 `_wrapSelection` / `_prefixLines` 基于 `TextEditingValue` 选区改写并回写选区（选区末尾恰好是换行符时不误加空行前缀）。
- 未新增第三方依赖（`pubspec.yaml` 未变）；`lib/format.dart`、`lib/models.dart`、`test/format_test.dart`、`test/feed_test.dart`、`test/composer_test.dart` 通过 `dart format --output=none --set-exit-if-changed`；`lib/main.dart`、`lib/app_state.dart`、`lib/forum_api.dart` 沿用 HEAD 现状未做全文件格式化，避免无关行改动。

**未验证**：真机 / 模拟器上的骨架占位与刷新细进度条观感、最近搜索条与系统输入法（中文组合输入）的配合、编辑页 Markdown 工具栏在真机键盘与不同字号（200%）下的光标 / 选区表现、横屏与 320 宽下的新控件排版；桌面真实窗口未目检；新 APK 未在 Android 真机或模拟器安装验证。以上新交互仅由 Flutter 组件测试（默认 400×850 视口）验证。

## 圣诞节日主题重做记录（2026-12-25）

**实际运行**

- Flutter：`flutter analyze --no-pub` 对 `lib/`、`test/`、`qa/` 为 0 issues（仅 `tool_preview/preview_capture_test.dart:38` 出现 1 条 `invalid_use_of_visible_for_testing_member` 警告，属预览截图辅助脚本，不参与 `flutter test` 与构建）；`flutter test --no-pub` 146/146（`api_test` 23、`auth_test` 2、`backend_client_test` 4、`christmas_test` 13、`composer_test` 1、`desktop_test` 10、`feed_test` 4、`format_test` 5、`forum_html_test` 20、`frontend_design_test` 12、`lightbox_test` 6、`profile_test` 17、`reading_test` 8、`shortcuts_test` 3、`state_test` 12、`widget_test` 6）；`flutter test qa/browsing_acceptance_test.dart --no-pub` 7/7。本轮新增 `test/christmas_test.dart` 13 条：节日配色浅色 / 深色与经典主题回退 2 条；`AppState.festiveTheme` 默认开启、切换持久化、只通知一次与重建恢复 2 条；宽屏 1280×800 节日横幅与装饰齐全 1 条、360×640 / 640×360 / 1280×800 三档无布局异常 3 条；窄屏短祝福语 1 条；320×720 且系统字体 200% 下首页与「我的」不溢出且横幅收起圣诞树 1 条；深色节日配色 1 条；收藏 / 草稿空状态花环 1 条；设置页开关关闭 → 经典首页 → 重建后保持关闭 → 重新开启恢复圣诞首页 1 条。同轮另有 `test/frontend_design_test.dart` 12 条（通知模型与接口 3、Markdown 预览安全渲染 2、宽屏内嵌阅读 / 板块导览 / 消息动态 / 紧凑密度与排序 / 编辑器预览 / iOS 平台 7）通过。
- 离线构建 arm64 Release APK（`--dart-define=COMMUNITY_ACCESS_ENABLED=true`）成功，`app-release.apk` 20.1 MB（21,103,578 字节，SHA-256 `ec5e96e6cb909d9061b27b2c98a2138a11d78ffd3c1bf01c7c444691835a99a9`，取代上一节的 `3fa204a9…` 构建）；`python scripts/check-apk.py ... --mode release --engine-abis arm64-v8a` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库）；`apksigner verify --print-certs` 通过（仍为 Android Debug 证书 `CN=Android Debug`，证书 SHA-256 `73e538afc238e267c85e7aa16ea39ba2d39cba8008bc796f8e5efdd84fd6332b`；正式签名见 FE-10；未在设备安装）；核对 APK 内 `lib/arm64-v8a/libapp.so` 含 `christmas-hero` / `festive_theme` / `festive-theme-switch` 与 UTF-16 编码的「MERRY CHRISTMAS」「圣诞快乐」字符串。首次以 `--no-pub` 构建失败（`compileReleaseJavaWithJavac` 找不到 `IntegrationTestPlugin`）：`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` 是 gitignore 的生成文件，保留了此前非 release 上下文写入的 dev 依赖 `integration_test` 条目；`--no-pub` 不会重新生成注册表，不带 `--no-pub` 时 Flutter 工具按 release 模式重新生成（仅含 5 个正式插件），待并发测试结束后构建通过。
- 测试环境渲染截图核对（临时用例与 `build/previews` 副本已删除）：390×844 浅色 / 深色首页（节日横幅、灯串、飘雪、圣诞树、品牌标记）、390×844 「我的」/ 应用设置 / 收藏空状态花环、844×390 横屏首页、1440×900 桌面浅色 / 深色首页（含上下文栏「站点概览」）与 1440×900 深色内嵌阅读；截图中文字为占位方块（无头环境缺少中文字体），仅核对布局、配色与装饰图形。
- Web：本轮未改动，`cd web && node --check server.mjs app.js sw.js api.js` 通过、`node --test test/*.test.mjs` 10/10 回归通过。

**静态检查**

- `lib/christmas.dart`（新文件）：`ChristmasColors` 色板；`ChristmasTree`（雪堆、树干、3 层圆角三角形树冠 + 右半压暗 + 雪帽、彩球、顶部描边五角星与光晕）、`GarlandLights`（每段二次曲线灯线 + 6 颗灯珠与辉光）、`SnowfallBackdrop`（固定种子 `math.Random` 静态雪点与最多 3 枚六角雪花）、`FestiveWreath`（叶环 + 金 / 红浆果 + 红色蝴蝶结 + 内盘）、`Snowflake`；全部为静态 `CustomPainter`，无 `AnimationController` 或重复动画，不阻塞 `pumpAndSettle`；装饰以 `ExcludeSemantics` / `IgnorePointer` 包裹，不影响语义与点击。
- `lib/app_theme.dart`：`buildShuiyuanTheme(Brightness, {bool festive = false})` 在 `festive` 时使用 `_festiveScheme`（以 `ChristmasColors.crimson` 为种子生成后覆盖主色 / 辅色 / 点缀色与各层表面色）及节日背景（浅 `#FBF5EE` / 深 `#0B1612`），并注入 `ThemeExtension<ShuiyuanSeason>`；`isFestiveTheme(context)` 读取扩展；`BrandMark` 节日态绘制红底金边圆角方块 + 白色三层圣诞树 + 金色树干与五角星 + 彩球与雪点，经典态保持原实现。
- `lib/app_state.dart`：`festiveTheme` 默认 `true`（读取 `festive_theme`）；`setFestiveTheme` 相同取值直接返回，否则先写本地偏好再通知。
- `lib/main.dart`：主题构建传入 `festive: state.festiveTheme`（`systemNavigationBarColor` 跟随背景）；`_HeroBanner` 按 `isFestiveTheme` 在 `_ClassicHeroBanner`（原实现）与 `_ChristmasHeroBanner`（`Key('christmas-hero')`）间切换，后者用 `LayoutBuilder` 计算 `compact = w < 520`、`showTree = w >= 310 && textScaler.scale(1) <= 1.15`、`treeWidth = (w * 比例).clamp(...)`、灯串段数 `(w / 150).ceil().clamp(2, 7)`，日期胶囊窄屏显示「圣诞快乐」、宽屏显示「MERRY CHRISTMAS · 圣诞快乐」；`EmptyState` 节日态改用 `FestiveWreath`（`Key('festive-empty-art')`）；应用设置外观卡片新增「圣诞节日主题」行与 `Switch(Key('festive-theme-switch'))`；`ProfilePage` 头部渐变、头像环、统计卡 / 快捷入口 / 列表行图标底色在节日态改用节日色。
- `lib/context_pane.dart`：「站点概览」卡片节日渐变与描边、`Icons.park_rounded` 图标与行尾 `Snowflake` 装饰，文案与 Key 不变。
- 未新增第三方依赖（`pubspec.yaml` 未变）；`lib/christmas.dart`、`test/christmas_test.dart` 通过 `dart format`；`lib/main.dart`、`lib/app_state.dart`、`lib/app_theme.dart`、`lib/context_pane.dart` 不做全文件格式化以控制无关行改动。

**未验证**：真机 / 模拟器上节日主题的实际观感（系统栏与背景色衔接、深色下圣诞树与灯串亮度、中文字形）、真实中文输入法与 200% 系统字号下的横幅观感（仅由 320×720@200% 等测试视口验证无溢出）、640×360 与 844×390 横屏及 1440×900 桌面之外的窗口尺寸；Android / iOS / Windows / macOS / Linux 均未在本轮于真机或真实桌面窗口目检（桌面与 iOS 分支由 `debugDefaultTargetPlatformOverride` 与测试视口模拟）；测试渲染截图无中文字体，文字排版仅按占位宽度核对；新 APK 未在 Android 真机或模拟器安装验证；`web/` 本轮未改动，不含圣诞主题。
## 圣诞与五端前端深度融合记录（2026-12-25，第二轮）

**实际运行**

- 门禁：仅对本轮改动文件运行 `dart format`；全工程 `flutter analyze` 为 **0 issues**（上一轮遗留的临时预览目录 `tool_preview/` 已删除，不再存在 `preview_capture_test.dart` 警告）；`flutter test` **147/147 通过**（`christmas_test` 由 13 增至 14：新增「板块导览与消息动态在节日与经典主题间切换装饰和色板」1 条；`frontend_design_test` 12 条中的 iOS 断言同步改为 `Icons.arrow_back_ios_new_rounded`；`profile_test` 原有的点击 hit-test 提示仍出现但不影响断言通过）；`flutter test qa/browsing_acceptance_test.dart` **7/7 通过**。Web 本轮未改源码，`node --check server.mjs app.js api.js sw.js` 与 `node --test test/*.test.mjs`（10/10）复跑通过。
- Release APK 构建与校验：不带 `--no-pub` 执行 `flutter build apk --release --target-platform android-arm64 --dart-define=COMMUNITY_ACCESS_ENABLED=true` 成功（20.1 MiB / 21,103,578 字节，SHA-256 `2c9d795ad6a6ac07129306fd78660f2207e2247df1dbcda7958ac55499fa849c`，取代上一版的 `ec5e96e6…`）。首次后台构建时并发运行了 `flutter test`，测试上下文把 `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` 覆写成含 dev 依赖 `integration_test` 的版本，导致 `compileReleaseJavaWithJavac` 找不到 `IntegrationTestPlugin` 失败；停止并发测试并单独执行 release 构建后注册表恢复为 5 个正式插件，构建通过（`--no-pub` 同理不可用）。`python scripts/check-apk.py --mode release --engine-abis arm64-v8a build/app/outputs/flutter-apk/app-release.apk` 返回 `PASS`（Flutter 引擎仅 `arm64-v8a`，`x86_64` 仅含插件库；若额外传 `--abis arm64-v8a` 会因白名单不含 `x86_64` 插件库报错，已用默认白名单复验通过）。`apksigner verify --print-certs` 通过，签名者 DN 为 `C=US, O=Android, CN=Android Debug`，本次实测证书 SHA-256 为 `92204ad9b985b9931d5e5f0605ecefe84160e6555b8d16b9199898c2c7a15907`（与上一轮记录的调试证书指纹不同，以本次实测输出为准；仍为调试证书而非正式发布证书，正式签名见 FE-10）。包内 `lib/arm64-v8a/libapp.so` 核对含 `christmas-hero`、`festive_theme`、`festive-theme-switch` 以及 UTF-16LE 编码的「圣诞快乐」「板块导览」「消息动态」字符串。APK 未安装到任何设备。
- 真实中文字形截图目检（绕过 `flutter test` 强制的 Ahem 方块字体：用 `dartaotruntime` + `frontend_server_aot.dart.snapshot` 编译纯 `main()` 为 kernel，再以不带 `--use-test-fonts` / `--disable-asset-fonts` 的 `flutter_tester.exe --run-forever` 加载微软雅黑与 MaterialIcons 字体渲染，脚本与图片均在 gitignored 的 `build/preview_tool/` 与 `build/previews/audit/` 下，共 20 张 PNG）：逐张目检确认——① 390×844 iOS 话题详情返回图标为清晰的 `<` 尖括号，不再是缺字方块；② 390×844 浅色与深色板块导览、1440×900 桌面板块导览顶部松绿灯线与红/金/松绿灯泡清晰可见，分类图标绯红/松绿/暖金/莓果色板与奶油底协调；③ 390×844 与 1440×900 消息动态的雪花提示卡、松绿「提到了你」图标正常；④ 400×850「我的」页金红头像环、圣诞树品牌图标、快捷入口与应用设置页 `festive-theme-switch` 开关渲染正常；⑤ 390×844 浅色/深色圣诞首页、844×390 横屏、1440×900 桌面浅色与深色内嵌阅读、桌面双栏 Markdown 实时预览排版正常；⑥ 320×720 系统字体 200% 首页排序行收缩为图标且无溢出（该窄屏大字号下 AppBar 按既有策略隐藏板块导览入口，仅保留消息动态入口）；⑦ `festive: false` 经典主题对照（桌面首页、桌面内嵌阅读、桌面板块导览、手机消息动态）保持墨绿/青绿原配色与图标色板，未被节日装饰污染。`pubspec.yaml` / `pubspec.lock` 依赖版本与 SDK 约束未变（误由 pub get 改写的镜像 URL 已还原）。

**静态检查**

- `lib/platform_ui.dart`：移除 `CupertinoIcons` 引用，仅保留 `import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;`（`CupertinoPageTransitionsBuilder` 定义于 cupertino/route.dart，不能靠 material 导出）；`adaptiveBackIcon()` 在 iOS 返回 `Icons.arrow_back_ios_new_rounded`（MaterialIcons 字体包内置），其他平台返回 `Icons.arrow_back_rounded`。
- `lib/main.dart`（承接前序轮次）：`ThreadPage` 内嵌返回按钮使用 `adaptiveBackIcon()`，非内嵌 iOS 分支显式 `IconButton`（`onPressed: () => Navigator.maybePop(context)`）使用同一尖括号图标；信息流标题行在宽度 <380 或字号倍率 >1.4 时以排序图标替代文字菜单、隐藏条数并加 `Flexible` 防溢出。
- `lib/christmas.dart`：`GarlandLights` 新增可选 `wireColor` 与 `bulbColors`（`shouldRepaint` 用 `listEquals` 比较色板），缺省值与原实现完全一致（半透明白色灯线 + 浅金/珊瑚/薄荷/白灯泡），保证首页深红横幅观感不回退。
- `lib/categories_page.dart`：节日态标题区为圆角 24 的浅红金（深色酒红/墨绿）渐变卡，顶部叠 `GarlandLights(height: 20, swags: 3)` 配松绿灯线与绯红/暖金/松绿/冬青灯泡；分类图标 `accent` 在节日态按分类 id 映射到 `scheme.primary` / `scheme.secondary` / 暖金 / 莓果色，非节日态仍用 `categoryAccent`。
- `lib/activity_page.dart`：顶部提示文字字符串未改，仅节日态包裹圆角 14 的 `primaryContainer` 浅底提示卡与右侧 `Snowflake(size: 16)`（`ExcludeSemantics` 包裹）；`_colorFor` 中提及类型 `1` 在节日态取 `scheme.secondary`，非节日态仍为 `0xFF3B6FE0`。

**未验证**：本轮仍未在 Android、iOS、Windows、macOS、Linux 任一端真机、模拟器或真实桌面窗口中运行目检（本机 `adb devices` 无连接设备，无 Visual Studio 不能编译 Windows 原生窗口，iOS/macOS 原生构建需 macOS；iOS 与桌面分支均由 `debugDefaultTargetPlatformOverride` 与视口模拟）。真实中文字形截图只证明无头引擎中的字体、配色与布局，不能替代真机系统栏衔接、触控/悬停反馈、iOS 边缘侧滑返回手势与键盘交互手感验证；`/notifications.json` 真实通知接口仍未对真实水源联调；新 APK 未安装到 Android 设备测试启动与升级覆盖。
