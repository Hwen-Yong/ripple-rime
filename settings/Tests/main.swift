//
//  Model tests: YAML round trips through librime, the patch editor, and the settings on repository
//  templates. Run with scripts/test-settings.sh.
//

import Foundation

enum Ripple {
  static let root = URL(fileURLWithPath: CommandLine.arguments[1])
  static let engine = URL(fileURLWithPath: CommandLine.arguments[2])
  static let user = root.appending(component: "Rime")
  static let support = root.appending(component: "Support")
  static let logs = root.appending(component: "Logs")
  static let downloads = root.appending(component: "Cache")
}

@MainActor final class Flag { var value = false }

var failures = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String, _ detail: @autoclosure () -> String = "") {
  if condition() {
    print("  ✓ \(message)")
  } else {
    print("  ✗ \(message)" + (detail().isEmpty ? "" : "\n      \(detail())"))
    failures += 1
  }
}

var traits = RimeTraits.rimeStructInit()
traits.min_log_level = 3
rime_get_api_stdbool().pointee.setup(&traits)

print("== YAML scalars survive a round trip")
let samples = ["rime_ice", "PingFang SC", "PingFangSC-Medium", "[label][candidate] [comment]", "derive/^([zcs])h/$1/",
               "it's", "a # b", "true", "null", "~", "-1.5", "16", "", "😄", "中文 / 英文", "Control+Shift+grave",
               "{ x }", "- item", "key: value", "0x7FFFFFFF", "…", "%", "@at", "line\nbreak", "tab\there"]
for sample in samples {
  let text = "value: \(YAMLNode.quoted(sample))\n"
  let back = RimeYAML.parse(text)?["value"]?.scalar
  check(back == sample, "\(sample.debugDescription) → \(YAMLNode.quoted(sample))", "read back \(back.debugDescription)")
}

print("== YAML collections survive a round trip")
let bindings = YAMLNode.list([
  .map([YAMLEntry(key: "accept", value: .scalar("comma")), YAMLEntry(key: "send", value: .scalar("Page_Up")), YAMLEntry(key: "when", value: .scalar("has_menu"))]),
  .map([YAMLEntry(key: "schema", value: .scalar("rime_ice"))]),
  .strings(["derive/^n/l/", "xform/(.)ai$/$1Ⓓ/"]),
  .map([YAMLEntry(key: "name", value: .scalar("emoji")), YAMLEntry(key: "states", value: .strings(["💀", "😄"])), YAMLEntry(key: "reset", value: .int(1)),
        YAMLEntry(key: "nested", value: .map([YAMLEntry(key: "a", value: .list([.scalar("x"), .map([YAMLEntry(key: "b", value: .scalar("y"))])]))]))]),
  .map([]), .list([]), .null,
])
let document = YAMLNode.map([YAMLEntry(key: "value", value: bindings)])
let parsed = RimeYAML.parse(document.documentText)
check(parsed?.sameValue(as: document) == true, "lists of maps, nested maps, empty collections", document.documentText)

print("== YAML paths and patches")
var tree = RimeYAML.parse("a:\n  b: 1\n  list: [x, y, z]\n")!
check(tree.value(at: "a/list/@1")?.scalar == "y", "@1 reads a list item")
check(tree.value(at: "a/list/@last")?.scalar == "z", "@last reads the last item")
tree = tree.setting(.scalar("Y"), at: "a/list/@1").setting(.int(2), at: "a/c/d").setting(.strings(["w"]), at: "a/list/+")
check(tree.value(at: "a/list")?.listValue?.compactMap(\.scalar) == ["x", "Y", "z", "w"], "@1 sets, /+ appends")
check(tree.value(at: "a/c/d")?.scalar == "2" && tree.value(at: "a/b")?.scalar == "1", "deeper keys create maps, others stay")

print("== patch editor")
let template = try! String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]).appending(components: "rime", "squirrel.custom.yaml"), encoding: .utf8)
var patch = PatchDocument(text: template)
let keys = (try? patch.entries().map(\.key)) ?? []
check(keys.count == 39 && keys.first == "style/candidate_list_layout", "reads the template's \(keys.count) entries")
check(patch.value("style/border_width")?.doubleValue == 9.5 && patch.value("style/font_face")?.scalar == "PingFang SC", "reads values")
try! patch.set("style/font_point", .int(18))
try! patch.set("style/new_key", .scalar("a b"))
// The template's actual last entry, so removing it (like setting the new key) stays near the end.
check(keys.last == "app_options/com.apple.Safari/ascii_mode", "the template still ends the way this test expects")
try! patch.remove("app_options/com.apple.Safari/ascii_mode")
let changedLines = zip(template.components(separatedBy: "\n"), patch.text.components(separatedBy: "\n")).filter { $0 != $1 }
check(patch.value("style/font_point")?.intValue == 18 && patch.text.contains("  style/font_point: 18\n"), "replaces a value in place")
check(patch.text.contains("  style/new_key: 'a b'\n") && !patch.text.contains("app_options/com.apple.Safari"), "adds after the last entry, removes")
check(patch.text.contains("# 动效：展开 0.20 s") && changedLines.count <= 2, "comments and other lines stay (\(changedLines.count) changed before the end)")

var commented = PatchDocument(text: "# head\npatch:\n  # about a\n  \"a/b\": \"x # y\"  # note\n# column 0 comment\n  list:\n    - 1\n\n    # - 2\n    - 3\n  c: 3\nother: 1\n")
check(commented.value("a/b")?.scalar == "x # y", "quoted key, # inside quotes")
check(commented.value("list")?.listValue?.compactMap(\.scalar) == ["1", "3"], "block list with a blank line and a comment")
try! commented.set("a/b", .scalar("z"))
try! commented.set("list", .strings(["9"]))
try! commented.set("d", .bool(true))
check(commented.text == "# head\npatch:\n  # about a\n  \"a/b\": z  # note\n# column 0 comment\n  list:\n    - 9\n  c: 3\n  d: true\nother: 1\n",
      "keeps key spelling and comment; replaces the block; adds before the next top-level key", commented.text)

var empty = PatchDocument(text: "")
try! empty.set("menu/page_size", .int(7))
check(empty.text == "\npatch:\n  menu/page_size: 7\n" || empty.text == "patch:\n  menu/page_size: 7\n", "creates the patch map", empty.text)
var inline = PatchDocument(text: "patch: {}\n")
try! inline.set("a", .int(1))
check(inline.text == "patch:\n  a: 1\n", "patch: {} becomes a block", inline.text)
check((try? PatchDocument(text: "patch: { a: 1 }\n").entries()) == nil, "refuses an inline patch with entries")
var top = PatchDocument(text: "installation_id: \"x\"\nrime_version: 1.17.0\n", topLevel: true)
try! top.set("sync_dir", .scalar("/Users/me/iCloud Drive/Rime"))
check(top.value("sync_dir")?.scalar == "/Users/me/iCloud Drive/Rime" && top.value("installation_id")?.scalar == "x", "top-level keys")
try! top.remove("sync_dir")
check(top.text == "installation_id: \"x\"\nrime_version: 1.17.0\n", "removes a top-level key")

// MARK: - Settings on Ripple templates

let sandbox = Ripple.user
RimePaths.userDir = sandbox
RimePaths.backupDir = sandbox.deletingLastPathComponent().appending(component: "backups")
print("== settings in \(sandbox.path)")
MainActor.assumeIsolated {
  let store = SettingsStore()
  store.deploysAfterSaving = false

  check(store.int(store.defaults, "menu/page_size") == 5 && store.enabledSchemas == ["rime_frost"], "reads page size and schemas")
  check(store.look == .liquidGlass && store.fontFamily == "PingFang SC" && store.highlightWeight == "medium", "reads the look and fonts")
  check(store.isPaging(.minusEqual) && !store.isPaging(.commaPeriod), "reads paging keys")

  // Which saves Squirrel applies by reloading only its look, without restarting Rime
  check(!store.onlyLookChanged, "nothing changed: nothing to reload")
  // Whatever the user's copy says now.
  let radius = store.int(store.squirrel, "style/corner_radius") ?? 18
  let pageSize = store.int(store.defaults, "menu/page_size") ?? 5
  let statusIcon = store.bool(store.squirrel, "status_icon/show") ?? true
  store.set(store.squirrel, "style/corner_radius", .int(radius + 3))
  store.set(store.squirrel, "status_icon/show", .bool(!statusIcon))
  check(store.onlyLookChanged && store.squirrel.changedKeys == ["style/corner_radius", "status_icon/show"], "style and the status icon: only the look",
        "\(store.squirrel.changedKeys)")
  store.set(store.squirrel, "app_options/com.example.editor/ascii_mode", .bool(true))
  check(!store.onlyLookChanged, "app options need a deploy (Squirrel applies them to new input sessions)")
  store.set(store.squirrel, "app_options/com.example.editor/ascii_mode", nil)
  store.set(store.defaults, "menu/page_size", .int(pageSize + 4))
  check(!store.onlyLookChanged, "a change in default.custom.yaml needs a deploy")
  store.set(store.defaults, "menu/page_size", .int(pageSize))
  store.set(store.squirrel, "status_icon/show", .bool(statusIcon))
  store.set(store.squirrel, "style/corner_radius", .int(radius))
  check(!store.squirrel.isDirty && !store.defaults.isDirty && store.squirrel.changedKeys.isEmpty, "changed back: nothing to save")
  check(SettingsStore.isLookKey("style/scroll_mode/max_rows") && SettingsStore.isLookKey("preset_color_schemes/mine/name")
        && !SettingsStore.isLookKey("app_options/com.apple.Terminal/ascii_mode") && !SettingsStore.isLookKey("unsafe/report_bundleid"),
        "look keys")

  store.set(store.squirrel, "style/label_font_point", .int(15))
  check(store.squirrel.isPatched("style/label_font_point"), "a value the base does not have is written")
  store.set(store.squirrel, "style/font_point", .int(17))
  store.set(store.squirrel, "style/font_point", .int(16))
  check(store.squirrel.isPatched("style/font_point"), "the user's line stays when it comes back to the base's value (16)")
  store.set(store.squirrel, "style/show_paging", .bool(false))
  check(!store.squirrel.isPatched("style/show_paging"), "a value equal to the base is not written")

  store.setPaging(.commaPeriod, true)
  check(store.isPaging(.commaPeriod) && store.defaults.isPatched("key_binder/bindings"), "turns on , . paging")
  store.setPaging(.commaPeriod, false)
  check(!store.isPaging(.commaPeriod) && !store.defaults.isPatched("key_binder/bindings"), "turning it off again drops the patch")
  store.setPaging(.commaPeriod, true)

  store.set(store.defaults, "menu/page_size", .int(7))
  let pageSizeLine = store.defaults.document.lines.firstIndex { $0.contains("menu/page_size") }
  check(pageSizeLine.map { store.defaults.document.lines[$0 - 1].contains("每页候选数") } == true, "a changed entry stays under its comment")
  store.setEnabledSchemas(["rime_frost", "rime_frost_double_pinyin_flypy"])
  check(store.iceSchemas == ["rime_frost", "rime_frost_double_pinyin_flypy"], "rime-frost schemas include enabled 双拼")

  let zh = SettingsStore.fuzzyRules[0]
  store.setFuzzy(zh, true)
  check(store.isFuzzy(zh) && store.strings(store.schema("rime_frost_double_pinyin_flypy"), "speller/algebra").first == zh.rules[0], "fuzzy rules go first, in both schemas")
  store.setFuzzy(SettingsStore.fuzzyRules[1], true)
  store.setFuzzy(SettingsStore.fuzzyRules[1], false)
  check(store.isFuzzy(zh) && !store.isFuzzy(SettingsStore.fuzzyRules[1]), "others stay as they are")

  let switches = store.switches(of: "rime_frost")
  let emoji = switches.first { $0.name == "emoji" }!
  let traditional = switches.first { $0.name == "traditionalization" }!
  check(store.switchDefault("emoji") == (emoji.reset ?? 0) && store.switchDefault("traditionalization") == 0, "reads switch defaults")
  let toggled = 1 - (emoji.reset ?? 0)
  store.setSwitchDefault("emoji", toggled)
  check(store.switchDefault("emoji") == toggled && store.schema("rime_frost").isPatched("switches/@\(emoji.index)/reset"), "sets emoji by schema index")
  store.setSwitchDefault("traditionalization", 0)
  check(!store.schema("rime_frost").isPatched("switches/@\(traditional.index)/reset"), "off for a switch without reset keeps the schema's behavior")

  // 中文标点下 / 打成「、」：写进 punctuator/half_shape/+，只加这一项，不动别的标点。
  // 先关掉，从一个确定的起点开始测
  store.setSlashIsIdea(false)
  check(!store.slashIsIdea, "默认 / 还是 /")
  store.setSlashIsIdea(true)
  let mergeText = store.defaults.document.text
  check(store.slashIsIdea && mergeText.contains("punctuator/half_shape/+:") && mergeText.contains("'/': '、'"),
        "打开后写入 punctuator/half_shape/+ 的 '/': '、'", String(mergeText.suffix(80)))
  store.setSlashIsIdea(false)
  check(!store.slashIsIdea && store.defaults.document.entry("punctuator/half_shape/+") == nil,
        "关掉后整项删掉，没留下空映射")
  store.setSlashIsIdea(true)
  // 用户自己写在同一个合并项里的别的标点要留着
  store.defaults.editDocument { try? $0.addMemberLine(to: "punctuator/half_shape/+", "'|': '｜'") }
  store.setSlashIsIdea(false)
  let kept = store.defaults.document.text
  check(!store.slashIsIdea && kept.contains("'|': '｜'") && !store.defaults.document.text.contains("'/'"),
        "删掉 / 那一行，用户自己的 | 留着", String(kept.suffix(60)))
  store.setSlashIsIdea(true)

  // 用户可能把以词定字设成「不使用」，所以先记下当前值再换回去
  let selectKeys = store.selectCharacterKeys
  store.setSelectCharacterKeys(.commaPeriod)
  check(store.selectCharacterKeys == .commaPeriod, "以词定字换成 , 和 .")
  store.setSelectCharacterKeys(selectKeys)
  check(store.selectCharacterKeys == selectKeys, "以词定字换回原来的：\(selectKeys?.title ?? "不使用")")

  store.setSwitchKey(.rightShift, "commit_text")
  store.setHotkey("F4", false)
  check(store.switchKey(.rightShift) == "commit_text" && !store.hotkeys.contains("F4"), "switch keys and hotkeys")

  let appsBefore = store.apps.count
  store.addApp("com.example.Editor")
  check(store.apps.count == appsBefore + 1 && store.apps.contains { $0.id == "com.example.Editor" }, "adds an app")
  store.setAppOption("com.apple.Terminal", "ascii_mode", false)
  check(store.apps.first { $0.id == "com.apple.Terminal" }?.options["ascii_mode"] == false, "turns an option off")
  store.removeApp("com.apple.dt.Xcode")
  check(!store.apps.contains { $0.id == "com.apple.dt.Xcode" }, "removes an app that Squirrel lists")

  // Squirrel ships presets for many apps nobody has installed; they stay out of the list (and out
  // of squirrel.custom.yaml) until the app is here or the user asks for it.
  check(store.isAppListed("com.github.atom", installed: true), "an installed app is listed, preset or not")
  check(!store.isAppListed("com.example.Uninstalled", installed: false), "an uninstalled preset nobody touched stays off the page")
  check(store.isAppListed("com.example.Editor", installed: false), "an app the user added stays on the page, installed or not")
  store.setAppOption("com.example.Uninstalled", "vim_mode", true)
  check(store.isAppListed("com.example.Uninstalled", installed: false), "a preset the user changed stays too")
  check(store.squirrel.document.text.contains("com.example.Uninstalled"), "it is written to squirrel.custom.yaml")

  store.setLook(.native)
  store.applyRecommendedLook()
  check(store.look == .liquidGlass, "recommended look")

  // An unfinished phrase (added, never filled in) keeps custom_phrase.txt from saving, on purpose;
  // the store should say so (incompletePhrases), not just sit "dirty" forever like a stuck save.
  let draft = Phrase(text: "", code: "")
  store.phrases.add(draft)
  store.changed()
  check(store.incompletePhrases == 1 && store.hasUnsavedChanges, "an unfinished phrase blocks saving and says so")
  store.phrases.remove([draft.id])
  store.changed()
  check(store.incompletePhrases == 0, "removing it clears the block")

  // The toolbar shows whether the changes are on disk. That depends on the views being told
  // about it: hasUnsavedChanges reads `revision`, which only changed() bumps — a save that
  // writes the files out has to bump it too, or the toolbar keeps saying 「保存中…」.
  let revisionBefore = store.revision
  store.set(store.squirrel, "style/glass_style", .scalar("clear"))
  check(store.revision > revisionBefore && store.hasUnsavedChanges, "a change marks the store dirty")
  store.saveNow()
  check(!store.hasUnsavedChanges, "saving writes the files out")
  check(store.revision > revisionBefore + 1, "and tells the views about it", "rev=\(store.revision)")

  let phraseCount = store.phrases.phrases.count
  store.phrases.add(Phrase(text: "测试短语", code: "cshi", weight: "100"))
  let identity = sandbox.appending(component: "installation.yaml")
  let marker = Data("installation_id: test-device\n".utf8)
  try! marker.write(to: identity)
  store.saveNow()
  check(store.saveError == nil && !store.hasUnsavedChanges, "saves", store.saveError ?? "")
  check((try? Data(contentsOf: identity)) == marker, "settings preserve engine identity")
  check(PhraseBook(url: sandbox.appending(component: "custom_phrase.txt")).phrases.count == phraseCount + 1, "the phrase is in custom_phrase.txt")
  for name in ["squirrel.custom.yaml", "default.custom.yaml", "rime_frost.custom.yaml", "rime_frost_double_pinyin_flypy.custom.yaml"] {
    let text = (try? String(contentsOf: sandbox.appending(component: name), encoding: .utf8)) ?? ""
    check(RimeYAML.isValid(text) && !text.isEmpty, "\(name) is valid YAML")
  }
}

// MARK: - White Frost & optional grammar model

print("== rime-frost and optional grammar model")
do {
  let manager = FileManager.default
  let work = Ripple.root.appending(component: "ripple-frost-\(UUID().uuidString)")
  let folder = work.appending(component: "Rime")
  try! manager.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? manager.removeItem(at: work) }
  let oldUser = RimePaths.userDir, oldSupport = RimePaths.supportDir
  let oldMinSize = GrammarModelInstaller.minimumValidSize
  RimePaths.userDir = folder
  RimePaths.supportDir = work.appending(component: "Support")
  GrammarModelInstaller.minimumValidSize = 16
  defer {
    RimePaths.userDir = oldUser
    RimePaths.supportDir = oldSupport
    GrammarModelInstaller.minimumValidSize = oldMinSize
  }
  let baseSchema = """
    schema:
      schema_id: rime_frost
      name: 白霜拼音
      version: "2024-02-25"
    switches:
      - name: ascii_mode
        states: [ 中文, 英文 ]
      - name: chinese_english
        states: [ 翻译关, 翻译开 ]
      - name: chaifen
        states: [ 拆分不提示, 拆分提示 ]
    engine:
      processors:
        - ascii_composer
        - lua_processor@*aux_lookup_filter*char_processor
        - speller
      translators:
        - table_translator@frost_aux
        - script_translator
      filters:
        - lua_filter@*aux_lookup_filter
        - uniquifier
    speller:
      alphabet: zyxwvutsrqponmlkjihgfedcba`/
    grammar:
      language: zh-moqi
      non_collocation_penalty: -4
    translator:
      max_homophones: 4
      max_homographs: 4
    """
  try! baseSchema.write(to: folder.appending(component: "rime_frost.schema.yaml"), atomically: true, encoding: .utf8)
  try! baseSchema.replacingOccurrences(of: "schema_id: rime_frost", with: "schema_id: rime_frost_double_pinyin_flypy")
    .write(to: folder.appending(component: "rime_frost_double_pinyin_flypy.schema.yaml"), atomically: true, encoding: .utf8)
  try! "schema:\n  schema_id: rime_frost_wubi86\n  name: 白霜五笔86\n"
    .write(to: folder.appending(component: "rime_frost_wubi86.schema.yaml"), atomically: true, encoding: .utf8)
  try! "schema:\n  schema_id: bopomofo\n  name: 注音\n"
    .write(to: folder.appending(component: "bopomofo.schema.yaml"), atomically: true, encoding: .utf8)
  try! "schema:\n  schema_id: melt_eng\n  name: Easy English Nano\n"
    .write(to: folder.appending(component: "melt_eng.schema.yaml"), atomically: true, encoding: .utf8)
  try! "patch:\n  schema_list:\n    - schema: rime_frost\n    - schema: rime_frost_double_pinyin_flypy\n"
    .write(to: folder.appending(component: "default.custom.yaml"), atomically: true, encoding: .utf8)

  let badFile = work.appending(component: "wanxiang-lts-zh-hans.dlm")
  try! Data(repeating: 1, count: 64).write(to: badFile)
  let sampleGram = work.appending(component: "sample.gram")
  try! Data(repeating: 2, count: 64).write(to: sampleGram)

  MainActor.assumeIsolated {
    @MainActor func wait(_ block: @escaping @MainActor () async -> Void) {
      let done = Flag()
      Task { @MainActor in
        await block()
        done.value = true
      }
      let deadline = Date().addingTimeInterval(30)
      while !done.value && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
      }
    }

    let frostStore = SettingsStore()
    frostStore.deploysAfterSaving = false
    check(frostStore.iceInstalled && frostStore.iceSchemas == ["rime_frost", "rime_frost_double_pinyin_flypy"],
          "discovers rime_frost and enabled double pinyin", "\(frostStore.iceSchemas)")
    check(frostStore.switches(of: "rime_frost").first { $0.name == "chinese_english" }?.title == "中英翻译",
          "maps rime_frost switch title")
    check(!frostStore.grammarModelInstalled && !frostStore.grammarModelEnabled, "grammar model starts absent and off")

    wait { await frostStore.importGrammarModel(from: badFile) }
    if case .failed(let msg) = frostStore.grammarInstaller.phase {
      check(msg.contains(".dlm"), "rejects .dlm model with clear message", msg)
    } else {
      check(false, "expected .dlm import to fail")
    }
    check(!frostStore.grammarModelInstalled && !frostStore.grammarModelEnabled, "failed import leaves state clean")

    wait { await frostStore.importGrammarModel(from: sampleGram) }
    check(frostStore.grammarModelInstalled && frostStore.grammarModelEnabled, "import installs and enables grammar model")
    check(frostStore.grammarModelSize == 64, "reports imported model size")
    check(frostStore.string(frostStore.schema("rime_frost"), "grammar/language") == SettingsStore.grammarModelID
          && frostStore.string(frostStore.schema("rime_frost_double_pinyin_flypy"), "grammar/language") == SettingsStore.grammarModelID
          && frostStore.bool(frostStore.schema("rime_frost"), "translator/contextual_suggestions") == true,
          "writes grammar patch to rime_frost and enabled double pinyin")

    frostStore.setGrammarModelEnabled(false)
    frostStore.saveNow(immediately: true)
    check(frostStore.grammarModelInstalled && !frostStore.grammarModelEnabled
          && frostStore.string(frostStore.schema("rime_frost"), "grammar/language") == "zh-moqi",
          "turning off falls back to built-in zh-moqi while keeping file")

    wait { await frostStore.removeGrammarModel() }
    check(!frostStore.grammarModelInstalled && !frostStore.grammarModelEnabled, "remove deletes file and disables patch")

    wait { await frostStore.downloadAndEnableGrammarModel(from: sampleGram) }
    check(frostStore.grammarModelInstalled && frostStore.grammarModelEnabled, "download flow installs and enables model")
    let yaml = (try? String(contentsOf: folder.appending(component: "rime_frost.custom.yaml"), encoding: .utf8)) ?? ""
    check(RimeYAML.isValid(yaml), "rime_frost.custom.yaml stays valid YAML")

    // Category grouping & double-pinyin auxiliary code toggle
    let grouped = frostStore.schemasByCategory
    check(grouped[.fullPinyin]?.first?.id == "rime_frost"
          && grouped[.doublePinyin]?.first?.id == "rime_frost_double_pinyin_flypy"
          && grouped[.wubi]?.first?.id == "rime_frost_wubi86"
          && grouped[.bopomofo]?.first?.id == "bopomofo",
          "groups schemas into 全拼/双拼/五笔/注音 categories")
    check(!grouped.values.flatMap { $0 }.contains { $0.id == "melt_eng" },
          "hides helper dependency schema melt_eng when not explicitly enabled")

    let flypy = "rime_frost_double_pinyin_flypy"
    check(frostStore.auxCapableSchemas == ["rime_frost", flypy] && frostStore.auxCodeEnabled,
          "aux code applies to both 全拼 and enabled 双拼")
    frostStore.setAuxCodeEnabled(false)
    frostStore.saveNow(immediately: true)
    check(!frostStore.auxCodeEnabled
          && !frostStore.isAuxCodeEnabled("rime_frost")
          && !frostStore.isAuxCodeEnabled(flypy)
          && !(frostStore.string(frostStore.schema("rime_frost"), "speller/alphabet") ?? "").contains("`")
          && !(frostStore.string(frostStore.schema(flypy), "speller/alphabet") ?? "").contains("`"),
          "turning aux code off removes hooks and backtick from both 全拼 and 双拼")
    let flypyYAML = (try? String(contentsOf: folder.appending(component: "\(flypy).custom.yaml"), encoding: .utf8)) ?? ""
    check(RimeYAML.isValid(flypyYAML), "double-pinyin custom.yaml stays valid YAML")
    frostStore.setAuxCodeEnabled(true)
    frostStore.saveNow(immediately: true)
    check(frostStore.auxCodeEnabled
          && !frostStore.schema("rime_frost").isPatched("engine/filters")
          && !frostStore.schema(flypy).isPatched("engine/filters"),
          "turning aux code back on restores base schemas cleanly")

    // Multi-auxiliary-code switching
    check(frostStore.auxCodeScheme == .moqi, "defaults to 墨奇辅助码")
    frostStore.setSwitchDefault("chaifen", 1)
    frostStore.setAuxCodeScheme(.zrm)
    frostStore.saveNow(immediately: true)
    check(frostStore.auxCodeScheme == .zrm
          && frostStore.auxCodeEnabled
          && frostStore.string(frostStore.schema("rime_frost"), "frost_aux_filter/aux_code_file") == "ZRM-wanxiang.txt"
          && frostStore.string(frostStore.schema(flypy), "frost_aux_filter/aux_code_file") == "ZRM-wanxiang.txt"
          && !frostStore.strings(frostStore.schema("rime_frost"), "engine/translators").contains(SettingsStore.auxTranslator)
          && !frostStore.strings(frostStore.schema(flypy), "engine/translators").contains(SettingsStore.auxTranslator)
          && frostStore.switchDefault("chaifen") == 0,
          "switching to 自然码 sets aux_code_file, disables Moqi frost_aux table, and turns off Moqi chaifen")

    frostStore.setAuxCodeEnabled(false)
    frostStore.saveNow(immediately: true)
    check(!frostStore.auxCodeEnabled && frostStore.auxCodeScheme == .zrm,
          "turning aux off preserves selected auxiliary code scheme")
    frostStore.setAuxCodeEnabled(true)
    frostStore.saveNow(immediately: true)
    check(frostStore.auxCodeEnabled
          && frostStore.auxCodeScheme == .zrm
          && !frostStore.strings(frostStore.schema("rime_frost"), "engine/translators").contains(SettingsStore.auxTranslator),
          "turning aux back on restores selected non-Moqi scheme cleanly")

    frostStore.setAuxCodeScheme(.wubi86)
    frostStore.saveNow(immediately: true)
    check(frostStore.auxCodeScheme == .wubi86
          && frostStore.string(frostStore.schema("rime_frost"), "frost_aux_filter/aux_code_file") == "wubi86-code.txt",
          "switches cleanly to 五笔 86 辅助码")

    frostStore.setAuxCodeScheme(.moqi)
    frostStore.saveNow(immediately: true)
    check(frostStore.auxCodeScheme == .moqi
          && !frostStore.schema("rime_frost").isPatched("frost_aux_filter/aux_code_file")
          && !frostStore.schema("rime_frost").isPatched("engine/translators")
          && !frostStore.schema(flypy).isPatched("frost_aux_filter/aux_code_file")
          && !frostStore.schema(flypy).isPatched("engine/translators"),
          "switching back to 墨奇 removes aux_code_file and translator overrides")
    let finalFrostYAML = (try? String(contentsOf: folder.appending(component: "rime_frost.custom.yaml"), encoding: .utf8)) ?? ""
    check(RimeYAML.isValid(finalFrostYAML), "rime_frost.custom.yaml stays valid YAML after aux scheme switches")

    // A migrated configuration may activate legacy Ice while Frost remains available.
    try! baseSchema.replacingOccurrences(of: "schema_id: rime_frost", with: "schema_id: rime_ice")
      .write(to: folder.appending(component: "rime_ice.schema.yaml"), atomically: true, encoding: .utf8)
    try! "patch:\n  schema_list:\n    - schema: rime_ice\n"
      .write(to: folder.appending(component: "default.custom.yaml"), atomically: true, encoding: .utf8)
    frostStore.reloadAfterMigration()
    check(frostStore.iceSchemas == ["rime_ice"], "migration keeps the enabled legacy schema")
    frostStore.setSwitchDefault("chinese_english", 1)
    frostStore.saveNow(immediately: true)
    let unchanged = try! String(contentsOf: folder.appending(component: "rime_frost.custom.yaml"), encoding: .utf8)
    check(unchanged == finalFrostYAML, "editing the migrated schema leaves Frost settings alone")
  }
}

// MARK: - The fallback save

print("== the fallback save")
MainActor.assumeIsolated {
  let store = SettingsStore()
  store.deploysAfterSaving = false
  // A change that does not get written out on its own: the app is suspended, or the wait for
  // Squirrel's answer never ends. The fallback writes it out anyway, so the toolbar cannot say
  // 「保存中…」 forever.
  SettingsStore.fallbackDelay = 0.2
  let url = RimePaths.userDir.appending(component: "squirrel.custom.yaml")
  let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  store.set(store.squirrel, "style/glass_style", .scalar("regular"))
  check(store.hasUnsavedChanges, "the change is not on disk yet")
  let deadline = Date().addingTimeInterval(3)
  while store.hasUnsavedChanges && Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
  }
  check(!store.hasUnsavedChanges, "the fallback wrote it out")
  let after = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  check(after != before && after.contains("glass_style"), "and the file really changed", String(after.suffix(40)))
  SettingsStore.fallbackDelay = 10
}

// MARK: - The deploy status

print("== deploy status")
MainActor.assumeIsolated {
  let deployer = Deployer()
  check(deployer.state == .idle && !deployer.isSlow, "nothing deployed yet")
  // The slow marker is what the toolbar shows after a while, so the user gets 「重新部署」
  // instead of waiting for the 45 s timeout. The test only starts the timer: asking the real
  // Squirrel to deploy would really deploy the user's configuration.
  Deployer.slowThreshold = 0.2
  deployer.startSlowTimer()
  check(!deployer.isSlow, "not slow yet")
  let deadline = Date().addingTimeInterval(3)
  while !deployer.isSlow && Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
  }
  check(deployer.isSlow, "taking longer than usual: the toolbar says so")
  Deployer.slowThreshold = 8
}

print("")
print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)
