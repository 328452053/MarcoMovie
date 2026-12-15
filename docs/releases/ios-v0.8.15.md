# Marco Movie iOS / iPadOS 0.8.15（构建号 122）

发布日期：2026-12-15。

## 主要优化与修复

- **修复播放中切后台返回卡顿及刷新/换源无法播放的问题**：
  - 为 `LoopbackTcpListener` 补齐后台挂起后的内核监听句柄存活检测（`isListeningHealthy` / `verifyLoopbackReachable`）与失效回调，带动本地请求头代理（`LocalHeaderProxyServer`）、网盘 Range 代理（`NetdiskRangeProxyServer`）、SMB 流代理（`SmbMediaStreamProxy`）、Python 本地代理（`PythonLocalProxyServer`）、离线 HLS 租约（`OfflineHlsLease`）、CatPaw 运行时宿主（`CatpawSourceHost`）与流预热器（`PlaybackStreamPrewarmer`）在切回前台或刷新/换源时自动重建监听端口并轮换失效的上游 `URLSession`。
  - 修复 `MMMpvNativeBridge` 与 `MarcoMpvMetalView` 进后台时的 OpenGL ES / Metal 渲染同步暂停（`glFinish()` + 排空渲染队列），避免 GPU 后台命令提交触发 iOS 挂起异常；完善 `AVAudioSession` 中断恢复、`resetEngineForRecovery()` 兜底重建与 `MarcoAvPlayerEngine` 前台音画恢复，并在 `SceneDelegate`、`AppStateStore`、`CinemaPlayerViewController` 与 `SplitMiniPlayerViewController` 协同执行切回前台后的播放链路恢复。
- **修复 MDBList 烂番茄 API Key 验证失败**：
  - 全面迁移至 MDBList 官方 API v2 路径（`/tmdb/{movie|show}/{id}`、`/imdb/{movie|show}/{id}`、`/search/{movie|show|any}?query=...&year=...` 适配嵌套 `ids.imdbid`/`tmdbid`，以及 `/user?apikey=...` 配额连通性兜底），彻底解决旧根路径返回 HTML 文档导致测试失败与评分缺失的问题。
  - 在 `IOSStorageManager` 与测试入口增加 `normalizeMdblistApiKey`，自动清洗首尾空白、引号与误粘贴的 `apikey=` 前缀，并返回清晰中文诊断提示。
- **优化本地已缓存视频播放，支持自动下一集连播**：
  - 新增 `OfflineDownloadPlaylistBuilder` 自动归组同一剧集已完成缓存的分集并按自然剧集序排序，`LibraryViewController` 点击任意本地缓存分集即可带入完整离线播放列表，支持自动连播下一集与手动切集。
  - 在 `CmsClient.resolvePlayableStream` 入口增加本地文件零网络直通快路径，彻底避免离线切集触发网络/爬虫解析；修复 `MarcoMpvMetalView` 在 `keep-open=yes` 模式下播完末尾触发 `eof-reached` 时未回调 `mpvMetalViewDidComplete` 的问题，使 AVPlayer 与 libmpv 双内核均能稳定自动下一集。
- **修复 AI 实验室 ChatGPT / Codex 订阅登录打开网页显示错误代码的问题**：
  - 将 Codex OAuth 回调地址修正为 OpenAI 官方白名单 `http://localhost:1455/auth/callback` 并补齐 `codex_cli_simplified_flow=true`、`originator=codex_cli_rs`、`id_token_add_organizations=true` 参数，彻底解决此前使用 `marcomovie://` 回调导致 `auth.openai.com` 返回原始 JSON 错误代码无法登录的问题。
  - 新增本地回环桥接服务 `AiOAuthLoopbackCallbackServer`（监听 `127.0.0.1:1455` 与 `[::1]:1455`），授权完成后自动捕获回调并 302 跳转 `marcomovie://oauth/callback` 一键关闭认证页返回应用；同时支持手动粘贴 `localhost:1455` 回调链接或 Codex CLI `auth.json`。
  - 完整适配 ChatGPT Codex 订阅后端（`/backend-api/codex`：自动解析 JWT `chatgpt_account_id` / 套餐邮箱、支持 `/models?client_version=...` 模型拉取与 `/responses` SSE 流式响应解析，并自动迁移旧版遗留的 `api.openai.com` 配置）。
- **优化字幕样式为无背景框纯文字，支持自由调整字体大小与垂直位置**：
  - 彻底移除播放页字幕半透明黑色背景框，采用纯文字白色填充搭配黑色描边与柔光投影（同时为 AVPlayer 注入全透明背景 `AVTextStyleRule`），画面观感更通透且在亮暗场景均清晰易读。
  - 在播放页「字幕/弹幕」菜单新增「字幕大小与位置…」入口，呼出顶部悬浮玻璃调节面板（不遮挡下方字幕区域；当前无台词时自动展示示例字幕实时预览），支持滑块与步进微调字号（`12–38 pt`）与垂直位置（`-60 ~ +220 pt`）并一键恢复默认。
  - 在「设置 → 播放设置」同步新增「字幕大小与位置（纯文字无背景框）」16:9 可视化预览设置页，调整结果实时持久化并同步至横屏、竖屏与折叠屏播放器。

## 下载

- iOS 15.0 及以上（含 iPhone Duo / iPad）选择 `MarcoMovie-0.8.15-ios-iphone-ipad-unsigned.ipa`。
- iOS 14 选择 `MarcoMovie-0.8.15-ios14-unsigned.ipa`。

## 验证范围

- CI 构建提交：[`ba5cebb1`](https://github.com/Pilipala9919/MarcoMovie/commit/ba5cebb1afca900e13dba388a1bc3c98b65e8ab2)
- CI 全量验证记录：[Run #49582177467](https://github.com/Pilipala9919/MarcoMovie/actions/runs/49582177467)（5/5 全部通过：离线护栏与 42 项 iOS Python 护栏、iPhone/iPad 横竖屏模拟器验证与 313 项 `MarcoIOSCore` Swift 单测、Xcode 27 主包与 Duo 姿态旋转测试、Xcode 26 主包与 Swift 单测、Xcode 16 iOS 14.0+ 兼容包构建验包）

## 安装包 SHA-256

| 文件 | 大小 / 说明 | SHA-256 |
|---|---|---|
| `MarcoMovie-0.8.15-ios-iphone-ipad-unsigned.ipa` | 62845182（iOS 15.0+ 主包，推荐） | `931c767da03281c11b142180b2333d43418b546b2fd0d3121ce6138cc3b1727e` |
| `MarcoMovie-0.8.15-ios-unsigned.ipa` | 62845182（iOS 15.0+ 主包，同字节兼容文件名） | `931c767da03281c11b142180b2333d43418b546b2fd0d3121ce6138cc3b1727e` |
| `MarcoMovie-0.8.15-ios14-unsigned.ipa` | 65423906（iOS 14.0+ 兼容包） | `020bc4b550037ad7a6d3a35889dc72858e0209da7a71cee43836bf6f05491d4e` |
| `MarcoMovie-ios-v0.8.15-source.zip` | 见 Release 页 | 对应主线提交完整源码包（精确字节与 SHA-256 见对应 GitHub Release 发布页） |
