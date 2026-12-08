# Godot: install on the phone straight from the PC, no Jenkins round trip

Date: 2026-12-06. Status: Proposed. Scope: `godot-chennai/` build and test loop on the owner's Android phone.

## Summary
Today every phone test goes PC -> Jenkins -> APK download -> copy to phone -> install. Slow and fiddly. Android can be installed to directly over USB or Wi-Fi with `adb`, and Godot can build the APK locally. Jenkins stays for release builds only.

## Evidence
- `godot-chennai/export_presets.cfg`: Android preset exists (arm64-v8a only, `use_gradle_build=false`, output `build/android/chennai-open-world.apk`) plus an "Android Smoke" preset.
- `godot-chennai/tools/android_smoke.sh` and `tools/apk_size_report.sh` exist.
- This PC has no `adb` (not on PATH, no Android SDK under `AppData/Local/Android/Sdk`). Godot 4.7.2 is on the PATH.

## Options (best first)
1. **USB cable + adb (recommended).** One-time: install Android platform-tools (`winget install Google.PlatformTools`), on the phone enable Developer options, USB debugging, accept the PC's key. Then `adb install -r build/android/chennai-open-world.apk` replaces the game in about 10 s, keeping the save. Add `tools/phone_install.ps1`: export debug APK, `adb install -r`, launch the game, and show `adb logcat` filtered to Godot (this also gives the real symptom for the open "mobile does not load" bug).
2. **Wi-Fi (wireless debugging, Android 11+).** Same adb commands, no cable: phone Developer options > Wireless debugging > pair, then `adb pair` and `adb connect <ip:port>` once. Slightly slower for a large APK.
3. **Godot's one-click deploy.** In the editor, set Editor Settings > Export > Android (SDK path, debug keystore), plug the phone in, and use the phone icon in the top right. Easy but needs the editor open; the script in option 1 does the same headless and can be run by an agent.
4. **Later, if APK size makes installs slow:** export a PCK only for content changes. Not worth it before options 1 and 2 are tried.

## What the local build needs
Godot Android export templates (4.7.2), a JDK 17 and the Android SDK command-line tools (build-tools and platform), set in Godot's editor settings, plus a debug keystore (Godot can create one). Everything is local and free. Release signing keys stay with Jenkins.

## Open questions
- Phone model, Android version and RAM (also needed for the "does not load" bug).
- USB or Wi-Fi preferred?
