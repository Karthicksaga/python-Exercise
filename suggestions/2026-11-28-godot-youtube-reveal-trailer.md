# Godot Chennai: YouTube reveal trailer "Madras 24/7"

- **Date:** 28 Nov 2026
- **Status:** Built, for the owner's review before upload. Music and Tamil lines need the owner's ear and eye.
- **Scope:** the first YouTube video: a reveal trailer cut from real in-engine footage, a vertical Short, a thumbnail and the upload text.
- **Output folder (not in the repo):** `D:/Madras247_YouTube/` (MP4s, thumbnail, `youtube_description.txt`).

## The idea

"One city, twenty-four hours." The trailer is the title-reveal concept A from `2026-11-28-godot-title-reveal-concepts.html`, stretched over the whole video:

- A clock in the corner runs from 06:24 to 23:59 across the shots.
- Each shot carries its real place name in Tamil and English (locals recognise and tag their areas).
- The day moves through dawn at the Marina and Kapaleeshwarar, the morning at Central and Ripon, autos and MTC buses, Kathipara, the monsoon arriving over T. Nagar, dusk at the gopuram, then the night.
- At 23:59 the shot pushes in on the Ripon Building clock tower. The temple bell strikes, the picture freezes grey, the clock hand spins and snaps in as the "/" of 24/7, and the title lands on two parai hits.

## Structure (87.6 s)

| Time | Section | Music and sound |
|---|---|---|
| 0:00–0:12 | Dawn: lighthouse, temple, Central | Nadaswaram (temple recording, quiet-drum section), sea, crows, temple bell |
| 0:12–0:29 | Day: Ripon, bus, auto, Kathipara. Cuts on the parai beat (0.682 s) | Parai/thappu live recording; horns |
| 0:29–0:46 | Monsoon: time-lapse 14:00 to 16:48 with rain arriving, then a bus in the rain, then the sky clears over Anna Nagar tower | Rain, synthesised thunder with lightning flashes |
| 0:46–1:06 | Dusk and night: gopuram at sunset, Central at blue hour, bus in night rain, Kathipara and Marina at night | Thavil and nadaswaram (the loudest drum passage), distant siren |
| 1:06–1:17 | Ripon push to 23:59, freeze, title | Accelerating clock ticks, midnight bell, sub boom, two parai hits |
| 1:17–1:27 | End card (room for YouTube end-screen elements) | Nadaswaram tail, sea |

Cards (bilingual, at most two lines): ONE CITY. TWENTY-FOUR HOURS. / REAL STREETS. REAL CHENNAI. (built from OpenStreetMap data) / AUTOS. MTC BUSES. EVERY STREET ALIVE. / THEN THE MONSOON ARRIVES. / CHENNAI NEVER SLEEPS. "In-engine footage · work in progress" stays in the corner throughout.

## How it was made (repeatable)

1. **Footage:** `godot-chennai/tests/tools/trailer_capture.gd` (+ `trailer_capture_run.gd`). It loads the real game, takes over the camera (orbit, path, tracking a real traffic vehicle or train, fixed pan), sets the hour, rain and exposure per shot, and saves JPG frames. `--fixed-fps 30` makes the footage perfectly smooth on any machine. Clearer air than the phone: `CityEnvironment.fog_far` 900 m (1,100 m for aerials) instead of the phone's 340 m. The shot list is a JSON file (`D:/tmp-build/trailer/final.json`).
2. **Edit, grade, titles and sound mix:** `D:/tmp-build/trailer/editor/editor.html`, driven by an edit list from `make_edl.py`. It runs in Edge through Playwright: canvas compositing (grade, grain, vignette, letterbox, captions, cards, the lockup animation), a Web Audio mix, then WebCodecs encodes H.264 High at 1080p30 (24 Mbps) and Opus 256 kbps into an MP4 (mp4-muxer).
3. **Why not ffmpeg:** Windows App Control blocks the installed ffmpeg on this machine, the same way it blocks `pyproj`.

## Research that shaped it (sources in the session)

- **Length and hook:** 60–90 s, with gameplay in the first 2 s and no logo first. The hook is the dawn lighthouse shot from frame 1.
- **Cards:** only cards with something to say, bilingual.
- **Honesty:** the Mumbai Gullies teaser looked far better than its demos, and that gap fed the backlash. Hence the permanent "in-engine footage · work in progress" label and no release date.
- **Music:** no film songs, because Content ID would claim or block the video. Sources used:
  - "Tamil Folk Drum beats" (thappu/parai) by Sudharsun Jayaraj, Wikimedia Commons, **CC BY-SA 3.0**.
  - "Thakil & Nadaswaram during temple Deeparadhana" by Vis M, **CC BY 4.0**.
  - The game's own CC0 and CC-BY recordings, and synthesised effects.
- **No GTA:** no "GTA" in the title or tags and no GTA-style art or fonts (the Take-Two takedown risk).
- **OpenStreetMap:** the credit with the openstreetmap.org/copyright URL goes on the end card and in the description.
- **Upload settings:** not made for kids. The altered-content answer is No, because game footage is exempt.

## Risks and open decisions for the owner

1. **The name "Project Madras".** A UE5 open-world game set in Chennai was revealed in May 2026. Expect "copy of Project Madras" comments. Lean on what differs: Android, the real OSM map, day and night, made by one creator.
2. **ShareAlike music.** Because the parai track is CC BY-SA, the trailer video must be shared under CC BY-SA 3.0 (said in the description). The game is not affected. To avoid this, swap the parai for a CC BY, CC0 or YouTube Audio Library track and rerun `make_edl.py` and `build.cjs`. The cuts sit on a 176/88 BPM grid.
3. **Music by ear.** The tempo, loudness and section choices were measured, not listened to. The owner must listen to the mix before upload.
4. **Tamil lines.** Written by Claude; the owner (a native speaker) should check every card and place name.
5. **Characters.** Kathir, Paati and the rest of the story cast are not built yet. The trailer keeps the city as the main character. The story cast can be the second video, a "meet the people of Madras 24/7" reveal, once they exist in the game.
6. **The capture tool** is uncommitted, like the rest of today's work.
7. **No train shot.** The tracking camera found trains (the hunt moves the railway clock), but its framing put the camera on rooftops beside the train. The shot was dropped rather than shown empty. A fixed platform camera that pans with an arriving EMU is the next thing to try.

## Files delivered (`D:/Madras247_YouTube/`)

- `Madras247_Reveal_Trailer_1080p.mp4`: 87.6 s, 1920×1080, 30 fps, H.264 High at 24 Mbps, Opus 256 kbps (235 MB). Checked by playing it back in Edge: full length, audio present.
- `Madras247_Reveal_Trailer_1080p.wav`: the sound mix alone, for listening.
- `Madras247_Short_vertical.mp4`: 31 s, 1080×1920, opening with "I'm building all of Chennai as a game".
- `thumbnail_1280x720.jpg`: the gopuram at dusk with the lockup.
- `youtube_description.txt`: titles, description with every credit, tags, pinned comment and upload settings.
