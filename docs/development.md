# Ripple for Rime 技术文档

- [Ripple 离线安装包](#ripple-离线安装包)
- [Ripple 独立开发](#ripple-独立开发)
- [迁移与恢复](#迁移与恢复)
- [跟踪 Squirrel 上游](#跟踪-squirrel-上游)
- [卷轴模式](#卷轴模式)
- [液态玻璃外观](#液态玻璃外观)
- [设置与部署](#设置与部署)

## Ripple 离线安装包

在 Apple 芯片 Mac 上使用 Xcode 和 Python 3.9+ 构建。依赖准备完成后，可离线重复打包。

```bash
./scripts/ripple-package.sh
./scripts/ripple-package-test.sh build/release/Ripple-0.1.0-arm64-local.dmg
```

版本号在 `tools/ripple/distribution.py`。未配置签名时输出带 `-local` 的临时签名 DMG 与 SHA-256 校验文件，仅供本机验证。测试只读挂载映像，在 `build/release/test.*` 模拟用户目录，替代系统注册回调，检查冲突、失败回滚、升级保留、动态库路径、词典和外观部署、首选词及翻页。测试不切换或注册真实输入源。

公开发布时需预先配置钥匙串中的 Developer ID Application 身份与 notarytool 凭据。设置以下两个环境变量会向 Apple 提交应用与磁盘映像以公证。请勿将凭据、钥匙串或本机用户数据加入仓库。

```bash
RIPPLE_SIGN_IDENTITY='Developer ID Application: 名称 (团队 ID)' \
RIPPLE_NOTARY_PROFILE='ripple-notary' ./scripts/ripple-package.sh
./scripts/ripple-package-test.sh build/release/Ripple-0.1.0-arm64.dmg
(cd build/release && shasum -a 256 -c Ripple-0.1.0-arm64.dmg.sha256)
```

签名从动态库到应用逐层完成。引擎和设置应用分别公证并附加票据后再嵌入安装器，最后签名、公证并验证 DMG。发布前还需在未安装开发工具的干净 Mac 上从浏览器下载，验证系统安全检查、键盘设置、首次输入和迁移。公开发布时提供对应源代码和许可信息。

### 正式版输入源图标

构建时为默认、微风、叶片、键盘分别生成完整引擎并签名。公开发布时每个引擎单独公证并附加票据。归档时去掉各版本完全相同的 Frameworks 与 SharedSupport，其他文件连同签名、票据及预览图由设置应用携带。安装器升级时从新包恢复上次选择的内置样式。

切换时先检查图标归档摘要和引擎签名，在临时目录用当前引擎的公共文件补齐已签名版本，严格验证完整签名后才交换。正式版不编译临时重签逻辑，也不接受外部图片。应用图标 Ripple.icns 始终相同。切换后沿用开发版的注册、失败回滚与系统图标刷新逻辑。

在没有 Developer ID 的机器上，可用本地签名验证相同的预设选择代码。此测试不会注册系统输入源，也不验证 Apple 公证和真实桌面显示。

```bash
RIPPLE_PRESET_ONLY=1 ./scripts/ripple-package.sh
./scripts/ripple-package-test.sh build/release/Ripple-0.1.0-arm64-presets-local.dmg
```

安装目标为 `~/Library/Input Methods/RippleIME.app` 与 `~/Applications/Ripple 设置.app`，不依赖构建目录。首次安装仅从仓库的三个默认模板创建 `~/Library/Ripple/`。升级不覆盖用户目录，替换应用后若注册失败会尝试回滚。安装器不会覆盖已注册的开发版或同名第三方应用。

## Ripple 独立开发

在 Apple 芯片 Mac 上双击 `scripts/ripple.command`，或从仓库根目录执行以下命令。首次准备需要 Python 3.9 以上、Swift 工具链和项目依赖。新检出先运行 `scripts/build.sh` 取得 librime、Sparkle、Plum、OpenCC 和 `.cache/rime-frost/rime-frost-schemas.zip`，不运行安装脚本。开发版不依赖已安装的鼠须管。优先使用已完成首次启动的 Xcode，也支持本机 Command Line Tools 的 SwiftUI.State 兼容模式。

| 命令 | 操作 |
|---|---|
| `scripts/ripple.command` | 退出本工作区的两个开发进程，编译、签名并打开 Ripple |
| `scripts/ripple.command build` | 仅停止开发进程并构建 |
| `scripts/ripple.command open` | 打开已编译的引擎和设置窗口 |
| `scripts/ripple.command status` | 查看进程和开发窗口大小 |
| `scripts/ripple.command test` | 在两进程运行且初次部署完成后，要求开发引擎重新部署并检查响应 |
| `scripts/ripple.command stop` | 只退出本工作区的两个开发进程 |
| `scripts/test-settings.sh` | 用项目模板测试设置读写和方案选项，可传入测试引擎的绝对路径 |
| `scripts/ripple-smoke.sh` | 用开发版资源和配置副本验证按键，可在命令后指定按键 |
| `scripts/ripple-panel.sh` | 在 Mac 图形会话中测试开发版卷轴和面板，面板快照保存在 `build/ripple/panel.*/out` 和 `build/ripple/panel.*/visual/out` |

未注册时，设置和引擎使用 `build/ripple/Rime/` 预览，以仓库中的默认配置模板初始化，预览缓存位于 `build/ripple/Cache/RimeBuild/`。注册后使用 `~/Library/Ripple/`，日志位于 `~/Library/Logs/Ripple/`，设置备份位于 `~/Library/Application Support/Ripple/Backups/`。引擎可脱离工作区读取用户数据。设置程序、图标工具和编译器缓存仍在 `build/ripple/`，请保留此目录。

开发版的设置标识符为 `com.hwen.Ripple.Settings`，引擎和输入源使用 `com.hwen.inputmethod.Ripple`，IMK 连接名为 `Ripple_Connection`，进程间通知使用 `com.hwen.Ripple.dev.` 前缀。默认构建不注册输入源。首次注册需单独执行注册脚本，启用和切换由用户完成。隔离针对本地开发流程，不提供操作系统沙箱。不要将正式数据软链接到开发目录或加载未经检查的 Lua 脚本。

日常修改 `settings/Sources` 和 `tools/ripple/`。开发专用入口、图标和简化的词库、关于页面位于 `tools/ripple/`。构建脚本在临时副本中应用上游适配，Swift 源码副本在 `build/ripple/RippleSettings` 和 `build/ripple/RippleIME`，不要直接修改。上游代码结构变化导致生成失败时，请检查 `tools/ripple/build.py` 的匹配规则。调试时在 Xcode 的 Debug 菜单附加到 RippleSettings 或 RippleIME。不要运行原 Squirrel scheme 调试开发版。

### 注册到当前用户

构建后运行 `scripts/ripple-register.sh`。脚本会先在临时目录测试，核验签名和标识，再停止 Ripple、将引擎移到 `~/Library/Input Methods/RippleIME.app`，并将原构建路径链接到该引擎。目标位置已有其他副本时会停止。注册只调用 TISRegisterInputSource，不操作 Squirrel，不写系统级目录。仅测试安装流程可运行 `bash scripts/test-install.sh --ripple`。

在系统设置的键盘页编辑输入源，点「＋」并在简体中文下添加 Ripple - Simplified（涟漪输入法 · 简体）。保留原有的 Squirrel。在菜单栏选择 Ripple 后，可在文本编辑中输入 `nihao` 并按 Tab 查看卷轴。默认方案为白霜拼音（`rime_frost`），可在 Ripple 设置的「拼音方案」页管理已添加的输入方案：仅展示当前已添加的方案（每类方案最多保留一种子方案）并支持行内切换同分类变体与拖动排序，底部通过 `+` / `−` 添加（弹出尚未添加的方案分类及对应子方案）或移除方案；紧随输入方案下方的「辅助码」区块支持开关反引号辅助码筛选并在多种主流码表间切换（墨奇辅助码、自然码辅助码、小鹤形码、五笔 86 辅助码、仓颉五代首尾码，对全拼与已启用的双拼同时生效，切换非墨奇码表时自动停用墨奇单字表和拆字提示，码表与扩展后的 `aux_lookup_filter.lua` 位于 `rime/lua/` 并在构建时打包到引擎）；下方还可按需下载或导入本地万象 LMDG 语法模型（`wanxiang-lts-zh-hans.gram`，配合内置 `librime-octagram` 增强整句与上下文选词），以及设置新输入框默认状态与模糊音；中英切换、翻页、以词定字、方案选单与标点按键集中在「快捷键」页，每页候选数位于「外观 → 布局」。请先切回其他输入法再重新编译或换图标，以免中断正在输入的内容。

注册后，后续编译会核验并替换用户目录中的 Ripple 引擎。后续构建不写入已迁移的配置和词库。停用时先切换到其他输入法，再在系统设置移除 Ripple。停止使用前不要移动或清理工作区。

### 数据目录

| 位置 | 内容 |
|---|---|
| `RippleIME.app/Contents/SharedSupport/` | 内置白霜输入方案、词典、OpenCC、Lua 脚本、辅助码和默认语法模型。构建只使用发行包和项目资源。 |
| `~/Library/Ripple/` | 自定义配置、短语、学习词库、设备标识、用户选择的附加模型及与内置版本不同的资源。用户文件优先。 |
| `~/Library/Caches/Ripple/build/` | librime 的 `staging_dir`，引擎和设置共用。缓存缺失时启动会重新部署。 |
| `~/Library/Caches/Ripple/Downloads/` | 设置中的下载缓存。 |
| `~/Library/Application Support/Ripple/Migrations/` | 升级和手动迁移前的完整快照，可能包含旧缓存和词库。 |

只需备份用户数据和自己保留的迁移快照，无需备份可重新生成的缓存。清理缓存前请切到 ABC 并退出 Ripple。旧格式恢复后，退出引擎和设置再运行 `scripts/ripple-upgrade-data.sh`，随后启动 Ripple。只恢复个人配置时也要重建缓存。

### 迁移与恢复

- 旧目录分离和导入共用 `RimeMigration`。先在临时目录复制并校验个人文件，再逐个比对内置资源，只去除相同副本。原版纠错脚本使用构建时保存的上游原件比对，新版还会查找内置纠错词表。修改过的词典、脚本、方案和模型保留在用户目录中。自定义配置、短语、设备标识和学习词库不参与去重。
- 迁移不复用旧编译结果。切换前清空专用缓存，回退时同样重新生成。旧版升级保留整个原目录，备份占用的空间不会随目录拆分释放。

- 首次注册和旧版升级时，`tools/ripple/seed.py` 在 Ripple 退出后将工作区数据复制到临时目录，逐文件比对，再以排他重命名创建 `~/Library/Ripple/`。保留原数据和安装标识。已有目标不会被覆盖，不会自动导入鼠须管的数据。
- 注册后首次打开设置会出现安装引导。后续使用「词库与部署 → 迁移 Rime 数据…」。手动选择包含配置的可信目录，默认来源为 `~/Library/Rime/`。切至 ABC 并停止源输入法，或使用离线备份。只切换输入源可能仍占用数据库。Lua 脚本会随方案加载，请先核对来源。
- 确认后暂时停止 Ripple，保留目标独有文件，导入配置、方案、短语、词典、脚本和模型。跳过来源的 `build`、`sync`、`installation.yaml` 和缓存。同名配置按文件替换，不逐项合并。勾选个人学习词库后同名 `.userdb` 整体替换，不勾选则保留 Ripple 的学习记录。占用中的数据库、链接、路径重叠会中止对应导入。
- 复制校验后，目录原子交换，旧目录保留在 `~/Library/Application Support/Ripple/Migrations/`。部署报错或超时时会尝试换回旧目录。若需手动恢复，切到 ABC 并退出 Ripple 和设置，把当前 `~/Library/Ripple` 改名留存，再将所选完整备份复制为 `~/Library/Ripple`，重新打开并部署。备份含个人数据，请妥善保存。
- 使用 `scripts/ripple-migration-test.sh` 在模拟目录中测试导入、冲突、词库锁和回退。使用 `bash scripts/test-install.sh --ripple` 测试注册路径和碰撞保护。测试不需要原鼠须管的用户数据。

### 输入法菜单

Ripple 在构建时读取上游的 `Localizable.xcstrings`，为简体中文、繁体中文和英文生成菜单与应用名称资源。简体中文下，菜单标题与应用名称均显示「涟漪输入法」。构建时将 `CFBundleName` 同时写入 `InfoPlist.strings` 和 `Localizable.strings`。菜单中的「涟漪输入法设置…」打开设置应用，「打开配置文件夹…」进入当前数据目录（注册后为 `~/Library/Ripple/`）。开发版仍禁用同步和更新操作。

### 更换 Ripple 输入源图标

开发版在「外观 → 菜单栏输入源 → RIME 图标」选择默认、微风、叶片、键盘，或点「选择文件…」导入透明背景的 PNG、PDF、ICNS（最多 10 MB，PDF 取首页）。图标按透明度生成单色模板，整张不透明的图片会显示成实心矩形。先看浅色和深色预览，再点「应用图标」。取消会撤销尚未应用的选择。恢复时点「恢复默认」后再点「应用图标」。

开发版只替换当前 RippleIME.app 的 22 × 16 pt 输入源资源，简体和繁体共用。图标文件名包含 PDF 内容的 SHA-256 前 20 位，每次应用都更新两种模式的菜单、备用菜单和调色板图标路径，同时保留 `rime.pdf` 供设置预览。设置程序会在副本上签名、校验，然后交换应用包并重新启动之前运行的开发引擎。自定义图标和选择记录保存在开发引擎包中，常规重新构建会保留，删除该包会丢失选择。已注册的 Ripple 在应用图标成功后会自动重启一次当前用户的 TextInputMenuAgent，所有输入源共用的菜单会短暂消失。Caps Lock 切换时光标旁的气泡由 CursorUIViewService 显示。应用图标后，设置会核对进程所属用户、标识和路径，请求当前用户的气泡服务退出。若一秒后同一服务仍在运行，会再次核验并强制结束该服务，由 macOS 按需重新启动。不会操作系统账户的同名服务或 TextInputSwitcher。若无法确认刷新成功，设置会提示并保留已保存的图标。未注册、仅预览、取消或应用失败时不会重启菜单。「中 / A」状态和应用图标不受影响。

可用 `swiftc tools/tis-props.swift -o build/tis-props && build/tis-props com.hwen.inputmethod.Ripple` 查看系统登记的图标路径。该路径只反映输入源注册信息，菜单栏可能仍缓存旧图案。

运行 `scripts/ripple-icon-test.sh` 可在临时副本上检查预设、导入、无效文件、签名及还原。实现位于 `tools/ripple/IconSection.swift`、`IconImage.swift`、`MenuIcon.swift`，开发构建脚本将它们接入外观页。

### 候选框翻页箭头

在 Ripple 设置的「外观」页开启「显示翻页箭头」（`style/show_paging`）。横排时箭头在候选框左侧，竖排时在上方。首页只显示下一页，末页只显示上一页。只有一页时不预留箭头位置。此选项可独立于卷轴模式使用。

设置预览与输入法共用面板代码。玻璃主题使用系统次要标签色绘制箭头，窗口和背景只计算一次箭头宽度。箭头尺寸、上下间距与左右间距分别由 `pagingArrowScale`、`pagingArrowGap`、`pagingLeftPaddingFactor`、`pagingRightPaddingFactor` 独立控制；液态玻璃下箭头锚定在首项候选胶囊左侧固定距离，调节 `border_width`（左右留白）时外侧留白随面板同步增减，箭头跟随候选词移动且尺寸不变，极小留白时自动保持防重叠间距。点击热区覆盖箭头至首项胶囊前的对应半格区域，不随绘制尺寸缩小。`scripts/ripple-panel.sh` 会检查横排、竖排、单行、单列和卷轴展开时的背景边界、文字留白、箭头热区、首末项点击位置以及不同 `border_width` 下的锚定与尺寸不变性。

### 跟踪 Squirrel 上游

Ripple 只跟踪 [rime/squirrel 的 master](https://github.com/rime/squirrel/tree/master)。主仓库锁定精确提交。已有检出首次迁移请运行 `git submodule sync --recursive` 和 `git submodule update --init --recursive --checkout`。新检出运行 `scripts/build.sh` 即可。

构建器将官方源码与默认外观模板复制到临时构建目录，再通过 `git apply` 应用 `tools/ripple/adapter/` 下的适配。补丁冲突会停止构建。请修改主仓库的适配文件，不要编辑子模块。卷轴测试位于 `tools/ripple/tests/main.swift`。适配与测试的原始来源见 README。

| 命令 | 用途 |
|---|---|
| `scripts/ripple-squirrel.sh check` | 检查官方 master 的新提交与文件差异，不切换工作树 |
| `scripts/ripple-squirrel.sh try` | 在没有本地改动时试用官方上游最新的快进提交，更新嵌套子模块，不暂存、不推送 |
| `scripts/ripple-squirrel.sh restore` | 试用期间恢复主仓库 HEAD 记录的版本，包括嵌套子模块。已暂存指针时先核对暂存区 |
| `git submodule update --init --recursive --checkout -- squirrel` | 首次检出或拉取已审核的更新后，按主仓库指针同步 |

`.github/dependabot.yml` 进入 GitHub 默认分支并启用 Dependabot 版本更新后，每个工作日北京时间 09:00 检查子模块更新，通过 PR 提议更新指针。没有配置自动合并。检查目标为 .gitmodules 指定的官方 master 分支。

试用前检查变更，尤其是 `action-install.sh`、`Makefile`、嵌套子模块版本及 Swift 接口。若依赖版本有变，先按所选版本重新准备依赖。适配代码放在 Ripple 主仓库中，禁止直接编辑子模块的受控文件。试用或恢复后重新构建并依次运行以下检查，等初次部署完成再执行 test。

```bash
scripts/ripple.command
scripts/ripple.command test
scripts/ripple-icon-test.sh
scripts/ripple-smoke.sh
scripts/ripple-panel.sh
git diff --submodule=log -- squirrel
```

通过后在主仓库暂存 `squirrel` 指针和适配文件。恢复命令只恢复 Git 管理的版本，编译产物与手工准备的依赖需按对应版本重建。

## 卷轴模式

横排单行候选按 Tab 展开成多行网格，每行就是 Rime 的一页，可以上下滚动。翻页键对齐微信输入法的「Tab / Shift+Tab 翻页」。

| 按键 | 单行时 | 展开后 |
|---|---|---|
| Tab、↓、`=`、滚轮向下 | 展开，高亮移到第 2 行同一列 | 下一行（同一列），超出可见行数时滚动 |
| Shift+Tab、↑、`-`、滚轮向上 | 回到第一个候选 | 上一行；在第一行时收起（`-` 不收起） |
| ←、→ | 前 / 后一个候选 | 同左，可跨行 |
| 数字键 | 选择本行候选 | 选择高亮行的候选（只有高亮行显示序号） |
| 空格 | 上屏高亮候选 | 同左 |
| 鼠标 | 点选、悬停高亮 | 可点选任意一行 |
| 继续输入、退格、Esc | — | 自动收起 |

配置（`~/Library/Ripple/squirrel.custom.yaml`；设置 App 的「外观」页也能改）：

```yaml
patch:
  style/candidate_list_layout: linear   # 卷轴模式需要横排单行
  style/scroll_mode/enable: true
  style/scroll_mode/max_rows: 5         # 展开后最多显示几行（2–20）
  style/scroll_mode/tab_paging: true    # Tab / Shift+Tab 翻页；关掉后 Tab 交还给 Rime
```

- 每行候选数就是每页候选数：`default.custom.yaml` 里的 `menu/page_size`。
- 每一行都不换行，单行和展开后的每一行都是。
  - 行宽最多可到屏幕宽度的 90%，候选框靠近屏幕右边时会整体左移。
  - 超过这个宽度时，最长的几个候选末尾截成「…」，截到正好放下。截断只影响显示，上屏的仍是完整候选。

## 液态玻璃外观

玻璃主题的布局和系统兼容处理如下。

- 背景：macOS 26 起用系统液态玻璃（`NSGlassEffectView`，regular 样式），更早的系统用毛玻璃。
  - 单行是胶囊形，展开后是 18 pt 圆角。
  - 深色模式在玻璃上加 50% 黑色遮罩，亮背景上的白字也清楚。
  - 系统开了「减少透明度」时，改用不透明底色。
- 选中项：系统蓝胶囊（0.5 pt 白边、顶部微光），配白色苹方 Medium。
- 其余文字：苹方 Regular 16，浅色 #282828、深色 #E8E8E8。序号是浅灰（#828282 / #B4B4B4），和候选同字号，并占固定宽度，所以每个词都从同一位置开始。
- 尺寸：单行高 32 pt，选中胶囊高 26 pt；展开后行距 32 pt、列宽至少 66 pt。行高固定，emoji 不会把行撑高。
- 动效：
  - 展开、收起时，窗口按 0.20 s / 0.16 s 伸缩，缓动曲线和微信输入法相同，内容固定在顶部。
  - 文字从 30% 不透明度淡入，展开时下移 4 pt 落位。
  - 动画中途反向，会从当前位置接着走。系统开了「减弱动态效果」时不播放。
- emoji 一律用彩色字体：苹方里 🉑 🉐 等是黑白字形。

配置项（`~/Library/Ripple/squirrel.custom.yaml`）：

| 配置 | 默认 | 说明 |
|---|---|---|
| `style/translucency` | `true` | 配合原生配色 `color_scheme: native` 即为液态玻璃外观；关掉回到不透明的系统窗口底色 |
| `style/glass_style` | `regular` | `regular` 磨砂、文字清楚；`clear` 更通透 |
| `style/corner_radius` | `18` | 展开（多行）时的圆角；单行总是胶囊形 |
| `style/border_width` / `border_height` | `9.5` / `4.8` | 左右 / 上下留白 |
| `style/candidate_spacing` | `13` | 候选之间的间距（pt） |
| `style/line_spacing` | `9.6` | 展开后行与行的间距 |
| `style/scroll_mode/column_width` | `66` | 展开后每列的最小宽度，短词排成整齐的格子 |
| `style/font_face` / `hilited_font_face` | 苹方 / 苹方 Medium | 候选字体 / 选中项字体；`system` 表示系统字体（SF + 苹方） |
| `style/font_point` / `label_font_point` / `comment_font_point` | `16` / `16` / `13` | 候选 / 序号 / 注释字号 |
| `style/candidate_format` | `"[label][candidate] [comment]"` | 序号紧贴候选 |
| `style/base_offset` | `-1.5` | 文字在面板里整体上下移动（负数向下），选中胶囊不动 |
| `style/motion` | `true` | 展开 / 收起动效 |

- Ripple 适配项：`glass_style`、`hilited_font_face`、`candidate_spacing`、`scroll_mode/column_width`、`motion`，以及 `system` 字体。
- 和上游鼠须管含义不同的：原生配色加 `translucency` 的外观，以及液态玻璃下 `corner_radius`、`border_*`、`base_offset` 的含义。

## 设置与部署

`settings/Sources` 负责界面、配置和候选框预览。`tools/ripple/RippleApp.swift` 负责启动和页面组合，`Runtime.swift` 统一确定目录。安装器独立构建，设置应用不包含其他输入法的安装、更新或卸载程序。内置白霜拼音和迁移的雾凇拼音可共存，设置按启用的方案编辑相应补丁。

### 怎么写配置

- 只改动用到的那几项，其他行、注释、空行原样保留。
  - 原来就在文件里的行就地修改。
  - 设回默认值时，App 自己加的项会删掉，你写的行会留着。
- 写之前用 librime 自己的 YAML 解析器检查一遍，读不了就不写。
- 每次打开 App 后第一次改动之前，原文件备份到 `~/Library/Application Support/Ripple/Backups/<时间>/`，保留最近 20 次。
- 用文本编辑器改过配置，切回 App 时会自动重新读取。
- 改动停手约 0.7 秒后保存，拖滑块也只算一次。

### 应用改动

外观修改通过 `com.hwen.Ripple.dev.ReloadNotification` 请求重载，其他改动请求重新部署。引擎通过 `com.hwen.Ripple.dev.DeployDidFinishNotification` 返回结果。设置保留等待超时和延迟保存机制，诊断日志位于 `~/Library/Application Support/Ripple/diagnostics.log`。用户配置和学习词库由引擎使用，设备标识文件 `installation.yaml` 由 librime 管理。

### 中文标点下 / 打成「、」

- 写进 `default.custom.yaml` 的 `punctuator/half_shape/+`，只加 `'/': '、'` 这一项：`+` 是 Rime 的合并写法，方案原来的标点和其他改动都不动。
- 不能按普通路径写：librime 用 `/` 分隔路径，键名是 `/` 的这一项读不回来（连 `config_get_cstring` 都取不到，只能枚举）。
  - 所以这一项以补丁文件的原文为准：`SettingsStore.isIdeaLine` 认 `'/': '、'` 这样的行，开关状态、增删都基于行文本（`PatchDocument.addMemberLine` / `removeMemberLines`）。
  - 用户自己在同一个合并项里加的标点会保留，关掉时只删 `/` 那一行。
