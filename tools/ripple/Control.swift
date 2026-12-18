import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appending(path: "build/ripple")
let targets = [("com.hwen.Ripple.Settings", "Ripple 设置.app"),
               ("com.hwen.inputmethod.Ripple", "RippleIME.app")]
let command = CommandLine.arguments[1]
func running(_ id: String) -> [NSRunningApplication] {
  NSRunningApplication.runningApplications(withBundleIdentifier: id)
}
func waitUntil(_ seconds: Double, _ condition: () -> Bool) -> Bool {
  let end = Date().addingTimeInterval(seconds)
  while !condition() && Date() < end {
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
  }
  return condition()
}
if command == "status" {
  for id in targets.map({ $0.0 }) + ["im.rime.inputmethod.Squirrel", "im.rime.ohmyrime.settings"] {
    for app in running(id) {
      print(id, app.processIdentifier, app.bundleURL?.path ?? "?", app.isFinishedLaunching)
    }
  }
  let pids = running(targets[0].0).map { $0.processIdentifier }
  let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
  for window in windows where pids.contains(window[kCGWindowOwnerPID as String] as? Int32 ?? -1) {
    print(window[kCGWindowBounds as String] ?? "")
  }
} else if command == "stop" {
  for (id, name) in targets {
    for app in running(id) {
      guard app.bundleURL?.resolvingSymlinksInPath().path == root.appending(path: name).resolvingSymlinksInPath().path,
            app.terminate(), waitUntil(12, { app.isTerminated }) else { exit(1) }
    }
  }
} else if command == "test" {
  guard targets.allSatisfy({ id, name in
    running(id).count == 1 && running(id)[0].bundleURL?.path == root.appending(path: name).path
  }) else { exit(2) }
  let center = DistributedNotificationCenter.default()
  var reply: String?
  let token = center.addObserver(forName: .init("com.hwen.Ripple.dev.DeployDidFinishNotification"), object: nil, queue: .main) {
    reply = $0.object as? String
  }
  center.postNotificationName(.init("com.hwen.Ripple.dev.ReloadNotification"), object: "quiet", userInfo: nil, deliverImmediately: true)
  guard waitUntil(60, { reply != nil }), ["success","unchanged"].contains(reply ?? "") else {
    print("Ripple deployment:", reply ?? "timeout")
    exit(3)
  }
  center.removeObserver(token)
  print("Ripple deployment:", reply!)
} else { exit(64) }
