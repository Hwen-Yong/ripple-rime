import AppKit
import CryptoKit

enum MenuIcon {
  static let iconPath = "Contents/Resources/rime.pdf"
  static let marker = "Contents/Resources/RippleIconChoice"
  static let identifier = "com.hwen.inputmethod.Ripple"

  enum Problem: LocalizedError {
    case invalidEngine, signature, busy, launch
    var errorDescription: String? {
      switch self {
      case .invalidEngine: "无法确认 Ripple 的位置，请检查安装。"
      case .signature: "图标签名校验失败，未替换原应用。"
      case .busy: "Ripple 引擎正在忙，请稍后重试。"
      case .launch: "Ripple 引擎未能启动，请重新打开 Ripple。"
      }
    }
  }

  #if !RIPPLE_SIGNED
  static func sign(_ app: URL, verify: Bool) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    task.arguments = (verify ? ["--verify", "--strict", "--deep"] : ["--force", "--sign", "-"]) + [app.path]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Problem.signature }
  }

  // TIS and the menu bar can retain an image by URL after a bundle swap.
  // Keep rime.pdf for old clients and settings, give the system a content-specific URL.
  static func resourceName(_ pdf: Data) -> String {
    let key = SHA256.hash(data: pdf).prefix(10).map { String(format: "%02x", $0) }.joined()
    return "RippleMenu-\(key).pdf"
  }

  static func updateReferences(_ app: URL, pdf: Data) throws {
    let plist = app.appending(path: "Contents/Info.plist")
    let resources = app.appending(path: "Contents/Resources")
    let name = resourceName(pdf)
    var format = PropertyListSerialization.PropertyListFormat.xml
    guard plist.resolvingSymlinksInPath().path == plist.path,
          var info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: &format) as? [String: Any],
          var component = info["ComponentInputModeDict"] as? [String: Any],
          var modes = component["tsInputModeListKey"] as? [String: [String: Any]],
          Set(modes.keys) == [identifier + ".Hans", identifier + ".Hant"] else { throw Problem.invalidEngine }
    for id in Array(modes.keys) {
      for key in ["tsInputModeMenuIconFileKey", "tsInputModeAlternateMenuIconFileKey", "tsInputModePaletteIconFileKey"] {
        modes[id]?[key] = name
      }
    }
    component["tsInputModeListKey"] = modes
    info["ComponentInputModeDict"] = component
    let encoded = try PropertyListSerialization.data(fromPropertyList: info, format: format, options: 0)
    try encoded.write(to: plist, options: .atomic)
    for file in try FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil)
      where file.lastPathComponent.hasPrefix("RippleMenu-") && file.pathExtension == "pdf" {
      try FileManager.default.removeItem(at: file)
    }
    try pdf.write(to: resources.appending(component: name), options: .atomic)
  }

  // Only touch a new copy. Keep the old signed engine available until relaunch succeeds.
  static func prepare(_ engine: URL, in folder: URL, pdf: Data, choice: String) throws -> URL {
    let target = folder.appending(component: "RippleIME.app")
    guard engine.resolvingSymlinksInPath().path == engine.path,
          Bundle(url: engine)?.bundleIdentifier == identifier,
          let provider = CGDataProvider(data: pdf as CFData), let page = CGPDFDocument(provider)?.page(at: 1),
          page.getBoxRect(.mediaBox).size == CGSize(width: 22, height: 16) else { throw Problem.invalidEngine }
    try sign(engine, verify: true)
    try FileManager.default.copyItem(at: engine, to: target)
    let icon = target.appending(path: iconPath)
    let record = target.appending(path: marker)
    guard [icon, record].allSatisfy({ $0.resolvingSymlinksInPath().path == $0.path }) else { throw Problem.invalidEngine }
    try pdf.write(to: icon, options: .atomic)
    try Data(choice.utf8).write(to: record, options: .atomic)
    try updateReferences(target, pdf: pdf)
    try sign(target, verify: false)
    try sign(target, verify: true)
    return target
  }

  #endif

  private enum SystemUI {
    case menu, cursor

    var id: String {
      switch self {
      case .menu: "com.apple.TextInputMenuAgent"
      case .cursor: "com.apple.TextInputUI.xpc.CursorUIViewService"
      }
    }

    var path: String {
      switch self {
      case .menu: "/System/Library/CoreServices/TextInputMenuAgent.app/Contents/MacOS/TextInputMenuAgent"
      case .cursor: "/System/Library/PrivateFrameworks/TextInputUIMacHelper.framework/Versions/A/XPCServices/CursorUIViewService.xpc/Contents/MacOS/CursorUIViewService"
      }
    }

    // AppKit can also list a system-owned copy of the cursor service.
    static func ownedByUser(_ pid: pid_t) -> Bool {
      guard pid > 1, getuid() != 0 else { return false }
      var info = proc_bsdinfo()
      let size = Int32(MemoryLayout<proc_bsdinfo>.size)
      return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size && info.pbi_uid == getuid()
    }

    @MainActor func refresh() async -> Bool {
      let agents = NSRunningApplication.runningApplications(withBundleIdentifier: id)
        .filter { Self.ownedByUser($0.processIdentifier) }
      if self == .cursor && agents.isEmpty { return true }
      guard agents.count == 1, let old = agents.first, old.executableURL?.path == path,
            !old.isTerminated, kill(old.processIdentifier, SIGTERM) == 0 else { return false }
      for step in 0..<50 {
        try? await Task.sleep(for: .milliseconds(200))
        if self == .cursor {
          // This XPC service starts on demand and can ignore a normal termination request.
          if old.isTerminated { return true }
          if step == 4 {
            guard let current = NSRunningApplication(processIdentifier: old.processIdentifier),
                  current == old, current.bundleIdentifier == id, current.executableURL?.path == path,
                  Self.ownedByUser(current.processIdentifier), !current.isTerminated else { return old.isTerminated }
            guard kill(current.processIdentifier, SIGKILL) == 0 else { return false }
          }
        } else if NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: {
          $0.processIdentifier != old.processIdentifier && $0.executableURL?.path == path &&
          Self.ownedByUser($0.processIdentifier) && !$0.isTerminated && $0.isFinishedLaunching
        }) { return true }
      }
      return false
    }
  }

  static func refreshRegistration() throws {
    guard Ripple.engine.path == Ripple.installed.path else { return }
    #if RIPPLE_RELEASE
    try registerRipple(Ripple.installed)
    #else
    let task = Process()
    task.currentDirectoryURL = Ripple.root.deletingLastPathComponent().deletingLastPathComponent()
    task.executableURL = Ripple.root.appending(component: "register")
    task.arguments = ["refresh"]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Problem.launch }
    #endif
  }

  enum ApplyResult { case saved, refreshUnconfirmed }

  @MainActor static func apply(_ pdf: Data, choice: String) async throws -> ApplyResult {
    let engine = Ripple.engine
    let folder = Ripple.support.appending(component: "icon-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    var clean = true
    defer { if clean { try? FileManager.default.removeItem(at: folder) } }
    let staged = try await Task.detached {
      #if RIPPLE_RELEASE
      if let resources = Bundle.main.resourceURL, SignedPreset.names[choice] != nil {
        return try SignedPreset.prepare(engine, in: folder, choice: choice, resources: resources)
      }
      #endif
      #if RIPPLE_SIGNED
      throw Problem.signature
      #else
      return try prepare(engine, in: folder, pdf: pdf, choice: choice)
      #endif
    }.value
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    guard running.allSatisfy({ $0.bundleURL?.path == engine.path }) else { throw Problem.invalidEngine }
    for app in running {
      guard app.terminate() else { throw Problem.busy }
      for _ in 0..<100 where !app.isTerminated { try await Task.sleep(for: .milliseconds(50)) }
      guard app.isTerminated else { throw Problem.busy }
    }
    func swap() throws {
      guard renamex_np(engine.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      }
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    var swapped = false
    do {
      try swap()
      swapped = true
      try refreshRegistration()
      if !running.isEmpty {
        let app = try await NSWorkspace.shared.openApplication(at: engine, configuration: config)
        try await Task.sleep(for: .milliseconds(500))
        guard !app.isTerminated else { throw Problem.launch }
      }
    } catch {
      if swapped {
        clean = false
        try swap()
        clean = true
        try? refreshRegistration()
      }
      if !running.isEmpty { _ = try? await NSWorkspace.shared.openApplication(at: engine, configuration: config) }
      throw error
    }

    // A stale menu must never roll back a successfully registered icon.
    guard engine.path == Ripple.installed.path else { return .saved }
    let cursorRefreshed = await SystemUI.cursor.refresh()
    let menuRefreshed = await SystemUI.menu.refresh()
    return cursorRefreshed && menuRefreshed ? .saved : .refreshUnconfirmed
  }
}
