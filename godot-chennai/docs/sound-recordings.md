# Sounds: what is real, what is synthetic, and what to record on a phone

Decisions G-370 to G-379 (`technical-decisions.md`). The sound files, their sources and licences
are in `assets/audio/manifest.json` and `assets/LICENSES.md`; the credits for CC-BY recordings
are on the ABOUT page (`SoundCredits`). Tools: `tools/audio/` (`fetch_commons.py`,
`fetch_sources.py`, `import_recordings.py`, `synth_extras.py`, `measure_manifest.py`, tests `test_audio_files.py`).

## What is real and what is synthetic (1 Dec 2026, G-883)
Almost every sound is a recording now: 134 of the 145 manifest rows (before: 35). The Internet Archive's CC0 sound libraries
(the Sunset Editorial / USC Cinema "SSE", "Red" and "GOLD TAPE" libraries and The Designer's Choice, all marked CC0 on their
item pages) answer without a limit from this network and hold the vehicles, horns, doors, sirens, crashes, trains and
ambiences the game needed. `tools/audio/fetch_sources.py` downloads from them (and from OpenGameArt) with their licence
metadata; the cuts are in `tools/audio/recordings.json`, every file has its row in `assets/LICENSES.md` and the manifest.

| Sound | State | Source |
|---|---|---|
| Car engine (start, stop, 4 loops); bus engine (6 loops, G-577); crickets, rain, crows, stone footsteps, the temple bell, sea, market, tea, crossing bell and boom, bus air brake, interface cues, wind, hurt, punch | Real (earlier work) | NSU Prinz and MAN bus (CC BY 4.0), OpenGameArt, Kenney, Commons |
| Horns: car, premium, race, bike (one two-tone car horn: honks cut as recorded and played at 0.82x, 1.25x, 1.6x), ambulance (an old two-tone horn), auto (a rubber-bulb reed horn), thumper (an old car horn), bus and goods (a diesel locomotive's three-tone air horn, the bus one at 1.25x) | **Real**, none recorded in India | Internet Archive, CC0 |
| Doors: car, ambulance (a van door), bus (a sliding metal door), auto (a light metal door); `siren.police` (a yelping siren, 2 cycles), `siren.ambulance` (the same siren at 0.55x, a slower wail); `vehicle.crash.heavy/light`, `vehicle.gear` | **Real** | Internet Archive, CC0 |
| `vehicle.skid` (tyre squeal loop) | **Real** | OpenGameArt, qubodup, CC BY 3.0 (credited on ABOUT) |
| Engines auto, bike, thumper (8 loops each: 4 rpm points, off and on load; start; stop) | **Real**: a steady idle of a small motorcycle (auto, bike) and of an older motorcycle (thumper), cut on whole firings and re-timed to the rpm points; the on-load loop is the same loop through a soft clip, +6 dB | Internet Archive, CC0 |
| Engines goods and ambulance (8 loops, start, stop) | **Real**: a steady truck idle and an old truck's sputtering idle, re-timed | Internet Archive, CC0 |
| Engine race (8 loops, start, stop); premium start and stop; bus start and stop | **Real**: a four-cylinder idle re-timed up to 270 Hz; cranking and cut-out recordings | Internet Archive, CC0 |
| `rail.rumble`, `rail.clatter`, `rail.squeal`, `rail.door.open/close/chime`, `rail.announce`, `rail.horn.emu`; `bed.city` (traffic of cars, trucks, buses and a motorcycle); `cue.fanfare` (two trumpets), `cue.shot` (a pistol), `step.land` (a body falling on grass), `step.wet.0-3` (footsteps in mud) | **Real** | Internet Archive, CC0 |
| **Still synthesised**: `engine.premium.loop.*` (a V8 idle re-timed above 100 Hz: the re-timed loops' notes measure 5 to 12 % off their labels, outside the tests' 6 %), `bird.koel.0/1` (no koel recording with a usable licence: the Commons ones are CC BY-SA, OpenGameArt and the Internet Archive libraries have none), `vehicle.reverse_beep` (no lorry back-up beeper found in the libraries searched) | Stand-ins (G-81) | |

Nothing is Indian-made except by pitch and choice: the Internet Archive libraries are American, mostly 1930s to 2020s. The
auto-rickshaw is a four-stroke-single idle slowed to 0.8x, the thumper an old motorcycle idle at 8.4 Hz, the horns are car,
bulb and locomotive horns. The owner could still record an auto-rickshaw (idle, held revs, start, stop, horn), a Royal Enfield,
a Chennai bus horn and the koel on a phone (see below) and drop the cuts into `recordings.json`.
Nothing here has been listened to by a person: the loops, levels, clicks and engine notes are measured (and the notes
tracked by `test_engine_sound`), the sound is not judged.

Engine notes: the tests find an engine's note by autocorrelation (stand-ins), by the comb of lines when the loops repeat over
several firings, and, for the recorded single-cylinder-like engines (auto, bike, thumper, goods, ambulance), in the loudness
contour (manifest `note_measure: "envelope"`, `AudioMeasure.fundamental(by_envelope)`) because the strongest periodicity of
their waveform is a 60 to 120 Hz resonance, not the 8 to 40 Hz firing. The tolerances are unchanged.

## How a recording gets in
1. Find a CC0, public-domain or CC-BY file (never -SA, -NC, -ND). Wikimedia Commons: its API and
   `upload.wikimedia.org` answer HTTP 429 with `Retry-After: 600` after about three downloads from
   this network; `fetch_commons.py` waits that out, so a run takes about ten minutes per three files.
   OpenGameArt and the Internet Archive answer without a limit (`fetch_sources.py`, titles
   `IA:<item>/<path>` and `OGA:<slug>#<file>`; an Internet Archive item must carry a CC0, public-domain or CC-BY
   `licenseurl`). Freesound, Pixabay, BigSoundBank and Kenney's site answer 403 or need a login.
2. Add the cut to `tools/audio/recordings.json` (start, length, what; engine loops also the band of
   the firing note, narrow enough that only one whole multiple of the sound's repeat fits it, and
   `measure` seconds of steady sound to measure over; `retime` to run the engine faster with its
   resonances kept, `speed` to resample, `highpass` to remove an offset). Find steady stretches with
   `audio_dsp.track` (the line spacing holds within about 1 % from window to window).
3. `python3 tools/audio/import_recordings.py --cache <dir>` trims, finds the loop period, crossfades
   the wrap, normalises (-16 LUFS, peak at most -2.2 dBFS; engine and horn replacements match the
   stand-in's RMS so the mix keeps its balance), writes mono Ogg Vorbis (engine loops WAV), and
   writes the manifest and LICENSES rows. `python3 tools/audio/synth_extras.py` makes the synthetic
   ones. `python3 tools/audio/measure_manifest.py` stores the measurements the tests check.
4. `godot --headless --path . --import`, `./run_tests.sh --filter=sound`.

## Replace with your own phone recordings
A phone recording of the real thing beats everything here. Record in landscape-quiet conditions,
mono is fine, WAV or high-quality m4a, no music, no talking. Name each file by the id; drop them in
a folder and ask for them to be imported (the tools above do the trimming and looping).

| Id | What to record | Length |
|---|---|---|
| `rail.horn.emu` | A suburban EMU's horn from the platform, one press, no train noise over it | 3 s |
| `rail.rumble` | Inside a moving EMU, standing near the door, steady speed | 20 s |
| `rail.clatter` | Same, on a stretch with rail joints, about 40 km/h (the game plays it at 20 m/s) | 20 s |
| `rail.squeal` | A train braking into a station seen from the platform end | 10 s |
| `rail.door.chime`, `rail.door.open`, `rail.door.close` | The door-closing chime and the doors, from inside the car | 8 s |
| `rail.announce` | The platform announcement jingle (the tune only, not the voice) | 5 s |
| `crossing.bell`, `crossing.boom` | A manned level crossing: the gate bell ringing, the boom coming down and up | 15 s |
| `engine.auto.*` | An auto-rickshaw: idle 15 s, held light revs 10 s, held high revs 10 s, start, stop (four loops at rising steady revs, standing still) | 1 min |
| the share auto, `engine.goods.*` | Same for a share auto and a small goods carrier (Tata Ace or similar), plus its horn | 1 min each |
| `engine.bike.*`, `engine.thumper.*` | A 150 cc commuter motorbike and a Royal Enfield 350: idle, then held revs at four steady points, start, stop | 1 min each |
| `engine.bus.*`, `horn.bus`, `bus.airbrake` | A city bus (MTC) idling at a stop and revving, the air horn, the air-brake hiss and the door | 1 min |
| `horn.goods` | A truck's air horn | 3 s |
| `bed.market` | A busy market lane (T. Nagar, Koyambedu) walking slowly, 30 s with no one speaking into the phone | 30 s |
| `bed.tea` | Standing at a tea stall: boiler hiss, glasses, pouring | 30 s |
| `bell.temple` | A temple bell struck once from 100 m | 10 s |
| `bed.falls`, `bed.falls_far` | A waterfall (Kutralam, Hogenakkal or similar): 30 s standing at the pool, 30 s from about 200 m down the valley (both stand in as synthesised loops now) | 1 min |

Hold the phone still, away from wind (a hand or cloth over the mic is not a windscreen: record in a
sheltered spot) and stand where the real player would hear it.
