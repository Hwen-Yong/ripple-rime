# Ripple · 涟漪输入法

Ripple 是一款基于 Rime 的 macOS 中文输入法，内置白霜拼音和独立的 SwiftUI 设置应用。你可以一边预览候选框，一边调整字体、间距和翻页方式，也可以从已有的 Rime 环境迁入方案和个人词库。

**运行环境**　Apple 芯片 Mac · macOS 14 或更高版本

[下载 v0.1.0 预发布版](https://github.com/Hwen-Yong/ripple-rime/releases/tag/v0.1.0) · [安装与启用](#安装与启用) · [从 Rime 迁移](#从-rime-迁移) · [从源码运行](#从源码运行) · [开发文档](docs/development.md)

## 界面预览

| 单行候选与外观设置 | 按 Tab 展开多行候选 |
| :---: | :---: |
| ![浅色外观下的单行候选和输入源图标设置](docs/images/appearance.png) | ![卷轴模式下展开的多行候选](docs/images/expanded.png) |
| **拼音方案与辅助码** | **中英切换与翻页快捷键** |
| ![深色外观下的白霜拼音和辅助码设置](docs/images/pinyin.png) | ![深色外观下的快捷键设置](docs/images/keys.png) |

## 用 Ripple 输入

| 想做什么 | 在哪里设置 |
| --- | --- |
| 调整候选框 | 在「外观」中预览横排、竖排、字体、配色、玻璃效果和翻页箭头 |
| 一次查看更多候选 | 在「外观」中开启卷轴模式。横排单行时按 Tab 展开，用 Shift + Tab 向前翻页 |
| 切换全拼或双拼 | 在「拼音方案」中选择方案，按需开启模糊音、辅助码或整句语法模型 |
| 为终端设置默认英文 | 在「应用」中为不同应用单独设置输入状态 |
| 添加常用短语 | 在「短语」中填写短语、编码和权重 |
| 更换输入源图标 | 在「外观 → 菜单栏输入源」中选择默认、微风、叶片或键盘 |

更换图标前请先切到 ABC。点击「应用图标」会重启 Ripple，并短暂刷新系统输入法菜单。简体和繁体共用菜单栏与输入法切换提示图标，应用图标保持不变。

## 安装与启用

[下载安装包](https://github.com/Hwen-Yong/ripple-rime/releases/download/v0.1.0/Ripple-0.1.0-arm64-presets-local.dmg) · [SHA-256 校验文件](https://github.com/Hwen-Yong/ripple-rime/releases/download/v0.1.0/Ripple-0.1.0-arm64-presets-local.dmg.sha256) · [所有版本](https://github.com/Hwen-Yong/ripple-rime/releases)

> **v0.1.0 是预发布版。** 安装包仅做了本地临时签名，尚无 Developer ID 签名和 Apple 公证，macOS 可能阻止打开。安装包内含引擎、词典和设置应用，基本输入可离线使用，无需安装 Xcode、Homebrew、Python 或鼠须管。

1. 打开下载的 DMG，双击「安装涟漪输入法」，点击「安装」。
2. 打开「系统设置 → 键盘 → 文本输入 → 编辑」，点击「＋」，在「简体中文」下添加「涟漪输入法 · 简体」。若列表还未更新，注销后重新登录。
3. 从菜单栏切换到涟漪输入法。首次使用时请等待词典索引生成，再输入 `nihao` 试试。
4. 从输入法菜单打开「涟漪输入法设置…」，或打开个人目录下的 `~/Applications/Ripple 设置.app`。

安装仅影响当前用户。你可以保留鼠须管和 ABC，随时切换。升级前请切到 ABC，退出「Ripple 设置」和 RippleIME，再运行新版安装器。升级会保留现有的 Ripple 用户数据。

## 从 Rime 迁移

Ripple 使用 `~/Library/Ripple/`，鼠须管使用 `~/Library/Rime/`。两者可以独立使用，迁移后各自保存新的学习记录。

1. 切换到 ABC，退出原输入法，或准备一份可信的离线备份。
2. 首次打开「Ripple 设置」时选择迁移，也可以稍后打开「词库与部署 → 迁移 Rime 数据…」。
3. 选择来源目录，确认是否同时导入个人学习词库，再开始迁移。

**迁移会覆盖 Ripple 中的同名文件，同名学习词库会整库替换。** 操作前会备份当前数据，原目录保持不变。方案可能包含可执行的 Lua 脚本，请只导入可信来源。详见[迁移与恢复](docs/development.md#迁移与恢复)。

| 目录 | 用途 |
| --- | --- |
| `~/Library/Ripple/` | 配置、个人短语、学习词库和自定义资源，建议定期备份 |
| `~/Library/Application Support/Ripple/Migrations/` | 迁移前的数据备份 |
| `~/Library/Caches/Ripple/build/` | 自动生成的词典索引和部署缓存，换机时无需复制 |

## 从源码运行

开发需要 Xcode 和 Python 3.9 或更高版本。首次构建需要联网获取依赖。

```bash
git clone --recurse-submodules https://github.com/Hwen-Yong/ripple-rime.git
cd ripple-rime
./scripts/build.sh
./scripts/ripple.command open
```

首次构建默认在 `build/ripple/` 中预览。要在其他应用中输入，运行 `./scripts/ripple-register.sh`，再按上面的步骤添加输入源。注册后，用户数据保存在 `~/Library/Ripple/`，开发版设置应用仍在工作区内。

开发版与安装包共用输入法标识，安装器会拒绝覆盖已注册的开发版。构建安装包、运行测试和同步上游的方法见[开发文档](docs/development.md)。

## 项目来源与许可

Ripple 基于 [ohmyrime](https://github.com/tarnish233/ohmyrime) 开发，沿用了 SwiftUI 设置界面、候选框预览和部分构建逻辑。原作 © 2026 tarnish233，采用 GPL-3.0 许可证。

- [Squirrel 鼠须管](https://github.com/rime/squirrel) 提供 macOS 输入法前端。Ripple 通过只读子模块跟踪官方上游，仅在构建副本中应用适配。卷轴模式、玻璃外观和设置联动的适配及测试源自 [tarnish233/squirrel 的 bb37e66 版本](https://github.com/tarnish233/squirrel/tree/bb37e66e8cd1b1c6644262f2ff40ebf0a45ce2b8)。
- [librime](https://github.com/rime/librime) 提供输入引擎，[Plum](https://github.com/rime/plum) 用于准备基础方案。
- [白霜拼音](https://github.com/gaboolic/rime-frost) 提供默认拼音方案和词库。Ripple 也支持迁移已有的[雾凇拼音](https://github.com/iDvel/rime-ice) 配置。

Ripple 采用 [GPL-3.0](LICENSE) 许可证。各依赖项目的版权和许可信息见对应仓库。
