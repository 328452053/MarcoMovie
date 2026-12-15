# Marco Movie iOS / iPadOS 0.8.13（构建号 120）

发布日期：2026-12-14。

## 主要优化与修复

- **首页沉浸式推荐三大评分铭牌与完整分类展示**：
  - 首页沉浸式推荐剧集新增**豆瓣**、**TMDB**、**烂番茄**三个独立评分指数及对应品牌铭牌，并支持零延迟并发聚合豆瓣、TMDB 及免代理评分桥接回填。
  - 同步在沉浸式推荐区清晰展示剧集对应的**剧集类别**（电影 / 剧集 / 动漫 / 综艺 / 纪录片 / 短剧）、**国家地区**与**剧集类型**毛玻璃标签，并在窄屏与 iPad 横竖屏间自适应换行防截断。
- **自动识别并独立承接订阅源配置中心**：
  - 自动识别各订阅源自带的配置中心（`配置中心`、`csp_Config`、`csp_Wexconfig`、`csp_MyDrive`、`csp_PanConfig`、CatPaw `/api/baseset`、Python/JS 配置脚本等），将其从播放线路、快捷换源与搜索线路池中彻底分离，不再误当作影视剧集进入详情页。
  - 在源管理弹窗顶部、首页菜单及配置中心内提供独立的「源配置中心」入口，支持分别进入每个订阅源的专属配置中心，直观核验 11 大网盘 Cookie 是否已同步至该源（含沙盒文件与 `ext` 参数实况核验及一键同步）。
- **修复源管理弹窗多选状态「默认分组」小字重复重叠**：
  - 修复进入多选状态时系统 `titleForHeaderInSection` 与自定义分组头视图同时渲染导致的「默认分组」小字双重错位叠加问题，统一由单一分组头视图承接并清理复用态内置标签。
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

- CI 构建提交：`7d70cc9220c8e6b610cb63760f2de0f639381d71`
- CI 全量验证记录：[GitHub Actions Run #49352096299](https://github.com/Pilipala9919/MarcoMovie/actions/runs/49352096299)（5/5 全部通过）
  - `Offline Guardrails, README Sync & iOS Python Tests`（40 项 Python / Mach-O / 公共内容合规测试）
  - `Build iOS 14.0+ Native Compat IPA (Xcode 16 / iOS 14.0+ Universal)`
  - `build-ios / Build iOS & iPadOS IPA (Xcode 27)`（含 Duo 姿态与旋转测试）
  - `build-ios / Build iOS & iPadOS IPA (Xcode 26)`（含 `MarcoIOSCore` 全量 Swift 单元测试）
  - `iOS & iPadOS Simulator (iPhone + iPad Portrait/Landscape HD Screenshots)`（含首页 Hero 三大评分铭牌与分类标签几何校验）

## 安装包 SHA-256

| 文件 | 大小 / 说明 | SHA-256 |
|---|---|---|
| `MarcoMovie-0.8.13-ios-iphone-ipad-unsigned.ipa` | iOS 15.0+ 主包（推荐） | `2f6d5b7190f15844a654aed7eba7acbec9300412198b5882e46a4de06e060053` |
| `MarcoMovie-0.8.13-ios-unsigned.ipa` | iOS 15.0+ 主包（同字节兼容文件名） | `2f6d5b7190f15844a654aed7eba7acbec9300412198b5882e46a4de06e060053` |
| `MarcoMovie-0.8.13-ios14-unsigned.ipa` | iOS 14.0+ 兼容包 | `3e33896691f53922732d8c50183325104aa5bb8898b0ea22ae7dddf120c3d5cc` |
| `MarcoMovie-ios-v0.8.13-source.zip` | 见 Release 页 | 对应主线提交完整源码包（精确字节与 SHA-256 见对应 GitHub Release 发布页） |
