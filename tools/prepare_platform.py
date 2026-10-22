#!/usr/bin/env python3
"""Idempotent patches applied in CI to the platform folders that `flutter create` generates.

Usage: python tools/prepare_platform.py <android|ios|windows>

Every patch checks whether it was already applied, so it is safe to run repeatedly
(and also safe if the platform folders were committed to the repo).
Fails loudly when an expected pattern is missing, so template changes are never silent.
"""
import pathlib
import sys


def patch_android() -> None:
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


def patch_ios() -> None:
    print("ios: nothing to patch yet")


def patch_windows() -> None:
    print("windows: nothing to patch yet")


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
