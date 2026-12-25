import Foundation

// Only unregistered previews use the working tree for user data.
enum Ripple {
  static let root: URL = {
    let url = URL(fileURLWithPath: rippleRoot, isDirectory: true)
    precondition(url.resolvingSymlinksInPath().path == url.path)
    for name in ["Rime", "Logs", "Support", "Cache", "Support/Backups"] {
      let dir = url.appending(path: name)
      precondition(dir.resolvingSymlinksInPath().path == dir.path)
    }
    return url
  }()
  static let installed = URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Library/Input Methods/RippleIME.app")
  #if RIPPLE_RELEASE
  static let engine = installed
  #else
  static let engine: URL = {
    let local = root.appending(component: "RippleIME.app")
    let resolved = local.resolvingSymlinksInPath()
    precondition(resolved.path == local.path || resolved.path == installed.path)
    return resolved
  }()
  #endif
  // The installed engine must keep working even if the build directory is removed.
  static let registered = Bundle.main.bundleURL.path == installed.path || engine.path == installed.path
  static let library = URL(fileURLWithPath: NSHomeDirectory()).appending(component: "Library")
  private static func directory(_ path: String, preview: String) -> URL {
    let url = registered ? library.appending(path: path) : root.appending(path: preview)
    precondition(url.resolvingSymlinksInPath().path == url.path)
    if !FileManager.default.fileExists(atPath: url.path) {
      try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
    }
    return url
  }
  static let user = directory("Ripple", preview: "Rime")
  static let staging = directory("Caches/Ripple/build", preview: "Cache/RimeBuild")
  static let downloads = directory("Caches/Ripple/Downloads", preview: "Cache/Downloads")
  static let logs = directory("Logs/Ripple", preview: "Logs")
  static let support = directory("Application Support/Ripple", preview: "Support")
}
