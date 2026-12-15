# Marco Movie Windows x64 0.7.7

发布日期：2026-12-15。应用版本 `0.7.7`（构建号 `84`）；支持 Windows 10 / 11（64 位安装版与绿色便携版）。

## 本次更新

- **全新 Windows 影院美学与沉浸式悬浮布局**：
  - 全新设计「悬浮玻璃孤岛竖条」侧边导航（`WindowsFluentNavRail`）与 `y = 0` 一体化沉浸顶栏（`WindowsTitleBar`），无硬割裂分界线并避免 Windows 实时全屏模糊开销；支持收起/展开与快捷键切换。
  - 首页顶部升级为全画幅沉浸式影院 Hero 舞台（`WindowsHeroStage`），底部平滑渐隐融入下方推荐区，支持窗口宽高比自适应横/竖版构图与宽屏兜底海报链；分离非艺术字阴影与 `ShaderMask` 消除字底隐约方框；设置页左侧导航宽度、字号与间距随窗口尺寸自适应缩放。
- **4K 原画海报、简体中文透明艺术字（ClearLogo）与高速流式刮削**：
  - 新增 `HeroArtworkCoordinator` 与 `CanonicalArtworkMatcher`，优先拉取 TMDB 原画（`/t/p/original`）与 Metahub 4K 大图，支持免 TMDB Key 场景自动匹配高清海报与透明艺术字；严格优先简体中文 ClearLogo 并拦截国产剧集误落英文艺术字，同时支持同系列季别归属核验与渐进流式回填。
- **详情页全画幅重构与「剧照」选集模式升级**：
  - 详情页采用全画幅沉浸式高清 Hero 与艺术字排版，取消小框海报卡片；默认展开选集区，支持网格 / 剧照 / 列表多视图切换。
  - 「剧照」卡片接入 TMDB / 豆瓣分集标题、分集简介与高清剧照（移除异常占位图床），统一文字区定高不受内容多少影响；「刮削匹配」补充 TMDB 候选直搜。
- **多协议片源适配、CatPaw 路径加固与坚果云 WebDAV 409 修复**：
  - 扩展猫源（CatPaw）、Python、本地脚本包、AppYsV2 / `v1.vod`、`XYQHiker` 等常用源解析与站源健康体检面板，对安卓专属 `.jar` / `.so` 站点提供清晰扩展包与蜘蛛网关引导。
  - 修复 Windows `\\?\` 扩展路径前缀导致 CatPaw 误报缺少运行组件的问题并加固回退链；修复坚果云 WebDAV `HTTP 409` 自动逐级建目录重试。

## 包信息与构建记录

- **Windows 64 位安装版（Inno Setup）**：`MarcoMovie-0.7.7-windows-x64-setup.exe`（`73242479` B，兼容别名 `MarcoMovie-0.7.7-windows-setup.exe`），SHA-256：`28efb3c6884298115a4b225a8b8f4478c4ffb3dc2946c94019a6ce435e7637f4`。
- **Windows 64 位绿色便携版**：`MarcoMovie-0.7.7-windows-x64-portable.zip`（`102215754` B，兼容别名 `MarcoMovie-0.7.7-windows-x64.zip`），SHA-256：`334a3b07942979f98f692689245f8052327b85cb62dc3cdedffe746bd61c292f`。
- **对应源码包**：`MarcoMovie-windows-v0.7.7-source.zip`（`61048844` B），SHA-256：`4be217511c04ca5eaf9172d1b6c87745019a3b84a29e9940796a91eb5d479cc7`。
- **精确构建提交与验证**：`0b2953a5ce79948d3e6bf110625aece182bded68`。公开内容合规守卫（`3516` 文件）、`README.md` 版本同步守卫、Inno Setup 6.7.3 脚本预检、Windows 与三端一致性 Flutter 测试（`153/153`）、打包 `libmpv-2.dll` 专项回放验证（`13/13`）、内嵌 Python `3.11.9` / Node `22.22.3` 校验及跨平台脚本回归（`58/58`）全部通过。
- **已知边界**：安装包与便携程序未购买商业代码签名；商业显卡与各类第三方站源实播仍待用户反馈持续验证。
