# Godot Chennai ("Madras 24/7"): open-world mission structure instead of 21 linear stages

- **Date:** 27 Nov 2026
- **Status:** Proposed. Research and design only; no game code changed, nothing run in the game.
- **Scope:** `godot-chennai/`: how missions are offered, unlocked, tracked and rewarded. Roadmap item 8 in
  `2026-11-27-godot-madras-247-roadmap.md`.
- **Related:** `2026-11-27-godot-story-mode.md` (திண்ணை, the family story) fits into this as one strand (section 4.2);
  `godot-chennai/docs/mission-design.md` (missions v2, G-140..G-149) gave the mechanics this design builds on.

**Request (owner):** replace "stage 1 → 2 → 3 …" with AAA open-world progression in the GTA-style genre, without
copying any game's missions, characters, names or story.

## 1. Summary

The city already has most of what an open-world mission game needs: 26 missions with checkpoints, medals,
choices and fail-forward; 13 city jobs; 3 short stories; homes to buy; a heritage journal; wanted stars; trains,
buses and Metro. What it lacks is **structure**: everything sits behind one queue (`MissionRunner._first_open()`
picks the first unfinished stage), and the side content lives in a menu instead of on the map.

The proposal:

1. **Seven strands, each with its own contact at a real Chennai place**, open in parallel, shown on the map
   as letter icons. The 21 stages, 5 extras and 3 stories are all reused; none is thrown away. Each strand
   keeps its own order, but the player picks which strand to play next.
2. **The player is an auto driver and hustler.** The auto is home base, the stand is the first hub, and fares
   are the backbone of the day. This suits Chennai better than a generic criminal lead.
3. **Side content moves onto the map:** work ladders (fares, courier, ambulance, bus), "Chennai characters"
   (one-off people with short chains, `?` icons), businesses to own, collectibles, seasons (monsoon, Margazhi).
4. **Progression is reputation, trust and the city opening up**, not a stage number: city reputation (exists,
   0 to 100), trust per contact, district renown from what you do there, and strand finales opening the next act.
5. **The pure logic stays in `src/missions/`** as a mission graph over the existing runner. The runner already
   plays any chosen mission through `play(id)`; the change is mostly *who chooses*.
6. **Seven phases, each playable and green.** Phase 1 alone ends the linear queue.

## 2. What exists now (read from the code and data, 27 Nov 2026)

### 2.1 Where things are

| What | File |
|---|---|
| The 21 stages, 13 jobs, 3 stories, 5 life places, gangs, crews, pickups, parking | `src/missions/content/content.json` (format `chennai-rules-content` v1, **baked from the Three.js game** by `tools/rules/export_content.ts`, G-41) |
| The 5 extra missions (stages 22 to 26) | `src/missions/content/missions_v2.json`, built from `anchors.json` by `tools/rules/build_missions_v2.py` (G-145) |
| Loader | `src/missions/game_content.gd` (`GameContent`) |
| Stage runner | `src/missions/mission_runner.gd`: linear `_mission_index = _first_open()`; `play(id)` / `_override` for replays and extras; checkpoints, fail-forward, choices (`_flags`), medals, `tail`, `fragile`, `hazard_zone` |
| One game's missions, jobs, stories and life together | `src/missions/mission_session.gd` (`stage_rows()` feeds the board's Stages tab) |
| Jobs | `job_runner.gd`, `job_data.gd` (`minReputation`, `hours`), `share_shift.gd`, `fare_stop.gd`, `goods_stop.gd` |
| Stories at places | `story_runner.gd` (`offeredAt`: home, gym) |
| Everyday life | `life.gd` (sleep, hospital, gym, cinema, outfits, snacks, day counter) |
| Random events | `dynamic_events.gd` (detour, procession, rain, bandh, passenger change) |
| Medals, failures, marker kinds | `medals.gd`, `mission_failure.gd`, `marker_kind.gd` (pickup, dropoff, mission, fight, vehicle, place, target) |
| Save | `save_store.gd`: `cow-progress-v1` {completed, money, life, medals, flags, extrasDone}, `cow-jobs-v1` {reputation, done, failed, best}, weapons, districts, hour, weather, `chennai-heritage-v1`; save version 2 |
| Glue and HUD | `src/app/missions_layer/missions_layer.gd`, `src/ui/mission_hud/`, `src/ui/minimap/` (`minimap.gd`, `full_map.gd`, `map_glyphs.gd`) |
| Other systems the missions use | `src/combat/wanted.gd` (5 stars, bust fines), `src/combat/gangs.gd`; `src/culture/` (heritage journal, 9 stops; peace zone at Kapaleeshwarar; temple visit; swimming); `src/transit/` (bus, train, Metro boarding); `src/homes/` (4 home types, ₹3,000 to ₹9,000); `src/places/` (1,180 street place sites: tea kadais, messes, stalls…); `src/game_world/visited_districts.gd`, `game_clock.gd` |
| Tests that pin today's order | `tests/unit/rules/test_mission_runner.gd` (`test_starts_on_first_stage_and_completes_it`), `test_content.gd` (`test_stages_11_to_15_follow_in_order`, `test_stages_16_to_21_follow_with_brief_money_and_reputation`, `test_every_stage_can_be_completed_by_the_runner`), `test_content_v2.gd`, `test_mission_session.gd`, `test_save_store.gd`; scene tests `test_missions_layer.gd`, `test_missions_v2.gd`, `test_missions_jobs.gd` |

**Constraint found:** `content.json` is a generated file baked from the Three.js game. It must not be hand-edited,
or the next bake overwrites it. The new structure therefore goes in a **separate overlay file** that refers to
missions by id (section 7.1), the same way `missions_v2.json` adds extras without touching `content.json`.

### 2.2 The 26 missions and 3 stories, and what each relies on

| # | id | Title | Where | Play | Systems it relies on |
|---|---|---|---|---|---|
| 1 | morning-walk | Morning walk | Anna Nagar, home | Walk to a marker | foot movement |
| 2 | borrowed-wheels | Borrowed wheels | to Kilpauk Garden Rd | Drive cousin's hatchback | car, parking |
| 3 | auto-shift | Auto shift | Perambur | One auto fare before the passenger loses patience | auto, `FareStop` |
| 4 | parcel-run | Parcel run | Chetpet to Nungambakkam | 3 timed drops | goods, timers |
| 5 | cross-town | Cross-town dash | Anna Nagar | Corner to corner, fast | timer |
| 6 | bike-courier | Two-wheel courier | city | 2 lunch drops on time | bike, goods |
| 7 | park-trouble | Park trouble | Tower Park | Fist fight, 3 thugs | melee, enemy group |
| 8 | bike-thieves | Bike thieves | Vadapalani | Fight armed thieves, pistol given | weapons, recover bike |
| 9 | godown-raid | Godown raid | Ambattur Industrial Estate | 4 armed guards | weapons, cover |
| 10 | roundtana-showdown | Roundtana showdown | Anna Nagar Roundtana | Boss fight | weapons |
| 11 | courier-chase | Courier chase | Peters Rd, Royapettah | Car chase, stop a rider | `chase` |
| 12 | tea-shop | Protection money | Flower Bazaar | Defend a tea shop, shotgun | gangs, weapons |
| 13 | drive-by | Hot wheels | KMS St to Marina | Ride out of an ambush | bike, ambush |
| 14 | snake-pit | Snake pit | off Pantheon Rd, Egmore | 6 armed, SMG | weapons |
| 15 | turf-war | Turf war | T. Nagar bus junction | Big final fight | gangs |
| 16 | stadium-biryani | Biryani for the dressing room | Egmore to Chepauk | 3-stop delivery | bike, goods |
| 17 | wedding-party | Muhurtham | Westcott Rd to Mylapore | Drive 3 guests in an auto | auto, `FareStop` |
| 18 | planted-chain | Hot property | Elliot's Beach | Lose the police, hand in a chain | `evade`, wanted |
| 19 | mumbai-mail | The Mumbai Mail | Mylapore to Central | Get a singer to her train | car, fare |
| 20 | beach-road-brawl | Beach road brawl | Santhome | Unarmed fight, police nearby | melee, police |
| 21 | harmonium-thief | The harmonium thief | Park to Egmore | Train one stop, then a bike chase | train boarding, `chase` |
| 22 | hall-ticket | Hall Ticket (extra) | Triplicane to Greams Rd | Timed dash, quiet zone, fail-forward to side gate | dynamic events, quiet zone |
| 23 | sambar-sixty | Sambar for Sixty (extra) | Mylapore | `fragile` cargo, speed breakers | stability meter |
| 24 | wrong-number | Wrong Number (extra) | Thousand Lights | `tail` then `choice` (sets `took_envelope`) | suspicion meter, flags |
| 25 | monsoon-night | Monsoon Night (extra) | Santhome to Alwarpet | Ambulance in flood | `hazard_zone`, rain |
| 26 | the-bandh | The Bandh (extra) | Egmore | 3 deliveries through a strike, `briefIf` the envelope | strike zones, no-police goal |
| S1 | paati-checkup | Paati's check-up (story) | home ↔ Sugam Hospital | Drive grandmother there and back | story runner, hospital place |
| S2 | gym-bet | Selva's gym bet (story) | Thol Power Gym | Workout mini-game, race on foot | life gym |
| S3 | first-show | First day, first show (story) | home → Minnal Cinemas | Pick up Ravi on the bike | cinema |

Counts: 26 missions, 81 objectives; stages 7 to 15 and 20 are fights (10 of 26). Rewards total ₹38,600
(stages 1 to 21) + ₹6,900 (extras 22 to 26). Jobs pay ₹50 to ₹1,200 each.

### 2.3 What is weak about the structure (not the missions)

| # | Problem | Evidence |
|---|---|---|
| S-1 | One queue: the next mission is always the first unfinished stage | `mission_runner.gd` `_first_open()` |
| S-2 | Story has no people: missions are briefs, not a person you go to see; the only "contacts" are 3 story givers | `stories[].offeredAt` |
| S-3 | Side content is a menu (job board), not the city | `MissionSession` board rows |
| S-4 | The gang arc (7 to 15) and the city-life arc (16 to 21) are glued together; a player who wants fares and weddings must fight through 9 gang stages first | stage order |
| S-5 | Reputation exists but only gates 3 bus jobs; nothing in the city reacts to progress | `minReputation` |
| S-6 | No time of day, season or weather gating of content, except jobs' `hours` and the extras' `rain` | `job_data.gd`, `missions_v2.json` |
| S-7 | Money has one sink (homes, outfits, snacks); a ₹9,000 house is the most expensive item | `docs/homes.md` |
| S-8 | No overview of what is left (no checklist), no reason to explore beyond the heritage journal | |

## 3. Research: how acclaimed open-world games structure progression

**Method:** live web search (WebSearch tool, 27 Nov 2026) plus my own knowledge of the genre. Sources are listed
at the end. Most are guides and press; developer statements are marked. Where sources disagree (counts, dates),
the pattern matters here, not the number. Only patterns are used; no mission, character, name or story is taken.

| Pattern | How the genre does it | Source |
|---|---|---|
| **Several story strands and contacts on the map** | Missions are given by people placed in the world, each with an initial or icon; several are open at once. San Andreas grouped missions by region and gated the next region after a block of missions (gtabase counts 28 missions before the next area opens; 86 of about 100 missions are mandatory) | [gtabase SA missions](https://gtabase.com/gta-san-andreas/missions/), [Sportskeeda SA list](https://www.sportskeeda.com/gta/full-gta-san-andreas-mission-list-order) |
| **Story at the player's pace** | The main story can be delayed without consequence; side content in between | [GameSpot user review, SA](https://www.gamespot.com/grand-theft-auto-san-andreas/user-reviews/2200-130050/) |
| **Strangers-style encounters** | One-off characters appear as a `?` on the map, named once met, with short chains (e.g. a five-part favour chain). In GTA V, 58 such missions, about 20 required for 100 % | [PowerPyx](https://www.powerpyx.com/gta-v-all-strangers-freaks-missions/), [gtabase strangers](https://gtabase.com/grand-theft-auto-v/strangers/), [Grand Theft Wiki](https://www.grandtheftwiki.com/Strangers_and_Freaks) |
| **Ambiguous strangers, honour** | Strangers whose need is unclear (help or trap); behaviour feeds a visible honour meter that changes scenes and tone. Critics: points for morality feel contrived when the story ignores them | [Inverse](https://inverse.com/gaming/red-dead-redemption-honor-system), [Collider](https://collider.com/red-dead-2-honor-system/), [GameSpot honor guide](https://www.gamespot.com/articles/red-dead-2-guide-to-honor-how-morality-and-the-hon/1100-6462777), [gtabase RDR2 strangers](https://www.gtabase.com/red-dead-redemption-2/strangers/) |
| **Side stories as tone balance** | Substories balance the main story's emotions and are a reliable income and a reason to explore (director's metaphor: the main dish alone does not earn the star) | [PC Gamer](https://www.pcgamer.com/games/rpg/like-a-dragon-series-director-sums-up-why-sidequests-are-essential-to-a-great-rpg-with-a-single-metaphor-a-good-main-dish-alone-will-not-earn-you-a-michelin-star), [Automaton interview](https://automaton-media.com/en/interviews/like-a-dragon-infinite-wealths-sicko-snap-was-created-to-solve-a-very-real-problem-during-development/) |
| **Two reputation tracks** | One meter grows with street reputation through side missions (to level 10), another with lawful, professional play, lost when breaking rules | [Hardcore Gaming 101](https://www.hardcoregaming101.net/sleeping-dogs/) |
| **Respect earned in activities gates story** | Early games required activity respect to open story missions; later ones made it a reward currency (players disliked forced grinding) | [Saints Row wiki](https://saintsrow.fandom.com/wiki/Respect?curid=4670), [GameSpot](https://www.gamespot.com/features/6159581/p-6.html), [Prima](https://primagames.com/eguides/saints-row-the-third-eguide/essentials/game-system/cash-respect-and-rank) |
| **Repeatable driving contracts** | Random-time driving contracts in four types, replayable from the phone; a vehicle unlocked at 20 done | [GamePressure](https://www.gamepressure.com/watchdogs/ways-to-unlock-and-general-premises/z1645b), [GameSkinny](https://www.gameskinny.com/3hant/watch-dogs-guide-side-missions-progression-rewards) |
| **Property and businesses** | Safehouses (save, garage) and businesses; each business has its own missions, and finishing them switches on daily income | [gtabase VC properties](https://gtabase.com/gta-vice-city/properties), [Grand Theft Wiki assets](https://www.grandtheftwiki.com/Assets), [Sportskeeda VCS](https://widgets.sportskeeda.com/gta/why-gta-6-bring-back-property-management-vice-city-stories) |
| **Heists with prep missions and an approach choice** | Choose an approach; it decides which setup missions follow (gear, intel, vehicles), the crew (driver, gunman, hacker; better crew takes a bigger cut) and costs | [Game Informer](https://gameinformer.com/games/grand_theft_auto_v/b/xbox360/archive/2013/05/02/the-art-of-the-heist-in-gta-v.aspx), [gta.wiki heists](https://gta.wiki/w/Heists_in_GTA_V), [Destructoid](https://www.destructoid.com/gta-v-guide-how-get-maximum-possible-share-each-heist/) |
| **Checkpoints and retry** | Early games restarted failed missions from the beginning; later ones offer RETRY from a checkpoint or QUIT as a modal; reports of a skip after repeated failures (low-reliability source, treat as a design idea) | [Sportskeeda SA](https://www.sportskeeda.com/gta/what-rockstar-right-gta-san-andreas), [WhatCulture](https://whatculture.com/gaming/10-huge-video-games-that-screwed-up-basic-things?page=3) |
| **Blurring mission and free roam** | A design lead (reported) said the next game blurs being on a mission and exploring freely; checkpointing improved | [games.gg](https://games.gg/news/gta-6-adopts-open-ended-mission-design-to-reduce-failures/), [Engadget](https://www.engadget.com/2321965/you-wont-find-this-fan-favorite-feature-in-gta-6/) |
| **Time-of-day gates** | Older games opened some contacts only in hour windows (players waited); later ones play a short time-lapse at the marker instead | [gta.wiki Time](https://gta.wiki/w/Time), [GamePressure tips](https://www.gamepressure.com/gtav/general-hints/zd54bb) |
| **100 % checklist** | A weighted checklist in the pause menu: story, strangers (10 %), hobbies, collectibles, etc. | [gtabase checklist](https://www.gtabase.com/grand-theft-auto-v/guides/gta-5-100-completion-guide-checklist) |
| **Less map clutter** | Map icon floods read as busywork; a diegetic guide (wind, birds) can replace waypoints | [CBR](https://www.cbr.com/ghost-of-tsushima-gets-open-world-right/), [Android Central interview](https://www.androidcentral.com/ghost-tsushima-creative-director-interview), [ESPN](https://www.espn.com/esports/story/_/id/29524519/how-made-world-ghost-tsushima) |

From my own knowledge of the genre (not separately cited): phone calls and texts that unlock the next mission;
briefing cut-scenes at the contact; vehicle, outfit and garage rewards; strand finales that open a new region;
a convergence finale that pulls contacts together; seasonal or event content.

**Lessons for a phone game in Chennai:** (1) never force grinding to open story (respect-gating was disliked);
(2) a short time-skip beats waiting for a window; (3) few icons, grouped, filterable; (4) choices should
change scenes and money, not be a points bar the story ignores; (5) retry from a checkpoint always, offer a skip
after repeated failures; (6) businesses need their own missions so income feels earned.

## 4. Design for Madras 24/7

### 4.1 The fantasy

**You drive an auto in Chennai, 24 hours a day.** The auto is your office, your taxi, your getaway and your
home on wheels. Fares pay the bills; the people you drive become your contacts; the city opens up because
people know your auto. You can go straight (fares, weddings, sabhas, hospital runs), lean into the street
(the gang arc), or both. No strand forces the other.

- **Lead:** one fixed adult lead (22 or older). If the owner chooses story-mode option B or C
  (`2026-11-27-godot-story-mode.md`, D1), the same lead is Kathir after the திண்ணை teen years; otherwise an
  unnamed "you". Decision M1 in section 9.
- **Your auto** is a real progression object: start in Raja anna's stand auto (rented by the day), buy your own,
  then a second you hire out (business). Paint, seat covers and back-panel slogans (original Tamil and English
  lines, no brands) are rewards.
- **Language:** Tamil and English through `Tr`; mission titles stay English in JSON (`Tr.src`, project rule);
  dialogue keys as proposed in the story-mode doc.

### 4.2 Strands and contacts (all people and businesses invented; places real)

Positions are world metres from existing data where a mission already starts there; new ones are
proposed by named place and must pass the content-on-map test before they count.

| Strand | Contact | Where (real place) | Tone | Reused missions | New missions (proposed) |
|---|---|---|---|---|---|
| **Prologue** | — | Anna Nagar, home (18, 42.8) | Tutorial | 1 morning-walk, 2 borrowed-wheels | none; ends at the auto stand and opens the map |
| **ஸ்டாண்ட் (The Stand)** | **Raja anna**, leader of an auto stand | Perambur (stand by `auto-park`, 3467, −3142) | Working life, pride, rivals | 3 auto-shift, 4 parcel-run, 5 cross-town, 22 hall-ticket, 20 beach-road-brawl | *Meter Day* (fair-fare inspection run), *Stand Election* (a choice vote that changes who runs the stand), finale *The Long Fare* (Pulicat or Chengalpattu run when the world grows there) |
| **கல்யாண சாப்பாடு (Kitchens)** | **Selvi akka**, caterer (already in stage 17) | Kitchen near Egmore station (stage 16 start) | Weddings, festivals, food | 6 bike-courier, 16 stadium-biryani, 17 wedding-party, 23 sambar-sixty | *Pongal Order* (fragile pots), *Night Tiffin* (night mess run), finale *Sixty Becomes Six Hundred* (a festival feed, fragile + bandh) |
| **சபா (Sabha)** | **Padma Raghavan**, Carnatic singer (already in 19, 21) | Mylapore, North Mada St (car-mylapore 6559, 5669) | Music season, heritage | 19 mumbai-mail, 21 harmonium-thief | Margazhi season chain (December, section 4.6): *Kutcheri Hop* (3 sabhas in one evening, timed), *The Tambura Repair*, finale *Last Song of the Season* |
| **தெரு (Street)** (adults; can be skipped) | **"Spanner" Durai**, mechanic who fixes your auto | Workshop off Jawaharlal Nehru Rd, Vadapalani (stage 8, near 214, 3624) | Gangs, loyalty | 7, 8, 9, 10 (act 1); 11, 12, 13, 14, 15 (act 2) | **The Big Job** (section 4.5, rebuilt around stage 9's godown); a choice after 12 that hands you a share in the tea shop (business) |
| **உண்மை (Truth)** | **Nirmala**, a crime reporter | Royapettah / Thousand Lights (stage 24 start) | Investigation, choices | 24 wrong-number, 26 the-bandh, 18 planted-chain (re-told: she clears your name) | *Night Edition* (deliver proofs to the press before 2 am), *Second Source* (tail), finale reacts to `took_envelope` |
| **சேவை (Seva)** | **Divya**, nurse at Sugam Hospital (invented; existing place) | Sugam Hospital (3581, 179) | Rescue, monsoon | 25 monsoon-night; ambulance jobs as its ladder | *Blood Bank Run* (fragile, timed), *Underpass* (flood rescue, monsoon season), finale *Cyclone Night* |
| **வீடு (Family)** | **Amma and Paati** | Home, Anna Nagar | Warm, everyday | S1 paati-checkup, S3 first-show | the திண்ணை story chapters if accepted; goal: buy the "Old house with a thinnai" in Mylapore (homes, ₹9,000 at today's scale) |

**Chennai characters** (strangers pattern: a `?` icon, named once met, 1 to 4 short missions, never required for
the story, all count for 100 %):

| Character | Where | Chain | Reuses |
|---|---|---|---|
| **Lakshmi**, jasmine seller | Elliot's Beach temple street | after Truth 1: flowers to three stalls before noon; a festival rush | stage 18 setting |
| **Selva**, gym-mad friend | Thol Power Gym | gym bet, then a sprint to Marina, then a "bring me a protein shake" joke chain | S2 gym-bet |
| **Joseph sir**, retired train driver | Perambur railway colony | rides beside you on the suburban line; a cab lesson presented as a simulator memory | train service |
| **A film assistant director** (invented) | Vadapalani studios area | needs props driven across town, a stand-in chase take (no real stars or studios named) | chase, goods |
| **A Kasimedu fish trader** (invented) | Kasimedu harbour (north; when the world reaches it) | ice and fish before the 5 am auction; fragile, dawn-only | fragile, hours |
| **A lost tourist couple** (adults) | Central station | heritage stops in order, photos at each | heritage journal |
| **A retired teacher** who reads newspapers to the street | Triplicane | quiet-zone driving to a library, a book delivery | quiet zone |
| **A water tanker driver** | Velachery | summer-only tanker rounds, no running dry | goods, hours |

No child is ever in danger: every character above is an adult; a student in Hall Ticket stays an adult
(as in the data). Children appear only as passengers with an adult or in station crowds (AGENTS.md).

### 4.3 How strands open (no grind gates)

```
Prologue (1 → 2)
  └─ opens Stand, Kitchens, Family, Seva (Seva shows its ambulance ladder; its story opens at rain or day 3)
Stand 2 done → Durai fixes your auto → Street opens (a one-line "this strand has fights" note; can be declined)
Kitchens 3 (Muhurtham) done → Padma was a wedding guest → Sabha opens
Street 4 or Lakshmi met → Nirmala calls → Truth opens
Any two strand finales → Act 2 (the south and the bigger roads) and the bigger businesses
Four strand finales → the convergence finale "Madras 24/7" (all contacts help; scenes vary with choices)
```

- **Order inside a strand is fixed** (each mission lists `after`), so the 26 missions keep their stories.
  Strands never wait for each other except at the openings above.
- **Reputation never blocks story.** It opens side content, prices and perks only (lesson from section 3).
- **Fight-free path:** Prologue, Stand (except Beach road brawl, which gets a fail-forward "call the patrol"
  branch), Kitchens, Sabha, Truth, Seva and Family give a complete game without the Street strand.

### 4.4 Side activities (on the map, repeatable)

| Activity | Today | Change |
|---|---|---|
| **Auto fares (hail)** | Fares exist inside missions and the share-auto job | People flag your auto in the street (`FareStop` + fare figures exist). Levels 1 to 10 with streak bonuses; level 5 unlocks the night-fare multiplier, level 10 a free auto upgrade |
| **Share auto** | `share-auto` job on one route | More routes as the Stand strand advances; your own route once you own a second auto |
| **Courier and lunch rush** | `courier`, `food-delivery`, `medicine-run` | Depots on the map (icon) instead of only the board; contracts at random times like the "fixer" pattern |
| **Ambulance** | 4 ambulance jobs | Seva's ladder; level 5 unlocks a free hospital visit perk |
| **City bus** | 3 bus jobs, `minReputation` | Keep; reputation keeps gating it (it is side content) |
| **Time trials** | stage 5 | 6 trials on real roads (Kathipara loop, Marina, Anna Salai, OMR when built) with medals |
| **Night races** (later) | Wave B in `mission-design.md` | Only after traffic AI allows it; on closed night streets, invented rivals |
| **Seasonal** | `rain` in extras | Monsoon (Nov): flood rescues; Margazhi (Dec): kolam mornings, sabha hops; summer: water tanker |
| **Life** | home, hospital, gym, cinema, mall | Unchanged; cinema shows and gym tie into characters |

### 4.5 The Big Job (heist pattern, Street strand)

Built around stage 9's godown in the Ambattur Industrial Estate. The gang stores the takings from its rackets
there; Durai's plan is to clear them out before turf war breaks.

1. **Scout** (`tail`): follow the gang's goods auto to learn the guard change.
2. **Approach choice** (`choice`, existing): **Quiet** (night, during a power cut; needs the Wave B on-foot stealth)
   or **Loud** (in the day, under cover of a bandh; uses the existing strike zones and stage 9's fight).
3. **Prep** (two per approach): Quiet: borrow a goods auto, get the shutter key copied. Loud: park a getaway
   bike at three points, start a "procession" distraction (dynamic event as an objective).
4. **Crew** (choice): a driver (Raja anna's best driver, or a cheaper newcomer who can stall) and a lookout
   (better lookout takes a bigger cut). Uses the people you met in other strands.
5. **The job** itself: stage 9's objectives plus the approach's extras; payout minus crew cuts.

Until the stealth objective exists, only Loud is offered (fail-safe, data says so).

### 4.6 Progression systems

| System | What it is | Built on |
|---|---|---|
| **City reputation** (நற்பெயர்) 0 to 100 | Unchanged rules; shown on the phone; opens bus jobs, better fares, cheaper repairs | `JobRunner._rep` |
| **Contact trust** 0 to 5 per contact | Rises with each strand mission and medal; opens perks: Raja anna free repairs, Selvi akka food heals, Nirmala lowers wanted by one star once a game day, Divya a free hospital visit, Durai a weapons locker (Street only) | new, pure logic |
| **District renown** | Per district: fares done, missions done, places visited. Renown 3 in a district shows its characters and its businesses for sale | `VisitedDistricts` + counts |
| **Acts** | Act 1 north and centre (Anna Nagar, Perambur, Egmore, Kilpauk), Act 2 south (Mylapore, T. Nagar, Adyar, Velachery), Act 3 the outskirts as the regional world grows (Ambattur, OMR, Pulicat, Chengalpattu). Acts open icons and businesses; **roads are never closed** (the world must stay free to drive) | world data |
| **Time and seasons** | A mission may have `hours` (as jobs have) or a `season`. Outside the window the start ring offers **WAIT** (time-skip with `Life.tick`, like a sleep) instead of making the player wait | `GameClock`, `Life` |
| **Choices** | Flags (exist) also gate missions (`requires_flag`, `blocks_flag`) and change briefs (`briefIf`, exists) and the finale's scenes | `_flags` |
| **Money sinks** | Your own auto (₹2,500), auto upgrades, homes (exist), businesses (below), outfits (exist), crew cuts | |
| **Businesses** (Vice City pattern) | Buy, then finish 2 or 3 business missions to switch on income, paid each game day at sleep. Proposed: **tea kadai** in Flower Bazaar (from Street 6, or bought), **second auto** hired out (Stand), **catering share** (Kitchens), **flower stall** (Lakshmi). Income small (₹100 to ₹400 a day at today's scale) so missions stay the main income | `Life.day()`, `places` sites |
| **Rewards** | money; vehicles (your auto, a bike from Durai, a car after Sabha); outfits (exist, add 4 from strands); safehouses (homes); auto paint and slogans; perks | |
| **Failure** | RETRY from checkpoint or QUIT (exists); after 3 failures at one checkpoint, offer **SKIP** this part at the fail-forward pay (scale 0.5, medal none) | `on_fail`, `_reward_scale` |
| **100 % checklist** | Weighted: strands 45 %, characters 15 %, work ladders 15 % (level 5 in each), heritage journal and collectibles 10 %, businesses and homes 10 %, time trials 5 %. Nothing missable: every choice branch still counts its strand mission | new |
| **Collectibles** | heritage stops (9, exist); auto back-panel slogans painted on walls (original lines, 30); tea kadai stamps (one per kadai type in the places catalog) | culture, places |

### 4.7 The map and HUD

- **Map icons** (letter in a plate, contact colour): R (Raja anna), S (Selvi akka), P (Padma), D (Durai),
  N (Nirmala), V (Seva, Divya), H (home). `?` for characters, a small icon each for work depots, businesses,
  homes for sale, heritage stops. **Filter chips** on the full map (Story, Characters, Work, Property,
  Collectibles), matching roadmap item 12's "full map with layer chips and a place card".
- **Minimap:** only the nearest 3 contact icons and the active target; everything else on the full map.
  `MarkerKind` gets `CONTACT`, `CHARACTER`, `ACTIVITY`, `PROPERTY`, `COLLECTIBLE` with text keys and colours.
- **Place card** (tap an icon): contact name, strand, next mission title, pay, hours, a SET ROUTE button
  (the router exists in `src/app/map_wiring/chennai_router.gd`).
- **Start ring at the contact:** ACTION reads **TALK**; a briefing card (plate style) with the brief, goals and
  START / NOT NOW; later the dialogue box from the story-mode doc. No close-up cameras at first.
- **Phone** (new, small): Messages (contacts text when a mission opens: "Raja anna: one fare in Perambur,
  come to the stand"), Missions (strand progress, replay with medals; replaces the board's Stages tab),
  Work (ladders), Checklist (100 %), Map shortcut. Opens from the pause plates.
- **Mission panel:** "Stage 4 · Parcel run" becomes "Stand 2/6 · Parcel run" (strand title and position).
- All layouts at 915x412 and 1830x824, touch targets per `chennai-game-design`.

### 4.8 Culture and safety rules (AGENTS.md)

- No mission objective with fighting, wanted stars or a weapon inside a peace zone (Kapaleeshwarar today);
  a data test checks every objective's position against `PeaceZones`.
- Gangs, businesses, papers, unions and parties stay invented; a bandh is generic, never a real party's.
  No caste or religion as a conflict. Temples are visited with the temple-visit rules; other faiths' places get
  the same care when added.
- Police are generic with no real insignia (existing rule).
- No children in anything that can hurt; Street strand content stays adult and can be declined.
- Tamil lines as `needs native review` until the owner reviews.

## 5. Module ownership (AGENTS.md)

| Piece | Module | Kind |
|---|---|---|
| `MissionGraph`: strands, `after`, flags, hours, seasons, acts; answers `available(state)`, `next_in(strand)`, `why_locked(id)` | `missions` | pure logic (RefCounted). Gets reputation, hour, day, districts and flags as plain values from `app`; `missions` may use nothing else |
| `ContactBook` (trust, perks), `WorkLadders` (levels, streaks), `Businesses` (income rules), `Completion` (checklist), `PhoneInbox` (messages to show, read state) | `missions` | pure logic |
| `MissionRunner` | `missions` | change: no linear `_first_open()` when a graph is given; play the chosen mission (the `play(id)` path already does this) |
| Overlay data `world_missions.json` | `missions/content/` | data, Godot-only (not baked from TS) |
| Map icons, filter chips, place card, phone screen, briefing card | `ui` | gets rows from `app` |
| Contact standing spots, start rings, WAIT time-skip, income at sleep | `app` (`missions_layer`, new `contacts_layer`) | glue only |
| Peace-zone check of objectives | test using `culture` data | test |
| Characters' standing people | `app` with the cast from `player` | glue |

## 6. Phased plan (each phase playable, tests green)

Every phase: typed GDScript, keys in `en.csv` and `ta.csv`, `python3 tools/i18n/review_table.py`, `./run_tests.sh`
(with the import lock), screenshots in a scratch folder, a handoff section and G-numbers after the highest
(G-576 today). Any changed test expectation is stated with its reason in the commit.

| Phase | What | Player sees | Tests | Size |
|---|---|---|---|---|
| **0. Graph, no behaviour change** | `world_missions.json` + `MissionGraph` + loader in `GameContent`; nothing uses it yet | Nothing | New unit tests: every mission id in content and v2 appears exactly once; no cycles; every mission reachable from the prologue; contacts and characters on the map (content-on-map test); no fight objective in a peace zone; Street strand skippable (a path to the finale exists without it) | Small |
| **1. Open strands** | Runner takes the graph; contacts appear (map icon, ring, TALK, briefing card); strand label on the panel; the board's Stages tab lists strands. Old saves: `completed` ids map 1:1 (ids unchanged), so a player on stage 12 has Prologue, Stand 1 to 3, Kitchens 1 and Street 1 to 5 done | Free choice of what to play | `test_starts_on_first_stage_and_completes_it` becomes "starts with the prologue available" (intended change); `test_every_stage_can_be_completed_by_the_runner` keeps passing via `play(id)`; save migration test (v2 → v3) | Medium |
| **2. Phone, time and retries** | Phone (Messages, Missions with replay, Checklist stub); mission `hours`/`season` with WAIT; SKIP after 3 failures | Texts from contacts, time-skips | Graph hour tests; WAIT advances `GameClock` and `Life` like sleep; SKIP pays 0.5, no medal | Medium |
| **3. Work on the map** | Depots and street hails; ladders with levels and streaks; perks from contact trust; your own auto purchase | Fares everywhere, levels | Ladder unit tests; job runner tests unchanged; hail fares spawn only on loaded ground | Medium |
| **4. Characters** | `?` icons; 4 characters first (Lakshmi, Selva, Joseph sir, tourist couple) reusing existing mechanics | People with chains | Character conditions (time, district renown, flags); on-map tests | Medium (content) |
| **5. Businesses and acts** | Tea kadai, second auto, catering share, flower stall; income at sleep; Act 2 icons | Owning things | Income rules, can't pay twice a day, saved | Medium |
| **6. New strand missions, Big Job, finale** | The proposed new missions per strand; the heist (Loud first, Quiet after stealth); convergence finale reading flags | Strand finales, endings | Each new mission completable by the runner; branch tests for flags | Large (content) |
| **7. 100 % and collectibles** | Checklist weights, slogans, kadai stamps, time trials | Completion | Checklist adds to exactly 100 %; nothing missable (every branch counts) | Small |

Phase 1 is the one that ends the linear stages. Phases 2 to 7 can be reordered by the owner.

## 7. Data formats (sketches)

### 7.1 `src/missions/content/world_missions.json` (new, Godot-only overlay)

```json
{
  "format": "madras-world-missions",
  "version": 1,
  "contacts": [
    {"id": "raja", "name": "Raja anna", "role": "Auto stand leader", "icon": "R", "colour": 16106496,
     "place": {"x": 3467.1, "z": -3142.3, "radius": 4}, "hours": {"from": 5, "to": 23},
     "perks": [{"trust": 2, "id": "free_repair"}]}
  ],
  "strands": [
    {"id": "stand", "title": "The Stand", "contact": "raja", "opens": {"after": ["borrowed-wheels"]},
     "missions": [
       {"id": "auto-shift"},
       {"id": "parcel-run", "after": ["auto-shift"], "message": "Raja anna: three parcels in Chetpet, the boy is sick."},
       {"id": "cross-town", "after": ["parcel-run"]},
       {"id": "hall-ticket", "after": ["cross-town"], "hours": {"from": 6, "to": 9}},
       {"id": "beach-road-brawl", "after": ["hall-ticket"]}
     ]},
    {"id": "street", "title": "Street", "contact": "durai", "adult": true, "skippable": true,
     "opens": {"after": ["parcel-run"]},
     "missions": [{"id": "park-trouble"}, {"id": "bike-thieves", "after": ["park-trouble"]}]}
  ],
  "characters": [
    {"id": "lakshmi", "name": "Lakshmi", "place": {"x": 0, "z": 0, "radius": 4},
     "appears": {"after": ["wrong-number"], "hours": {"from": 6, "to": 12}},
     "missions": [{"id": "planted-chain"}, {"id": "jasmine-rush", "after": ["planted-chain"]}]}
  ],
  "activities": [
    {"id": "hail_fares", "kind": "fares", "vehicle": "auto", "levels": 10, "streak_bonus": 0.1},
    {"id": "ambulance", "kind": "jobs", "jobs": ["ambulance-run", "hospital-transfer", "egmore-transfer"], "levels": 5}
  ],
  "businesses": [
    {"id": "tea-kadai", "name": "Tea kadai", "price": 1500, "income": 200,
     "place": {"site_kind": "tea_kadai", "district": "George Town"},
     "missions": ["kadai-milk-run", "kadai-rival-boiler"], "opens": {"after": ["tea-shop"]}}
  ],
  "acts": [{"id": 1, "districts": ["Anna Nagar", "Perambur", "Egmore", "Kilpauk"]},
           {"id": 2, "opens": {"finales": 2}}],
  "completion": {"strands": 45, "characters": 15, "work": 15, "collectibles": 10, "property": 10, "trials": 5}
}
```

Visible text (names, titles, messages) stays English in this file and is translated with `Tr.src`, as mission
text is today; dialogue lines (if the story-mode proposal is accepted) use keys instead. Lakshmi's position is
a placeholder in this sketch.

New missions themselves go in `missions_v2.json` (same format, new `strand` field) or a `missions_v3.json`, built
from named anchors like the extras, so every new position is checked on the regional world.

### 7.2 Save (save version 3, new section `madras-world-v1`; old sections unchanged)

```json
"madras-world-v1": {
  "trust": {"raja": 2, "selvi": 1},
  "messages": {"read": ["raja.parcel-run"]},
  "ladders": {"hail_fares": {"level": 3, "count": 41, "best_streak": 6}},
  "businesses": {"tea-kadai": {"owned": true, "missions": ["kadai-milk-run"], "paid_day": 12}},
  "characters": {"lakshmi": {"met": true}},
  "collectibles": {"slogans": ["s03", "s17"], "stamps": ["mess"]},
  "auto": {"owned": true, "paint": "green-yellow", "slogan": "s03"},
  "street_declined": false
}
```

- Mission completion stays in `cow-progress-v1.completed` and `extrasDone` (ids unchanged), so the graph reads
  progress from where it is today; no data is moved. Migration v2 → v3 only adds the empty section and
  merges `extrasDone` into the graph's done set.
- Choices stay in `cow-progress-v1.flags`. Reputation stays in `cow-jobs-v1`.
- `madras-world-v1` joins `PROGRESS_KEYS` so NEW GAME clears it.

## 8. Risks

| Risk | What to do |
|---|---|
| Parallel strands break stories that assumed order (stage 13 "word is out that you took the Neela Nandu's money" follows 12) | Order inside a strand stays; cross-strand references only through flags and `briefIf` |
| A content bake from the Three.js game reorders stages | The overlay refers to ids only; a test fails if an id disappears |
| Too many icons on a 915x412 map | Minimap shows 3 nearest; filter chips; screenshot review |
| Hand-placed contact spots on bad ground (inside buildings, off-road) | Content-on-map test before any spot counts; anchor by named place |
| New missions are a large writing load, Tamil review heavier | Phases 1 to 5 reuse the 29 existing missions; new content comes in phase 6, one strand at a time |
| Stealth and races are not built | The Big Job ships Loud first; races wait for traffic AI |

## 9. Decisions for the owner

- **M1. The lead:** adult Kathir (if the திண்ணை teen years are a separate prologue mode) or an unnamed adult driver.
- **M2. Street strand:** keep it optional and skippable (recommended), or required for the finale.
- **M3. Names:** strand titles in Tamil with English subtitles as above, and the contact names (Raja anna, Durai, Nirmala, Divya are new).
- **M4. Phone:** a phone screen (recommended) or keep everything in the pause plates.
- **M5. Order of phases 2 to 7.**

## 10. Not checked

- No game code was changed or run. The mapping comes from the JSON and code; I did not play the missions.
- Positions of proposed contacts other than existing mission starts are not checked on the map.
- Research sources are mostly guides and press; developer statements are rare and are marked "reported".
  Counts quoted from guides vary between sources.

## Sources

- gtabase, GTA San Andreas missions: https://gtabase.com/gta-san-andreas/missions/
- Sportskeeda, San Andreas mission list: https://www.sportskeeda.com/gta/full-gta-san-andreas-mission-list-order
- Sportskeeda, what Rockstar didn't do right in San Andreas: https://www.sportskeeda.com/gta/what-rockstar-right-gta-san-andreas
- GameSpot user review, San Andreas: https://www.gamespot.com/grand-theft-auto-san-andreas/user-reviews/2200-130050/
- PowerPyx, GTA V strangers and freaks: https://www.powerpyx.com/gta-v-all-strangers-freaks-missions/
- gtabase, GTA V strangers: https://gtabase.com/grand-theft-auto-v/strangers/
- Grand Theft Wiki, Strangers and Freaks: https://www.grandtheftwiki.com/Strangers_and_Freaks
- gtabase, GTA V 100 % checklist: https://www.gtabase.com/grand-theft-auto-v/guides/gta-5-100-completion-guide-checklist
- Game Informer, the art of the heist: https://gameinformer.com/games/grand_theft_auto_v/b/xbox360/archive/2013/05/02/the-art-of-the-heist-in-gta-v.aspx
- gta.wiki, heists in GTA V: https://gta.wiki/w/Heists_in_GTA_V
- Destructoid, heist cuts: https://www.destructoid.com/gta-v-guide-how-get-maximum-possible-share-each-heist/
- Inverse, RDR2 honor: https://inverse.com/gaming/red-dead-redemption-honor-system
- Collider, RDR2 honor: https://collider.com/red-dead-2-honor-system/
- GameSpot, RDR2 honor guide: https://www.gamespot.com/articles/red-dead-2-guide-to-honor-how-morality-and-the-hon/1100-6462777
- gtabase, RDR2 strangers: https://www.gtabase.com/red-dead-redemption-2/strangers/
- PC Gamer, Like a Dragon director on side quests: https://www.pcgamer.com/games/rpg/like-a-dragon-series-director-sums-up-why-sidequests-are-essential-to-a-great-rpg-with-a-single-metaphor-a-good-main-dish-alone-will-not-earn-you-a-michelin-star
- Automaton, Infinite Wealth interview: https://automaton-media.com/en/interviews/like-a-dragon-infinite-wealths-sicko-snap-was-created-to-solve-a-very-real-problem-during-development/
- Hardcore Gaming 101, Sleeping Dogs: https://www.hardcoregaming101.net/sleeping-dogs/
- Saints Row wiki, Respect: https://saintsrow.fandom.com/wiki/Respect?curid=4670
- GameSpot, Saints Row feature: https://www.gamespot.com/features/6159581/p-6.html
- Prima, Saints Row: The Third cash and respect: https://primagames.com/eguides/saints-row-the-third-eguide/essentials/game-system/cash-respect-and-rank
- GamePressure, Watch Dogs fixer contracts: https://www.gamepressure.com/watchdogs/ways-to-unlock-and-general-premises/z1645b
- GameSkinny, Watch Dogs side mission rewards: https://www.gameskinny.com/3hant/watch-dogs-guide-side-missions-progression-rewards
- gtabase, Vice City properties: https://gtabase.com/gta-vice-city/properties
- Grand Theft Wiki, assets: https://www.grandtheftwiki.com/Assets
- Sportskeeda, Vice City Stories property: https://widgets.sportskeeda.com/gta/why-gta-6-bring-back-property-management-vice-city-stories
- WhatCulture, checkpoint complaints: https://whatculture.com/gaming/10-huge-video-games-that-screwed-up-basic-things?page=3
- games.gg, open-ended mission design (reported): https://games.gg/news/gta-6-adopts-open-ended-mission-design-to-reduce-failures/
- Engadget, replay from pause menu dropped (reported): https://www.engadget.com/2321965/you-wont-find-this-fan-favorite-feature-in-gta-6/
- gta.wiki, Time: https://gta.wiki/w/Time
- GamePressure, GTA V tips: https://www.gamepressure.com/gtav/general-hints/zd54bb
- CBR, Ghost of Tsushima open world: https://www.cbr.com/ghost-of-tsushima-gets-open-world-right/
- Android Central, Ghost of Tsushima interview: https://www.androidcentral.com/ghost-tsushima-creative-director-interview
- ESPN, how the world of Ghost of Tsushima was made: https://www.espn.com/esports/story/_/id/29524519/how-made-world-ghost-tsushima
