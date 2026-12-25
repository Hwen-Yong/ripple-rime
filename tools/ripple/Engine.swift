import InputMethodKit

// No registration, activation, switching, sync or working-directory deployment commands.
@main
struct SquirrelApp {
  static let userDir = Ripple.user
  static let stagingDir = Ripple.staging
  static let appDir = Bundle.main.bundleURL
  static let logDir = Ripple.logs

  static func main() {
    let bundle = Bundle.main
    guard let id = bundle.bundleIdentifier,
          let name = bundle.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
          let shared = bundle.sharedSupportPath, FileManager.default.changeCurrentDirectoryPath(shared)
    else { exit(64) }
    let server = IMKServer(name: name, bundleIdentifier: id)
    let app = NSApplication.shared
    let delegate = SquirrelApplicationDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    delegate.setupRime()
    // macOS can purge caches without changing any source YAML timestamps.
    let cached = ["default.yaml", "squirrel.yaml"].allSatisfy {
      FileManager.default.fileExists(atPath: stagingDir.appending(component: $0).path)
    }
    delegate.startRime(fullCheck: !cached)
    delegate.loadSettings()
    withExtendedLifetime((server, delegate)) { app.run() }
    delegate.rimeAPI.finalize()
  }
}
