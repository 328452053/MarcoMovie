# Marco Movie macOS 0.6.3

发布日期：2026-12-02。应用版本 `0.6.3`（构建号 `75`）；Apple Silicon（`arm64`）与 Intel（`x86_64`）通用纯原生桌面应用（`.app` ZIP）。

## 本次更新

- **100% 纯原生 macOS Spatial Cinema 桌面体验重构**：
  - 界面层全面重构为纯原生 SwiftUI + AppKit + `libmpv` 播放内核（零 `FlutterView` / `FlutterViewController`），保留独立无头核心引擎负责片源、脚本与网盘调度。
  - 顶部导航栏、左侧 Logo 与右侧「多仓 / 换源」按钮针对 MacBook 刘海 / 挖孔与左上角红黄绿窗口控制键精确下移避让，播放页顶部采用无框透明 HUD 展示片名、规格徽章与独立操作按钮。
  - 卡片悬停恢复顺滑 Apple TV+ 3D 弹性微倾与空间景深动效，滚动与交互流畅度全面优化，彻底消除沙盒凭据库反复弹出钥匙串密码提示问题。
  - 专题页扩展至 8 个精选专题入口，剧集详情页全面升级为沉浸式全幅大海报背景，优化本周趋势榜单数字排版与整体视觉层级。
- **首页巨幕与详情页头图：纯原生透明艺术字 ClearLogo + 16:9 高清横版海报引擎**：
  - 实现与 iPhone 端一致的纯原生 Swift 透明艺术字 ClearLogo 与 16:9 无字纯净横版底图双通道竞速引擎（支持 TMDB 个人 API 与国内直连通道快速回退），首页巨幕与详情页共享零闪烁缓存并支持 3D 空间视差。
- **片源兼容性百倍升级（JS / JAR / Guard / AppGet / QiJi / App3Q / 网盘）**：
  - `.guard` XOR 多 DEX 深度静态只读解析：支持解包 `assets/ftyshinidie.guard` / `wexshinidie.guard` 等嵌套多 DEX（容量上限提升至 48 MB）、`fill-array-data` 字节/短整型 XOR 字符串表、`merge/*` 伴生类遍历与加密上下文 AES Key/IV、域名池自动提取。
  - 完整原生适配 `AppGet` / `QiJi`（`qijiappapi`）/ `App3Q` 协议：支持 `url|key|iv` 管道配置、远程 `.txt`/`.json` 域名池展开、AES-128/192/256-CBC 加解密与签名 POST 表单请求及 `vodParse` / `get_show` 播前解析。
  - 新增 Guard 插件零死路静态回退（上游社区 JAR 更新触发不兼容时自动走同源 `ext` 或 `.guard`/DEX 静态解包）、`csp_XBPQ` 与标准 HTTP 源 `HTTP 403` 浏览器 UA 自动重试、10 大网盘 Cookie 自动同步全订阅源与核验，并修复 `csp_DanmakuSpider` 误归类与 `csp_Mogg` 网盘识别。
- **一键片源联通性核验、批量清理与搜索重构**：
  - 订阅管理新增一键联通性核验与失效源一键清理，批量核验对重型脚本/Guard/JAR 源启用最多 4 路并发子信号量防止初始化队头饥饿超时（默认超时升级至 8s / 重型冷启动 10s）。
  - 重新设计搜索页源筛选布局，彻底消除横向片源标签与右侧排版按钮重叠问题，大幅提升多仓搜索响应速度。
- **历史记录直连续播修复**：
  - 同步包含「聚剧|四盘」及同类聚合盘搜源占位 ID（`"0"` / `"1"`）防护、净分享标识保留与历史记录原地键迁移修复。

## 包信息与构建记录

- **macOS 桌面应用包**：`MarcoMovie-0.6.3-macos-desktop.zip`（`146410510` B，兼容别名 `MarcoMovie-0.6.3-macos.zip`），SHA-256：`5362523c4efea13878ba274b9a121ecb7c5fec0e0852e1fce80451dc571a3f9b`。
- **对应源码包**：`MarcoMovie-macos-v0.6.3-source.zip`（精确体积与 SHA-256 见对应 GitHub Release 发布页）。
- **构建提交与 CI 记录**：精确构建 `macos/` 提交 `79e163a6`。[Build macOS Desktop (Job 142869683142 · Run 46710010705)](https://github.com/Pilipala9919/MarcoMovie/actions/runs/46710010705/job/142869683142) / [Public Guardrails (Job 142866592744)](https://github.com/Pilipala9919/MarcoMovie/actions/runs/46710010705/job/142866592744)（全量 `1592` 项 Flutter 测试通过 / `15` 项非桌面跳过、`82/82` 项未修改 `.app` `Mpv.framework` 实测通过、`codesign --verify --deep --strict` 无 `get-task-allow`、Universal `arm64 + x86_64` 与 `pgssub` 校验通过、`INTEL_LAUNCH_SMOKE=ALIVE_3S`）。
- **公证与已知限制**：应用采用 ad-hoc 签名未做 Apple 公证，首次运行如遇系统拦截请右键点击应用选择“打开”或核对官方 `.sha256` 校验和。
