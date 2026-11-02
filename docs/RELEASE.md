# Releasing

A release builds the Android APKs, the Windows zip and the iOS IPA from one tag and puts them on
the GitHub "Releases" page of the repository.

## Steps
1. Choose the new version. In `pubspec.yaml` change `version:` (for example `0.7.0+8` becomes
   `0.8.0+9`). The part before `+` is the release name, the number after `+` is the build number
   and must go up every time (Android uses it to accept an update).
2. Commit and push to `main`. Wait until "Analyze and test" and the builds are green.
3. Tag and push the tag (the tag is `v` plus the version before the `+`):
   ```
   cd D:\Projects\anisere
   git add -A
   git commit -m "Version 0.8.0"
   git push
   git tag v0.8.0
   git push origin v0.8.0
   ```
4. Open GitHub -> Actions -> "Release". It does this in order:
   - checks that the tag matches `pubspec.yaml`
   - analyze and all tests
   - builds Android (must be signed with the release key), Windows and iOS
   - checks the APKs (internet permission present, not debuggable, smaller than 200 MB) and that
     `anisere.exe` exists
   - publishes the release with `AniSere-v0.8.0-android-<abi>.apk`, `AniSere-v0.8.0-windows-x64.zip`,
     `AniSere-v0.8.0-ios-unsigned.ipa`, `SHA256SUMS.txt` and generated release notes
5. Open GitHub -> Releases and download.

A tag with a suffix, for example `v0.8.0-beta1`, needs `version: 0.8.0-beta1+9` in `pubspec.yaml`
and is published as a pre-release.

## Which file to install
- **Android phone:** `android-arm64-v8a.apk` fits almost every phone from the last years.
  Older 32-bit phones need `armeabi-v7a`. Check with
  `adb shell getprop ro.product.cpu.abilist`.
- **Windows:** unzip the whole zip into a folder and run `anisere.exe`. Do not move the exe out of
  the folder.
- **iPhone:** install the unsigned IPA with Sideloadly or AltStore (free Apple ID: expires after
  7 days).

Every build of the same app must be signed with the same key, or Android refuses to update the old
install. The key is in the GitHub secrets (workflow "Generate Android Keystore", run once).

## If the release fails
- "The tag does not match the version": fix `pubspec.yaml` or the tag. To tag again:
  ```
  git tag -d v0.8.0
  git push origin :refs/tags/v0.8.0
  ```
  then commit the fix and tag again.
- "A release must be signed with the release key": the keystore secrets are missing. Run the
  "Generate Android Keystore" workflow and add the three secrets.
- An APK check fails: the log says which one (no INTERNET permission, debuggable, too big).

## Same package versions in every build
Each "Analyze and test" run uploads the artifact `pubspec-lock`. Download it, put the file
`pubspec.lock` in the project root and commit it. From then on every build uses exactly those
package versions, so a new package release cannot break a build by surprise. To update the
packages later, delete `pubspec.lock`, push, and commit the new one from the next run.

## Caches and memory (Phase 6)
- Posters and backdrops are kept on disk (`anisere_images` in the system temporary folder, at most
  150 MB, files older than 14 days are downloaded again) and decoded at the size they are shown.
- Decoded images are limited to 150 images and 80 MB. On a system low-memory warning the image
  cache and the BDIX folder listings, search answers and logins are dropped.
- Tabs are built when they are first opened.
- Settings (gear on the Home screen): version, image cache size with Clear, BDIX caches Clear,
  and the error log with Copy.
