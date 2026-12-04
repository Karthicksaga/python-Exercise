# Android start-up: the boot log, the safe start and how to look at a phone that does not load

Decisions G-1020 to G-1022 (`technical-decisions.md`). Written for the owner's report "when I run
this game on mobile the game itself does not load" (POCO M6 Pro 5G, Adreno 613, 6 GB). No phone,
adb or Android SDK was available on the PC where this was written, so nothing here was run on a
phone. The numbers below are desktop numbers, and the desktop (8 GB RAM) was busy with other test runs
(12 to 16 Godot processes, 100 % CPU, about 1 GB of RAM free): read them as orders of magnitude.

## 1. What a start writes

- `user://boot.log`: one line per stage, flushed when it is written, so a crash or a kill keeps
  everything up to the last stage. Each line has the seconds since the engine started, the free
  memory (`avail`), the game's memory (`game`, Godot's static memory), video memory (`vram`, read
  on the main thread only) and the stage. The first line names the device, GPU, renderer, driver
  and screen. The start before is kept as `user://boot.prev.log`.
- `user://boot_state.cfg`: "loading" from the first line of `Main._ready`, "ok" at the title or
  play, "failed" at the failure screen.
- `user://renderer.cfg` (Android only, G-1022): written only by the fallback or by the player.
- On Android `user://` is `/data/data/com.chennaiopenworld.godot/files/` (the GL APK:
  `com.chennaiopenworld.godot.compat`). The title's SETTINGS has a "Start log" row that copies
  both logs to the clipboard, so no adb is needed if the title is reached on a later start.

The stages: `start`, `guard`, (`safe start`), `state loading`, `step N/5 begins` and `done`, in
step 3 `city scene loaded`, `city set up, streets round the start building`, `streets round the
start built`, `player ready`, `traffic and people ready`, in step 4 `vehicles parked, driving
ready`, `combat ready`, `transit ready`, `places: catalog read …`, `places: home and food models
loaded`, `places: stall people loaded`, `places ready, animals loading`, `places and animals ready`,
`road works ready`, then `shader warm-up begins` and `done` (with the pipeline count and time),
`title spot begins` and `ready`, `state title`. Every 5 s without a new stage the heartbeat writes
`… still running after N s (last: …)` and shows the same line on the loading screen (also during the
warm-up and the title spot, where every segment is already lit). When no frame comes for 5 s the
watchdog thread writes `no frame for N s (frame F): the main loop is stalled (last: …)`.

## 2. The safe start and the renderer fallback

A start that finds "loading" in `boot_state.cfg` follows one that crashed, hung or was killed while
loading. On phones it is a safe start: Low held for that run, the title stays at the player (no
far-away title spot), the loading film holds still, and an amber note names the stage where the
last start stopped. On Android the same start writes `renderer.cfg` asking for the Compatibility
renderer, and removes it if it reaches the title: the renderer changes only after two unfinished
starts in a row on Vulkan. The third start then runs on OpenGL ES 3 and says so. The GL APK, whose
renderer comes from its command line, never gets the file or the Settings row. On desktop the
guard's effects are switched on with `-- --boot-guard`.

## 3. Likely causes, by evidence

1. **Loading is very long and parts of it look stuck.** Desktop (i5-10500H, RTX 3050, Mobile
   renderer, Low, the busy machine): first `Main._ready` line at 34 to 55 s (the main scene and
   its scripts compile before any loading screen exists; 2.4 s when the machine was quiet), step 3
   66 to 100 s, the title at 294 s in the one run that finished. The Godot splash is all the phone
   shows before `Main._ready`. Before G-1020 the last minute or so (shader warm-up and title spot)
   showed every segment lit with no line moving. A phone core is slower than a desktop core, so
   several minutes on the phone is plausible. The owner may have given up first. The boot log
   answers this directly.
2. **The main loop stops for minutes when the machine is short of CPU or memory.** In 3 of 3
   desktop runs at normal priority today the frame counter stopped for over 100 s (once it moved
   by 1 frame in 100 s), after `transit ready`, after `combat ready` or after `player ready`. With
   the process at high priority one start reached the title; the next high-priority run stopped
   making frames in step 3 and then disappeared without a crash report. The PC has 8 GB of RAM and
   about 16 Godot processes were running: 1 GB physical memory free and the commit limit nearly
   reached (other processes failed to fork), so these stalls are at least partly paging, not the
   game. Separately, the main thread does wait on worker threads (CityLife's AI step, chunk
   workers, threaded loads), and on Windows those threads run at low priority; Godot applies
   thread priorities only through a platform hook that the POSIX driver (Linux, Android) does not
   set. On a 6 GB phone with background apps, memory pressure while step 3 builds the streets (the
   game's own peak, item 4) is the version of this that matters. Low to medium evidence for the
   phone; the watchdog lines and `avail` in the boot log would show it.
3. **The Vulkan driver.** The phone ran Vulkan builds on 24 and 26 Nov, so Vulkan works there in
   general. Since then shaders were added (signage, lens, police lights and others) and the
   pipelines compile behind the loading screen. CI saw a Vulkan (lavapipe) deadlock in step 3 in 4
   of about 20 launches (`handoff.md`). The emulator smoke uses Compatibility and `--start=play`,
   so it tests neither Vulkan nor the title spot. G-1022 is the fallback. Whether the GL APK loads
   on the phone is the quickest test.
4. **Memory.** Desktop Low: the game's memory peaks at 1,229 MB while the streets round the start
   are built, then holds about 1,000 to 1,070 MB; video memory reaches about 630 MB at the title.
   On a 6 GB phone that is inside what Android gives a foreground game, but the GPU's memory is
   the same RAM, and the low-memory killer would close the app without any message. The logcat
   `lowmemorykiller` line and `exit-info` answer this.
5. **Not found:** no Windows paths and no `OS.execute` in `src/`. Every file read by path is a
   type that ships (JSON, bin, ogg, scenes, shaders); the new untracked assets are all of those
   types. The export presets for Android, the smoke and Windows have the same filters. The
   project asks for no permissions.

Also: no APK was built since run 46593815909 (1 Dec, master 241dfd86, 268.66 MB), because the master
test jobs failed in the runs after it. Which APK the owner installed matters.

## 4. What to ask the owner

- What the screen shows and for how long: the splash only, the loading film with which step
  named, the film frozen, all five segments lit, a black screen, or the app closing (with or
  without an "isn't responding" dialog).
- Which APK: the date, or the CI run, and whether it is the Vulkan one or the "(GL)" one. Does the
  GL APK load?
- Free storage, RAM variant (6 or 8 GB) and the Android/HyperOS version.
- After a start that did not load, start again: the second start is a safe one and the loading
  screen names where the first one stopped (photograph it). If the title is reached, SETTINGS >
  "Start log" copies both logs.
- With a USB cable and adb (Developer options > USB debugging):

```
adb logcat -c
# start the game, wait until it closes or 5 minutes pass
adb logcat -d -v time godot:V AndroidRuntime:E DEBUG:E libc:F Adreno:V vulkan:V ActivityManager:I lowmemorykiller:I *:S > madras_boot.txt
adb logcat -b crash -d > madras_crash.txt
adb shell dumpsys activity exit-info com.chennaiopenworld.godot > madras_exit.txt
adb shell run-as com.chennaiopenworld.godot cat files/boot.log > boot.log        # debug APKs only
adb shell run-as com.chennaiopenworld.godot cat files/boot.prev.log > boot.prev.log
```

`run-as` works only on a debuggable APK (the smoke APK, or an export with `--export-debug`). Every
boot log line is also printed to logcat with the prefix `[boot]`, so `madras_boot.txt` has it on a
release APK too.

## 5. Building an APK on a Windows PC

1. Export templates: `Godot_v4.7.2-stable_export_templates.tpz` from godotengine.org (Download >
   Export templates). It is a zip: put the files of its `templates/` folder in
   `%APPDATA%\Godot\export_templates\4.7.2.stable\` (the PC used here has `APPDATA` folders under
   `D:\godot-appdata\Godot\…`, with Windows templates only).
2. JDK 17 (Eclipse Temurin 17).
3. Android SDK: the command-line tools, then
   `sdkmanager "platform-tools" "build-tools;35.0.0" "platforms;android-35"`.
4. A debug keystore:
   `keytool -genkeypair -v -keystore %USERPROFILE%\.android\debug.keystore -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"`.
5. Editor settings (`%APPDATA%\Godot\editor_settings-4.7.tres`, or Editor > Editor Settings >
   Export > Android): `export/android/android_sdk_path`, `export/android/java_sdk_path`,
   `export/android/debug_keystore`, `debug_keystore_user = "androiddebugkey"`,
   `debug_keystore_pass = "android"`. CI sets the same keys (`.github/workflows/godot-chennai.yml`,
   step "Debug keystore and Android editor settings"); the release export is signed with the same
   debug key through the `GODOT_ANDROID_KEYSTORE_RELEASE_*` variables.
6. In `godot-chennai/`: `godot --headless --import`, then
   `godot --headless --audio-driver Dummy --path . --export-release "Android" build\android\chennai-open-world.apk`
   (`--export-debug` for a debuggable APK that `run-as` can read). For the GL APK, run
   `python tools/compat_preset.py` first, export `"Android Compatibility"`, then
   `git checkout -- export_presets.cfg`.
7. `adb install -r build\android\chennai-open-world.apk`.
