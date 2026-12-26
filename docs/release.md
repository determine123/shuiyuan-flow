# 发版流程

版本与变更日志、APK 构建与 GitHub Release 的标准入口。工程背景见 [开发环境](development.md)，合规红线见 [AGENTS.md](../AGENTS.md)。

## 版本约定

- 版本号在 `pubspec.yaml` 的 `version: <semver>+<build>`（当前 `0.2.0+2`）；Git tag 用 `vX.Y.Z`，例如 `v0.2.0`，不含 build 号。
- 预发布用 `v0.3.0-beta.1` 这类带后缀的 tag，Release 会被标为 prerelease。
- 提交信息遵循 Conventional Commits，分组由 [cliff.toml](../cliff.toml) 定义，与 [CHANGELOG.md](../CHANGELOG.md) 的章节一致。

## 发版前检查清单

1. `flutter analyze` 0 issues；`flutter test` 全绿；`flutter test qa/browsing_acceptance_test.dart` 全绿。
2. `cd web && node --check server.mjs && node --test test/*.test.mjs` 全绿；`/api/v1/config` 与 `/api/v1/health` 实测可访问。
3. 工作区干净，README 的「验证状态」、[CHANGELOG.md](../CHANGELOG.md) 与 `pubspec.yaml` 版本一致。
4. 确认未提交凭据、Cookie、签名私钥、真实社区帖子或个人测试数据；默认离线演示声明保留。
5. 若启用真实接入，确认站方书面许可与 User API 配置有效，并在 Release 说明中标注仍为**非官方**客户端。

## 变更日志

提交信息即数据源，用 [git-cliff](https://git-cliff.org/) 生成：

```bash
git cliff --tag v0.2.0 --output CHANGELOG.md      # 生成到指定 tag
git cliff --unreleased --prepend CHANGELOG.md      # 预览未发布变更
```

CI 的 `ci.yml` 只做门禁，不自动改写 CHANGELOG；生成结果需人工审阅后以 `chore(changelog)` 类提交入库（该前缀在 `cliff.toml` 中被跳过，避免自我引用）。dry-run 时先执行 `git cliff --unreleased`，不落盘。

## 构建与校验 APK

```bash
flutter build apk --release --target-platform android-arm64 \
  --dart-define=COMMUNITY_ACCESS_ENABLED=true
python scripts/check-apk.py build/app/outputs/flutter-apk/app-release.apk \
  --mode release --engine-abis arm64-v8a
adb -s <serial> install -r build/app/outputs/flutter-apk/app-release.apk
```

- `check-apk.py` 校验 ABI 白名单（arm64-v8a / x86_64）、`libflutter.so` 与 `libapp.so` 的架构一致性；debug 包自动改查 `kernel_blob.bin`，也可用 `--mode debug` 显式指定。x86_64 目录若只含插件 native 库，属正常现象。
- 当前产物为 **debug 签名**，仅可侧载；正式分发需 release keystore 并在 `android/app/build.gradle.kts` 配置签名，keystore 与口令不入库。
- 升级安装必须保持同一签名；签名变更时需先导出用户数据。

## 创建 GitHub Release

```bash
# 以 tag 为准生成说明（模板见 .github/release_template.md）
git tag v0.2.0 && git push origin v0.2.0
gh release create v0.2.0 \
  build/app/outputs/flutter-apk/app-release.apk#shuiyuan-flow-v0.2.0-arm64.apk \
  --title "源流 v0.2.0" --notes-file .github/release_template.md
```

推送 `v*` tag 会触发 `.github/workflows/release.yml`：跑门禁 → 构建 arm64 Release APK → 按模板创建 Release 并附加 APK。若已手动创建 Release，workflow 会复用而非重复创建。

Release 说明必须包含：非官方声明、离线演示/真实接入条件、签名性质（debug 侧载 / release 正式）、架构与最低 Android 版本，以及已知未验证项（真机 Profile、iOS/macOS 宿主）。

## 回滚

- 用 `gh release delete <tag>` 删除有问题的 Release；`--cleanup-tag` 会一并删除 tag，默认保留 tag 以便追溯。
- 代码修复走新的 patch 版本与新的 tag，不复用已发布的 tag；在 CHANGELOG 中记录回滚与修复原因。

## 合规

本项目与上海交通大学水源社区官方无直接关联。未经许可，Release 不得包含真实站点数据或宣称已完成官方联调；源码交付不等于已提供五个平台的安装包。

## 应用内更新（preview.2 起）

沿用 v0.3.4 的本机签名，妥善备份原密钥，不得提交。同步修改 pubspec.yaml 与 lib/update_page.dart 的 flowVersion，递增 versionCode（大于 9）。先用同签名本机包创建 GitHub Release，再同步官网。临时构建机签名不同会停止上传。

使用 vX.Y.Z 或 vX.Y.Z-preview.N，发布公开附件 shuiyuan-flow-<tag>-arm64.apk。核对 GitHub Releases API 中 digest 为 sha256，下载地址和官网一致。应用按版本号比较，正式版优先于同版本预览版。安装由系统确认。

### Android 更新清单

每次发布同步更新 website/update.json。按现有数组格式填入最新版本 tag_name、body 和 arm64 APK 的 name、size（字节）、digest（sha256: 加小写十六进制）、browser_download_url。核对 Release 附件和 Pages 清单一致。客户端优先使用该文件，过期清单会影响新版本发现。
