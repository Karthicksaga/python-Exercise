# Godot Chennai: story mode "திண்ணை" (Thinnai)

- **Date:** 27 Nov 2026
- **Status:** Proposed. Design and prototype only; no game code changed.
- **Scope:** a story mode for `godot-chennai/`: opinion, story bible, mission map, sample Tamil scenes, how dialogue fits i18n.
- **Prototype:** https://claude.ai/artifact/Aq64qdNGSikQnS4w4V1FpX (private). Source: `godot-chennai/docs/concept/story/thinnai-prototype.html`.
- **Tamil:** every Tamil line here and in the prototype is written by Claude and is **needs native review**.

**Request (owner):** bring everything together as a story mode that moves the way real life in Chennai does. The lead starts as a teenager and grows up. All dialogue is in Tamil. Side missions are small everyday jobs (deliveries, fetching tea).

## 1. My opinion

**Do it.** It is the best next step for this game. The game has many systems (jobs, fares, transit, temple visit, homes, weather, 21 stages) but nothing that tells the player why to use them. A family story gives each one a reason, and "run to get tea" is something GTA-style games don't have. It is also the part nobody can copy from you.

Two changes I would make to the idea:

1. **Keep fighting out of the story.** The existing gang stages (7 to 15 and the beach-road brawl) stay in free play, for adults. A story about a family in Anna Nagar that turns into a gang war stops feeling like real life. Story conflicts are money, marks, Appa's knee, rain and honesty. No story mission needs a punch or a gun.
2. **Give it one goal you can see.** Paati grew up in a Mylapore house with a thinnai. It was sold. Every tea tip, fare and delivery goes towards one day buying a thinnai house. The game already sells one: the "Old house with a thinnai" (`data/homes/homes.json`), listed in Mylapore, about ₹9,000 in game money.

### Risks, biggest first

| Risk | Why it matters | What to do |
|---|---|---|
| **Teen lead in a game with combat, police and traffic** | The project rule protects children, and the cast and combat code already treat teens as minors (`docs/characters.md`, `src/combat/fight_safety.gd`) | Your decision, section 6 (D1). Decide before any code |
| **The game under the story is not steady yet** | A large merge repair is uncommitted, walk speed and arm swing are being worked on, and `docs/progress.md` records no run on your phone | Finish those and play it on the phone before building chapter 1 |
| **Close-up people** | Conversations put the camera near faces and hands. Pose and animation weak points will show far more than in street play | First version: a dialogue box with a still, wide camera. No close-ups, no lip sync |
| **Tamil quality** | I can draft spoken Chennai Tamil, but I am not a native speaker. Stiff lines would ruin exactly what you want | You review each chapter before it counts as done |
| **No voice** | Players on phones skip long text | At most 2 short lines per box, at most about 8 boxes between actions |
| **Boring walking** | On foot is 2.4 m/s walking and 6.2 m/s running (`docs/progress.md`, G-60). A 1 km walking errand is about 7 minutes of walking | Errands stay within about 250 m of home. Longer trips use bus or Metro with a skip |
| **Scope** | Six chapters is roughly 40 missions and 1,500+ lines in two languages | Build one slice, then one chapter at a time |

### What to build first

**A 15-minute slice of chapter 1, all within about 250 m of home:** wake-up scene, milk errand, tea round for Mari anna, lunch to Appa at the auto stand, Paati's thinnai talk. It needs four new things (dialogue box, standing story characters, the walking tea meter, the teen safety gate) and one new character model. If it is fun on your phone, the rest of the story is worth writing. If it isn't, little is lost.

## 2. Story bible

**Title:** திண்ணை (Thinnai).
**Logline:** Kathir, 17, is waiting for Plus Two results in Anna Nagar. Over seven years of small jobs, Kathir grows into the person who can give Paati a thinnai to sit on again.
**Home:** a rented ground-floor portion, using the game's existing `home` place (Anna Nagar, x 18, z 43).
**Everyone is invented.** No real people, businesses or brands.

### Family and friends

| Character | Who | In the game today | Voice |
|---|---|---|---|
| **கதிர் (Kathir)**, 17 to 24 | Lead. Good with directions and vehicles, average with books | Player model exists; a 17-year-old model is new | Quick, teasing, honest when pushed |
| **முருகன் (Appa)**, 48 | Auto driver. Studied to 10th. Hides a bad knee | Auto; cast `father` / `auto_driver` | Auto-stand Chennai: "என்னடா", dry jokes |
| **வள்ளி (Amma)**, 43 | Stitches blouses at home and runs the money | Cast `mother` | Fast, practical, soft at the right moment |
| **திவ்யா (Akka)**, 22 | Nurse at the game's invented Sugam Hospital | Hospital place; cast `nurse` | Straight talker |
| **கமலா பாட்டி**, 70 | Appa's mother. Grew up in Mylapore | "Paati's check-up" story; cast `elderly_woman` | Older speech: "ராசா", "சாப்ட்டியா" |
| **செல்வா** | Friend, gym-mad | "Selva's gym bet" | Big talk |
| **ரவி** | Friend, cinema-mad | "First day, first show" | "மச்சான்" |
| **மீனா** | Neighbour and sharpest friend; wants to plan cities | New; cast `student_backpack` | Dry, exact |
| **மாரி அண்ணா** | Tea stall owner, the street's job board | New; cast `tea_vendor` | Warm, bargains |
| **லட்சுமி அக்கா** | Jasmine seller | "Hot property" stage; cast `flower_vendor` | Sharp, kind |
| **ஜோசப் சார்** | Retired train driver, neighbour | New; cast `retired_man` | Slow, precise; teaches the train cab |

There are no characters under 13 anywhere in the story. Friends are Kathir's age and follow Kathir's safety rules. No romance arc.

### Chapters

| # | Chapter | Age, season | What changes | Opens |
|---|---|---|---|---|
| 1 | **ரிசல்ட்டுக்கு முன்னாடி** (Before the results) | 17, April and May | Learning the street. Paati's thinnai memory. Appa's knee | Walking, errands, bus and Metro with an adult, temple visit |
| 2 | **மார்க் ஷீட்** (The mark sheet) | 17, May and June, ends on the 18th birthday | A pass, but below the cut-off. **Big choice:** engineering with a loan, evening college with day work, or a mechanic diploma | Study and work path |
| 3 | **முதல் சம்பளம்** (First pay) | 18 and 19 | Two-wheeler and car licence, delivery work, first real salary | Vehicles, courier jobs |
| 4 | **வடகிழக்கு மழை** (Northeast monsoon) | 20, November | The knee gives way. Kathir takes Appa's auto through a flooding city | Auto fares, share auto, flood |
| 5 | **அக்கா கல்யாணம்** (Akka's wedding) | 21 and 22 | Money is tight. A tempting envelope. Divya's wedding | Cab and more jobs |
| 6 | **திண்ணை** (Thinnai) | 23 and 24, Margazhi to Pongal | Buy the Mylapore house. Paati sits down | Ending varies with choices |

The licence ages are how I understand Indian rules (18 for private two-wheelers and cars, older for commercial autos). Please check them.

**Choices that carry forward** (a few flags, not a branching tree): the study path (ch 2, changes which jobs come first in ch 3); whether Kathir kept Appa's knee secret (ch 1, changes the ch 4 scene and who is angry); honesty with the envelope (ch 5); how often Kathir sat with Paati (adds lines to the ending). The plot has one spine; choices change scenes, money and trust ("நற்பெயர்" is the existing reputation).

## 3. Main missions mapped to the game

**Reuse** = runs on a system that exists, with new data and text. **Retarget** = an existing mission with new story, people or places. **New** = needs code or art. "Exists" does not mean tested on a phone. New spots (milk booth, tea stall, auto stand and so on) have no coordinates yet; place them by named place and the content-on-map test.

| Ch | Mission | Real place | System | Work |
|---|---|---|---|---|
| 1 | காலை பால் (morning milk) | Home street | `reach` on foot | Reuse; dialogue new |
| 1 | அப்பா சாப்பாடு (Appa's lunch) | Auto stand near home | `reach`, bag carry pose | Reuse; dialogue and standing character new |
| 1 | பாட்டியோட கோயில் (temple with Paati) | Kapaleeshwarar Temple, Mylapore | Transit, temple visit, peace zone, heritage journal | Reuse; **walking companion new** (a teen rides only beside an adult) |
| 1 | கடற்கரை சாயங்காலம் (beach evening) | Marina, family outing, **no swimming** | Heritage stop, snacks (`life.gd`) | Reuse; companions new |
| 2 | ரிசல்ட் நாள் (results day) | Home street | `reach`, `choice` | Retarget; dialogue choices and flags new |
| 2 | ஃபார்ம் ஓட்டம் (application run) | Egmore | Metro or train, `reach` + time limit | Reuse |
| 3 | லைசென்ஸ் டெஸ்ட் (licence test) | A quiet Anna Nagar road | `reach` with stop + `fragile` as smoothness | Retarget |
| 3 | First delivery shift | Chetpet, Nungambakkam | "Parcel run", "Two-wheel courier" | Retarget |
| 3 | முதல் ஷோ (first show) | Minnal Cinemas (invented) | "First day, first show" | Retarget |
| 4 | அப்பாவோட ஆட்டோ (Appa's auto) | Perambur | "Auto shift" | Retarget |
| 4 | மழை ராத்திரி (rain night): neighbour to hospital | Anna Nagar to Sugam Hospital | `hazard_zone` flood, `fragile` patient (from "Monsoon Night") | Retarget with an auto |
| 4 | Medicine round in the flood | Home district | `reach`, flood, dynamic events | Reuse |
| 5 | Hall Ticket: Kathir drives a student, remembering ch 2 | Greams Road | "Hall Ticket" (the student is an adult) | Retarget |
| 5 | Wrong Number | Mount Road, T. Nagar | `tail` + `choice` | Retarget |
| 5 | அறுபது பேருக்கு சாம்பார் (sambar for Akka's wedding) | Wedding hall | "Sambar for Sixty" | Retarget |
| 5 | முகூர்த்தம் (muhurtham) | Mylapore | "Muhurtham" | Retarget |
| 5 | Joseph sir's lesson (optional) | Suburban line | Train cab | Reuse; story reason for a private lesson needs care so it stays believable (a simulator-style flashback) |
| 6 | பாட்டியோட செக்-அப் (the check-up, grown up) | Home to Sugam Hospital | "Paati's check-up" | Retarget |
| 6 | திண்ணை | Mylapore | Homes: BUY the old house, furnish, kolam | Reuse; ending scene new |

## 4. Side missions: small everyday jobs

Offered by people on the street with an exclamation marker, paid in small tips and trust.

| Side mission | From | Play | System and work |
|---|---|---|---|
| **டீ ரவுண்டு** (tea round) | Mari anna | Carry 4 glasses; running and sharp turns spill | `fragile` exists for vehicles only. **Walking meter new** |
| பால் பாக்கெட் (milk) | Amma | Short timed walk, bring the change | `reach` + time limit |
| பாட்டி மருந்து (medicine) | Paati | Pharmacy and back | Goods hand-over, bag pose |
| இஸ்திரி துணி (ironed clothes) | Ironing cart | Three houses, right bundle to each | Multi-stop goods, on foot (check goods works on foot) |
| தண்ணி கேன் (water can) | Neighbour | Shoulder carry, no running | Shoulder pose exists; speed limit new |
| பிளவுஸ் டெலிவரி (blouse delivery) | Amma | Deliver before the function | `reach` + time limit |
| காப்பி எடுத்துட்டு வா (photocopies) | Meena | Shop, wait, return before the office shuts | `reach`, wait activity new |
| கரண்ட் பில் வரிசை (bill queue) | Appa | Queue; let an elderly person go first or not | `activity` + choice; queue new |
| பூ கூடை (flower basket) | Lakshmi akka | To a temple-street stall, with an adult | Carry pose, transit |
| செல்வா பெட் (gym bet) | Selva (adult chapters) | Existing story | Exists |
| Lunch rush, medicine run | Job board (18+) | Bike | Jobs exist |
| Share auto, cab, Marina evening drive | Job board (20+) | Fares | Jobs exist |

Bus, ambulance and gang content stays in free play. Kathir's story doesn't claim those licences.

**Day rhythm (new, small):** each chapter is a handful of story days with morning, noon, evening and night, using the existing clock. Errands appear when real life would: milk in the morning, tea at 11 and 4, sundal in the evening.

## 5. Dialogue in Tamil

### Style
- Spoken Chennai Tamil in Tamil script, including everyday English words as people say them: ரிசல்ட், லீவு, ஆஸ்பத்திரி.
- Spoken endings (பண்றீங்க, வேணும், இருக்கு, போறேன்), not written Tamil.
- Each character keeps their own register. Chennai slang is warm family and street speech, never a joke about a class of people, and nothing tied to caste or religion.
- Brand words used as common nouns are out: "ஃபோட்டோகாப்பி" or "காப்பி", not the brand people usually say.

### Where the text lives
Today mission text stays English in its JSON and Tamil is found by `Tr.src(english)`. **Dialogue should not use that.** `Tr.src` finds the key by the English text, and the first key wins. Dialogue repeats short English lines ("Okay, ma") that need different Tamil for different speakers, and fixing an English subtitle would silently break the link.

Proposal:
- A new module `src/story/` (pure logic). Story JSON holds ids, speakers, order, choices and flags. **It holds no text.**
- Lines are keys, for example `st.c1.wake.010`, in their own catalogs `assets/i18n/story/c1_en.csv` and `c1_ta.csv` (same `key,text,status` format), which `Tr` loads with the main ones. This keeps the 855-row main catalog and review table readable. `Tr` and the i18n tools need a small change.
- **Tamil is the original; English is the subtitle.**
- A separate **Dialogue** setting: Tamil with English subtitle (default), Tamil, or English. It reads `Tr.lang(key, "ta")` directly, so dialogue can be Tamil while the menus are English. The stacked "Both" mode is not used for dialogue boxes.
- Mission titles and objective labels keep today's rule (English in JSON, `Tr.src`). Nothing existing changes.
- A release with `tamil_reviewed_only` hides unreviewed Tamil, so the story would show in English. **You are the natural reviewer.** Add a per-chapter review sheet: speaker, Tamil, English, tone note, status.
- Tests: the existing missing-key, placeholder and glyph tests extended to story files, plus a layout test that no box exceeds 2 Tamil lines at 915x412.

### Voice
There is no voice plan, so ship text only, with a soft sound per box. Later, you and family or friends could record chapter 1, with their written permission. Lip sync stays out. Synthetic Tamil voices would need a licence check and would likely sound wrong for slang.

### Sample scenes

**1. காலை, வீடு (chapter 1)**

> **அம்மா:** கதிரு... டேய் கதிரு! எழுந்திரிடா. மணி எட்டாச்சு.
> **கதிர்:** ம்ம்... லீவுதானேம்மா. இன்னும் அஞ்சு நிமிஷம்.
> **அம்மா:** பரீட்சை முடிஞ்சு ஒரு வாரம் ஆச்சு. உன் அஞ்சு நிமிஷம் இன்னும் முடியல.
> **பாட்டி:** விடு வள்ளி, புள்ள படிச்சு களைச்சுப் போயிருக்கு.
> **அம்மா:** அத்தை, நீங்க குடுக்கற செல்லம்தான் இதெல்லாம். டேய், பால் தீர்ந்துருச்சு. ஒரு பாக்கெட் வாங்கிட்டு வா.

*"Kathir! Get up, it's eight." "It's the holidays, Ma. Five more minutes." "Exams ended a week ago and your five minutes still haven't." "Leave the child, Valli, all that studying." "This is your spoiling, Athai. The milk's finished. Go get a packet."*

**2. மாரி அண்ணா கடை (chapter 1)**

> **மாரி:** வாடா கதிரு! ரிசல்ட் எப்போ?
> **கதிர்:** ஐயோ அண்ணா, நீங்களுமா? தெருவுல யாரைப் பாத்தாலும் இதே கேள்வி.
> **மாரி:** கேக்காம இருப்பாங்களா? சரி, ஒரு உதவி பண்ணு. தையல் கடைக்கு நாலு டீ போகணும். பையன் இன்னிக்கு வரல.
> **கதிர்:** எவ்ளோ தருவீங்க?
> **மாரி:** பத்து ரூபா, கூடவே ஒரு பன்னு. ஓடாத! டீ சிந்துனா காசு கட்.

**3. ஆட்டோ ஸ்டாண்ட் (chapter 1)**

> **அப்பா:** என்னடா அதிசயம், சார் சாப்பாடு எடுத்துக்கிட்டு வந்திருக்காரு?
> **கதிர்:** அம்மாதான் அனுப்புச்சு. நீங்க மறந்துட்டுப் போயிட்டீங்களாம்.
> **அப்பா:** மறக்கல. காலைலயே ஒரு அவசர சவாரி... ஸ்ஸ்... ஆ...
> **கதிர்:** அப்பா, முட்டி இன்னும் வலிக்குதா?
> **அப்பா:** அதெல்லாம் ஒண்ணுமில்ல. அம்மாகிட்ட எதுவும் சொல்லாத.
> **அப்பா:** ஒண்ணு சொல்றேன் கேளு. ரிசல்ட் என்ன வந்தாலும் பயப்படாத. நான் பத்தாவதோட நின்னவன். இந்த ஆட்டோதான் உங்க ரெண்டு பேரையும் படிக்க வெச்சிருக்கு.

**4. சாயங்காலம், பாட்டி (chapter 1)**

> **பாட்டி:** மயிலாப்பூர்ல எங்க வீட்டு வாசல்ல பெரிய திண்ணை ஒண்ணு இருந்துச்சு. சாயங்காலம் ஆனா பாதித் தெரு அங்கதான் உக்காந்திருக்கும்.
> **கதிர்:** இப்போ அந்த வீடு இருக்கா பாட்டி?
> **பாட்டி:** அது கைவிட்டுப் போயி முப்பது வருஷம் ஆச்சு ராசா. உங்க தாத்தா வைத்தியச் செலவுக்கு வித்துட்டோம்.
> **கதிர்:** ஒரு நாள் உங்களுக்குத் திண்ணை வீடு வாங்கித் தரேன் பாட்டி.
> **பாட்டி:** வாங்கலாம், வாங்கலாம். முதல்ல பால் பாக்கெட்ட ஒழுங்கா வாங்கிட்டு வா.

**5. ரிசல்ட் நாள் (chapter 2)**

> **ரவி:** மச்சான், சைட் ஓபனே ஆகலடா. சுத்திக்கிட்டே இருக்கு.
> **மீனா:** ரெஜிஸ்டர் நம்பர் சொல்லு, என் ஃபோன்ல பாக்கறேன்... வந்துருச்சு.
> **கதிர்:** என்ன ஆச்சு? சீக்கிரம் சொல்லு.
> **மீனா:** பாஸ். நல்ல மார்க்தான். ஆனா நீ ஆசைப்பட்ட காலேஜ் கட்-ஆஃப்க்கு கொஞ்சம் கம்மி.
> **அம்மா:** பாஸ் ஆயிட்டல்ல? அது போதும். வாயத் தொற, ஸ்வீட் எடுத்துக்கோ.
> **திவ்யா:** இன்ஜினியரிங்னா லோன் எடுக்கணும். இல்லன்னா ஈவினிங் காலேஜ், பகல்ல வேலை. நீ என்ன நினைக்கிற?

## 6. Decisions for you

### D1. The teenage lead (needed before any code)
The project rule says children appear only where nothing can hurt them, and never in anything that can be hit, shot or hurt. `child` means under 13, but teens are already kept out of combat casting, and the combat code treats them as minors.

| Option | What it means | Cost |
|---|---|---|
| **A. Safe chapters (recommended)** | Chapters 1 and 2 at 17, protected by one story rule set in code. Kathir turns 18 at the end of chapter 2 | New gate and tests |
| B. Start at 18 | Results day on the 18th birthday. Still a teenager, legally adult | Least work. Loses the school-leaver summer as a minor, though the story survives |
| C. Teen years told, not played | Illustrated memory scenes only; play starts at 18 | Little code, weaker opening |

**What option A must guarantee, in code and tests, whenever the chapter says "teen":**
- The temple peace zone's rule keys applied to the whole city: no violence, no wanted level, no crash effects, no horn, no boarding a vehicle as driver, no TAKE OVER, **no swimming**. Running stays on.
- Beyond those keys: **no weapons, pickups, gang crews or police officers are spawned at all** (not just disarmed); HIT, FIRE, the health bar and stars are hidden.
- The player drives nothing. Rides are bus or train **beside an adult**.
- Traffic can never touch Kathir. AI traffic already receives the walking player as an obstacle (`CityLife._obstacles`), but I have not verified that this guarantees no contact. It needs its own long test, and it may need Kathir kept to footpaths with marked crossings. **If it can't be guaranteed, use option B.**
- No flood or other hazard zones.
- Free play, job board stages and the title menu's other modes can't be entered with the teen lead.
- The gate fails closed: an unknown or missing age setting counts as teen.

If you pick A, the rule in `AGENTS.md` should say so in your words, so no later agent loosens it by accident.

### Others
- **D2.** Story fully without fighting (recommended), with gang stages left in free play.
- **D3.** The name: **திண்ணை**.
- **D4.** Lead: one fixed lead, Kathir (recommended). A choice of lead would double much of the writing and checking.
- **D5.** Temple, faith and culture: the story visits the temple with the existing care rules. Friends or neighbours of other faiths should appear as ordinary people, with the same care for their places.

## 7. New work, listed

| Item | Size | Note |
|---|---|---|
| `src/story/`: chapters, scenes, flags, choices, story days, save section | Medium | Pure logic; `choice` and `SaveStore` sections exist to build on |
| Dialogue box with speaker, subtitle, choices | Small to medium | |
| Standing story characters with TALK on the action button | Medium | Cast and a `talk` clip exist |
| Story catalogs, Dialogue setting, review sheet, tests | Small | |
| Teen safety gate and its tests (option A) | Medium, safety-critical | |
| Walking tea meter | Small | Feed `Stability` from walking |
| Walking companion (Paati, Akka) and riding beside them | Medium to large | Not needed for the slice |
| Kathir at 17 (new model); an adult look | Art | `teen_boy` (16, 1.56 m) can stand in while building |
| New spots near home | Small | Named places plus the content-on-map test |
| Bicycle | Large | **Not needed.** None exists yet (G-488). A nice later add for an adult |
| Family home interior for scenes | Medium | Slice plays scenes at the front door instead |

**Suggested order:** (0) commit the repaired game, finish the movement fix, play it on the phone. (1) D1 to D3. (2) Slice. (3) You review its Tamil and play it. (4) Finish chapter 1, then one chapter at a time.

## 8. Not checked
- No game code was changed or run. The mapping is from the docs and mission data; I did not play the missions.
- Nothing has been checked on a phone. The prototype is a web page that shows the feel and flow, not the game's look.
- Chennai life details (results timing, licence ages, daily rhythm) are from general knowledge and need your eye.
