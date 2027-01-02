<p align="center"><img src="assets/diskwisp.png" width="92" alt="DiskWisp"></p>
<h1 align="center">DiskWisp</h1>
<p align="center">看清磁盘空间去了哪里，选好再清理。</p>
<p align="center">1.0.1 · macOS · Windows 实验支持 · MIT</p>

![DiskWisp首页，含智能扫描、空间分析、照片与视频等入口](docs/images/home.png)

DiskWisp是一款用 Flutter 编写的桌面空间分析工具。想腾出空间时，先用智能扫描找缓存和日志。想知道整块磁盘被谁占用时，再看空间概览、目录和大文件排行。扫描与图片比对均在本机完成。

[English guide](docs/EN.md)

## 1.0.1 更新

- 左下角「设置」可切换简体中文和 English，外观可选择跟随系统、浅色或深色，偏好保存在本机。
- 首页整合磁盘容量和常用工具，扫描完成后直接展示分类与勾选列表。

![英文深色首页](docs/images/english-dark.png)


- 重复文件按大小分组，再逐字节核实内容。每组保留一份，可逐项隔离并从清理记录恢复。仅比较文件内容，忽略标签和扩展属性。请优先选择本地、非同步的个人文件夹。
- 添加自定义保护目录。保护覆盖目录内文件，也阻止整体清理其上级目录。
- 智能扫描搜索保留选择，支持仅看已选。全选排除需要单项核实的开发缓存。
- 增加开发工具缓存与本地模型的空间统计。模型仅统计，不参与清理。

## 第一次使用

1. 点击 **智能扫描**。总量包含受保护的内容，只有符合规则的项目可以勾选。
2. 在 **全部项目** 中按名称或路径筛选，展开查看原路径和清理影响。退出相关应用后再操作。
3. 先用 **移入隔离区**，需要时从 **清理记录** 恢复。隔离仍占磁盘空间，恢复遇到同名文件会停止。
4. **永久删除无法撤销**。确认有备份且不再需要后再使用。批量停止只影响尚未开始的项目。

![智能扫描结果，展示已分析、可选清理和受保护空间](docs/images/scan.png)

*截图由应用界面使用示例数据渲染，数字不代表性能或可释放空间。*

| 入口 | 可以查看什么 |
| --- | --- |
| 智能扫描 | 缓存、日志、Xcode 编译数据、Gradle 版本及 npm 缓存 |
| 磁盘空间分析 | 分类占比、逐层目录、跳过项目及读取错误 |
| 大文件查找 | ≥ 100 MB 的文件，最多列出最大的 100 个 |
| 照片与视频 | 指定文件夹内的相似照片和大视频，仅预览和定位，跳过系统照片图库 |
| 资源监视 | 整机 CPU、内存和进程排行。进程 CPU 按单核计 |

## 从源码运行

推荐 Flutter 3.47.1，先运行 `flutter doctor` 检查桌面工具链。macOS 需要 Xcode，Windows 需要 Visual Studio 的“使用 C++ 的桌面开发”工作负载。此仓库只提供源码，不包含本地签名的预览包。

```sh
flutter pub get
flutter run -d macos
```

Windows 将最后一行换成 `flutter run -d windows`。构建使用 `flutter build macos --release` 或 `flutter build windows --release`。Windows 需保留完整 Release 目录。

macOS 已在 Apple Silicon 本机运行。当前为非沙盒预览版，未完成 Developer ID 签名与公证。Windows 尚待实机验证。[桌面 CI](.github/workflows/desktop.yml) 包含静态分析、测试、临时目录清理验证和双平台构建。

## 了解更多

[清理规则](docs/CLEANUP.md) · [隐私说明](PRIVACY.md) · [贡献与反馈](CONTRIBUTING.md) · [第三方声明](THIRD_PARTY.md) · [MIT 许可证](LICENSE)
