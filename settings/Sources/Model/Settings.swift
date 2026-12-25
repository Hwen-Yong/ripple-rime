//
//  Settings.swift
//  Ripple 设置
//
//  The settings of each page, on top of the raw config values.
//

import AppKit

// MARK: - Appearance

enum PanelLook: String, CaseIterable, Identifiable {
  /// Native colors over the system's Liquid Glass material.
  case liquidGlass
  /// Native colors, opaque.
  case native
  /// One of Squirrel's preset color schemes.
  case preset

  var id: String { rawValue }
  var title: String {
    switch self {
    case .liquidGlass: "液态玻璃"
    case .native: "系统配色（不透明）"
    case .preset: "预设配色"
    }
  }
}

struct Choice: Hashable, Identifiable {
  let value: String
  let title: String
  var id: String { value }
}

extension SettingsStore {
  /// nil: back to Squirrel's default.
  static let recommendedLook: [(String, YAMLNode?)] = [
    ("style/candidate_list_layout", .scalar("linear")),
    ("style/text_orientation", .scalar("horizontal")),
    ("style/scroll_mode/enable", .bool(true)),
    ("style/scroll_mode/max_rows", .int(5)),
    ("style/scroll_mode/tab_paging", .bool(true)),
    ("style/scroll_mode/column_width", .int(66)),
    ("style/color_scheme", .scalar("native")),
    ("style/color_scheme_dark", nil),
    ("style/translucency", .bool(true)),
    ("style/glass_style", .scalar("regular")),
    ("style/corner_radius", .int(18)),
    ("style/hilited_corner_radius", .int(0)),
    ("style/border_width", .number(9.5)),
    ("style/border_height", .number(4.8)),
    ("style/candidate_spacing", .int(13)),
    ("style/line_spacing", .number(9.6)),
    ("style/font_face", .scalar("PingFang SC")),
    ("style/hilited_font_face", .scalar("PingFangSC-Medium")),
    ("style/font_point", .int(16)),
    ("style/label_font_point", .int(16)),
    ("style/comment_font_point", .int(13)),
    ("style/candidate_format", .scalar("[label][candidate] [comment]")),
    ("style/base_offset", .number(-1.5)),
    ("style/motion", .bool(true)),
  ]

  /// The Ripple look: Liquid Glass after WeType, scroll mode.
  func applyRecommendedLook() {
    for (path, value) in Self.recommendedLook {
      squirrel.set(path, value)
    }
    changed()
  }

  var look: PanelLook {
    if (string(squirrel, "style/color_scheme") ?? "native") != "native" {
      return .preset
    }
    return bool(squirrel, "style/translucency") == true ? .liquidGlass : .native
  }

  func setLook(_ look: PanelLook) {
    switch look {
    case .liquidGlass, .native:
      squirrel.set("style/color_scheme", .scalar("native"))
      squirrel.set("style/color_scheme_dark", nil)
      squirrel.set("style/translucency", .bool(look == .liquidGlass))
    case .preset:
      if self.look != .preset {
        squirrel.set("style/color_scheme", .scalar(colorSchemes.first { $0.value != "native" }?.value ?? "aqua"))
        squirrel.set("style/translucency", .bool(false))
      }
    }
    changed()
  }

  /// Squirrel's preset color schemes, by name.
  var colorSchemes: [Choice] {
    (value(squirrel, "preset_color_schemes")?.mapValue ?? []).map {
      Choice(value: $0.key, title: $0.value["name"]?.scalar ?? $0.key)
    }
  }

  /// Font families: the system font first, then the installed ones by their localized names.
  static let fontFamilies: [Choice] = {
    let manager = NSFontManager.shared
    let families = manager.availableFontFamilies.filter { !$0.hasPrefix(".") }.map { family in
      Choice(value: family, title: manager.localizedName(forFamily: family, face: nil))
    }
    return [Choice(value: "system", title: "系统字体（SF + 苹方）")] + families.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }()

  /// Weights for the highlighted candidate, as font names of a family.
  static let highlightWeights: [Choice] = [
    Choice(value: "", title: "与候选相同"),
    Choice(value: "medium", title: "中等"),
    Choice(value: "semibold", title: "中粗"),
    Choice(value: "bold", title: "粗体"),
  ]

  /// The family of the first font in font_face.
  var fontFamily: String {
    let face = (string(squirrel, "style/font_face") ?? "Avenir").split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "Avenir"
    if face.hasPrefix("system") {
      return "system"
    }
    return NSFont(name: face, size: 12)?.familyName ?? face
  }

  func setFontFamily(_ family: String) {
    let weight = highlightWeight
    squirrel.set("style/font_face", .scalar(family))
    squirrel.set("style/hilited_font_face", Self.fontName(family: family, weight: weight).map { .scalar($0) })
    changed()
  }

  var highlightWeight: String {
    guard let face = string(squirrel, "style/hilited_font_face") else { return "" }
    if face.hasPrefix("system-") {
      return String(face.dropFirst("system-".count))
    }
    guard let font = NSFont(name: face, size: 12) else { return "" }
    let weight = NSFontManager.shared.weight(of: font)
    return weight >= 9 ? "bold" : weight >= 7 ? "semibold" : weight >= 6 ? "medium" : ""
  }

  func setHighlightWeight(_ weight: String) {
    squirrel.set("style/hilited_font_face", Self.fontName(family: fontFamily, weight: weight).map { .scalar($0) })
    changed()
  }

  /// A family member of a weight, by its font name: PingFangSC-Medium, system-medium.
  static func fontName(family: String, weight: String) -> String? {
    guard !weight.isEmpty else { return nil }
    if family == "system" {
      return "system-\(weight)"
    }
    let wanted: ClosedRange<Int> = switch weight {
    case "medium": 6...6
    case "semibold": 7...8
    default: 9...10
    }
    let members = NSFontManager.shared.availableMembers(ofFontFamily: family) ?? []
    let upright = members.filter { ($0[3] as? UInt).map { $0 & NSFontTraitMask.italicFontMask.rawValue == 0 } ?? true }
    let match = upright.first { wanted.contains(($0[2] as? Int) ?? 5) } ?? upright.min { abs((($0[2] as? Int) ?? 5) - wanted.lowerBound) < abs((($1[2] as? Int) ?? 5) - wanted.lowerBound) }
    return match?[0] as? String
  }

  static let candidateFormats: [Choice] = [
    Choice(value: "[label][candidate] [comment]", title: "1你好"),
    Choice(value: "[label] [candidate] [comment]", title: "1 你好"),
    Choice(value: "[label]. [candidate] [comment]", title: "1. 你好"),
    Choice(value: "[candidate] [comment]", title: "你好（不显示序号）"),
  ]
}

// MARK: - Input

/// What a modifier key does on its own: switch between Chinese and English, and what to do with
/// what is being typed.
enum SwitchKey: String, CaseIterable, Identifiable {
  case leftShift = "Shift_L", rightShift = "Shift_R", leftControl = "Control_L", rightControl = "Control_R", capsLock = "Caps_Lock"
  var id: String { rawValue }
  var title: String {
    switch self {
    case .leftShift: "左 Shift"
    case .rightShift: "右 Shift"
    case .leftControl: "左 Control"
    case .rightControl: "右 Control"
    case .capsLock: "Caps Lock"
    }
  }
  var actions: [Choice] {
    let all = [
      Choice(value: "commit_code", title: "切换中英，已输入的编码上屏"),
      Choice(value: "commit_text", title: "切换中英，已拼出的字词上屏"),
      Choice(value: "clear", title: "切换中英，清空已输入的编码"),
      Choice(value: "inline_ascii", title: "临时英文，回车上屏后回到中文"),
      Choice(value: "noop", title: "不切换"),
    ]
    return self == .capsLock ? all.filter { ["commit_code", "commit_text", "clear", "noop"].contains($0.value) } : all
  }
}

enum PagingKeys: String, CaseIterable, Identifiable {
  case minusEqual, commaPeriod, brackets
  var id: String { rawValue }
  var keys: (up: String, down: String) {
    switch self {
    case .minusEqual: ("minus", "equal")
    case .commaPeriod: ("comma", "period")
    case .brackets: ("bracketleft", "bracketright")
    }
  }
  var title: String {
    switch self {
    case .minusEqual: "- 和 ="
    case .commaPeriod: ", 和 ."
    case .brackets: "[ 和 ]"
    }
  }
}

extension SettingsStore {
  var enabledSchemas: [String] {
    value(defaults, "schema_list")?.listValue?.compactMap { $0["schema"]?.scalar } ?? []
  }

  func setEnabledSchemas(_ ids: [String]) {
    let previousAux = Set(auxCapableSchemas)
    let currentEnabled = auxCodeEnabled
    let currentScheme = auxCodeScheme
    set(defaults, "schema_list", .list(ids.map { .map([YAMLEntry(key: "schema", value: .scalar($0))]) }))
    if !currentEnabled || currentScheme != .moqi {
      let added = auxCapableSchemas.filter { !previousAux.contains($0) }
      if !added.isEmpty {
        for schemaID in added {
          applyAuxCodePatch(enabled: currentEnabled, scheme: currentScheme, for: schemaID)
        }
        changed()
      }
    }
  }

  func switchKey(_ key: SwitchKey) -> String {
    string(defaults, "ascii_composer/switch_key/\(key.rawValue)") ?? "noop"
  }

  func setSwitchKey(_ key: SwitchKey, _ action: String) {
    set(defaults, "ascii_composer/switch_key/\(key.rawValue)", .scalar(action))
  }

  private var bindings: [YAMLNode] {
    value(defaults, "key_binder/bindings")?.listValue ?? []
  }

  func isPaging(_ paging: PagingKeys) -> Bool {
    func has(_ accept: String, _ send: String) -> Bool {
      bindings.contains { $0["accept"]?.scalar == accept && $0["send"]?.scalar == send }
    }
    return has(paging.keys.up, "Page_Up") && has(paging.keys.down, "Page_Down")
  }

  func setPaging(_ paging: PagingKeys, _ enabled: Bool) {
    let keys = [paging.keys.up, paging.keys.down]
    var list = bindings.filter { binding in
      !(keys.contains(binding["accept"]?.scalar ?? "") && ["Page_Up", "Page_Down"].contains(binding["send"]?.scalar ?? ""))
    }
    if enabled {
      for (accept, send) in [(paging.keys.up, "Page_Up"), (paging.keys.down, "Page_Down")] {
        list.append(.map([YAMLEntry(key: "accept", value: .scalar(accept)), YAMLEntry(key: "send", value: .scalar(send)),
                          YAMLEntry(key: "when", value: .scalar("has_menu"))]))
      }
    }
    setUnordered(defaults, "key_binder/bindings", list)
  }

  /// The keys of 以词定字 (rime-ice's select_character.lua), as a pair, or none.
  var selectCharacterKeys: PagingKeys? {
    let first = string(defaults, "key_binder/select_first_character") ?? ""
    return PagingKeys.allCases.first { $0.keys.up == first }
  }

  func setSelectCharacterKeys(_ keys: PagingKeys?) {
    set(defaults, "key_binder/select_first_character", .scalar(keys?.keys.up ?? ""))
    set(defaults, "key_binder/select_last_character", .scalar(keys?.keys.down ?? ""))
  }

  static let switcherHotkeys: [Choice] = [
    Choice(value: "F4", title: "F4"),
    Choice(value: "Control+grave", title: "Control-`"),
    Choice(value: "Control+Shift+grave", title: "Control-Shift-`"),
    Choice(value: "Alt+grave", title: "Option-`"),
  ]

  var hotkeys: [String] { strings(defaults, "switcher/hotkeys") }

  func setHotkey(_ key: String, _ enabled: Bool) {
    var keys = hotkeys.filter { $0 != key }
    if enabled {
      keys.append(key)
    }
    setUnordered(defaults, "switcher/hotkeys", keys.map { .scalar($0) })
  }
}

// MARK: - 标点

extension SettingsStore {
  /// Rime's merge path: `punctuator/half_shape/+` adds to the map rime-ice defines, leaving its
  /// other punctuation alone (naming the `/` key directly needs quoting Rime does not read).
  static let halfShapeMerge = "punctuator/half_shape/+"

  /// 中文标点下 / 打成「、」，像微信输入法那样。
  ///
  /// librime reads a config *path* segment by segment (`/` separates them), so it cannot read a
  /// map entry keyed "/" back — only list it. Hence the patch's own lines are the source of truth
  /// here, both ways: `punctuator/half_shape/+` with a `'/': '、'` member.
  var slashIsIdea: Bool {
    guard let entry = defaults.document.entry(Self.halfShapeMerge) else { return false }
    return defaults.document.lines[entry.range].contains { Self.isIdeaLine($0) }
  }

  func setSlashIsIdea(_ on: Bool) {
    do {
      if on {
        guard !slashIsIdea else { return }
        try defaults.editDocument { try $0.addMemberLine(to: Self.halfShapeMerge, "'/': '、'") }
      } else {
        // Only our line goes: the merge entry may hold the user's own additions too.
        try defaults.editDocument { try $0.removeMemberLines(of: Self.halfShapeMerge, where: Self.isIdeaLine) }
      }
    } catch {
      defaults.reportProblem(error.localizedDescription)
    }
    changed()
  }

  /// A line of the merge entry that maps "/" to 、 ("'/': '、'", "/: '、'", "\"/\": '、'").
  nonisolated static func isIdeaLine(_ line: String) -> Bool {
    let text = line.trimmingCharacters(in: .whitespaces)
    let keyed = text.hasPrefix("/") || text.hasPrefix("'/\'") || text.hasPrefix("\"/\"")
    return keyed && text.contains("、")
  }
}

// MARK: - rime-ice

struct SchemaSwitch: Identifiable, Hashable {
  let index: Int
  let name: String
  let states: [String]
  let reset: Int?
  var id: String { name }

  var title: String {
    switch name {
    case "ascii_mode": "中文 / 英文"
    case "ascii_punct": "中文标点 / 英文标点"
    case "traditionalization": "简体 / 繁体"
    case "emoji": "Emoji 候选"
    case "full_shape": "半角 / 全角"
    case "search_single_char": "辅码查词时单字优先"
    case "chinese_english": "中英翻译"
    case "mars": "火星文"
    case "chaifen": "拆字提示"
    case "pin_cand": "候选置顶"
    default: name
    }
  }
  var options: [String] {
    switch name {
    case "ascii_mode": ["中文", "英文"]
    case "ascii_punct": ["中文标点", "英文标点"]
    case "traditionalization": ["简体", "繁体"]
    case "emoji", "search_single_char", "chinese_english", "mars", "chaifen", "pin_cand": ["关", "开"]
    case "full_shape": ["半角", "全角"]
    default: states.count == 2 ? states : ["关", "开"]
    }
  }
}

struct FuzzyRule: Identifiable, Hashable {
  let id: String
  let title: String
  let rules: [String]
}

extension SettingsStore {
  static let fuzzyRules: [FuzzyRule] = [
    FuzzyRule(id: "zh", title: "z c s ↔ zh ch sh", rules: ["derive/^([zcs])h/$1/", "derive/^([zcs])([^h])/$1h$2/"]),
    FuzzyRule(id: "nl", title: "n ↔ l", rules: ["derive/^n/l/", "derive/^l/n/"]),
    FuzzyRule(id: "fh", title: "f ↔ h", rules: ["derive/^f/h/", "derive/^h/f/"]),
    FuzzyRule(id: "rl", title: "r ↔ l", rules: ["derive/^r/l/", "derive/^l/r/"]),
    FuzzyRule(id: "gk", title: "g ↔ k", rules: ["derive/^g/k/", "derive/^k/g/"]),
    FuzzyRule(id: "an", title: "an ↔ ang", rules: ["derive/ang$/an/", "derive/an$/ang/"]),
    FuzzyRule(id: "en", title: "en ↔ eng", rules: ["derive/eng$/en/", "derive/en$/eng/"]),
    FuzzyRule(id: "in", title: "in ↔ ing", rules: ["derive/ing$/in/", "derive/in$/ing/"]),
    FuzzyRule(id: "ian", title: "ian ↔ iang", rules: ["derive/iang$/ian/", "derive/ian$/iang/"]),
    FuzzyRule(id: "uan", title: "uan ↔ uang", rules: ["derive/uang$/uan/", "derive/uan$/uang/"]),
  ]

  /// Primary pinyin schemas these settings apply to: 白霜全拼 (or legacy 雾凇全拼), and enabled 双拼 schemas.
  var iceSchemas: [String] {
    let available = Set(schemas.map(\.id))
    let primary = ["rime_frost", "rime_ice"].filter(available.contains)
    let active = enabledSchemas.filter(primary.contains)
    var ids = active.isEmpty ? Array(primary.prefix(1)) : active
    ids += enabledSchemas.filter {
      ($0.hasPrefix("rime_frost_double_pinyin") || $0.hasPrefix("double_pinyin")) && available.contains($0)
    }
    return ids
  }

  var mainIceSchema: String? { iceSchemas.first }

  func switches(of schemaID: String) -> [SchemaSwitch] {
    let items = value(schema(schemaID), "switches")?.listValue ?? []
    return items.enumerated().compactMap { index, item in
      guard let name = item["name"]?.scalar else { return nil }
      return SchemaSwitch(index: index, name: name, states: item["states"]?.listValue?.compactMap(\.scalar) ?? [], reset: item["reset"]?.intValue)
    }
  }

  /// The state each new input field starts with.
  func switchDefault(_ name: String) -> Int {
    guard let schemaID = mainIceSchema else { return 0 }
    return switches(of: schemaID).first { $0.name == name }?.reset ?? 0
  }

  func setSwitchDefault(_ name: String, _ state: Int) {
    for schemaID in iceSchemas {
      let file = schema(schemaID)
      let items = (file.baseValue("switches")?.listValue ?? []).enumerated()
      guard let (index, base) = items.first(where: { $0.element["name"]?.scalar == name }) else { continue }
      // No reset and off keeps the schema's own behavior (the switcher remembers it).
      let keepsBase = base["reset"] == nil && state == 0
      file.set("switches/@\(index)/reset", keepsBase ? nil : .int(state))
    }
    changed()
  }

  func isFuzzy(_ rule: FuzzyRule) -> Bool {
    guard let schemaID = mainIceSchema else { return false }
    let algebra = strings(schema(schemaID), "speller/algebra")
    return rule.rules.allSatisfy(algebra.contains)
  }

  func setFuzzy(_ rule: FuzzyRule, _ enabled: Bool) {
    let wanted = Self.fuzzyRules.filter { $0 == rule ? enabled : isFuzzy($0) }
    let known = Set(Self.fuzzyRules.flatMap(\.rules))
    for schemaID in iceSchemas {
      let file = schema(schemaID)
      let algebra = file.value("speller/algebra")?.listValue?.compactMap(\.scalar) ?? []
      // Spelling rules apply in order: fuzzy ones first, on the full pinyin.
      let rules = wanted.flatMap(\.rules) + algebra.filter { !known.contains($0) }
      file.set("speller/algebra", .strings(rules))
    }
    changed()
  }

  // MARK: - Octagram grammar model

  nonisolated static let grammarModelID = "wanxiang-lts-zh-hans"
  nonisolated static let grammarModelFilename = "wanxiang-lts-zh-hans.gram"
  nonisolated static let grammarModelURL = URL(string: "https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/wanxiang-lts-zh-hans.gram")!
  static let grammarPatchEntries: [(String, YAMLNode)] = [
    ("grammar/language", .scalar(grammarModelID)),
    ("grammar/collocation_max_length", .int(5)),
    ("grammar/collocation_min_length", .int(2)),
    ("translator/contextual_suggestions", .bool(true)),
    ("translator/max_homophones", .int(7)),
    ("translator/max_homographs", .int(7)),
  ]

  var grammarModelFileURL: URL {
    RimePaths.userDir.appending(component: Self.grammarModelFilename)
  }

  var grammarModelInstalled: Bool {
    grammarModelSize != nil
  }

  var grammarModelSize: Int64? {
    let rev = revision
    let path = grammarModelFileURL.path
    if let cached = grammarModelCache, cached.revision == rev, cached.path == path {
      return cached.size
    }
    let size: Int64?
    if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
       let bytes = attrs[.size] as? Int64, bytes > 0 {
      size = bytes
    } else {
      size = nil
    }
    grammarModelCache = (rev, path, size)
    return size
  }

  var grammarModelEnabled: Bool {
    guard let schemaID = mainIceSchema else { return false }
    return string(schema(schemaID), "grammar/language") == Self.grammarModelID
  }

  var grammarModelMissingFile: Bool {
    grammarModelEnabled && !grammarModelInstalled
  }

  func setGrammarModelEnabled(_ enabled: Bool) {
    for schemaID in iceSchemas {
      let file = schema(schemaID)
      for (path, value) in Self.grammarPatchEntries {
        file.set(path, enabled ? value : nil)
      }
    }
    changed()
  }

  // MARK: - Schema categories & double-pinyin auxiliary code

  static let auxProcessor = "lua_processor@*aux_lookup_filter*char_processor"
  static let auxTranslator = "table_translator@frost_aux"
  static let auxFilter = "lua_filter@*aux_lookup_filter"

  /// Helper schemas mounted as dependencies rather than standalone input methods.
  nonisolated static let helperSchemaIDs: Set<String> = [
    "melt_eng", "melt_eng_t9", "radical_pinyin", "rime_frost_aux"
  ]

  /// Whether `schemaID` defines rime-frost's toggleable backtick auxiliary code.
  func supportsAuxCodeToggle(_ schemaID: String) -> Bool {
    let file = schema(schemaID)
    let filters = file.baseValue("engine/filters")?.listValue?.compactMap(\.scalar) ?? []
    let translators = file.baseValue("engine/translators")?.listValue?.compactMap(\.scalar) ?? []
    return filters.contains(Self.auxFilter) || translators.contains(Self.auxTranslator)
  }

  /// Whether auxiliary code is active on `schemaID` (true for schemas with built-in 4-code aux).
  func isAuxCodeEnabled(_ schemaID: String) -> Bool {
    if schemaID == "rime_frost_moqi_single_xh" { return true }
    let filters = strings(schema(schemaID), "engine/filters")
    let translators = strings(schema(schemaID), "engine/translators")
    return filters.contains(Self.auxFilter) || translators.contains(Self.auxTranslator)
  }

  /// Pinyin schemas that support toggling rime-frost's backtick auxiliary code (全拼 + enabled 双拼).
  var auxCapableSchemas: [String] {
    iceSchemas.filter { supportsAuxCodeToggle($0) }
  }

  /// Whether auxiliary code filtering is enabled across the primary pinyin schemas.
  var auxCodeEnabled: Bool {
    guard let first = auxCapableSchemas.first else { return false }
    return isAuxCodeEnabled(first)
  }

  /// Active auxiliary code scheme across the primary pinyin schemas (defaults to 墨奇辅助码).
  var auxCodeScheme: AuxCodeScheme {
    guard let first = auxCapableSchemas.first else { return .moqi }
    return AuxCodeScheme.from(filename: string(schema(first), "frost_aux_filter/aux_code_file"))
  }

  /// Switches the auxiliary code table across 全拼 and all enabled 双拼 schemas together.
  func setAuxCodeScheme(_ scheme: AuxCodeScheme) {
    let enabled = auxCodeEnabled
    for schemaID in auxCapableSchemas {
      applyAuxCodePatch(enabled: enabled, scheme: scheme, for: schemaID)
    }
    if !scheme.supportsChaifenHint && switchDefault("chaifen") == 1 {
      setSwitchDefault("chaifen", 0)
    }
    changed()
  }

  /// Toggles backtick auxiliary code across 全拼 and all enabled 双拼 schemas together.
  func setAuxCodeEnabled(_ enabled: Bool) {
    let scheme = auxCodeScheme
    for schemaID in auxCapableSchemas {
      applyAuxCodePatch(enabled: enabled, scheme: scheme, for: schemaID)
    }
    changed()
  }

  func setAuxCodeEnabled(_ enabled: Bool, for schemaID: String) {
    guard supportsAuxCodeToggle(schemaID) else { return }
    applyAuxCodePatch(enabled: enabled, scheme: auxCodeScheme, for: schemaID)
    changed()
  }

  private func applyAuxCodePatch(enabled: Bool, scheme: AuxCodeScheme, for schemaID: String) {
    let file = schema(schemaID)
    file.set("frost_aux_filter/aux_code_file", scheme == .moqi ? nil : .scalar(scheme.filename))
    if enabled {
      file.set("engine/processors", nil)
      file.set("engine/filters", nil)
      file.set("speller/alphabet", nil)
      if scheme == .moqi {
        file.set("engine/translators", nil)
      } else {
        let translators = (file.baseValue("engine/translators")?.listValue?.compactMap(\.scalar) ?? [])
          .filter { $0 != Self.auxTranslator }
        if !translators.isEmpty { file.set("engine/translators", .strings(translators)) }
      }
    } else {
      let processors = (file.baseValue("engine/processors")?.listValue?.compactMap(\.scalar) ?? [])
        .filter { $0 != Self.auxProcessor }
      let translators = (file.baseValue("engine/translators")?.listValue?.compactMap(\.scalar) ?? [])
        .filter { $0 != Self.auxTranslator }
      let filters = (file.baseValue("engine/filters")?.listValue?.compactMap(\.scalar) ?? [])
        .filter { $0 != Self.auxFilter }
      if !processors.isEmpty { file.set("engine/processors", .strings(processors)) }
      if !translators.isEmpty { file.set("engine/translators", .strings(translators)) }
      if !filters.isEmpty { file.set("engine/filters", .strings(filters)) }
      if let baseAlphabet = file.baseValue("speller/alphabet")?.scalar {
        file.set("speller/alphabet", .scalar(baseAlphabet.replacingOccurrences(of: "`", with: "")))
      }
    }
  }

  /// Grouped standalone schemas in each category, sorted with the recommended default first.
  var schemasByCategory: [SchemaCategory: [SchemaInfo]] {
    let rev = revision
    if let cached = schemasByCategoryCache, cached.revision == rev {
      return cached.map
    }
    let enabledSet = Set(enabledSchemas)
    var byID = Dictionary(schemas.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    for id in enabledSchemas where byID[id] == nil {
      let name = id == "rime_frost" ? "白霜拼音" : (id == "rime_ice" ? "雾凇拼音" : id)
      byID[id] = SchemaInfo(id: id, name: name, dependencies: [], bundled: false, missing: true)
    }
    var grouped = [SchemaCategory: [SchemaInfo]]()
    for schema in byID.values {
      if Self.helperSchemaIDs.contains(schema.id) && !enabledSet.contains(schema.id) {
        continue
      }
      let cat = SchemaCategory.of(schema.id)
      grouped[cat, default: []].append(schema)
    }
    for cat in grouped.keys {
      grouped[cat]?.sort { a, b in
        let pa = SchemaCategory.priority(of: a.id)
        let pb = SchemaCategory.priority(of: b.id)
        if pa != pb { return pa < pb }
        return a.name.localizedStandardCompare(b.name) == .orderedAscending
      }
    }
    schemasByCategoryCache = (rev, grouped)
    return grouped
  }
}

enum AuxCodeScheme: String, CaseIterable, Identifiable, Hashable {
  case moqi
  case zrm
  case flypy
  case wubi86
  case cangjie5

  var id: String { rawValue }

  var title: String {
    switch self {
    case .moqi: "墨奇辅助码"
    case .zrm: "自然码辅助码"
    case .flypy: "小鹤形码"
    case .wubi86: "五笔 86 辅助码"
    case .cangjie5: "仓颉五代首尾码"
    }
  }

  /// Table file under `lua/aux_code/`.
  var filename: String {
    switch self {
    case .moqi: "moqi_aux_code.txt"
    case .zrm: "ZRM-wanxiang.txt"
    case .flypy: "flypy_full.txt"
    case .wubi86: "wubi86-code.txt"
    case .cangjie5: "cangjie5_quick_code.txt"
    }
  }

  /// Whether rime-frost's built-in `moqi_chaifen` opencc hints match this scheme.
  var supportsChaifenHint: Bool { self == .moqi }

  var example: String {
    switch self {
    case .moqi: "shishi`b、ni`rx"
    case .zrm: "shishi`bt、ni`re"
    case .flypy: "zhong`ll、wo`pd"
    case .wubi86: "shi`yff、ni`wq"
    case .cangjie5: "shishi`jk、ni`of"
    }
  }

  nonisolated static func from(filename: String?) -> AuxCodeScheme {
    guard let filename else { return .moqi }
    return allCases.first { $0.filename == filename } ?? .moqi
  }
}

enum SchemaCategory: String, CaseIterable, Identifiable, Hashable {
  case fullPinyin, doublePinyin, wubi, bopomofo, cangjie, stroke, other
  var id: String { rawValue }

  var title: String {
    switch self {
    case .fullPinyin: "全拼"
    case .doublePinyin: "双拼"
    case .wubi: "五笔"
    case .bopomofo: "注音"
    case .cangjie: "仓颉"
    case .stroke: "笔画"
    case .other: "其他"
    }
  }

  nonisolated static func of(_ schemaID: String) -> SchemaCategory {
    if schemaID.hasPrefix("rime_frost_double_pinyin") || schemaID.hasPrefix("double_pinyin") || schemaID == "rime_frost_moqi_single_xh" {
      return .doublePinyin
    }
    if schemaID == "rime_frost" || schemaID == "rime_ice" || schemaID == "rime_frost_14key" || schemaID == "rime_frost_t9"
        || schemaID.hasPrefix("luna_") || schemaID.hasPrefix("terra_") {
      return .fullPinyin
    }
    if schemaID.contains("wubi") {
      return .wubi
    }
    if schemaID.hasPrefix("bopomofo") || schemaID == "detenele" {
      return .bopomofo
    }
    if schemaID.hasPrefix("cangjie") || schemaID.hasPrefix("quick") {
      return .cangjie
    }
    if schemaID == "stroke" || schemaID.contains("stroke") {
      return .stroke
    }
    return .other
  }

  nonisolated static func priority(of schemaID: String) -> Int {
    let order = [
      // 全拼
      "rime_frost", "rime_ice", "luna_pinyin_simp", "luna_pinyin", "luna_pinyin_fluency", "luna_pinyin_tw",
      "luna_quanpin", "terra_pinyin", "terra_pinyin_12345", "rime_frost_14key", "rime_frost_t9",
      // 双拼
      "rime_frost_double_pinyin_flypy", "rime_frost_double_pinyin", "rime_frost_double_pinyin_mspy",
      "rime_frost_double_pinyin_sogou", "rime_frost_double_pinyin_abc", "rime_frost_double_pinyin_ziguang",
      "rime_frost_moqi_single_xh",
      // 五笔 / 注音 / 仓颉 / 笔画
      "rime_frost_wubi86",
      "bopomofo", "bopomofo_express", "bopomofo_tw", "detenele",
      "cangjie5", "cangjie5_express", "quick5",
      "stroke", "rime_frost_stroke_t9",
    ]
    return order.firstIndex(of: schemaID) ?? 100
  }
}

// MARK: - Apps

struct AppEntry: Identifiable, Hashable {
  let id: String
  let options: [String: Bool]

  private struct Meta {
    let url: URL?
    let name: String
    let icon: NSImage
  }

  @MainActor private static var cache: [String: Meta] = [:]

  @MainActor private var meta: Meta {
    if let cached = Self.cache[id] { return cached }
    let resolvedURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    let resolvedName = resolvedURL.map {
      FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "")
    } ?? id
    let resolvedIcon = resolvedURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
      ?? NSWorkspace.shared.icon(for: .application)
    let entry = Meta(url: resolvedURL, name: resolvedName, icon: resolvedIcon)
    Self.cache[id] = entry
    return entry
  }

  @MainActor var url: URL? { meta.url }
  @MainActor var name: String { meta.name }
  @MainActor var icon: NSImage { meta.icon }
}

extension SettingsStore {
  static let appOptions: [Choice] = [
    Choice(value: "ascii_mode", title: "默认英文"),
    Choice(value: "no_inline", title: "不内嵌编码"),
    Choice(value: "vim_mode", title: "Vim 模式"),
  ]

  var apps: [AppEntry] {
    let rev = revision
    if let cached = appsCache, cached.revision == rev {
      return cached.list
    }
    let result = (value(squirrel, "app_options")?.mapValue ?? []).compactMap { entry -> AppEntry? in
      var options = [String: Bool]()
      for option in entry.value.mapValue ?? [] {
        options[option.key] = option.value.boolValue
      }
      guard !options.isEmpty else { return nil }
      let app = AppEntry(id: entry.key, options: options)
      return isAppListed(entry.key, installed: app.url != nil) ? app : nil
    }.sorted {
      // Installed apps first: a few are not (the ones the user added without them being there).
      ($0.url == nil ? 1 : 0, $0.name.lowercased()) < ($1.url == nil ? 1 : 0, $1.name.lowercased())
    }
    appsCache = (rev, result)
    return result
  }

  /// Whether an app with a preset belongs on the page: installed here, or the user set something
  /// for it (added it, or changed one of its options). Squirrel ships presets for many apps most
  /// people do not have — editors, terminals, IM clients — so that they take effect the moment one
  /// of those apps is installed; until then they stay in squirrel.yaml without cluttering this list.
  func isAppListed(_ id: String, installed: Bool) -> Bool {
    installed || squirrel.document.values().contains { $0.key == "app_options/\(id)" || $0.key.hasPrefix("app_options/\(id)/") }
  }

  func setAppOption(_ app: String, _ option: String, _ enabled: Bool) {
    let path = "app_options/\(app)/\(option)"
    if !enabled && squirrel.baseValue(path) == nil {
      squirrel.set(path, nil)
      // With every option off, keep the app listed.
      if (squirrel.value("app_options/\(app)")?.mapValue ?? []).isEmpty {
        squirrel.set(path, .bool(false))
      }
    } else {
      squirrel.set(path, .bool(enabled))
    }
    changed()
  }

  func addApp(_ bundleID: String) {
    guard !apps.contains(where: { $0.id == bundleID }) else { return }
    squirrel.set("app_options/\(bundleID)/ascii_mode", .bool(true))
    changed()
  }

  func removeApp(_ bundleID: String) {
    squirrel.removeAll(under: "app_options/\(bundleID)")
    if squirrel.baseValue("app_options/\(bundleID)") != nil {
      squirrel.set("app_options/\(bundleID)", .map([]))
    }
    changed()
  }
}
