import SwiftUI

enum SquirrelApp {
  static let userDir = Ripple.user
  static let appDir = Ripple.engine
  static let logDir = Ripple.logs
}

@MainActor @Observable final class AppState {
  var page: Page = .appearance
  var previewExpanded = false
}

@main
struct RippleSettings: App {
  @NSApplicationDelegateAdaptor(RippleDelegate.self) private var delegate
  @State private var store: SettingsStore
  @State private var state = AppState()

  init() {
    var traits = RimeTraits.rimeStructInit()
    traits.min_log_level = 2
    traits.setCString(Ripple.logs.path, to: \.log_dir)
    traits.setCString(Ripple.user.path, to: \.user_data_dir)
    traits.setCString(RimePaths.sharedDir.path, to: \.shared_data_dir)
    traits.setCString("rime.ripple-settings", to: \.app_name)
    rime_get_api_stdbool().pointee.setup(&traits)
    let model = SettingsStore()
    _store = State(initialValue: model)
    RippleDelegate.store = model
  }

  var body: some Scene {
    Window("Ripple 设置", id: "ripple") {
      ContentView().environment(store).environment(state)
        .frame(minWidth: 780, minHeight: 560)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
          store.reloadChangedFiles()
        }
    }
    .defaultSize(width: 880, height: 720)
    .commands {
      CommandGroup(replacing: .newItem) {}
      CommandGroup(after: .saveItem) {
        Button("保存并部署到 Ripple") { store.redeploy() }.keyboardShortcut("s")
      }
    }
  }
}

final class RippleDelegate: NSObject, NSApplicationDelegate {
  @MainActor static var store: SettingsStore?
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationWillTerminate(_ notification: Notification) {
    MainActor.assumeIsolated {
      if let store = Self.store, store.hasUnsavedChanges { store.saveNow(immediately: true) }
    }
  }
}

struct DataPage: View {
  @Environment(SettingsStore.self) private var store
  var body: some View {
    Form {
      Section("Ripple 开发环境") {
        Text("配置、词库、日志和备份仅供开发版使用。系统安装、云同步和自动更新已停用。")
        Text(Ripple.root.path).textSelection(.enabled).foregroundStyle(.secondary)
        Button("打开开发目录") { NSWorkspace.shared.open(Ripple.root) }
        Button("重新部署 Ripple") { store.redeploy() }
      }
    }.formStyle(.grouped)
  }
}

struct AboutPage: View {
  var body: some View {
    VStack(spacing: 14) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92)
      Text("Ripple for Rime").font(.largeTitle.bold())
      Text("涟漪输入法 · 本地开发版").foregroundStyle(.secondary)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
