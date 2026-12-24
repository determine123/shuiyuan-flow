# 参与开发

请先阅读 [README](README.md) 中的实现范围、已知问题和测试状态，再按需要查阅：

- [AGENTS.md](AGENTS.md)：仓库结构、命令、实现约定与合规红线（AI 助手同样适用）
- [MVP 规划与前后端契约](docs/MVP_PLAN.md)：MVP 边界、任务拆解与验收口径
- [开发环境与日常命令](docs/development.md)：工具链、日常检查与联调
- [发版流程](docs/release.md)、[变更日志](CHANGELOG.md)：版本与交付约定
- [构建说明](docs/BUILD.md)：五端构建与原生依赖

使用 Flutter 3.47.9，运行 `flutter pub get`、`flutter analyze`、`flutter test`；改动 `web/` 时另跑 `cd web && node --check server.mjs && node --test test/*.test.mjs`。CI 门禁（`.github/workflows/ci.yml`）在 push 与 PR 上执行同一组检查，包含 `flutter test qa/browsing_acceptance_test.dart`。原生桌面测试入口为 `integration_test/desktop_native_test.dart`，Android 测试入口为 `integration_test/app_test.dart`。

`qa/` 含专门重现已知浏览缺陷的验收测试，当前存在预期失败，不能把它们的失败隐藏为全绿状态。参见 [QA 说明](qa/README.md)。

不要提交凭据、Cookie、签名私钥、真实社区帖子或个人测试数据。未经社区许可，保持离线模式；测试使用虚构数据或本地 Mock。任何真实社区写操作需要独立明确的授权和指定测试区域。

提交改动时请说明行为变化、验证命令及结果。功能与测试记录应区分实际运行、静态检查和未验证项。提交信息使用 Conventional Commits（`feat/fix/docs/test/chore/ci/refactor/perf`），以便 `cliff.toml` 生成变更日志；用户可察觉的变化同步更新 [CHANGELOG.md](CHANGELOG.md)。Issue 与 PR 请使用 `.github/` 下的模板并填写审查清单。

贡献代码按本仓库 GPL-3.0 许可提供，并保留第三方来源及版权说明。
