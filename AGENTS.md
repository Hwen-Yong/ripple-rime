# AGENTS.md

当前项目为 Ripple for Rime（涟漪输入法），GitHub 仓库 Hwen-Yong/ripple-rime。日常构建和启动使用 scripts/ripple.command，停止、状态和重新部署验证分别用 stop、status、test。隔离测试用 scripts/ripple-smoke.sh、scripts/ripple-panel.sh、scripts/ripple-icon-test.sh。开发入口在 tools/ripple/，数据在 build/ripple/，输入法标识符 com.hwen.inputmethod.Ripple，设置标识符 com.hwen.Ripple.Settings。不运行上游正式安装、卸载或注册流程。详见 docs/development.md 的「Ripple 独立开发」。

上游 ohmyrime 基于鼠须管（Squirrel）的 macOS 输入法，加上设置 App「鼠须管设置」和安装脚本。实现细节见 [docs/development.md](docs/development.md)。

## 约定

- 用中文和用户交流，回答简洁。
- 推送、发布、删除用户数据等对外可见或不可逆的操作，先征得用户同意。
- 本仓库提交信息用中文。不要在 `squirrel/` 内创建提交或推送。
- 改了行为就同步改文档：README 只写安装和设置 App 展示，其余写进 `docs/development.md`。

## 结构

| 路径 | 内容 |
|---|---|
| `squirrel/` | 只读 Git 子模块，直接跟踪 rime/squirrel 的 master，差异放在 tools/ripple/adapter |
| `settings/` | 鼠须管设置（SwiftUI）。构建时把 `squirrel/sources` 的面板代码一起编进去做预览。它同时是安装器：`Contents/Resources/Payload` 里带着鼠须管和雾凇拼音 |
| `rime/` | Rime 用户配置模板 |
| `scripts/` | 构建、安装、测试脚本 |
| `docs/` | 技术文档、README 截图 |

## 命令

| 做什么 | 命令 |
|---|---|
| 构建全部 | `scripts/build.sh` |
| 检查官方更新 | `scripts/ripple-squirrel.sh check` |
| 测试鼠须管 | `scripts/ripple-panel.sh`（先构建） |
| 测试设置图标 | `scripts/ripple-icon-test.sh` |
| 验证输入 | `scripts/ripple-smoke.sh` |

## 必须遵守

- 不在 `squirrel/` 里运行 `make install`：它会改 `/Library/Input Methods` 的属主。安装只用 `scripts/install.sh`，或设置 App 里的「安装」。
- 安装流程的改动先用 `scripts/test-install.sh` 验证（`OHMYRIME_TEST_ROOT`），不要为了测试真装一遍。真机试装要先备份 `~/Library/Rime`，并得到用户同意。
- 不切换当前输入法（欢迎页「试一试」里用户自己点的「切换到鼠须管」除外），只注册；添加第三方输入法由用户在系统设置里做，App 只引导（`InstallState.addToInputSources`）。不碰别的输入法（如 `/Library/Input Methods/WeType.app`），不改 `../wetype`（只读参考）。
- 不读写用户词库 `~/Library/Rime/*.userdb`；测试用 `~/Library/Rime` 的副本（脚本已排除词库）。必须改真实配置的自测，结束时要恢复原样。
- 需要管理员权限时用 osascript（见 `install.sh`），不用 sudo。
- 新编译的程序第一次运行可能被终端安全软件结束（`Killed: 9`，退出码 137）：重试即可。产物放 `build/`，不要放 `/tmp`。
- 脚本里不设置、不使用代理：要不要用代理是用户自己的事（`https_proxy` 等环境变量照常生效）。
- `squirrel/` 保持上游原样，不编辑受版本控制的文件，不在子模块内合并、变基或打补丁。适配放在 `tools/ripple/`、`settings/` 和主仓库脚本。生成的源码只放在构建目录。
- 使用 `scripts/ripple-squirrel.sh check` 检查更新。试用新版后需检查依赖、构建、独立部署、图标、输入和面板测试。仅在主仓库提交已发布的子模块指针和适配改动。不要自动合并未经测试的更新。
- 截图只截自己的窗口，不能拍到别的应用（`Snapshot.swift`、`preview.sh` 已有检查）。
- bash 脚本里变量后面紧跟全角字符时写成 `${var}`：macOS 自带的 bash 3.2 在 UTF-8 下会把全角字符的字节读进变量名。
