# 鸿蒙界面测试剧照

这些影片素材供 Flutter 的手机、平板和智慧屏验收使用。夹具只提供 CMS 响应和素材，截图由生产页面渲染。

## 与 Apple TV 共用的《Tears of Steel》

《Tears of Steel》（2012）由 Blender Institute 制作，© Blender Foundation，按 Creative Commons Attribution 3.0 使用。这里使用官方新闻包中的无字剧照和透明片名进行界面验收。Apple TV 美术采集提交为 `668a2b833aa513f05530cc115dff599e07ee1ed3`，新闻包 SHA-256 为 `4caa3af6046970d5d33d6c8b2ee2556094e1c96eaf3813d0912c1df3780dd34e`。[电影署名与许可](https://mango.blender.org/about/) · [官方新闻资料](https://mango.blender.org/events/) · [Apple TV 原图及导出物](https://github.com/Pilipala9919/MarcoMovie/actions/runs/46898684348)

| 鸿蒙夹具 | Apple TV 来源与处理 | SHA-256 |
| --- | --- | --- |
| `tears-of-steel.jpg` | `originals/07_3f.jpg`，取自新闻包的 `4k_renders/07_3f.jpg`。保留 3840 × 1600 原始 JPEG 字节及 2.4:1 画幅 | `8dfd0b6b85f6b3795564196920b4e31bde8db2568f87f8b1e5aeecb3a7466009` |
| `tears-of-steel-logo.png` | `46-TOSlogo.png`，Apple TV 流程按官方 `TOSlogo.svg` 的绘图边界导出，1600 × 271。保留白色字形与透明通道，未改色 | `46193f6e28c6c2af9eb35ac9d6a4f0a047b13b59b2e13a9f83f6a038236dff40` |

鸿蒙测试片单为这张特定剧照补充了人工标注的演员面部中心，原图归一化坐标为 `(0.57, 0.33)`。播放源可用 `vod_backdrop_focus_x`、`vod_backdrop_focus_y` 两个可选字段表达同类信息。生产页面按实际画幅和窗口取景，缺少有效坐标时沿用窗口的默认取景。

## 交互回归素材

- `bunny.png` 是《Big Buck Bunny》的 1280 × 720 原比例剧照（片段 39 秒）。`bunny-title.png` 从同片开场 27 秒处的白色片名提取透明通道。© 2008 Blender Foundation，按 CC BY 3.0 使用。[剧照片段](https://github.com/ietf-wg-cellar/matroska-test-files/blob/master/test_files/test4.mkv) · [片名片段](https://github.com/ietf-wg-cellar/matroska-test-files/blob/master/test_files/test1.mkv)
- `dream.png` 是《Elephants Dream》的 1024 × 576 剧照（片段 38 秒），用于片库卡片。© 2006 Blender Foundation / Netherlands Media Art Institute，按 CC BY 2.5 使用。[片段](https://github.com/ietf-wg-cellar/matroska-test-files/blob/master/test_files/test3.mkv)
- [Matroska 测试集出处及署名说明](https://github.com/ietf-wg-cellar/matroska-test-files#license)

## 重拍

在 `flutter/` 准备好依赖和工程素材后运行以下命令。在 Linux 可使用本地 Noto Sans CJK 字体。普通 CI 测试省略两个环境变量，仍会检查四个窗口中剧照和片名均完成解码，并能从首页进入同一影片的详情。

```sh
MARCO_UI_CAPTURE_DIR=../dist/harmony-screenshots \
MARCO_UI_CAPTURE_FONT=/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc \
flutter test test/harmonyos_screenshots_test.dart
```

截图采用离线导入的 CMS 片单、深色主题，并在设置中关闭联网精选。手机窗口为 390 × 844，平板为 1100 × 760，二合一由 1280 × 800 调整至 640 × 800，智慧屏为 1920 × 1080，尺寸单位均为 Flutter 逻辑像素。
