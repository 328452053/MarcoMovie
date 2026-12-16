# Marco Movie Android 手机 / 平板 0.7.28

适用于 Android 6 及以上，版本代码 128。沿用正式签名，可覆盖升级此前的手机版并保留本地配置与收藏；本次更新仅面向 Android 手机和平板，不更改电视端或其他平台。

- **修复 Android 16 / MPV Native `SIGABRT` 崩溃与内存膨胀**：移除 `MpvPlayer` 中无读取方的 `sub-text` 字符串属性监听，为全部 `MPVLib.EventObserver` JNI 回调增加异常兜底并将 `freezeWatchdog` 统一调度到主线程；`releaseInternal()` 调整为先置 `vo="null"` 并解绑 Surface 再执行 `stop`/`destroy`；收敛 64 位 `vd-lavc-threads`（6 线程）与 `demuxer-max-bytes` 上限（≤ 96 MB / 128 MB）；修复 `VideoOutput`、`MobileInlinePlayer` 与 `PlaybackController` 在 Surface 切换/接管失败与关闭动效期间提前释放 `ANativeWindow` 的竞态。
- **修复 Android 12–16 大体积 Tombstone 截断乱码**：将 `CrashReportStore` 读取 `ApplicationExitInfo` 崩溃流上限提升至 `512 KB` 并支持 Protobuf 尾部截断容错，确保完整保留 `Signal`、`AbortMessage`、`Cause` 与崩溃线程堆栈。
- **修复 `.iso` 蓝光原盘播放失败（含夸克等网盘 4K / Dolby Vision / TrueHD 原盘）**：扩展 `BlurayIsoProxy` 识别夸克 CDN 查询参数文件名、本地代理 `/proxy` 路径与原盘剧集名；修复 63.7 GB+ UHD UDF 2.50 元数据分区跳过块 0（正确识别 `0xFFFFFFFF` 未使用哨兵）、Type 2 分区误判、Reserve VDS、多扇区 AED、大数量 `.mpls` 扫描超时回退及网盘 302 重定向保留 `Cookie` 与过期自刷；新增 `annotateBlurayIsoPreflight()` 将蓝光 `.m2ts`/`.vob`/`.iso` 预检直走 MPV，并在 Media3 内置 192 字节 `BdavM2tsExtractor` 解封装适配器，即便关闭自动切核或强制使用 Media3 也可顺畅播放与拖动进度。
