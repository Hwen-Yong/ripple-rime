import AppKit

struct InstallationError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

struct OfflineInstaller {
  let home: URL
  let resources: URL
  let fm = FileManager.default
  var settings: URL { home.appending(path: "Applications/Ripple 设置.app") }
  var engine: URL { home.appending(path: "Library/Input Methods/RippleIME.app") }
  var data: URL { home.appending(path: "Library/Ripple") }

  func run(_ path: String, _ arguments: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = arguments
    try task.run()
    task.waitUntilExit()
    if task.terminationStatus != 0 { throw InstallationError("解压或签名验证失败，请重新下载安装包。") }
  }

  func validate(_ url: URL, id: String) throws {
    let plist = url.appending(path: "Contents/Info.plist")
    guard let info = NSDictionary(contentsOf: plist),
          info["CFBundleIdentifier"] as? String == id, info["RippleRelease"] as? Bool == true else {
      throw InstallationError("发现开发版或其他同名应用，已停止安装。请先检查 " + url.path)
    }
    if id == "com.hwen.inputmethod.Ripple" {
      guard info["TISInputSourceID"] as? String == id,
            info["InputMethodConnectionName"] as? String == "Ripple_Connection",
            info["CFBundleExecutable"] as? String == "RippleIME" else {
        throw InstallationError("输入法标识异常，已停止安装。")
      }
    }
    try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", url.path])
  }

  func install(checkIdle: (String) throws -> Void, register: (URL) throws -> Void) throws {
    let apps = [(settings, "com.hwen.Ripple.Settings"), (engine, "com.hwen.inputmethod.Ripple")]
    for path in [settings, engine, data] {
      guard path.resolvingSymlinksInPath().path == path.path else {
        throw InstallationError("无法安装到链接目录 " + path.path)
      }
    }
    var directory: ObjCBool = false
    if fm.fileExists(atPath: data.path, isDirectory: &directory) && !directory.boolValue {
      throw InstallationError("用户数据路径已被其他文件占用，请先检查 " + data.path)
    }
    for (url, id) in apps {
      try checkIdle(id)
      if fm.fileExists(atPath: url.path) { try validate(url, id: id) }
    }
    let work = home.appending(component: ".ripple-install-" + UUID().uuidString)
    try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    var cleanup = true
    defer { if cleanup { try? fm.removeItem(at: work) } }
    var changes: [(URL, URL, UInt32)] = []
    for (url, id) in apps {
      let archive = resources.appending(component: url.deletingPathExtension().lastPathComponent + ".zip")
      try run("/usr/bin/ditto", ["-x", "-k", archive.path, work.path])
      let staged = work.appending(component: url.lastPathComponent)
      try validate(staged, id: id)
      if url == engine,
         let choice = try? String(contentsOf: engine.appending(path: "Contents/Resources/RippleIconChoice"), encoding: .utf8),
         choice != "默认", SignedPreset.names[choice] != nil {
        let variant = work.appending(component: "variant")
        try fm.createDirectory(at: variant, withIntermediateDirectories: false)
        let assets = work.appending(path: "Ripple 设置.app/Contents/Resources")
        let selected = try SignedPreset.prepare(staged, in: variant, choice: choice, resources: assets)
        try validate(selected, id: id)
        changes.append((selected, url, UInt32(RENAME_SWAP)))
        continue
      }
      try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      changes.append((staged, url, fm.fileExists(atPath: url.path) ? UInt32(RENAME_SWAP) : UInt32(RENAME_EXCL)))
    }
    if !fm.fileExists(atPath: data.path) {
      let seed = work.appending(component: "Defaults")
      try fm.copyItem(at: resources.appending(component: "Defaults"), to: seed)
      try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: seed.path)
      changes.insert((seed, data, UInt32(RENAME_EXCL)), at: 0)
    }
    for (_, id) in apps { try checkIdle(id) }
    var count = 0
    do {
      for (from, to, flags) in changes {
        if renamex_np(from.path, to.path, flags) != 0 {
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        count += 1
      }
      try register(engine)
    } catch {
      for (from, to, flags) in changes.prefix(count).reversed() {
        if renamex_np(to.path, from.path, flags) != 0 { cleanup = false }
      }
      if !cleanup { throw InstallationError("未能完全还原，请保留备份目录 " + work.path) }
      throw error
    }
  }
}

#if !INSTALL_TEST
@main
enum Installer {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.activate()
    let installer = OfflineInstaller(home: URL(fileURLWithPath: NSHomeDirectory()),
                                     resources: Bundle.main.resourceURL!)
    let prompt = NSAlert()
    prompt.messageText = "安装涟漪输入法"
    prompt.informativeText = """
    仅为当前用户安装 Ripple 和「Ripple 设置」。已包含 Rime 引擎和白霜拼音，首次使用时会自动编译词典。

    保留现有 Ripple 数据，不会修改鼠须管或切换输入源。安装后可选择迁移旧词库。
    """
    prompt.addButton(withTitle: "安装")
    prompt.addButton(withTitle: "取消")
    guard prompt.runModal() == .alertFirstButtonReturn else { return }
    let progress = NSAlert()
    progress.messageText = "正在安装涟漪输入法…"
    progress.informativeText = "正在解压词典并校验应用签名，请稍候。"
    progress.window.center()
    progress.window.makeKeyAndOrderFront(nil)
    progress.window.displayIfNeeded()
    do {
      try installer.install(checkIdle: { id in
        if !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
          throw InstallationError("请切换到 ABC，退出「Ripple 设置」并在活动监视器中退出 RippleIME 后重试。")
        }
      }, register: registerRipple)
    } catch {
      progress.window.orderOut(nil)
      NSAlert(error: error).runModal()
      return
    }
    progress.window.orderOut(nil)
    let done = NSAlert()
    done.messageText = "安装完成，请添加输入源"
    done.informativeText = """
    在「系统设置 → 键盘 → 文本输入 → 编辑」点 ＋，选择「简体中文」下的「涟漪输入法 · 简体」。如果列表没有更新，请注销后重新登录。

    「Ripple 设置」位于个人文件夹的「应用程序」中。首次打开可选择迁移 Rime 数据。
    """
    done.addButton(withTitle: "打开键盘设置")
    done.addButton(withTitle: "打开 Ripple 设置")
    done.addButton(withTitle: "完成")
    switch done.runModal() {
    case .alertFirstButtonReturn:
      NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    case .alertSecondButtonReturn: NSWorkspace.shared.open(installer.settings)
    default: break
    }
  }
}
#endif
