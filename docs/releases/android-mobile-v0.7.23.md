# Marco Movie Android 手机 / 平板 0.7.23

适用于 Android 6 及以上，版本代码 123。可覆盖升级此前的手机版并保留本地配置与收藏；本次更新仅面向 Android 手机和平板，不更改电视端或其他平台。

- **MPV 缓存长时间播放防卡屏**：普通 SDR 片源改为以更稳定的 `vo=gpu` 启动（仅在开启 Anime4K 或检测到真实 HDR / 杜比视界时自动切换 `vo=gpu-next`），避免 Android `TextureView` 下 `libplacebo` 播放约 20 分钟后画面卡死但仍有声音的问题；针对本地离线/缓存文件关闭网络流缓存并注入 HLS/TS 容错 `fflags` 与 `framedrop=vo`；新增画面停滞看门狗（`VideoFreezeWatchdog`），出现有声无画时自动尝试 VO 恢复并在必要时按当前进度无缝回退 Media3；保护 `MediaDiskCache` 当前正在播放的缓存目录与 `meta.json` 不被容量裁剪误删，仅按块号从旧到新清理历史分块。
- **首页上下滑动闪屏抖动修复**：滚动经过顶部精选大图横幅时改用轻量级状态栏图标反色更新（`updateMobileStatusBarIconPolarity`），不再反复重置窗口背景或触发 `DecorView` / `WindowInsets` 级联重布局，配合 38%–46% 迟滞防抖与 `relayoutForCurrentPosture` 无变化跳过守卫，彻底消除首页滑动中途重建横幅导致的闪屏与跳动；回顶部悬浮按钮改用 `INVISIBLE` 切换，避免滑动时触发 `requestLayout`。
- **剧集详情与每集剧集画面刮削修复**：扩展 TMDB 中文 CMS 分类（国产剧、美剧、韩剧、日剧、动漫、综艺、短剧等）与分集编号识别，新增面向第 2 季+跨年与带清晰度后缀片名的两阶段智能匹配与季数/英文缺省剧照补全；修复 TMDB 异步回调返回后未刷新已渲染分集卡片剧照与简介的问题，按实际集号（兼容倒序与偏移）准确加载 16:9 居中分集画面；支持手动绑定后继续补全 TMDB 分集剧照，并在「作品刮削」弹窗接入已配置的 TMDB 候选与分集剧照持久化。
- **半屏小窗竖屏短剧换集比例修复**：切集过渡阶段在新集分辨率尚未回报前保留当前竖屏比例框而不拉伸成铺满效果，并在 `MoviePlayer` 绑定监听、`STATE_READY` 与首帧渲染时主动回放 `VideoSize`；统一先 `setSurfaceSize` 再 `setSurface`，同时在 `isInLayout`、槽位重绑与播放心跳中增加比例自愈校验。
- **搜索页左侧片源筛选栏生效修复**：将 `MobileLargeScreenPolicy.searchSidebarDp` 最小可用阈值调整为 `280dp`，解决常规手机屏幕扣除页面边距后（`328dp–358dp`）即使在设置中打开「搜索页左侧片源筛选栏」也无法显示侧栏的问题。
