# Godot: start-up time and the main thread's waits on worker threads (4 Dec 2026)

Found while looking at "the game does not load on the phone" (`godot-chennai/docs/android-boot.md`).
Not fixed: these are in other people's systems or need a phone to measure.

## 1. The main thread blocks on low-priority threads
`CityLife._process` calls `_done.wait()` on its AI thread once `ai_patience` frames pass; the AI
thread and the chunk workers start with `Thread.PRIORITY_LOW`. On the busy desktop (about 12 other
Godot processes at 100 % CPU) 3 of 3 starts at normal process priority stopped making frames for
over 100 s during loading (once 1 frame in 100 s), and the same start at high process priority
reached the title. The PC (8 GB) had about 1 GB of RAM free and its commit limit nearly reached
at the time, so paging is part of those stalls. Godot applies thread priorities through a platform hook that only some
platforms set; the POSIX driver (Linux, Android) sets only thread names, so on the phone the
threads are not lowered. A phone with busy background apps still makes the main thread wait the
whole AI step.
Proposal: during loading, never block on the AI step (skip the frame and step again later, as
already done before patience runs out), or start the AI thread at normal priority. Measure with
`boot.log`'s watchdog lines on the phone first.

## 2. Loading takes minutes on Low
Desktop Low (busy machine): the first `Main._ready` at 34 to 55 s (2.4 s when quiet: the main scene
and the scripts it names compile before any loading screen exists), step 3 66 to 100 s, the shader
warm-up 96 s in a minimized window (no frames drawn while minimized, so that number is not a real
compile time), the title at 294 s. Ideas, to measure on the phone before building:
- a tiny first scene that shows the loading screen at once and loads `main.tscn` behind it;
- on Low, skip the title spot (the title at the player);
- lift Low's 30 fps cap while loading (tried and reverted here: it could not be measured on this
  machine, and drawing the film at 60 fps also costs the phone's GPU).

## 3. The emulator smoke does not test the phone's start
The CI smoke runs the Compatibility renderer with `--start=play`, so it skips Vulkan, the title
spot and the warm-up the real start does. A second smoke without `--start=play` (until
`state title` appears in logcat) would cover the start the owner sees.
