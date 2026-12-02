# 鸿蒙界面测试剧照

两张无字剧照与一张透明片名图供 Flutter 的手机、平板和智慧屏截图测试使用。夹具只提供 CMS 响应和素材，截图由生产页面渲染。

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
