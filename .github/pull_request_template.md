## 改动说明

（描述行为变化，不写「仿 XX」「XX 式」等特指其他产品的说法）

关联 Issue：

## 验证命令与结果

- [ ] `flutter analyze`
- [ ] `flutter test`
- [ ] `flutter test qa/browsing_acceptance_test.dart`
- [ ] `cd web && node --check server.mjs && node --test test/*.test.mjs`
- [ ] 手动验证（说明平台与步骤）

请区分「实际运行 / 静态检查 / 未验证」，不要把未验证写成已通过。

## 审查要点

- [ ] 提交信息遵循 Conventional Commits，`cliff.toml` 能正确分组
- [ ] 未提交凭据、Cookie、签名私钥、真实社区帖子或个人测试数据
- [ ] 改到 `lib/` 自适应骨架时已评估手机与桌面两端
- [ ] 涉及代理接口时遵守白名单、限流与「私有接口永不缓存」规则
- [ ] `pubspec.lock` 与平台 `generated_plugin_*` 文件随依赖变更同步
- [ ] 文档与 CHANGELOG 已同步（用户可察觉的变化）
