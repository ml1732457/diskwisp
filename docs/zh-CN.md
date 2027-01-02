<p align="center"><img src="../assets/diskwisp.png" width="86" alt="DiskWisp"></p>
<h1 align="center">DiskWisp</h1>
<p align="center"><strong>500 GB 的磁盘快满了，空间都花在哪儿了？</strong></p>
<p align="center"><a href="../README.md">English</a> · <a href="#从源码运行">从源码运行</a> · <a href="CLEANUP.md">清理规则</a> · <a href="../PRIVACY.md">隐私说明</a></p>

DiskWisp 是一款免费开源的 macOS 和 Windows 磁盘分析与清理工具。你可以逐层查找占空间的文件夹，核对重复下载的文件，查看开发缓存和本地 AI 模型的大小。扫描和比对在本机完成，无需注册或订阅。

**1.0.1 预览版**

[**下载 Mac 版**](https://github.com/ml1732457/diskwisp/releases/download/v1.0.1-preview.1/DiskWisp-1.0.1-macOS-universal.zip) · [**下载 Windows 版**](https://github.com/ml1732457/diskwisp/releases/download/v1.0.1-preview.1/DiskWisp-1.0.1-Windows-x64.zip) · [版本说明和校验值](https://github.com/ml1732457/diskwisp/releases/tag/v1.0.1-preview.1)

- **macOS 12+（Apple 芯片和 Intel）** 解压后将 DiskWisp 拖入「应用程序」。仅有临时签名，未经 Apple 公证，系统可能阻止打开。
- **Windows x64** 解压整个文件夹后运行 DiskWisp.exe。未签名，尚未完成真机验证。如缺少运行库，请安装 [Microsoft VC++ x64](https://aka.ms/vs/17/release/vc_redist.x64.exe)。

首次体验建议只扫描。请先备份重要文件，永久删除无法撤销。

![概览和智能扫描示例](images/tour-zh.gif)

[查看高清扫描截图](images/scan.png)

上图使用示例数据。扫描统计了 **5 GB**，其中 **900 MB** 可以勾选，另外 **4.1 GB** 受保护。最终释放多少，还取决于选择和实际处理结果。

## 从你遇到的问题开始

| 你想知道什么 | 打开哪个工具 |
| --- | --- |
| 哪个目录占了最多空间？ | **磁盘分析** 按分类展示占比，逐层查看文件夹，还能检查跳过的路径。 |
| 旧工程留下了哪些缓存？ | **智能扫描** 区分 Xcode 索引、编译中间文件和 Gradle 发行包，保留识别出的最新两个稳定版本。 |
| 本地大模型占了多少空间？ | 查看 Ollama 和 Hugging Face 已知目录的占用。模型目录只统计，不参与清理。 |
| 两份下载文件内容相同吗？ | **重复文件** 对同大小文件逐字节核对，选好保留项后再隔离副本。 |
| 相似照片和大视频在哪儿？ | **照片与视频** 按画面相似度分组，列出至少 100 MB 的视频，点击定位后自行核对。 |
| 哪个进程占用了 CPU 和内存？ | **资源监视** 按资源占用查看进程排行。 |

![DiskWisp 中文首页，展示系统盘容量和常用工具](images/home.png)

## 第一次清理

1. 在 **保护名单** 加入重要目录。清理上级目录时也会检查保护范围。
2. 点击 **智能扫描**，查看每项的路径和影响。搜索会保留勾选，点击 **仅已选** 核对完整清单。部分开发缓存需单独勾选。
3. 有疑问时先 **移入隔离区**。隔离仍占磁盘空间，可从 **清理记录** 恢复。原位置有同名文件时会停止恢复。

**永久删除无法撤销。** 请提前备份并退出相关应用。操作中途失败时可能已删除部分内容。重复文件只核对内容，不比较标签和扩展属性。同步目录中的改动可能传播到其他设备。

## 从源码运行

推荐 Flutter 3.47.1。macOS 需要 Xcode，Windows 需要安装 Visual Studio 的「使用 C++ 的桌面开发」工作负载。

```sh
git clone https://github.com/ml1732457/diskwisp.git
cd diskwisp
flutter doctor
flutter pub get
```

| 平台 | 运行 | 构建 |
| --- | --- | --- |
| macOS | `flutter run -d macos` | `flutter build macos --release` |
| Windows | `flutter run -d windows` | `flutter build windows --release` |

左下角 **设置** 支持简体中文、English，以及跟随系统、浅色和深色模式。两平台均通过自动构建。Mac 预览版未开启沙盒，尚未完成正式签名和公证。Windows 仍需实机交互验证，分发时需保留整个 Release 目录。

[反馈问题或建议清理规则](https://github.com/ml1732457/diskwisp/issues/new/choose) · [贡献指南](../CONTRIBUTING.md) · [第三方声明](../THIRD_PARTY.md) · [MIT 许可证](../LICENSE)
