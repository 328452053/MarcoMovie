# Marco Movie iOS / iPadOS 0.8.14（构建号 121）

发布日期：2026-12-15。

## 主要优化与修复

- **修复配置中心顶部背景与文字可读性**：
  - 将配置中心顶部总览卡与订阅源配置中心详情头部卡改为高对比度不透明卡片底色，彻底消除浅色模式下深灰半透明底色遮盖文字的问题，同步提升统计说明、网盘优先序提示条及底部快捷按钮在深浅模式下的清晰度。
- **首页沉浸式推荐重设计为无边框专属品牌铭牌**：
  - 移除外框与填充底色，为**豆瓣**（翡翠绿「豆」字方徽）、**TMDB**（官方薄荷青渐变徽标）、**烂番茄**（红番茄 / 绿番茄酱矢量图标）定制高分矢量小铭牌，后接带柔光阴影的白色等宽评分指数，并精简国家地区、剧集类别、剧集类型与年份的排版风格。
- **新增首页铭牌自定义开关与评分数据源配置通道 / 指引**：
  - 在「设置 → 外观与首页定制 → 首页推荐铭牌与评分数据源」（支持设置页搜索直达）中可自由逐项开关豆瓣、TMDB、烂番茄铭牌及剧集类别、国家地区、剧集类型、上映年份，开关修改返回首页实时生效。
  - 豆瓣免登录开箱即用；TMDB 新增免 API Key 网页解析兜底；烂番茄新增免费 MDBList 官方 API Key 配置通道（Keychain 加密保存）、一键连通性测试以及三大评分源分步免费获取指引。
- **更新检测与第三方配置卡片兜底加固**：
  - 当更新镜像站短暂滞后于 GitHub Releases 时自动探测 GitHub Releases 返回最新版本，避免误报「已是最新版本」；补充拦截无播放线路的第三方「点击扫码登录」配置卡片。

## 下载

- iOS 15.0 及以上（含 iPhone Duo / iPad）选择 `MarcoMovie-0.8.14-ios-iphone-ipad-unsigned.ipa`。
- iOS 14 选择 `MarcoMovie-0.8.14-ios14-unsigned.ipa`。

## 验证范围

- CI 构建提交：`47a0eea957c44fdd19d20f2d60bf249ef2d4eb45`
- CI 全量验证记录：[GitHub Actions Run #49450041601](https://github.com/Pilipala9919/MarcoMovie/actions/runs/49450041601)（5/5 全部通过）
  - `Offline Guardrails, README Sync & iOS Python Tests`（41 项 Python / Mach-O / 公共内容合规测试）
  - `Build iOS 14.0+ Native Compat IPA (Xcode 16 / iOS 14.0+ Universal)`
  - `build-ios / Build iOS & iPadOS IPA (Xcode 27)`（含 Duo 姿态与旋转测试）
  - `build-ios / Build iOS & iPadOS IPA (Xcode 26)`（含 `MarcoIOSCore` 全量 Swift 单元测试）
  - `iOS & iPadOS Simulator (iPhone + iPad Portrait/Landscape HD Screenshots)`（含无框品牌铭牌、配置中心不透明高对比度卡片及铭牌设置页 UI 校验）

## 安装包 SHA-256

| 文件 | 大小 / 说明 | SHA-256 |
|---|---|---|
| `MarcoMovie-0.8.14-ios-iphone-ipad-unsigned.ipa` | iOS 15.0+ 主包（推荐） | `cdcabcfb00c3c4d3d8c9f2a53ccdf73c716ac9b4742bf7a5fdfb834c813f2142` |
| `MarcoMovie-0.8.14-ios-unsigned.ipa` | iOS 15.0+ 主包（同字节兼容文件名） | `cdcabcfb00c3c4d3d8c9f2a53ccdf73c716ac9b4742bf7a5fdfb834c813f2142` |
| `MarcoMovie-0.8.14-ios14-unsigned.ipa` | iOS 14.0+ 兼容包 | `50ce40b9b6311fb67775797e624486a8ba28d8e4e33407cdb839f94adc093654` |
| `MarcoMovie-ios-v0.8.14-source.zip` | 见 Release 页 | 对应主线提交完整源码包（精确字节与 SHA-256 见对应 GitHub Release 发布页） |
