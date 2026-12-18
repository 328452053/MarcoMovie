# Marco Movie Android 手机 / 平板 0.7.34

适用于 Android 6 及以上，版本代码 134。沿用正式签名，可覆盖升级此前的手机版并保留本地配置与收藏；本次更新仅面向 Android 手机和平板，不更改电视端或其他平台。

- **修复播放页左上角剧集小标题与实际集数错位**：修正 `PlayerChrome` 构造时硬编码回落下标 `0`（导致任意未命中集号正则的剧集永远拼接第 1 集刮削小标题）及 `switchEpisode` 克隆对象无法命中 `indexOf` 的问题，新增 `resolveEpisodeIndexInLine(...)` 按引用、`activeEpisode` 回退、唯一 URL、唯一原名顺序精确解析（并隔离跨片旧线路与重名歧义，`switchEpisode` 严防匹配到上一集）。
- **增强常见网盘与资源命名的集号识别与标题净化**：在 `EpisodeNameCleaner` 中抽离共享的右锚定技术尾标剥离与 `extractTrailingEpisodeNumber(...)`，支持紧跟中文字符的 2–3 位集号（如 `[LIBVIO]求婚大作战日版02`、`日版11`）、技术尾标与压制组后缀（如 `太阳的后裔.02.1080p.AAC.HD-GROUP.mp4`、`太阳的后裔02.HD1080P.中韩双字.mp4`）、方括号集号（如 `[02][1080P]`）及前置画质词（如 `狂飙 4K 02.mp4`），同时严格排除 `SP`/花絮/预告、4 位年份、精确剧名（如 `速度与激情10`）、单项续集（如 `沙丘2`）与 `H.265`；`clean(...)` 先剥离尾标再归一化纯数字，避免左上角出现生硬的 `02` 或长文件名回退为 `第 1 集`。
- **同步修复选集抽屉偏移与片头片尾跳过集号回退**：`PlaybackControls.formatEpisodePickerLabel` 同步应用 `boundWork` 的 `offset` 并传入 `video.title`，与刮削小标题保持一致；`MobilePlayerOverlay` 片头片尾跳过集号回退改为复用 `PlayerChrome.resolveEpisodeIndexInLine(...)`。
