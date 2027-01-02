# 第三方软件与图标

DiskWisp原创部分适用 [MIT](LICENSE)。下列素材和组件保留各自的版权和许可条件。

| 内容 | 来源与许可 |
| --- | --- |
| Flutter 框架、测试库、平台工程模板 | [Flutter SDK，BSD-3-Clause](docs/licenses/Flutter.txt) |
| ffi、path、file_selector 及锁定依赖 | [随包附带的许可证文本](docs/licenses/packages.txt)，包含运行和开发依赖 |
| Material Icons | Google，来自 Flutter SDK 的 MaterialIcons-Regular.otf。保留 [SDK 随附的 CC BY 4.0 声明](docs/licenses/MaterialIcons.txt) 和 [上游项目](https://github.com/google/material-design-icons) 信息。界面调整了颜色和显示尺寸，构建时可能对子集进行裁剪 |
| DiskWisp应用图标 | 本项目用 [AppKit 绘图脚本](script/icon.swift) 绘制。首页 PNG、macOS 图标集和 Windows ICO 为同一图案的不同尺寸，按本仓库 MIT 许可使用 |
| 系统图标、应用图标与字体 | 运行时由本机提供，仓库不分发已安装第三方应用的图标或系统字体 |

依赖版本见 [pubspec.lock](pubspec.lock)。分发编译版本时保留 Flutter 生成的 flutter_assets/NOTICES.Z，其中包含引擎及其第三方组件的声明。更换 SDK、插件或图标后需重新核对许可和署名。
语言和主题使用 Flutter SDK 的 flutter_localizations 和 intl。
