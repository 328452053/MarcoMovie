# Marco Movie iOS / iPadOS 0.8.13（构建号 120）

发布日期：2026-12-14。

## 主要优化与修复

- **精简软件更新页更新摘要**：
  - 自动提炼版本核心亮点（最多 4 条简洁要点），过滤冗长技术细节、验证段落与 SHA-256 表格，并修复未携带构建号时显示 `(0)` 的问题。
- **修复更新页背景与文字对比度**：
  - 修复摘要卡片误用 `subtleFill.withAlphaComponent(0.55)` 导致深浅模式下背景与文字颜色过于接近无法阅读的问题，换用深浅双模式高对比度不透明卡片底色与正文字色（对比度 > 13:1），并区分正常/成功/报错状态语义色。
- **修复拉取更新下载未完成与请求超时**：
  - 升级为持久化 `.part` + HTTP `Range` 断点续传下载引擎，内置 25 秒无数据假死看门狗、全新连接自动重试（302 重定向保留 `Range` 且强制 HTTPS）与损坏分片自愈。
  - 下载期间启用引用计数防锁屏与后台任务保活，中断后保留已下进度支持一键续传；检查更新 GitHub 回退改为轻量分页，显著降低检查与下载超时概率。

## 下载

- iOS 15.0 及以上（含 iPhone Duo / iPad）选择 `MarcoMovie-0.8.13-ios-iphone-ipad-unsigned.ipa`。
- iOS 14 选择 `MarcoMovie-0.8.13-ios14-unsigned.ipa`。

## 验证范围

待 GitHub Actions `ios-verify.yml` 构建完成后补充精确构建提交、CI 链接与安装包 SHA-256 校验值。

## 安装包 SHA-256

| 文件 | SHA-256 |
|---|---|
| `MarcoMovie-0.8.13-ios-iphone-ipad-unsigned.ipa` | `待 CI 构建后回填` |
| `MarcoMovie-0.8.13-ios-unsigned.ipa` | `待 CI 构建后回填` |
| `MarcoMovie-0.8.13-ios14-unsigned.ipa` | `待 CI 构建后回填` |
