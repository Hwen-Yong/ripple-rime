import Foundation

// Both executables use the same fixed development tree even when opened in Finder.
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
  static let engine = root.appending(component: "RippleIME.app")
  static let user = root.appending(component: "Rime")
  static let logs = root.appending(component: "Logs")
  static let support = root.appending(component: "Support")
}
