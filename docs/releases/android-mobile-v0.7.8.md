# Marco Movie Android 手机 / 平板 0.7.8

发布日期：2026-11-29。应用版本 `0.7.8`（版本代码 `108`）；最低 Android 6 / API 23（双架构 `armeabi-v7a` + 16 KB 页面对齐 `arm64-v8a`）。

## 本次更新

- **修复 Android 16（384 MB 堆上限机型）多源/多仓并发下的底层 `SIGABRT` 闪退与 Tombstone 诊断截断**：
  - `NativePythonEngine` 与 `android_runner.py` 改为共享 4 线程有界工作池（2 MB 栈守护线程）与按操作分级的执行超时（12s/15s/30s），统一配置 `socket.setdefaulttimeout(12.0)`、`requests.Session.request` 默认超时 `(8.0, 12.0)` 与线程局部连接池复用（避免频繁重建 OpenSSL `X509_STORE`），并实现 `_SPIDERS` 24 实例 LRU 回收。
  - `python_bridge.c` 与 `quickjs_deadline.c` 移除多线程初始化期 `setenv()` 竞争（改由 Python `configure_runtime` 注入路径），补齐全部 JNI `ExceptionCheck`/`ExceptionClear` 与 4 MB/8 MB 传输上限守卫。
  - `NativePythonEngine` 将解压后的 `lib-dynload/*.so` 硬化为只读（兼容 Android 16 W^X 动态加载与符号回溯），并在 `build_android_mobile.py` 剔除冗余 `lib*_chaquopy.so` 桩库以免干扰第三方 JAR 插件。
  - `SourceController` 新增跨仓异构外置 `spider.jar` 原生库隔离与访问序 LRU 引擎缓存淘汰（结合 `MobileSearchPage` 低内存钩子与 384 MB 堆并发上限收敛），防止多仓全搜期间 Native 内存膨胀。
  - `CrashReportStore` 新增零依赖 Android 12–16 AOSP `tombstone.proto` 解析器与规范化崩溃帧指纹，优先输出 `Signal`、完整脱敏 `AbortMessage`、`Cause` 与按 `crashingTid` 定位的崩溃线程栈，避免同类信号碰撞为同一指纹。
- **播放页字幕调整与弹幕设置全面重构**：
  - `PlaybackControls` 与 `MobileBottomSheet` 将字幕控制台重构为紧凑居中卡片，限制安全高度与卡片宽度防止超出屏幕边界。
  - `MobilePlayerOverlay` 与 `Prefs` 放宽四角 HUD 信息浮窗偏移范围，支持实机全屏拖拽并贴合屏幕顶部/边缘至 `(0, 0)`。
  - `DanmuSettingsPanel`、`DanmuSegmentCache` 与 `DanmakuView` 固定弹幕弹窗顶部标题栏防止滚动内容遮挡，并将行数（`1–14`）、字体大小（`10sp–30sp`）、移动速度（`0.50x–2.00x`）与不透明度（`0%–100%`）改为线性无极滑轨调节。
- **搜索页多仓同步搜索与左右双栏网格**：
  - `MobileSearchPage` 与 `Cms` 支持在搜索界面勾选多个子仓库同步搜索以及一键全搜，并默认开启左侧线路筛选栏 + 右侧 `2–4` 列自适应海报网格（`DEFAULT_SEARCH_SIDEBAR = true`）。
- **首页、多仓小卡片、片源气泡菜单与二级设置收纳**：
  - `MobileHomePage` 约束顶栏超长站源名称最大宽度并省略号截断，防止超出屏幕右侧边界。
  - `MobileHomeSections` 将首页专题显示开关升级为胶囊风格并支持长按拖拽排序。
  - `SourcePicker` 将多仓订阅管理改造为双列紧凑小卡片视图；点击片源线路 `...` 改为就地弹出轻量锚定气泡，保持母弹窗驻留且父子返回层级清晰一对一，全面清理手机端旧液态玻璃弹窗回退残留。
  - `MobileSettingsScreen` 对二级设置页面重新分组归纳，将低频进阶明细收纳进可折叠分组同时保留全部设置检索入口。

## 安装与校验

- **正式包名**：`com.pilipala.marcomovie`（Mobile edition，`minSdk 23` / `targetSdk 28`；同字节兼容别名 `MarcoMovie-0.7.8-mobile.apk`）。
- **官方签名证书 SHA-256**：`2549f01e89c41201ea171847048228c6df79a7c57fff2ec9a439195c757a80de`。
- 说明：最终构建提交哈希、APK / `.idsig` / 源码包字节大小与 SHA-256 校验值随正式 Release 发布记录同步更新。
