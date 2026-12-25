import Foundation

@main struct MigrationTest {
  static func main() throws {
    let fm = FileManager.default
    let tmp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).resolvingSymlinksInPath()
    let source = tmp.appending(component: "Rime")
    let data = tmp.appending(component: "Ripple")
    let backups = tmp.appending(component: "Backups")
    func put(_ dir: URL, _ path: String, _ value: String) throws {
      let f = dir.appending(path: path)
      try fm.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(value.utf8).write(to: f)
    }
    func check(_ dir: URL, _ path: String, _ expected: String?) {
      let result = try? String(contentsOf: dir.appending(path: path), encoding: .utf8)
      precondition(result == expected, "Unexpected value in \(path)")
    }
    func reject(_ dir: URL) throws {
      do {
        _ = try RimeMigration.migrate(from: dir, to: data, backups: backups, dictionaries: true)
        fatalError("Unexpectedly accepted \(dir)")
      } catch { check(data, "default.custom.yaml", "old") }
    }
    for dir in [source, data] {
      let label = dir == source ? "new" : "old"
      for name in ["default.custom.yaml", "test.userdb/CURRENT", "installation.yaml", "build/default.yaml", "sync/id/data", "lua/test.lua"] {
        try put(dir, name, label)
      }
    }
    try put(data, "other.schema.yaml", "mine")
    try put(data, "test.userdb/old.ldb", "keep")
    try put(source, "custom_phrase.txt", "phrase")
    try put(source, "test.userdb/new.ldb", "import")
    try put(source, "test.userdb/LOCK", "")
    for db in [false, true] {
      let saved = try RimeMigration.migrate(from: source, to: data, backups: backups, dictionaries: db)
      check(data, "custom_phrase.txt", "phrase")
      check(data, "default.custom.yaml", "new")
      check(data, "other.schema.yaml", "mine")
      check(data, "installation.yaml", "old")
      check(data, "sync/id/data", "old")
      check(data, "build/default.yaml", nil)
      check(data, "lua/test.lua", "new")
      check(data, "test.userdb/old.ldb", db ? nil : "keep")
      check(data, "test.userdb/new.ldb", db ? "import" : nil)
      check(saved, "test.userdb/old.ldb", "keep")
      check(saved, "build/default.yaml", "old")
      try RimeMigration.swap(data, saved)
      check(data, "default.custom.yaml", "old")
      check(source, "test.userdb/new.ldb", "import")
    }
    do {
      _ = try RimeMigration.migrate(from: source, to: data, backups: backups, dictionaries: true) {
        throw RimeMigration.Failure("Interrupted")
      }
      fatalError("Unexpected swap")
    } catch { check(data, "default.custom.yaml", "old") }
    let shared = tmp.appending(component: "SharedSupport")
    let cache = tmp.appending(path: "Caches/Ripple/build")
    try put(cache, "stale.bin", "stale")
    try put(shared, "lua/test.lua", "new")
    try put(shared, "default.custom.yaml", "new")
    try put(shared, "other.schema.yaml", "stock")
    try put(shared, "cn_dicts/demo.dict.yaml", "stock")
    try put(data, "cn_dicts/demo.dict.yaml", "stock")
    let saved = try RimeMigration.migrate(from: source, to: data, backups: backups, dictionaries: true,
                                          shared: shared, cache: cache)
    check(data, "cn_dicts/demo.dict.yaml", nil)
    check(data, "other.schema.yaml", "mine")
    check(data, "lua/test.lua", nil)
    check(data, "default.custom.yaml", "new")
    check(data, "test.userdb/new.ldb", "import")
    check(cache, "stale.bin", nil)
    check(saved, "cn_dicts/demo.dict.yaml", "stock")
    try RimeMigration.swap(data, saved)
    let previous = try RimeMigration.migrate(from: nil, to: data, backups: backups, dictionaries: true,
                                             shared: shared, cache: cache)
    check(data, "lua/test.lua", "old")
    check(data, "cn_dicts/demo.dict.yaml", nil)
    check(data, "test.userdb/old.ldb", "keep")
    try RimeMigration.swap(data, previous)
    try reject(data)
    try reject(data.appending(component: "lua"))
    try reject(tmp)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    let pipe = Pipe()
    process.standardOutput = pipe
    process.arguments = ["-c", "import fcntl,sys,time; f=open(sys.argv[1],'r+'); fcntl.lockf(f,fcntl.LOCK_EX); print('1',flush=True); time.sleep(8)", source.appending(path: "test.userdb/LOCK").path]
    try process.run()
    precondition(pipe.fileHandleForReading.readData(ofLength: 1).count == 1)
    try reject(source)
    process.terminate()
    process.waitUntilExit()
    try fm.createSymbolicLink(at: source.appending(path: "lua/link.lua"), withDestinationURL: data)
    try reject(source)
    print("PASS: split layout, cache reset, import, dictionary selection, conflicts, backup, rollback, overlap, active DB and links")
  }
}
