# Marco Movie Android 电视 / 盒子 0.6.8

发布日期：2026-11-29。应用版本 `0.6.8`（版本代码 `105`）；最低 Android 6 / API 23（`armeabi-v7a`）。

## 本次更新

- **全界面统一弹簧平滑聚焦动效、聚焦音效与搜索引擎焦点/遮挡修复**：
  - 将 `TvFocusFrame` 与 `FocusMotion` 物理弹簧浮起/滑动焦点动效统一应用于首页、导航栏、设置页、历史记录及搜索键盘，消除移动生硬感并支持聚焦音效调节（`TvFocusSound`）；
  - 取消搜索页输入按钮异常抖动，修复联想词展示区上方留白过大与收起再展开输入框后右侧线路名称卡片遮挡输入框的问题。
- **10 大网盘一级卡片配置中心、全源凭据同步与 1:1 正方形扫码弹窗**：
  - `AccountPanel` 统一并列展示夸克、UC、百度、阿里、115、光鸭（PikPak）、迅雷、天翼、移动、123 共 10 大网盘一级入口，下线并清理冗余「更多网盘」二级 picker 及旧版嵌套列表页；
  - 新增 `NetdiskCookieSync`，扫码登录后自动将网盘 Cookie/Token 同步写入当前全部有效订阅蜘蛛源并修复「光鸭」误识别；
  - 将 `NetdiskQrBubble` 与 `PluginDialogStyler` 扫码弹窗收紧为四边等距极简 1:1 正方形二维码卡片。
- **彻底消除浅色海报背景菱形纹与封面沉浸式海报平滑切换**：
  - `ImmersivePoster`（`decodeHeroPreviewBytes` / `decodeWideBytes` / `decodePortraitHdBytes`）全面改用 32 位 `Bitmap.Config.ARGB_8888` 并移除 `composeFeatheredHeroBitmap` 与 `HomeAmbient`（`320×180`）中的 `Paint.DITHER_FLAG`，在 `MainActivity.onCreate` 声明 `PixelFormat.RGBA_8888`；新增高调浅色海报亮度感知压暗（`estimateHeroHighKeyFactor`）与氛围光亮区收敛，消除高明度海报上的 Bayer/FRC 菱形网格伪影；
  - `HomeScreen` 新增 `HeroCoverImageView` 与 `HeroCrossfadeDrawable`（基于 `PorterDuff.Mode.ADD` 线性恒等式实现 280ms 零闪暗交叉过渡），同步移除竖版缓存直接填充宽框的逻辑并对左右邻卡预热 `HERO_FEATHERED_CACHE`。
- **首页「未完待续」双卡直达续播与全站专题/片库直达详情页**：
  - 在「近期热剧」左侧并排新增 **「未完待续」** 专题，展示最近最多 2 条观看记录与进度条，点击经由 `CatalogScreen.resumeHistoryPlaybackDirect` 直达对应集数与断点全屏续播（并保护 `miniMode` 与播放器返回栈回到首页原卡位）；
  - `MainActivity.openListing` 与 `TvDetailHost` 统一拦截 `msearch:` 及纯推荐源卡片，首页专题栏与片库剧集点击及第 3 阶段扩展跨源自动匹配均直接在 `TvV17DetailScreen` 内完成，不再跳入全局搜索页。

## 安装与校验

- **正式包名**：`com.pilipala.marcomovie`（TV edition，`minSdk 23` / `targetSdk 28`；同字节兼容别名 `MarcoMovie-0.6.8-preview.apk`）。
- **官方签名证书 SHA-256**：`2549f01e89c41201ea171847048228c6df79a7c57fff2ec9a439195c757a80de`。
- **精确产物摘要与验证记录**：将在干净构建、签名校验与小米电视实机升级验证后补齐精确 COMMIT SHA 与校验和。
