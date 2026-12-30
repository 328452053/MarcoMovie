# Marco Movie Windows x64 0.7.14

2026 年 12 月 30 日发布，构建号 91。支持 Windows 10 / 11 64 位，提供安装版与绿色便携版。应用不内置影视资源。

## Emby / Jellyfin `.strm` 302 直链播放修复

- **修复 Emby / Jellyfin `.strm` 302 直链资源误走 NAS 转码导致服务端 CPU 满载问题**：在 `PlaybackInfo` 请求中将 `MaxStreamingBitrate` 提高至 `1000000000`，为 `DirectPlayProfiles` 补充 `strm`、主流音视频编码及兜底 Video Profile，并补充内封与外挂字幕 `SubtitleProfiles`，从源头避免服务端因未探测 `.strm` 媒体信息而下发转码流。
- **统一 Emby 与 Jellyfin 客户端直连地址解析与鉴权隔离**：优先使用外部 `DirectStreamUrl`、客户端可达的 HTTP(S) `Path`（自动跳过回环与容器内网单标签主机）、保留反代前缀并剥离凭据参数的同源 `DirectStreamUrl` 与 `/Videos/{id}/stream?Static=true` 直链，仅在命中转码分支时才退回同源 `TranscodingUrl`；同时严格按同源规则附带认证请求头，防止向外部 302 直链透传服务器 Token。
