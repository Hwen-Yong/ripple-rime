"""Generate both dev targets without editing the pinned Squirrel checkout."""
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import struct
import tempfile
import zipfile

tools = Path(__file__).resolve().parent
repo = tools.parents[1]
os.chdir(repo)
root = repo / "build/ripple"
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
    if name == "ConfigFile.swift":
        s = section(s, "enum RimePaths {", "  /// Where the files", """enum RimePaths {
  static let userDir = Ripple.user
  static let squirrelApp = Ripple.engine
  static let sharedDir = squirrelApp.appending(components: "Contents", "SharedSupport")
  static let logDir = Ripple.logs
  static let supportDir = Ripple.support
""")
    elif name == "SettingsStore.swift":
        s = section(s, "    let path = ProcessInfo", "RimePaths.supportDir", "    let path = ")
        s = section(s, '    if ProcessInfo.processInfo.environment["SQUIRREL_SETTINGS_DIAG"]', '    let url = URL(fileURLWithPath: path)')
    elif name == "RimeIceInstaller.swift":
        s = section(s, "  nonisolated(unsafe) static var cacheDir", "  @ObservationIgnored private var process",
                    '  static let cacheDir = Ripple.root.appending(component: "Cache")\n')
    elif name == "AppearancePage.swift":
        s = s.replace("        lookSection\n", "        lookSection\n        IconSection()\n", 1)
    elif name == "ContentView.swift":
        s = section(s, "struct UpdateBanner:", "struct EnglishOnlyBanner:")
        s = s.replace("  @Environment(InstallState.self) private var install", "")
        s = section(s, "        UpdateBanner()", "        if !store.problems")
        s = s.replace(".navigationTitle(state.page.title)", '.navigationTitle("Ripple · " + state.page.title)')
        s = s.replace("~/Library/Application Support/鼠须管设置/Backups", "Ripple 的 Support/Backups")
        s = s.replace("~/Library/Rime", "Ripple 的 Rime 目录").replace("鼠须管", "Ripple")
    elif name == "IcePage.swift":
        s = section(s, "        Section {\n          IceInstallRow()", "    .formStyle", "      }\n    }\n")
        s = s[:s.index("/// Installs or updates")]
    elif name == "InputSource.swift":
        s = section(s, "  enum InputMode", "  static func currentInputSourceID")
        s = s[:s.index("  func disable(")] + "}\n"
    elif name == "SquirrelApplicationDelegate.swift":
        s = section(s, "  func syncUserData()", "  func openLogFolder", "  func syncUserData() {}\n")
        s = section(s, "  func checkForUpdates()", "  func openWiki", "  func checkForUpdates() {}\n")
        s = section(s, "  static func showMessage(", "  func setupRime()", "  static func showMessage(msgText: String?) {}\n")
        s = section(s, "  func problematicLaunchDetected()", "  func addObservers()")
        s = s.replace("updateController.updater.checkForUpdates()", "return completionHandler()")
        s = s.replace('setCString("Squirrel",', 'setCString("Ripple",')
    elif name == "Deployer.swift":
        s = section(s, "  func syncUserData()", "  private func endActivity()")
    s = s.replace('setCString("鼠鬚管",', 'setCString("涟漪输入法",')
    s = s.replace('NSLocalizedString("Squirrel", comment: "")', '"Ripple"')
    s = s.replace("im.rime.inputmethod.Squirrel", ime).replace("im.rime.ohmyrime.settings", ui)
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
    if not (root / "Rime").exists():
        with tempfile.TemporaryDirectory(dir=root) as tmp:
            data = Path(tmp) / "Rime"
            with zipfile.ZipFile(".cache/rime-ice/full.zip") as archive:
                archive.extractall(data)
            (data / "squirrel.yaml").unlink(missing_ok=True)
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
        shutil.copy(adapted / "data/squirrel.yaml", shared)
        previous = root / "RippleIME.app/Contents/Resources"
        marker = previous / "RippleIconChoice"
        if marker.is_file() and marker.read_text() != "默认":
            run("codesign", "--verify", "--strict", "--deep", root / "RippleIME.app")
            shutil.copy(previous / "rime.pdf", resources)
            shutil.copy(marker, resources)
        else:
            shutil.copy(sq / "resources/rime.pdf", resources)
        shutil.copytree(sq / "lib/rime-plugins", frameworks / "rime-plugins")
    else:
        shutil.copy(sq / "resources/rime.pdf", resources / "DefaultRime.pdf")
        info = plistlib.loads(Path("settings/Info.plist").read_bytes())
        (resources / "zh-Hans.lproj").mkdir()
    info.update(CFBundleIdentifier=identifier, CFBundleName=name, CFBundleDisplayName=name,
                CFBundleExecutable=exe, CFBundleIconFile="Ripple.icns", LSMinimumSystemVersion="14.0")
    if engine:
        info["CFBundleDisplayName"] = "涟漪输入法"
        localized = resources / "zh-Hans.lproj"
        localized.mkdir()
        titles = {ime: "涟漪输入法", ime + ".Hans": "涟漪输入法 · 简体", ime + ".Hant": "涟漪输入法 · 繁体"}
        (localized / "InfoPlist.strings").write_bytes(plistlib.dumps(titles, fmt=plistlib.FMT_BINARY))
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    shutil.copy(stage / "Ripple.icns", resources)
    shutil.copy(sq / "lib/librime.1.dylib", frameworks)
    shutil.copytree(sq / "Frameworks/Sparkle.framework", frameworks / "Sparkle.framework", symlinks=True)
    sources = [adapted / "sources" / (stem + ".swift") for stem in (
        "BridgingFunctions", "InputSource", "MacOSKeyCodes", "ReservedProperty", "SquirrelApplicationDelegate",
        "SquirrelConfig", "SquirrelInputController", "SquirrelPanel", "SquirrelScrollMode", "SquirrelTheme", "SquirrelView")]
    sources += [tools / "Runtime.swift", tools / ("Engine.swift" if engine else "RippleApp.swift")]
    if not engine:
        sources.extend(tools / file for file in ["IconSection.swift", "MenuIcon.swift", "IconImage.swift"])
        for folder in ["Model", "Views", "Preview"]:
            sources.extend(p for p in (settings / folder).glob("*.swift") if p.stem not in
                           {"AboutPage", "DataPage", "WelcomeView", "Installation", "Update", "UpdateCenter"})
    if len({p.name for p in sources}) != len(sources):
        raise ValueError("Duplicate Swift filenames")
    dest = stage / exe
    dest.mkdir()
    generated = [generate(p, dest) for p in sorted(sources)]
    constants = dest / "Paths.swift"
    constants.write_text("let rippleRoot = " + json.dumps(str(root), ensure_ascii=False) + "\n" +
                         ("import SwiftUI\ntypealias RippleState<T> = SwiftUI.State<T>\n" if clt else ""))
    print("Building", name, flush=True)
    run("swiftc", "-j4", "-g", "-Onone", "-swift-version", "5", "-parse-as-library",
        "-enable-bare-slash-regex", "-target", "arm64-apple-macos14.0",
        "-debug-prefix-map", f"{stage}={root}", "-module-name", "Squirrel" if engine else exe,
        "-import-objc-header", sq / "sources/Squirrel-Bridging-Header.h",
        "-I", sq / "librime/src", "-I", sq / "librime/include", "-L", sq / "lib", "-lrime.1",
        "-F", sq / "Frameworks", "-framework", "Sparkle", "-framework", "InputMethodKit",
        "-framework", "Carbon", "-framework", "UserNotifications", "-Xlinker", "-rpath",
        "-Xlinker", "@executable_path/../Frameworks", *generated, constants, "-o", contents / "MacOS" / exe)
    run("codesign", "--force", "--deep", "--sign", "-", app)
    run("codesign", "--verify", "--strict", "--deep", app)
    return app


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
    for app in apps:
        old = root / app.name
        if old.exists():
            old.rename(stage / ("previous-" + app.name))
        app.rename(old)
    for folder in ["RippleSettings", "RippleIME"]:
        dest = root / folder
        if dest.exists():
            dest.rename(stage / ("previous-" + folder))
        (stage / folder).rename(dest)
