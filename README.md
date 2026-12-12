<p align="center">
  <img src="assets/branding/app-icon.png" width="96" alt="轻小说文库 Pro" />
</p>

<h1 align="center">轻小说文库 Pro</h1>

<p align="center">基于 Flutter 的 Android 轻小说阅读客户端</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-Android-555555?style=flat-square" alt="Android" />
  <a href="assets/licenses/GPL-3.0.txt"><img src="https://img.shields.io/badge/License-GPL--3.0-555555?style=flat-square" alt="GPL 3.0" /></a>
</p>

## 来源与署名

本项目是 [mikufoxxx/Wenku8_Flutter](https://github.com/mikufoxxx/Wenku8_Flutter) 的衍生作品，后者重构自 [MewX/light-novel-library_Wenku8_Android](https://github.com/MewX/light-novel-library_Wenku8_Android)。

感谢 MewX、Baby Pepper（SeraphRoy）、Jack Liu（aaassseee）以及两个上游项目的全部贡献者。完整署名、修改说明与许可边界见 [NOTICE](NOTICE) 与 [第三方组件与条件](docs/THIRD_PARTY.md)。

## 简介

轻小说文库 Pro 是面向 Android 手机与平板的轻小说阅读客户端，集成书籍发现、书架管理、本地书库、离线阅读与在线听书。奶白玻璃材质、档案式排版与立体书架贯穿界面，阅读器支持滚动、横排翻页、竖排翻页和大屏对页。

## 界面预览

<p align="center">
  <img src="docs/images/discovery.png" width="30%" alt="发现" />
  &nbsp;
  <img src="docs/images/reader.png" width="30%" alt="阅读器" />
  &nbsp;
  <img src="docs/images/settings.png" width="30%" alt="设置" />
</p>

## 功能特性

- **书籍发现**：分类、排行、出版文库；按书名、作者或标签筛选搜索，点击详情页作者或标签查看相应书单。
- **书架管理**：立体书架支持循环轮播、惯性滚动、吸附与触觉反馈，可切换为纯列表；与本地书库共用自定义分类，分类可与阅读状态、书籍来源叠加筛选。
- **阅读排版**：上下滚动、横排翻页与竖排翻页，大屏对页；可选逐段接续、平移、覆盖、纸页翻动或无动画。配色、字号、行距、页边距、段落间距、缩进与对齐支持实时预览；支持导入 TTF／OTF，App 与阅读器可分别设置字体。
- **阅读工具**：可展开的分卷目录、书签定位与高亮、章内查找、封面与插图大图查看、双指缩放与原图保存、分区点按与音量键翻页、自动滚动与跨章衔接；可选择点书直接续读，在阅读器打开书籍详情。
- **离线阅读**：App 内章节缓存、缓存管理、阅读历史、进度续读与本地备份。
- **本地书库**：多选导入 TXT、EPUB、Kindle、FB2、PDF、DOCX、RTF、HTML、Markdown 与 ZIP；支持扫描共享存储或指定文件夹，勾选后导入。同系列分卷可合并，保留目录、插图与阅读记录；支持分类整理、书籍信息编辑与分卷顺序调整，可单独管理或与缓存书籍合并展示，并按来源筛选。
- **网盘与同步**：OpenList／WebDAV、夸克网盘导入（实验性），通过 OneDrive、Google Drive 等系统云文档入口手动合并同步原书与阅读记录。
- **在线听书**：中文音色、自定义 Microsoft SSML 接口、0.5～3 倍速、段落跟随、睡眠定时、后台与锁屏控制。
- **账号与社区**：文库账号、云书架、书评与回复。
- **中文支持**：简体中文、香港繁体与台湾繁体，可跟随系统或手动选择。
- **性能设置**：帧率偏好与低性能设备模式，可独立调整玻璃折射、模糊、动效与立体书架。
- **使用方式**：离线时隐藏发现、保留可离线阅读的书；阅读器模式保留本地或合并书架与「我的」，随书库展示方式联动。

## 本分支相对上游的改动

- **液态玻璃**：改用 `liquid_glass_widgets` 包；滑块拇指与底部 Dock 共用同一套磨砂玻璃，共享设置里的模糊度与不透明度。
- **官网登录**：新增内置 WebView 登录与安全验证恢复，保留中继登录路径。
- **预测式返回**：新增开关。关闭后边缘滑动仍然返回，但不再用缩小卡片预览接管手势，封面与图标的共用元素飞行不会被打断。
- **发现页**：常用榜单直接可见，已选标签显示为可移除的标签。
- **账号页**：身份信息在前，连接诊断在后。
- **阅读器**：修复顶栏标题在浅色纸张下被正文穿透的问题。
- **动效**：进场与按压释放曲线重做为更平缓的版本。
- **细节**：书签页删除操作移到行尾，详情页状态与编号排成一行，列表结束标记加细线，装饰性档案编号降低字重与字距。

## 构建

开发环境：**Flutter 3.44.8 / Dart 3.12.2、JDK 17、Android SDK**。

```sh
git clone https://github.com/AAACheems/Wenku8_Flutter_Pro.git
cd Wenku8_Flutter_Pro
flutter pub get
flutter build apk --release --target-platform android-arm64
```

公开源码不附带文库 API 实现：`libcpp.so` 不在仓库内，直接构建可用于本地导入与阅读，文库联网功能不可用；正式 APK 需单独提供该运行库。

签名配置与发布流程见 [构建发布指南](docs/RELEASING.md)。阅读与自定义语音见 [阅读器与本地书库](docs/READER.md)，网盘连接见 [网盘导入指南](docs/CLOUD_IMPORT.md)，标签与关键词用法见 [搜索指南](docs/SEARCH.md)。

## 许可

应用源码保留原项目的 [GPL v2 或后续版本声明](LICENSE)，本 Flutter 组合版本按 [GPL v3](assets/licenses/GPL-3.0.txt) 分发。衍生作品不能改标为 MIT 或 Apache。

- 内置字体：[Adobe Source Han Serif CN](https://github.com/adobe-fonts/source-han-serif)，[SIL OFL 1.1](assets/fonts/OFL-SourceHanSerif.txt)。
- 在线语音协议适配：[rany2/edge-tts](https://github.com/rany2/edge-tts)，[LGPL v3](assets/licenses/edge-tts.txt)。
- 液态玻璃：[liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets)，MIT。

完整版权声明与接口运行库分发条件见 [NOTICE](NOTICE) 和 [第三方组件与条件](docs/THIRD_PARTY.md)。
