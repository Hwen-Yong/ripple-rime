"""Generate both dev targets without editing the pinned Squirrel checkout."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import struct
import sys
import tempfile
import zipfile

tools = Path(__file__).resolve().parent
repo = tools.parents[1]
os.chdir(repo)
release = sys.argv[1:] == ["--release"]
if sys.argv[1:] and not release:
    sys.exit("Usage: build.py [--release]")
if release:
    import distribution
root = repo / ("build/release" if release else "build/ripple")
sq = repo / "squirrel"
settings = repo / "settings/Sources"
ime = "com.hwen.inputmethod.Ripple"
ui = "com.hwen.Ripple.Settings"
clt = "CommandLineTools" in os.environ.get("DEVELOPER_DIR", "")
os.umask(0o077)


def run(*args):
    subprocess.run(args, check=True)


def section(text, start, end, value=""):
    # Fail the build on upstream changes instead of silently losing isolation.
    a = text.index(start)
    b = text.index(end, a + len(start))
    return text[:a] + value + text[b:]


def generate(path, dest):
    s = path.read_text()
    name = path.name
    if name == "InputSource.swift":
        s = section(s, "  enum InputMode", "  static func currentInputSourceID")
        s = s[:s.index("  func disable(")] + "}\n"
    elif name == "SquirrelApplicationDelegate.swift":
        if release:
            s = s.replace("import Sparkle", "").replace(", SPUStandardUserDriverDelegate", "")
            s = section(s, "  func openSettings() {", "  static let settingsAppIdentifier", """
  func openSettings() {
    let url = URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Applications/Ripple 设置.app")
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
  }
""")
            s = section(s, "  let updateController =", "  func userNotificationCenter(")
        anchor = r"    squirrelTraits.setCString(SquirrelApp.userDir.path(), to: \.user_data_dir)"
        if s.count(anchor) != 1:
            raise ValueError("Unexpected librime setup")
        s = s.replace(anchor, anchor + "\n" + r"    squirrelTraits.setCString(SquirrelApp.stagingDir.path, to: \.staging_dir)")
        s = section(s, "  func syncUserData()", "  func openLogFolder", "  func syncUserData() {}\n")
        s = section(s, "  func checkForUpdates()", "  func openWiki", "  func checkForUpdates() {}\n")
        s = section(s, "  static func showMessage(", "  func setupRime()", "  static func showMessage(msgText: String?) {}\n")
        s = section(s, "  func problematicLaunchDetected()", "  func addObservers()")
        s = s.replace("updateController.updater.checkForUpdates()", "return completionHandler()")
        s = s.replace('setCString("Squirrel",', 'setCString("Ripple",')
    s = s.replace('setCString("鼠鬚管",', 'setCString("涟漪输入法",')
    s = s.replace('NSLocalizedString("Squirrel", comment: "")', '"Ripple"')
    s = s.replace("im.rime.inputmethod.Squirrel", ime)
    s = s.replace("rime.squirrel", "rime.ripple").replace('"SquirrelNotification"', '"com.hwen.Ripple.dev.Notification"')
    s = re.sub(r'"Squirrel(\w+(?:Notification|Response|DidReload))"', r'"com.hwen.Ripple.dev.\1"', s)
    if clt:
        s = re.sub(r"@State\b", "@RippleState", s)
    code = "\n".join(line for line in s.splitlines() if not line.lstrip().startswith("//"))
    if re.search(r'\bTIS(?:Register|Enable|Disable|Select)InputSource\(|"Squirrel\w*(?:Notification|Response)"', code):
        raise ValueError(f"Unsafe input source or notification in {path}")
    for forbidden in ['"im.rime.', '"SquirrelReload', '"SquirrelSync', '"SquirrelDeploy',
                      '"/Library/Input Methods', 'homeDirectoryForCurrentUser', 'TISRegisterInputSource(',
                      'TISEnableInputSource(', 'TISDisableInputSource(', 'SQUIRREL_SETTINGS_', 'sync_user_data()']:
        if forbidden in code:
            raise ValueError((path, forbidden))
    out = dest / name
    out.write_text(s)
    return out


def initialize():
    if root.resolve() != root:
        raise ValueError("Development root cannot be a symlink")
    for folder in ["Logs", "Support/Backups", "Cache", "Rime"]:
        target = root / folder
        if target.resolve() != target:
            raise ValueError(target)
        if folder != "Rime":
            target.mkdir(parents=True, exist_ok=True)
    if (root / "RippleIME.app").is_symlink():
        return  # Registered data is never rewritten by a build.
    if not (root / "Rime").exists():
        with tempfile.TemporaryDirectory(dir=root) as tmp:
            data = Path(tmp) / "Rime"
            data.mkdir()
            for template in Path("rime").glob("*"):
                if template.is_file():
                    shutil.copy(template, data)
            data.rename(root / "Rime")
    for folder in ["Rime", "Support", "Cache"]:
        for p in (root / folder).rglob("*"):
            if p.is_symlink() or (p.is_file() and p.stat().st_nlink > 1):
                raise ValueError(f"Linked development data: {p}")


def adapt(stage):
    """Apply the Ripple UI to a scratch copy, never to the official checkout."""
    target = stage / "adapter"
    target.mkdir()
    shutil.copytree(sq / "sources", target / "sources")
    (target / "data").mkdir()
    shutil.copy(sq / "data/squirrel.yaml", target / "data")
    adapter = tools / "adapter"
    patches = sorted(adapter.glob("*.patch"))
    # git apply validates all hunks and fails on upstream context changes.
    run("git", "apply", "--directory", target.relative_to(repo), *patches)
    scroll = target / "sources/SquirrelScrollMode.swift"
    if scroll.exists():
        raise ValueError("Upstream now includes scroll mode. Review Ripple's adapter.")
    shutil.copy(adapter / scroll.name, scroll)
    return target


def localize_engine(resources):
    catalog = json.loads((sq / "resources/Localizable.xcstrings").read_text())["strings"]
    for language, title, simplified, traditional, settings_title, folder_title in [
        ("zh-Hans", "涟漪输入法", "简体", "繁体", "涟漪输入法设置…", "打开配置文件夹…"),
        ("zh-Hant", "漣漪輸入法", "簡體", "繁體", "漣漪輸入法設定…", "開啟設定資料夾…"),
        ("en", "Ripple", "Simplified", "Traditional", "Ripple Settings…", "Open Configuration Folder…"),
    ]:
        folder = resources / (language + ".lproj")
        folder.mkdir()
        prefix = title + (" - " if language == "en" else " · ")
        names = {"CFBundleName": title, "CFBundleDisplayName": title, ime: title,
                 ime + ".Hans": prefix + simplified, ime + ".Hant": prefix + traditional}
        strings = {}
        for key, entry in catalog.items():
            unit = entry.get("localizations", {}).get(language, {}).get("stringUnit")
            if unit:
                strings[key] = unit["value"].replace("Squirrel", "Ripple")
        strings["CFBundleName"] = names["CFBundleName"]
        strings["Squirrel"] = title
        strings["Squirrel settings..."] = settings_title
        strings["Settings..."] = folder_title
        (folder / "InfoPlist.strings").write_bytes(plistlib.dumps(names, fmt=plistlib.FMT_BINARY))
        (folder / "Localizable.strings").write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))


def build(stage, engine, adapted):
    name, identifier = ("RippleIME", ime) if engine else ("Ripple 设置", ui)
    exe = "RippleIME" if engine else "RippleSettings"
    app = stage / (name + ".app")
    contents = app / "Contents"
    frameworks = contents / "Frameworks"
    resources = contents / "Resources"
    for folder in [frameworks, resources, contents / "MacOS"]:
        folder.mkdir(parents=True)
    if engine:
        xml = (sq / "resources/Info.plist").read_text().replace("im.rime.inputmethod.Squirrel", ime)
        info = plistlib.loads(xml.encode())
        info.update(InputMethodConnectionName="Ripple_Connection", CFBundleVersion="1.1.2")
        for key in list(info):
            if key.startswith("SU"):
                del info[key]
        shared = contents / "SharedSupport"
        shutil.copytree(sq / "data/plum", shared)
        shutil.copytree(sq / "data/opencc", shared / "opencc", dirs_exist_ok=True)
        # Only distribution assets go into the signed bundle, never a live profile.
        with zipfile.ZipFile(".cache/rime-frost/rime-frost-schemas.zip") as archive:
            for entry in archive.infolist():
                path = Path(entry.filename)
                if (path.is_absolute() or ".." in path.parts or
                        any(part in ("build", "sync", "installation.yaml", "user.yaml", "custom_phrase.txt")
                            or part.endswith((".custom.yaml", ".userdb")) or part.startswith(".") for part in path.parts)):
                    continue
                archive.extract(entry, shared)
        if release:
            for entry in ["aux_lookup_filter.lua", "aux_code/wubi86-code.txt", "aux_code/cangjie5_quick_code.txt",
                          "aux_code/ZRM-wanxiang.txt", "aux_code/flypy_full.txt"]:
                target = shared / "lua" / entry
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(Path("rime/lua") / entry, target)
        else:
            shutil.copytree("rime/lua", shared / "lua", dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns(".*"))
        # Match original copies during upgrades, while retaining customized scripts.
        corrector = shared / "lua/corrector.lua"
        shutil.copyfile(corrector, resources / "OriginalCorrector.txt")
        lua = corrector.read_text()
        lookup = 'local file = io.open(rime_api.get_user_data_dir() .. corrections_file, "r")'
        if lookup in lua:
            corrector.write_text(lua.replace(lookup, lookup + """
    if not file and rime_api.get_shared_data_dir then
        file = io.open(rime_api.get_shared_data_dir() .. corrections_file, "r")
    end""", 1))
        shutil.copy(adapted / "data/squirrel.yaml", shared)
        previous = root / "RippleIME.app/Contents/Resources"
        marker = previous / "RippleIconChoice"
        if not release and marker.is_file() and marker.read_text() != "默认":
            run("codesign", "--verify", "--strict", "--deep", root / "RippleIME.app")
            shutil.copy(previous / "rime.pdf", resources)
            shutil.copy(marker, resources)
        else:
            shutil.copy(sq / "resources/rime.pdf", resources)
        # Match MenuIcon.resourceName when preserving a choice across rebuilds.
        icon = resources / "rime.pdf"
        name_hash = hashlib.sha256(icon.read_bytes()).hexdigest()[:20]
        filename = f"RippleMenu-{name_hash}.pdf"
        shutil.copy(icon, resources / filename)
        for mode in info["ComponentInputModeDict"]["tsInputModeListKey"].values():
            for key in ("tsInputModeMenuIconFileKey", "tsInputModeAlternateMenuIconFileKey", "tsInputModePaletteIconFileKey"):
                mode[key] = filename
        shutil.copytree(sq / "lib/rime-plugins", frameworks / "rime-plugins")
    else:
        shutil.copy(sq / "resources/rime.pdf", resources / "DefaultRime.pdf")
        info = plistlib.loads(Path("settings/Info.plist").read_bytes())
        (resources / "zh-Hans.lproj").mkdir()
    info.update(CFBundleIdentifier=identifier, CFBundleName=name, CFBundleDisplayName=name,
                CFBundleExecutable=exe, CFBundleIconFile="Ripple.icns", LSMinimumSystemVersion="14.0")
    if engine:
        info.update(CFBundleName="涟漪输入法", CFBundleDisplayName="涟漪输入法", CFBundleDevelopmentRegion="zh-Hans")
        localize_engine(resources)
    if release:
        info.update(distribution.metadata)
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    shutil.copy(stage / "Ripple.icns", resources)
    shutil.copy(sq / "lib/librime.1.dylib", frameworks)
    if not release:
        shutil.copytree(sq / "Frameworks/Sparkle.framework", frameworks / "Sparkle.framework", symlinks=True)
    sources = [adapted / "sources" / (stem + ".swift") for stem in (
        "BridgingFunctions", "InputSource", "MacOSKeyCodes", "ReservedProperty", "SquirrelApplicationDelegate",
        "SquirrelConfig", "SquirrelInputController", "SquirrelPanel", "SquirrelScrollMode", "SquirrelTheme", "SquirrelView")]
    sources += [tools / "Runtime.swift", tools / ("Engine.swift" if engine else "RippleApp.swift")]
    if not engine:
        sources.extend(tools / file for file in ["IconSection.swift", "MenuIcon.swift", "IconImage.swift", "Migration.swift", "MigrationView.swift"])
        for folder in ["Model", "Views", "Preview"]:
            sources.extend((settings / folder).glob("*.swift"))
    if len({p.name for p in sources}) != len(sources):
        raise ValueError("Duplicate Swift filenames")
    dest = stage / exe
    dest.mkdir()
    generated = [generate(p, dest) for p in sorted(sources)]
    if release and not engine:
        generated.extend([tools / "Registration.swift", tools / "SignedPreset.swift"])
    constants = dest / "Paths.swift"
    constants.write_text(('import Foundation\nlet rippleRoot = NSHomeDirectory() + "/Library/Application Support/Ripple"\n'
                          if release else "let rippleRoot = " + json.dumps(str(root), ensure_ascii=False) + "\n") +
                         ("import SwiftUI\ntypealias RippleState<T> = SwiftUI.State<T>\n" if clt else ""))
    print("Building", name, flush=True)
    run("swiftc", "-j4", *(["-D", "RIPPLE_SIGNED"] if release and distribution.preset_only else []), *(["-O", "-D", "RIPPLE_RELEASE", "-file-prefix-map", f"{repo}=."] if release else ["-g", "-Onone"]), "-swift-version", "5", "-parse-as-library",
        "-enable-bare-slash-regex", "-target", "arm64-apple-macos14.0",
        "-debug-prefix-map", f"{stage}={root}", "-module-name", "Squirrel" if engine else exe,
        "-import-objc-header", sq / "sources/Squirrel-Bridging-Header.h",
        "-I", sq / "librime/src", "-I", sq / "librime/include", "-L", sq / "lib", "-lrime.1",
        *([] if release else ["-F", sq / "Frameworks", "-framework", "Sparkle"]), "-framework", "InputMethodKit",
        "-framework", "Carbon", "-framework", "UserNotifications", "-Xlinker", "-rpath",
        "-Xlinker", "@executable_path/../Frameworks", *generated, constants, "-o", contents / "MacOS" / exe)
    if release:
        distribution.sign(app)
    else:
        run("codesign", "--force", "--deep", "--sign", "-", app)
    run("codesign", "--verify", "--strict", "--deep", app)
    return app


if release:
    if root.resolve() != root:
        raise ValueError("Unsafe release root")
    root.mkdir(parents=True, exist_ok=True)
    os.umask(0o022)
else:
    initialize()
with tempfile.TemporaryDirectory(dir=root) as tmp:
    stage = Path(tmp)
    adapted = adapt(stage)
    icons = stage / "Ripple.iconset"
    icons.mkdir()
    run("swift", tools / "Icon.swift", icons)
    def chunk(tag, data):
        return struct.pack(">4sI", tag, len(data) + 8) + data
    images = b"".join(chunk(tag, (icons / f"icon_{n}x{n}{suffix}.png").read_bytes())
                      for n, suffix, tag in [(16,"",b"icp4"), (32,"",b"icp5"), (32,"@2x",b"icp6"),
                                             (128,"",b"ic07"), (256,"",b"ic08"), (512,"",b"ic09"), (512,"@2x",b"ic10")])
    (stage / "Ripple.icns").write_bytes(chunk(b"icns", images))
    apps = [build(stage, target, adapted) for target in (True, False)]
    if release:
        distribution.package(stage, apps)
        sys.exit(0)
    for app in apps:
        old = root / app.name
        if old.is_symlink():
            installed = Path.home() / "Library/Input Methods/RippleIME.app"
            if old.name != installed.name or old.resolve() != installed:
                raise ValueError(f"Unexpected linked bundle: {old}")
            run(root / "register", "replace", app)
            continue
        if old.exists():
            old.rename(stage / ("previous-" + app.name))
        app.rename(old)
    for folder in ["RippleSettings", "RippleIME"]:
        dest = root / folder
        if dest.exists():
            dest.rename(stage / ("previous-" + folder))
        (stage / folder).rename(dest)
