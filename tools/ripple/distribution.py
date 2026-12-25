"""Build an offline, per-user installer. No reads from developer profiles."""
import hashlib
import os
from pathlib import Path
import plistlib
import shutil
import subprocess

version = "0.1.0"
metadata = dict(CFBundleShortVersionString=version, CFBundleVersion="1", RippleRelease=True)
identity = os.getenv("RIPPLE_SIGN_IDENTITY", "-")
profile = os.getenv("RIPPLE_NOTARY_PROFILE")
if (identity != "-") != bool(profile):
    raise ValueError("Set both Developer ID Application identity and notary profile, or neither")


preset_only = bool(profile) or os.getenv("RIPPLE_PRESET_ONLY") == "1"
if profile:
    metadata["RippleDeveloperID"] = True


def run(*args):
    subprocess.run(args, check=True)


def sign(app, *, libraries=True):
    options = ["--options", "runtime", "--timestamp"] if profile else []
    libs = sorted(app.rglob("*.dylib")) if libraries else []
    for path in [*libs, app]:
        run("codesign", "--force", "--sign", identity, *options, path)
    run("codesign", "--verify", "--deep", "--strict", app)


def notarize(file, target):
    run("xcrun", "notarytool", "submit", file, "--keychain-profile", profile, "--wait")
    run("xcrun", "stapler", "staple", target)
    run("xcrun", "stapler", "validate", target)


def prepare_presets(stage, engine, settings):
    presets = settings / "Contents/Resources/Presets"
    presets.mkdir()
    run("swiftc", "-parse-as-library", "tools/ripple/IconImage.swift",
        "tools/ripple/MakePresets.swift", "-o", stage / "make-presets")
    run(stage / "make-presets", presets)
    shutil.copyfile(engine / "Contents/Resources/rime.pdf", presets / "default.pdf")
    hashes = {}
    base = stage / "base" / engine.name
    shutil.copytree(engine, base)
    for key, label in [("default", "默认"), ("wind", "微风"), ("leaf", "叶片"), ("keyboard", "键盘")]:
        app = engine if key == "default" else stage / key / engine.name
        if app != engine:
            shutil.copytree(base, app)
        contents = app / "Contents"
        resources = contents / "Resources"
        pdf = (presets / (key + ".pdf")).read_bytes()
        name = "RippleMenu-" + hashlib.sha256(pdf).hexdigest()[:20] + ".pdf"
        for old in resources.glob("RippleMenu-*.pdf"):
            old.unlink()
        (resources / name).write_bytes(pdf)
        (resources / "rime.pdf").write_bytes(pdf)
        (resources / "RippleIconChoice").write_text(label)
        plist = contents / "Info.plist"
        info = plistlib.loads(plist.read_bytes())
        for mode in info["ComponentInputModeDict"]["tsInputModeListKey"].values():
            for prop in ("tsInputModeMenuIconFileKey", "tsInputModeAlternateMenuIconFileKey", "tsInputModePaletteIconFileKey"):
                mode[prop] = name
        plist.write_bytes(plistlib.dumps(info))
        sign(app, libraries=False)
        if profile:
            submission = stage / (key + ".zip")
            run("ditto", "-c", "-k", "--keepParent", app, submission)
            notarize(submission, app)
        # Keep the complete default engine for the first installation.
        archive = presets / (key + ".zip")
        for folder in ("SharedSupport", "Frameworks"):
            (contents / folder).rename(stage / folder)
        run("ditto", "-c", "-k", "--keepParent", app, archive)
        for folder in ("SharedSupport", "Frameworks"):
            (stage / folder).rename(contents / folder)
        run("codesign", "--verify", "--deep", "--strict", app)
        hashes[key] = hashlib.sha256(archive.read_bytes()).digest()
    (presets / "Hashes.plist").write_bytes(plistlib.dumps(hashes))
    sign(settings, libraries=False)


def package(stage, apps):
    volume = stage / "DMG"
    installer = volume / "安装涟漪输入法.app"
    contents = installer / "Contents"
    resources = contents / "Resources"
    resources.mkdir(parents=True)
    (contents / "MacOS").mkdir()
    info = dict(metadata, CFBundleIdentifier="com.hwen.Ripple.Installer",
                CFBundleExecutable="Installer", CFBundlePackageType="APPL",
                CFBundleName="安装涟漪输入法", CFBundleIconFile="Ripple.icns",
                CFBundleDevelopmentRegion="zh-Hans", LSMinimumSystemVersion="14.0")
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    shutil.copy(stage / "Ripple.icns", resources)
    defaults = resources / "Defaults"
    defaults.mkdir()
    for name in ("default.custom.yaml", "squirrel.custom.yaml", "custom_phrase.txt"):
        shutil.copyfile(Path("rime") / name, defaults / name)
    prepare_presets(stage, *apps)
    for app in apps:
        archive = resources / (app.stem + ".zip")
        def compress():
            run("ditto", "-c", "-k", "--keepParent", app, archive)
        compress()
        if profile and app != apps[0]:
            notarize(archive, app)
            archive.unlink()
            compress()
    run("swiftc", "-O", "-parse-as-library", "-target", "arm64-apple-macos14.0",
        "tools/ripple/Installer.swift", "tools/ripple/Registration.swift", "tools/ripple/SignedPreset.swift",
        "-o", contents / "MacOS/Installer")
    sign(installer)
    for src, name in [("LICENSE", "Ripple"), ("squirrel/LICENSE.txt", "Squirrel"),
                      ("squirrel/librime/LICENSE", "librime")]:
        shutil.copyfile(src, volume / (name + "-LICENSE.txt"))
    (volume / "安装说明.txt").write_text(
        "涟漪输入法 " + version + " · 适用于 Apple 芯片的 Mac，macOS 14 或更新版本。\n\n"
        "1. 双击「安装涟漪输入法」，选择安装，无需下载依赖。\n"
        "2. 打开系统设置 → 键盘 → 文本输入 → 编辑 → ＋ → 简体中文，添加涟漪输入法。\n"
        "3. 从菜单栏选择涟漪输入法，首次自动部署词典时请稍候。\n"
        "4. 从输入法菜单打开 Ripple 设置，可按需迁移原有 Rime 数据。\n\n"
        "基于 ohmyrime · 原作 © 2026 tarnish233 · GPL-3.0 · https://github.com/tarnish233/ohmyrime\n"
        "项目及源代码 https://github.com/Hwen-Yong/ripple-rime\n"
        "内置白霜拼音 https://github.com/gaboolic/rime-frost\n")
    suffix = "" if profile else ("-presets-local" if preset_only else "-local")
    dmg = stage / f"Ripple-{version}-arm64{suffix}.dmg"
    run("hdiutil", "create", "-fs", "HFS+", "-format", "UDZO", "-volname",
        "Ripple 涟漪输入法", "-srcfolder", volume, dmg)
    if profile:
        run("codesign", "--sign", identity, "--timestamp", dmg)
        notarize(dmg, dmg)
    run("hdiutil", "verify", dmg)
    digest = hashlib.sha256(dmg.read_bytes()).hexdigest()
    dest = stage.parent / dmg.name
    dmg.replace(dest)
    dest.with_suffix(".dmg.sha256").write_text(f"{digest}  {dest.name}\n")
    print(dest)
