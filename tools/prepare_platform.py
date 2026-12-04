#!/usr/bin/env python3
"""Idempotent patches applied in CI to the platform folders that `flutter create` generates.

Usage: python tools/prepare_platform.py <android|ios|windows>

Every patch checks whether it was already applied, so it is safe to run repeatedly
(and also safe if the platform folders were committed to the repo).
Fails loudly when an expected pattern is missing, so template changes are never silent.
"""
import pathlib
import re
import sys


def patch_android() -> None:
    _patch_android_signing()
    _patch_android_manifest()
    _patch_android_cleartext()
    _patch_android_label()


def _patch_android_manifest() -> None:
    """Release builds need the INTERNET permission (flutter create only adds it for debug)."""
    path = pathlib.Path("android/app/src/main/AndroidManifest.xml")
    if not path.exists():
        sys.exit("ERROR: AndroidManifest.xml not found")
    text = path.read_text(encoding="utf-8")
    if "android.permission.INTERNET" in text:
        print("android: INTERNET permission already present")
        return
    if "<application" not in text:
        sys.exit("ERROR: android manifest patch failed, <application not found")
    permission = '<uses-permission android:name="android.permission.INTERNET" />\n    '
    text = text.replace("<application", permission + "<application", 1)
    path.write_text(text, encoding="utf-8")
    print("android: INTERNET permission added")


def _patch_android_label() -> None:
    """The app name under the icon: AniSere."""
    path = pathlib.Path("android/app/src/main/AndroidManifest.xml")
    text = path.read_text(encoding="utf-8")
    if 'android:label="anisere"' in text:
        path.write_text(text.replace('android:label="anisere"', 'android:label="AniSere"', 1), encoding="utf-8")
        print("android: app name set")


def _patch_android_cleartext() -> None:
    """BDIX servers are plain http, so allow cleartext traffic."""
    path = pathlib.Path("android/app/src/main/AndroidManifest.xml")
    text = path.read_text(encoding="utf-8")
    if "usesCleartextTraffic" in text:
        print("android: cleartext already allowed")
        return
    if "<application" not in text:
        sys.exit("ERROR: android cleartext patch failed, <application not found")
    text = text.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
    path.write_text(text, encoding="utf-8")
    print("android: cleartext traffic allowed")


def _patch_android_signing() -> None:
    path = pathlib.Path("android/app/build.gradle.kts")
    if not path.exists():
        sys.exit("ERROR: android/app/build.gradle.kts not found")
    text = path.read_text(encoding="utf-8")
    if "keystoreProperties" in text:
        print("android: signing already patched")
        return

    imports = "import java.io.FileInputStream\nimport java.util.Properties\n\n"
    loader = (
        'val keystorePropertiesFile = rootProject.file("key.properties")\n'
        "val keystoreProperties = Properties()\n"
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
        "}\n\n"
    )
    signing = (
        "    signingConfigs {\n"
        '        create("release") {\n'
        "            if (keystorePropertiesFile.exists()) {\n"
        '                keyAlias = keystoreProperties["keyAlias"] as String\n'
        '                keyPassword = keystoreProperties["keyPassword"] as String\n'
        '                storeFile = file(keystoreProperties["storeFile"] as String)\n'
        '                storePassword = keystoreProperties["storePassword"] as String\n'
        "            }\n"
        "        }\n"
        "    }\n\n"
    )
    old_sign = 'signingConfig = signingConfigs.getByName("debug")'
    new_sign = (
        "signingConfig = if (keystorePropertiesFile.exists()) "
        'signingConfigs.getByName("release") else signingConfigs.getByName("debug")'
    )

    for needle in ("\nandroid {", "    buildTypes {", old_sign):
        if needle not in text:
            sys.exit("ERROR: android patch failed, pattern not found: " + repr(needle))

    text = text.replace("\nandroid {", "\n" + loader + "android {", 1)
    text = text.replace("    buildTypes {", signing + "    buildTypes {", 1)
    text = text.replace(old_sign, new_sign, 1)
    path.write_text(imports + text, encoding="utf-8")
    print("android: signing patched")


MIN_IOS = 13  # media_kit_libs_video needs iOS 13 or newer


def _patch_ios_names() -> None:
    """The app name under the icon: AniSere."""
    path = pathlib.Path("ios/Runner/Info.plist")
    if not path.exists():
        return
    text = path.read_text(encoding="utf-8")
    patched = text
    for key in ("CFBundleDisplayName", "CFBundleName"):
        patched = re.sub(
            r"(<key>%s</key>\s*<string>)[^<]*(</string>)" % key,
            r"\g<1>AniSere\g<2>",
            patched,
            count=1,
        )
    if patched != text:
        path.write_text(patched, encoding="utf-8")
        print("ios: app name set")


def _patch_ios_plist() -> None:
    """Allow plain http (BDIX servers) and explain the local network access."""
    path = pathlib.Path("ios/Runner/Info.plist")
    if not path.exists():
        print("ios: Info.plist not found, leaving it")
        return
    text = path.read_text(encoding="utf-8")
    additions = ""
    if "NSAppTransportSecurity" not in text:
        additions += (
            "\t<key>NSAppTransportSecurity</key>\n"
            "\t<dict>\n"
            "\t\t<key>NSAllowsArbitraryLoads</key>\n"
            "\t\t<true/>\n"
            "\t</dict>\n"
        )
    if "NSLocalNetworkUsageDescription" not in text:
        additions += (
            "\t<key>NSLocalNetworkUsageDescription</key>\n"
            "\t<string>AniSere connects to media servers on your ISP or local network.</string>\n"
        )
    if not additions:
        print("ios: Info.plist already patched")
        return
    index = text.rfind("</dict>")
    if index < 0:
        sys.exit("ERROR: ios plist patch failed, </dict> not found")
    path.write_text(text[:index] + additions + text[index:], encoding="utf-8")
    print("ios: Info.plist patched")


def patch_ios() -> None:
    podfile = pathlib.Path("ios/Podfile")
    if podfile.exists():
        text = podfile.read_text(encoding="utf-8")
        match = re.search(r"^(#\s*)?platform :ios, '([0-9.]+)'", text, flags=re.MULTILINE)
        if match is None:
            print("ios: no platform line in Podfile, leaving it")
        elif match.group(1) or int(match.group(2).split(".")[0]) < MIN_IOS:
            text = text.replace(match.group(0), "platform :ios, '%d.0'" % MIN_IOS, 1)
            podfile.write_text(text, encoding="utf-8")
            print("ios: Podfile platform set to %d.0" % MIN_IOS)
        else:
            print("ios: Podfile platform already ok")

    _patch_ios_plist()
    _patch_ios_names()

    project = pathlib.Path("ios/Runner.xcodeproj/project.pbxproj")
    if project.exists():
        text = project.read_text(encoding="utf-8")

        def raise_target(found):
            major = int(found.group(1).split(".")[0])
            if major >= MIN_IOS:
                return found.group(0)
            return "IPHONEOS_DEPLOYMENT_TARGET = %d.0;" % MIN_IOS

        patched = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);", raise_target, text)
        if patched != text:
            project.write_text(patched, encoding="utf-8")
            print("ios: deployment target raised to %d.0" % MIN_IOS)
        else:
            print("ios: deployment target already ok")


def _patch_windows_coroutines() -> None:
    """webview_windows still uses the /await coroutine headers, which recent Visual Studio
    versions reject unless this macro is defined (it must be set before the plugins are added)."""
    path = pathlib.Path("windows/CMakeLists.txt")
    if not path.exists():
        print("windows: CMakeLists.txt not found, leaving it")
        return
    text = path.read_text(encoding="utf-8")
    if "_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS" in text:
        print("windows: coroutine macro already defined")
        return
    needle = "include(flutter/generated_plugins.cmake)"
    if needle not in text:
        sys.exit("ERROR: windows CMake patch failed, pattern not found: " + repr(needle))
    define = "add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)\n"
    path.write_text(text.replace(needle, define + needle, 1), encoding="utf-8")
    print("windows: coroutine deprecation macro defined for plugins")


def patch_windows() -> None:
    """The window title: AniSere, and the build fix for webview_windows."""
    _patch_windows_coroutines()
    path = pathlib.Path("windows/runner/main.cpp")
    if not path.exists():
        print("windows: main.cpp not found, leaving it")
        return
    text = path.read_text(encoding="utf-8")
    if 'L"anisere"' in text:
        path.write_text(text.replace('L"anisere"', 'L"AniSere"'), encoding="utf-8")
        print("windows: window title set")
    else:
        print("windows: window title already set")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: prepare_platform.py <android|ios|windows>")
    platform = sys.argv[1]
    patches = {"android": patch_android, "ios": patch_ios, "windows": patch_windows}
    if platform not in patches:
        sys.exit("ERROR: unknown platform " + platform)
    patches[platform]()


if __name__ == "__main__":
    main()
