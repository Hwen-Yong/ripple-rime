import AppKit

// One-time conversion of pre-split profiles. Run only with both Ripple apps closed.
@main struct UpgradeData {
  static func main() throws {
    let fm = FileManager.default
    let root = URL(fileURLWithPath: fm.currentDirectoryPath).appending(path: "build/ripple")
    let library = fm.homeDirectoryForCurrentUser.appending(component: "Library")
    let engine = root.appending(component: "RippleIME.app").resolvingSymlinksInPath()
    let installed = engine.path == library.appending(path: "Input Methods/RippleIME.app").path
    let data = installed ? library.appending(component: "Ripple") : root.appending(component: "Rime")
    let support = installed ? library.appending(path: "Application Support/Ripple") : root.appending(component: "Support")
    let shared = engine.appending(path: "Contents/SharedSupport")
    let cache = installed ? library.appending(path: "Caches/Ripple/build") : root.appending(path: "Cache/RimeBuild")
    guard fm.fileExists(atPath: data.appending(component: "build").path) ||
          fm.contentsEqual(atPath: data.appending(path: "cn_dicts/base.dict.yaml").path,
                           andPath: shared.appending(path: "cn_dicts/base.dict.yaml").path) else { return }
    guard fm.fileExists(atPath: shared.appending(component: "rime_frost.schema.yaml").path),
          fm.fileExists(atPath: shared.appending(path: "lua/aux_lookup_filter.lua").path) else {
      throw RimeMigration.Failure("请先重新构建包含内置资源的 Ripple。")
    }
    func stopped() throws {
      for id in ["com.hwen.inputmethod.Ripple", "com.hwen.Ripple.Settings"] {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty else {
          throw RimeMigration.Failure("请切到 ABC 并退出 Ripple 后再次运行。")
        }
      }
    }
    try stopped()
    let backup = try RimeMigration.migrate(from: nil, to: data, backups: support.appending(component: "Migrations"),
                                          dictionaries: true, shared: shared, cache: cache, beforeSwap: stopped)
    print("Ripple 升级前的完整备份：", backup.path)
  }
}
