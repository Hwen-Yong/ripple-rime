import SwiftUI

enum SquirrelApp {
  static let userDir = Ripple.user
  static let stagingDir = Ripple.staging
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
  @State private var installing = Ripple.registered && !UserDefaults.standard.bool(forKey: "didOfferRimeMigration")
  @State private var state = AppState()

  init() {
    var traits = RimeTraits.rimeStructInit()
    traits.min_log_level = 2
    traits.setCString(Ripple.logs.path, to: \.log_dir)
    traits.setCString(Ripple.staging.path, to: \.staging_dir)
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
        .sheet(isPresented: $installing, onDismiss: {
          UserDefaults.standard.set(true, forKey: "didOfferRimeMigration")
        }) {
          MigrationView(installing: true).environment(store)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
          if !RippleDelegate.migrating { store.reloadChangedFiles() }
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
  @MainActor static var migrating = false
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Self.migrating ? .terminateCancel : .terminateNow
  }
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
  @State private var migrating = false
  var body: some View {
    Form {
      Section("从 Rime 迁移") {
        Text("从鼠须管、其他 Rime 用户目录或离线备份复制配置、短语和个人学习词库。")
        Button("迁移 Rime 数据…") { migrating = true }
          .sheet(isPresented: $migrating) { MigrationView(installing: false).environment(store) }
        Button("查看迁移备份") { NSWorkspace.shared.open(Ripple.support.appending(component: "Migrations")) }
          .disabled(!FileManager.default.fileExists(atPath: Ripple.support.appending(component: "Migrations").path))
      }
      Section("Ripple 用户数据") {
        Text("配置和词库独立保存。云同步和自动更新已停用。")
        Text(Ripple.user.path).textSelection(.enabled).foregroundStyle(.secondary)
        Button("打开用户目录") { NSWorkspace.shared.open(Ripple.user) }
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
      #if RIPPLE_RELEASE
      Text("涟漪输入法 · " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
      #else
      Text("涟漪输入法 · 本地开发版").foregroundStyle(.secondary)
      #endif
      Text("基于 ohmyrime · 原作 © 2026 tarnish233 · GPL-3.0").font(.caption).foregroundStyle(.secondary)
      Link("项目主页与来源", destination: URL(string: "https://github.com/Hwen-Yong/ripple-rime")!)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
