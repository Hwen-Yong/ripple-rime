# Ripple for Rime · 涟漪输入法

Ripple（涟漪输入法）是面向 macOS 的 Rime 输入法前端。通过「Ripple 设置」可以预览候选框、调整外观、选择输入方案和更换输入源图标。

## 本地运行

使用 Apple 芯片 Mac、Xcode 和 Python 3.9 或更高版本。首次检出后，在仓库根目录执行以下命令。后续双击 `scripts/ripple.command` 可重新构建并启动。

```bash
./scripts/build.sh
./scripts/ripple.command open
```

已构建的版本可用 `./scripts/ripple.command open` 打开，用 `./scripts/ripple.command stop` 退出两个开发进程。

## 开发版与日常输入法

设置应用和 RippleIME 在 `build/ripple/` 中运行，配置与用户词库保存在 `build/ripple/Rime/`。开发版不会自动注册或切换系统输入源。日常打字仍使用当前输入法。清理构建目录前请备份开发数据。

**请勿使用上游的 `scripts/install.sh` 和 `scripts/uninstall.sh` 来管理 Ripple。** 这些脚本操作正式版鼠须管。

## 项目来源与致谢

Ripple 基于以下开源项目开发，感谢原作者和社区的贡献。

- [ohmyrime](https://github.com/tarnish233/ohmyrime) 是 Ripple 最初的代码来源。Ripple 沿用了它的 SwiftUI 设置界面、候选框预览和构建脚本，并在此基础上加入独立开发环境和输入源图标切换功能。
- [鼠须管 Squirrel](https://github.com/rime/squirrel) 提供 macOS 输入法前端。Ripple 通过只读子模块直接跟踪官方 `master`。卷轴模式、液态玻璃和设置联动的适配及测试源自 [tarnish233/squirrel 的 bb37e66 版本](https://github.com/tarnish233/squirrel/tree/bb37e66e8cd1b1c6644262f2ff40ebf0a45ce2b8)，仅在构建副本中应用。
- [librime](https://github.com/rime/librime) 提供输入法引擎，[Plum](https://github.com/rime/plum) 用于准备基础方案，[雾凇拼音](https://github.com/iDvel/rime-ice) 提供默认拼音方案和词库。

Ripple 延续上游的 [GPL-3.0 许可证](LICENSE)。各依赖项目的版权和许可信息见对应仓库。

[开发与测试](docs/development.md#ripple-独立开发) · [项目仓库](https://github.com/Hwen-Yong/ripple-rime) · [GPL-3.0](LICENSE)
