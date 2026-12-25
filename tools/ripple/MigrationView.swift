import SwiftUI

struct MigrationView: View {
  let installing: Bool
  @Environment(SettingsStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var source = Ripple.library.appending(component: "Rime")
  @State private var dictionaries = true
  @State private var confirm = false
  @State private var busy = false
  @State private var message: String?
  @State private var backup: URL?
  @State private var success = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label(installing ? "设置涟漪输入法" : "从 Rime 迁移数据", systemImage: "folder.badge.plus")
        .font(.title2.bold())
      if installing {
        Text("已安装 Ripple。可以先迁移原有数据，也可以稍后在「词库与部署」中迁移。完成后请在系统设置的「键盘」中添加涟漪输入法。")
      }
      GroupBox {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text("来源").foregroundStyle(.secondary)
            Text(source.path).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
            Spacer()
            Button("选择文件夹…") {
              let picker = NSOpenPanel()
              picker.canChooseDirectories = true
              picker.canChooseFiles = false
              picker.allowsMultipleSelection = false
              if picker.runModal() == .OK, let url = picker.url { source = url; message = nil }
            }
          }
          Text("目标   " + Ripple.user.path).textSelection(.enabled)
          Divider()
          Text("导入配置、输入方案、短语、词典和 Lua 脚本。保留 Ripple 的设备标识，不导入缓存和同步目录。与内置资源相同的文件会自动去重。")
          Toggle("同时导入个人学习词库（.userdb）", isOn: $dictionaries)
        }.padding(8)
      }.disabled(busy || success)
      Text("请先切到 ABC，退出原输入法或选择离线备份。只导入可信文件夹，方案中的 Lua 脚本可能执行代码。原目录不会被修改。")
        .foregroundStyle(.secondary)
      if let message {
        Text(message).foregroundStyle(success ? Color.secondary : Color.red).textSelection(.enabled)
      }
      HStack {
        if let backup { Button("查看迁移前备份") { NSWorkspace.shared.activateFileViewerSelecting([backup]) } }
        if busy { ProgressView().controlSize(.small); Text("正在迁移并重新部署…") }
        Spacer()
        Button(success ? "完成" : installing ? "暂不迁移" : "取消") { dismiss() }.disabled(busy)
        if !success {
          Button("迁移数据…") { confirm = true }.buttonStyle(.borderedProminent).disabled(busy)
        }
      }
    }
    .padding(24).frame(width: 560)
    .interactiveDismissDisabled(busy)
    .alert("确认迁移到 Ripple？", isPresented: $confirm) {
      Button("取消", role: .cancel) {}
      Button("备份并迁移") { start() }
    } message: {
      Text("会先备份当前 Ripple 数据，再用来源中的同名文件覆盖，其他文件保留。"
           + (dictionaries ? "同名学习词库将整体替换，不合并学习记录。" : "保留当前学习词库。")
           + "迁移期间会重启 Ripple。")
    }
  }

  private func start() {
    guard !busy else { return }
    guard !store.hasUnsavedChanges, store.deployer.state != .deploying,
          !store.grammarInstaller.isRunning else {
      message = "请先完成保存、下载或部署。"; return
    }
    guard let input = SquirrelInstaller.currentInputSourceID(), !input.hasPrefix(MenuIcon.identifier) else {
      message = "请先切到 ABC 再迁移。"; return
    }
    busy = true
    RippleDelegate.migrating = true
    message = nil
    let source = source, dictionaries = dictionaries
    Task { @MainActor in
      defer { busy = false; RippleDelegate.migrating = false }
      do {
        try await stopEngine()
        let saved = try await Task.detached {
          try RimeMigration.migrate(from: source, to: Ripple.user,
                                    backups: Ripple.support.appending(component: "Migrations"),
                                    dictionaries: dictionaries, shared: RimePaths.sharedDir, cache: Ripple.staging) {
            guard NSRunningApplication.runningApplications(withBundleIdentifier: MenuIcon.identifier).isEmpty else {
              throw MenuIcon.Problem.busy
            }
          }
        }.value
        backup = saved
        do {
          try await deploy()
        } catch {
          try await stopEngine()
          try RimeMigration.swap(Ripple.user, saved)
          try RimeMigration.resetCache(Ripple.staging)
          backup = nil
          store.reloadAfterMigration()
          store.redeploy()
          message = "部署失败，已恢复迁移前的数据。请检查来源中的方案和词典。"
          return
        }
        store.reloadAfterMigration()
        success = true
        message = "已迁移并重新部署。迁移前的完整数据已单独保留。"
      } catch {
        if backup != nil {
          store.reloadAfterMigration()
          message = "无法自动恢复，请先切到 ABC 并检查迁移前备份。" + error.localizedDescription
        } else {
          message = error.localizedDescription
        }
        if !store.deployer.isSquirrelRunning { store.redeploy() }
      }
    }
  }

  @MainActor private func stopEngine() async throws {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: MenuIcon.identifier) {
      guard app.bundleURL?.path == Ripple.engine.path, app.terminate() else { throw MenuIcon.Problem.busy }
      for _ in 0..<100 where !app.isTerminated { try await Task.sleep(for: .milliseconds(100)) }
      guard app.isTerminated else { throw MenuIcon.Problem.busy }
    }
  }

  @MainActor private func deploy() async throws {
    store.deployer.deploy(timeout: 90)
    while store.deployer.state == .deploying { try await Task.sleep(for: .milliseconds(200)) }
    guard case .succeeded = store.deployer.state else { throw RimeMigration.Failure("部署失败") }
  }
}
