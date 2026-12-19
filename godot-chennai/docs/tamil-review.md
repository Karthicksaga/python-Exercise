# Tamil review table

Every Tamil string in the game, with its English, for a **native Tamil speaker** to read (decision
G-443). The Tamil was written by Claude, not by a person: **machine Tamil is never shipped
unreviewed**. Until a string is reviewed its status is `needs native review`.

How to review: fix the Tamil of a row in `assets/i18n/ta.csv` (column `text`), set its `status`
to `reviewed`, then run `python3 tools/i18n/review_table.py` to refresh this table. Placeholders
(`{0}`, `{1}`, `{name}`) must stay in the text. Look especially at: station and street names (OSM
and transliterations), the jokes in the cinema and gym texts, words for game things (பொத்தான்
for button, நற்பெயர் for reputation) and politeness: the game speaks to the player as "you"
(நீங்கள்).

A release build can leave the unreviewed rows out (the export feature tag `tamil_reviewed_only`,
or the project setting `chennai/i18n/hide_unreviewed`): the game then shows those texts in
English only.

**2471 Tamil strings, 2471 still need native review, 0 reviewed.**

| key | English | Tamil | status |
|---|---|---|---|
| `about.buildings` | Buildings where OpenStreetMap has none: {0}. | OpenStreetMap-இல் இல்லாத இடங்களில் கட்டடங்கள்: {0}. | needs native review |
| `about.fonts` | Fonts: Barlow Condensed and Noto Sans Tamil, SIL Open Font Licence 1.1. | எழுத்துருக்கள்: Barlow Condensed, Noto Sans Tamil (SIL Open Font Licence 1.1). | needs native review |
| `about.intro` | Madras 24/7 is an original game set in real Chennai. | மெட்ராஸ் 24/7: உண்மையான சென்னையில் நடக்கும் ஒரு புத்தம் புதிய ஆட்டம். | needs native review |
| `about.map` | Map: {0}{1}, ODbL 1.0. Building heights, colours and road widths are estimated where OpenStreetMap has none. | வரைபடம்: {0}{1}, ODbL 1.0. OpenStreetMap-இல் இல்லாத இடங்களில் கட்டடங்களின் உயரம், நிறம், சாலையின் அகலம் ஆகியவை மதிப்பீடுதான். | needs native review |
| `about.map_date` | (map data {0}) | (வரைபடத் தரவு {0}) | needs native review |
| `about.tamil_review` | The Tamil text in this game is still being checked by Tamil speakers, so some lines may read oddly. | இந்த ஆட்டத்தில் உள்ள தமிழ் எழுத்துக்களைத் தமிழ் தெரிந்தவர்கள் இன்னும் சரிபார்த்துக் கொண்டிருக்கிறார்கள்; சில வரிகள் இயல்பாக இல்லாமல் இருக்கலாம். | needs native review |
| `act.board_train` | BOARD THE TRAIN | ரயிலில் ஏறு | needs native review |
| `act.get_in` | GET IN | ஏறு | needs native review |
| `act.take_over` | TAKE OVER | வண்டியைப் பிடி | needs native review |
| `atc.abort_takeoff` | {callsign}, stop immediately, I say again, stop immediately! Takeoff cancelled. | {callsign}, உடனே நிறுத்துங்கள், மீண்டும் சொல்கிறேன், உடனே நிறுத்துங்கள்! புறப்பாடு ரத்து. | needs native review |
| `atc.airline.annam` | Annam | அன்னம் | needs native review |
| `atc.airline.kili` | Kili | கிளி | needs native review |
| `atc.airline.kuyil` | Kuyil | குயில் | needs native review |
| `atc.airline.mayil` | Mayil | மயில் | needs native review |
| `atc.btn.go_around` | GO AROUND | மீண்டும் ஏறு | needs native review |
| `atc.btn.land` | LAND | தரையிறக்கம் | needs native review |
| `atc.btn.pushback` | PUSHBACK | பின்தள்ளல் | needs native review |
| `atc.btn.say_again` | SAY AGAIN | மீண்டும் சொல் | needs native review |
| `atc.btn.takeoff` | TAKEOFF | புறப்பாடு | needs native review |
| `atc.btn.taxi` | TAXI | டாக்ஸி | needs native review |
| `atc.btn.vacate` | VACATE | வெளியேறு | needs native review |
| `atc.callsign` | {airline} {number} | {airline} {number} | needs native review |
| `atc.cleared_land` | {callsign}, wind {wind_dir} at {wind_kt} knots, runway {runway}, cleared to land. | {callsign}, காற்று {wind_dir} திசையில் {wind_kt} நாட்ஸ், ஓடுபாதை {runway}, தரையிறங்க அனுமதி. | needs native review |
| `atc.cleared_takeoff` | {callsign}, wind {wind_dir} at {wind_kt} knots, runway {runway}, cleared for takeoff. | {callsign}, காற்று {wind_dir} திசையில் {wind_kt} நாட்ஸ், ஓடுபாதை {runway}, புறப்பட அனுமதி. | needs native review |
| `atc.continue_approach` | {callsign}, number {n}, continue approach runway {runway}. | {callsign}, நீங்கள் {n}-ஆவது, ஓடுபாதை {runway}-க்கு அணுகுதலைத் தொடருங்கள். | needs native review |
| `atc.cross_runway` | {callsign}, cross runway {runway} without delay. | {callsign}, தாமதமின்றி ஓடுபாதை {runway}-ஐக் கடந்து செல்லுங்கள். | needs native review |
| `atc.extend` | {callsign}, number {n}, extend downwind, expect {delay} seconds delay for runway {runway}. | {callsign}, நீங்கள் {n}-ஆவது, சுற்றை நீட்டுங்கள், ஓடுபாதை {runway}-க்கு சுமார் {delay} வினாடி தாமதம். | needs native review |
| `atc.go_around_ack` | {callsign}, roger, climb on runway {runway} heading, you will be sequenced again. | {callsign}, சரி, ஓடுபாதை {runway} திசையில் ஏறுங்கள், மீண்டும் வரிசையில் சேர்ப்போம். | needs native review |
| `atc.go_around_no_clearance` | {callsign}, go around, no landing clearance yet. Climb on runway {runway} heading. | {callsign}, மேலே ஏறுங்கள், இன்னும் தரையிறங்க அனுமதி இல்லை. ஓடுபாதை {runway} திசையில் ஏறுங்கள். | needs native review |
| `atc.go_around_occupied` | {callsign}, go around, I say again, go around! Runway {runway} is occupied. | {callsign}, மேலே ஏறுங்கள், மீண்டும் சொல்கிறேன், மேலே ஏறுங்கள்! ஓடுபாதை {runway}-இல் வேறு வாகனம் உள்ளது. | needs native review |
| `atc.handoff` | {callsign}, leaving the circuit, frequency change approved. Good day. | {callsign}, சுற்றை விட்டுச் செல்கிறீர்கள், அலைவரிசை மாற்ற அனுமதி. நல்வாழ்த்துகள். | needs native review |
| `atc.hold_short_landing` | {callsign}, hold short runway {runway}, landing traffic. | {callsign}, ஓடுபாதை {runway}-க்கு முன் நில்லுங்கள், ஒரு விமானம் தரையிறங்குகிறது. | needs native review |
| `atc.hold_short_spacing` | {callsign}, hold short runway {runway}, number {n} for departure. | {callsign}, ஓடுபாதை {runway}-க்கு முன் நில்லுங்கள், புறப்பட நீங்கள் {n}-ஆவது. | needs native review |
| `atc.hold_traffic` | {callsign}, hold position, traffic ahead. | {callsign}, இருந்த இடத்திலேயே நில்லுங்கள், முன்னால் வேறு விமானம் உள்ளது. | needs native review |
| `atc.incursion` | {callsign}, runway {runway} is in use and you are on it! Vacate the runway immediately. | {callsign}, பயன்பாட்டில் உள்ள ஓடுபாதை {runway}-இல் இருக்கிறீர்கள்! உடனே ஓடுபாதையை விட்டு வெளியேறுங்கள். | needs native review |
| `atc.line_up` | {callsign}, runway {runway}, line up and wait. | {callsign}, ஓடுபாதை {runway}, வரிசையில் நின்று காத்திருங்கள். | needs native review |
| `atc.next.approach` | Fly the approach to runway {runway} and wait for landing clearance. | ஓடுபாதை {runway}-ஐ நோக்கிப் பறந்து, தரையிறங்கும் அனுமதிக்குக் காத்திருங்கள். | needs native review |
| `atc.next.climb_away` | Climb away from the airport. Ask for landing when you want to come back. | விமான நிலையத்திலிருந்து மேலே ஏறிச் செல்லுங்கள். திரும்பி வர விரும்பும்போது தரையிறங்க அனுமதி கேளுங்கள். | needs native review |
| `atc.next.cross` | Cross the runway now, without stopping. | நிற்காமல் இப்போதே ஓடுபாதையைக் கடந்து செல்லுங்கள். | needs native review |
| `atc.next.go_around` | Full throttle, climb straight ahead, gear and flaps up. The tower will sequence you again. | முழு வேகம், நேராக மேலே ஏறுங்கள், சக்கரங்களையும் இறக்கைத் தட்டுகளையும் உயர்த்துங்கள். கோபுரம் உங்களை மீண்டும் வரிசையில் சேர்க்கும். | needs native review |
| `atc.next.hold` | Hold here and wait for the tower. | இங்கேயே நின்று கோபுரத்தின் அறிவிப்புக்குக் காத்திருங்கள். | needs native review |
| `atc.next.land` | Cleared: land on runway {runway}, then slow down. | அனுமதி கிடைத்தது: ஓடுபாதை {runway}-இல் தரையிறங்கி, வேகத்தைக் குறையுங்கள். | needs native review |
| `atc.next.leave_runway` | You are on a runway without clearance: leave it now. | அனுமதியின்றி ஓடுபாதையில் இருக்கிறீர்கள்: உடனே வெளியேறுங்கள். | needs native review |
| `atc.next.line_up` | Taxi onto runway {runway}, line up on the centre line and wait. | ஓடுபாதை {runway}-க்குள் சென்று, நடுக்கோட்டில் நின்று காத்திருங்கள். | needs native review |
| `atc.next.parked` | Parked. Open the door to get out, or ask for taxi to fly again. | நிறுத்திவிட்டீர்கள். இறங்க கதவைத் திறங்கள், அல்லது மீண்டும் பறக்க டாக்ஸி அனுமதி கேளுங்கள். | needs native review |
| `atc.next.pushback` | Push back from the stand, then ask for taxi. | நிறுத்துமிடத்திலிருந்து பின்னோக்கி வந்து, பிறகு டாக்ஸி அனுமதி கேளுங்கள். | needs native review |
| `atc.next.request_landing` | Ask the tower for landing before you join the approach. | அணுகுதலில் சேரும் முன் கோபுரத்திடம் தரையிறங்க அனுமதி கேளுங்கள். | needs native review |
| `atc.next.request_takeoff` | At the holding point: ask the tower for takeoff. | காத்திருப்பு இடத்தில் இருக்கிறீர்கள்: கோபுரத்திடம் புறப்பட அனுமதி கேளுங்கள். | needs native review |
| `atc.next.request_taxi` | Ask the tower for taxi when you are ready to fly. | பறக்கத் தயாரானதும் கோபுரத்திடம் டாக்ஸி அனுமதி கேளுங்கள். | needs native review |
| `atc.next.takeoff` | Full throttle along the centre line, pull up at rotation speed. | நடுக்கோட்டில் முழு வேகம் கொடுத்து, எழும் வேகம் வந்ததும் மேலே இழுங்கள். | needs native review |
| `atc.next.taxi` | Follow the taxi line to the holding point and stop before runway {runway}. | டாக்ஸி கோட்டைப் பின்பற்றி காத்திருப்பு இடத்துக்குச் சென்று, ஓடுபாதை {runway}-க்கு முன் நில்லுங்கள். | needs native review |
| `atc.next.taxi_gate` | Follow the taxi line to your stand. | டாக்ஸி கோட்டைப் பின்பற்றி உங்கள் நிறுத்துமிடத்துக்குச் செல்லுங்கள். | needs native review |
| `atc.next.vacate` | Slow down and leave the runway at the next exit. | வேகத்தைக் குறைத்து அடுத்த வெளியேறும் வழியில் ஓடுபாதையை விட்டு வெளியேறுங்கள். | needs native review |
| `atc.nothing_to_repeat` | {callsign}, no instruction for you yet, stand by. | {callsign}, உங்களுக்கு இன்னும் அறிவுறுத்தல் இல்லை, காத்திருங்கள். | needs native review |
| `atc.parked` | {callsign}, parked. Shut down when ready. | {callsign}, நிறுத்திவிட்டீர்கள். தயாரானதும் எஞ்சினை அணைக்கலாம். | needs native review |
| `atc.pushback` | {callsign}, push back and start approved. | {callsign}, பின்னோக்கித் தள்ளவும் எஞ்சினைத் தொடங்கவும் அனுமதி. | needs native review |
| `atc.rb.continue` | Continuing approach, number {n}, {callsign}. | அணுகுதலைத் தொடர்கிறோம், {n}-ஆவது, {callsign}. | needs native review |
| `atc.rb.go_around` | Going around, {callsign}. | மேலே ஏறுகிறோம், {callsign}. | needs native review |
| `atc.rb.handoff` | Good day, {callsign}. | நன்றி, வணக்கம், {callsign}. | needs native review |
| `atc.rb.hold` | Holding position, {callsign}. | இருந்த இடத்தில் நிற்கிறோம், {callsign}. | needs native review |
| `atc.rb.hold_short` | Holding short runway {runway}, {callsign}. | ஓடுபாதை {runway}-க்கு முன் நிற்கிறோம், {callsign}. | needs native review |
| `atc.rb.land` | Cleared to land runway {runway}, {callsign}. | ஓடுபாதை {runway}-இல் தரையிறங்க அனுமதி பெற்றோம், {callsign}. | needs native review |
| `atc.rb.line_up` | Lining up and waiting runway {runway}, {callsign}. | ஓடுபாதை {runway}-இல் வரிசையில் நின்று காத்திருக்கிறோம், {callsign}. | needs native review |
| `atc.rb.pushback` | Pushing back, {callsign}. | பின்னோக்கித் தள்ளுகிறோம், {callsign}. | needs native review |
| `atc.rb.takeoff` | Cleared for takeoff runway {runway}, {callsign}. | ஓடுபாதை {runway}-இலிருந்து புறப்பட அனுமதி பெற்றோம், {callsign}. | needs native review |
| `atc.rb.taxi` | Taxiing as cleared, {callsign}. | அனுமதித்தபடி டாக்ஸி செய்கிறோம், {callsign}. | needs native review |
| `atc.rb.vacated` | Runway vacated, {callsign}. | ஓடுபாதையை விட்டு வெளியேறினோம், {callsign}. | needs native review |
| `atc.rb.wilco` | Wilco, {callsign}. | அப்படியே செய்கிறோம், {callsign}. | needs native review |
| `atc.req.go_around` | {tower}, {callsign}, going around. | {tower}, {callsign}, மேலே ஏறுகிறோம். | needs native review |
| `atc.req.landing` | {tower}, {callsign}, inbound, request landing. | {tower}, {callsign}, விமான நிலையத்தை நோக்கி வருகிறோம், தரையிறங்க அனுமதி கேட்கிறோம். | needs native review |
| `atc.req.pushback` | {tower}, {callsign}, request push back and start. | {tower}, {callsign}, பின்னோக்கித் தள்ளவும் எஞ்சினைத் தொடங்கவும் அனுமதி கேட்கிறோம். | needs native review |
| `atc.req.say_again` | {tower}, {callsign}, say again. | {tower}, {callsign}, மீண்டும் சொல்லுங்கள். | needs native review |
| `atc.req.takeoff` | {tower}, {callsign}, holding point runway {runway}, ready for departure. | {tower}, {callsign}, ஓடுபாதை {runway} காத்திருப்பு இடத்தில் இருக்கிறோம், புறப்படத் தயார். | needs native review |
| `atc.req.taxi` | {tower}, {callsign}, request taxi. | {tower}, {callsign}, டாக்ஸி செய்ய அனுமதி கேட்கிறோம். | needs native review |
| `atc.req.vacate` | {tower}, {callsign}, request to vacate the runway. | {tower}, {callsign}, ஓடுபாதையை விட்டு வெளியேற அனுமதி கேட்கிறோம். | needs native review |
| `atc.runway_change` | All stations, runway in use is now {runway}. | அனைவருக்கும்: இப்போது பயன்பாட்டில் உள்ள ஓடுபாதை {runway}. | needs native review |
| `atc.runway_entered` | {callsign}, you entered runway {runway} without clearance. Vacate the runway. | {callsign}, அனுமதியின்றி ஓடுபாதை {runway}-இல் நுழைந்தீர்கள். ஓடுபாதையை விட்டு வெளியேறுங்கள். | needs native review |
| `atc.say_again` | {callsign}, I say again: {text} | {callsign}, மீண்டும் சொல்கிறேன்: {text} | needs native review |
| `atc.taxi_cross_hold` | {callsign}, taxi as cleared, hold short of runway {runway}. | {callsign}, அனுமதித்த வழியில் டாக்ஸி செய்து, ஓடுபாதை {runway}-க்கு முன் நில்லுங்கள். | needs native review |
| `atc.taxi_gate` | {callsign}, taxi to stand {gate}. | {callsign}, நிறுத்துமிடம் {gate}-க்கு டாக்ஸி செய்யுங்கள். | needs native review |
| `atc.taxi_holding` | {callsign}, taxi to holding point runway {runway} and hold short. | {callsign}, ஓடுபாதை {runway} காத்திருப்பு இடத்துக்கு டாக்ஸி செய்து, ஓடுபாதைக்கு முன் நில்லுங்கள். | needs native review |
| `atc.tower_generic` | Tower | கட்டுப்பாட்டுக் கோபுரம் | needs native review |
| `atc.tower_name` | {place} Tower | {place} கட்டுப்பாட்டுக் கோபுரம் | needs native review |
| `atc.traffic_alert` | {callsign}, caution, traffic on runway {runway}. | {callsign}, எச்சரிக்கை, ஓடுபாதை {runway}-இல் வேறு வாகனம் உள்ளது. | needs native review |
| `atc.unable` | {callsign}, unable at this time, stand by. | {callsign}, இப்போது முடியாது, காத்திருங்கள். | needs native review |
| `atc.vacate` | {callsign}, vacate the runway at the next exit, taxi to stand {gate}. | {callsign}, அடுத்த வெளியேறும் வழியில் ஓடுபாதையை விட்டு, நிறுத்துமிடம் {gate}-க்கு டாக்ஸி செய்யுங்கள். | needs native review |
| `atc.vacated` | {callsign}, runway vacated, continue to stand {gate}. | {callsign}, ஓடுபாதையை விட்டு வெளியேறினீர்கள், நிறுத்துமிடம் {gate}-க்குத் தொடருங்கள். | needs native review |
| `brand.clock` | 24/7 | 24/7 | needs native review |
| `brand.name` | MADRAS | மெட்ராஸ் | needs native review |
| `brand.tagline` | CHENNAI, DAY AND NIGHT | சென்னை, இரவும் பகலும் | needs native review |
| `busted.fine` | Fine | அபராதம் | needs native review |
| `busted.no_money` | No money for the fine | அபராதத்துக்குப் பணம் இல்லை | needs native review |
| `busted.released` | You are released outside {0}. | {0} வெளியே விடுவிக்கப்படுகிறீர்கள். | needs native review |
| `busted.station` | the police station | காவல் நிலையம் | needs native review |
| `busted.station_at` | {0} police station | {0} காவல் நிலையம் | needs native review |
| `busted.taken` | Taken by police | காவல்துறை எடுத்துக்கொண்டது | needs native review |
| `busted.title` | Busted | கைது | needs native review |
| `busted.walk_out` | WALK OUT | வெளியே செல் | needs native review |
| `busted.wanted` | Wanted level | தேடப்படும் நிலை | needs native review |
| `busted.weapons` | Weapons | ஆயுதங்கள் | needs native review |
| `c.missions.anna-salai-blackout.brief` | The cyclone has knocked out the power and every signal on Mount Road is dark. Sugam Hospital is running out of oxygen. Take the ambulance to the supplier in Royapettah, load the cylinders, and get them across the city without dropping one: the subways are filling with water. | புயலால் மின்சாரம் போய்விட்டது; மவுண்ட் ரோட்டின் எல்லா சிக்னல்களும் இருட்டில். சுகம் மருத்துவமனையில் ஆக்சிஜன் தீர்ந்துகொண்டிருக்கிறது. ஆம்புலன்ஸை ராயப்பேட்டை விநியோகஸ்தரிடம் கொண்டு சென்று சிலிண்டர்களை ஏற்றி, ஒன்றையும் விழவிடாமல் நகரத்தைக் கடந்து கொண்டு சேருங்கள்: சுரங்கப்பாதைகளில் தண்ணீர் நிரம்புகிறது. | needs native review |
| `c.missions.anna-salai-blackout.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.anna-salai-blackout.goals.early.label` | Arrive with 30 seconds to spare | 30 வினாடிகள் மீதமிருக்க வந்து சேருங்கள் | needs native review |
| `c.missions.anna-salai-blackout.goals.intact.label` | The cylinders over 70% safe | சிலிண்டர்கள் 70%க்கு மேல் பாதுகாப்பாக | needs native review |
| `c.missions.anna-salai-blackout.objectives.0.label` | Get in the ambulance on Anna Salai | அண்ணா சாலையில் ஆம்புலன்ஸில் ஏறுங்கள் | needs native review |
| `c.missions.anna-salai-blackout.objectives.1.label` | Load the oxygen cylinders at the supplier, Royapettah High Road | ராயப்பேட்டை ஹை ரோடு விநியோகஸ்தரிடம் ஆக்சிஜன் சிலிண்டர்களை ஏற்றுங்கள் | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.hazards.0.label` | Flooded subway | வெள்ளம் நிறைந்த சுரங்கப்பாதை | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.hazards.1.label` | Water over the road | சாலை மேல் தண்ணீர் | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.label` | Get the oxygen to Sugam Hospital | ஆக்சிஜனைச் சுகம் மருத்துவமனைக்குக் கொண்டு சேருங்கள் | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.rough.0.label` | pothole | குழி | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.rough.1.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.anna-salai-blackout.objectives.2.rough.2.label` | pothole | குழி | needs native review |
| `c.missions.anna-salai-blackout.title` | Blackout on Anna Salai | அண்ணா சாலையில் மின்தடை | needs native review |
| `c.missions.anna-salai-blackout.where` | Thousand Lights | ஆயிரம் விளக்கு | needs native review |
| `c.missions.bandh-betrayal.brief` | A citywide strike has shut every shop, and the relief camp in T. Nagar has run out of rice. Load the rations in Egmore and get them through. Checkpoints and gangs both own the roads today, and what you did about the dispatcher decides who is waiting for you. | நகரம் முழுவதும் வேலைநிறுத்தம்; எல்லாக் கடைகளும் மூடியுள்ளன. தி. நகர் நிவாரண முகாமில் அரிசி தீர்ந்துவிட்டது. எழும்பூரில் ரேஷன் பொருட்களை ஏற்றி அங்கே சேர்த்துவிடுங்கள். இன்று சாலைகள் சோதனைச் சாவடிகளுக்கும் கும்பல்களுக்கும் சொந்தம்; டிஸ்பேச்சர் விஷயத்தில் நீங்கள் எடுத்த முடிவே யார் உங்களுக்காகக் காத்திருக்கிறார்கள் என்பதைத் தீர்மானிக்கும். | needs native review |
| `c.missions.bandh-betrayal.briefIf.meter_deal` | The dispatcher's men want their cut back. They know the auto. | டிஸ்பேச்சரின் ஆட்கள் தங்கள் பங்கைத் திரும்பக் கேட்கிறார்கள். அவர்களுக்கு அந்த ஆட்டோ தெரியும். | needs native review |
| `c.missions.bandh-betrayal.briefIf.meter_exposed` | The dispatcher has friends at the checkpoints. Expect the police to stop you. | சோதனைச் சாவடிகளில் டிஸ்பேச்சருக்கு நண்பர்கள் உண்டு. காவல்துறை உங்களை நிறுத்தும் என எதிர்பாருங்கள். | needs native review |
| `c.missions.bandh-betrayal.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.bandh-betrayal.goals.first.label` | No retries | மறுமுயற்சி இல்லாமல் | needs native review |
| `c.missions.bandh-betrayal.goals.quick.label` | Finish in 14 minutes | 14 நிமிடங்களில் முடியுங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.0.label` | Get in the goods auto behind the store | கடைக்குப் பின்னால் உள்ள சரக்கு ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.1.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.bandh-betrayal.objectives.1.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.bandh-betrayal.objectives.1.label` | Load the rations at the store's back door, Pantheon Road | பாந்தியன் சாலை, கடையின் பின்வாசலில் ரேஷனை ஏற்றுங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.2.label` | The dispatcher's men block the road: fight them off | டிஸ்பேச்சரின் ஆட்கள் சாலையை மறிக்கிறார்கள்: அவர்களை விரட்டுங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.3.label` | A checkpoint wants to search you: lose the police | சோதனைச் சாவடி உங்களைச் சோதிக்க விரும்புகிறது: காவல்துறையிடமிருந்து தப்புங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.4.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.bandh-betrayal.objectives.4.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.bandh-betrayal.objectives.4.label` | Deliver the rations to the relief camp, Venkatanarayana Road | வெங்கடநாராயணா சாலை நிவாரண முகாமுக்கு ரேஷனை ஒப்படையுங்கள் | needs native review |
| `c.missions.bandh-betrayal.objectives.5.label` | Take the last sack to the school shelter in Chintadripet | கடைசி மூட்டையைச் சிந்தாதிரிப்பேட்டை பள்ளித் தங்குமிடத்துக்குக் கொண்டு செல்லுங்கள் | needs native review |
| `c.missions.bandh-betrayal.title` | The Bandh Betrayal | பந்த் துரோகம் | needs native review |
| `c.missions.bandh-betrayal.where` | Egmore | எழும்பூர் | needs native review |
| `c.missions.beach-tambaram-express.brief` | A thief snatched a sabha's only recording of a concert from Anthony's sister at Park station and jumped on the Tambaram train. Get on the next one, get off at Egmore where a friend has left a motorbike, and catch him on the road before he crosses at Kodambakkam. | பார்க் நிலையத்தில் ஆண்டனியின் சகோதரியிடமிருந்து ஒரு சபாவின் ஒரே கச்சேரிப் பதிவை ஒரு திருடன் பறித்துக்கொண்டு தாம்பரம் ரயிலில் ஏறிவிட்டான். அடுத்த ரயிலில் ஏறுங்கள், நண்பர் மோட்டார் சைக்கிளை வைத்திருக்கும் எழும்பூரில் இறங்குங்கள், அவன் கோடம்பாக்கத்தைக் கடக்கும் முன் சாலையில் பிடியுங்கள். | needs native review |
| `c.missions.beach-tambaram-express.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.beach-tambaram-express.goals.quick.label` | Finish in 12 minutes | 12 நிமிடங்களில் முடியுங்கள் | needs native review |
| `c.missions.beach-tambaram-express.goals.signals.label` | No red lights run on the chase | துரத்தலில் சிவப்பு விளக்கைத் தாண்ட வேண்டாம் | needs native review |
| `c.missions.beach-tambaram-express.objectives.0.label` | Run to Park station | பார்க் நிலையத்துக்கு ஓடுங்கள் | needs native review |
| `c.missions.beach-tambaram-express.objectives.1.label` | Take a Tambaram train to Chennai Egmore | தாம்பரம் ரயிலில் சென்னை எழும்பூருக்குச் செல்லுங்கள் | needs native review |
| `c.missions.beach-tambaram-express.objectives.2.label` | Get on the motorbike outside Egmore station | எழும்பூர் நிலையத்துக்கு வெளியே மோட்டார் சைக்கிளில் ஏறுங்கள் | needs native review |
| `c.missions.beach-tambaram-express.objectives.3.label` | Catch the thief before Kodambakkam | கோடம்பாக்கத்துக்கு முன் திருடனைப் பிடியுங்கள் | needs native review |
| `c.missions.beach-tambaram-express.title` | Beach-Tambaram Express | கடற்கரை–தாம்பரம் விரைவு | needs native review |
| `c.missions.beach-tambaram-express.where` | Park | பூங்கா | needs native review |
| `c.missions.cyclone-lifeline.brief` | The cyclone has made landfall. A cold-chain canister of antivenom and insulin has come in on the last boat to Kasimedu, and the hospital in Adyar has hours of generator left. Motorbike down the coast, auto through blacked-out Triplicane with no map, the train to Guindy because the road bridge is gone, the ambulance over the flooded junctions, and the last stretch on foot through the water. | புயல் கரையைக் கடந்துவிட்டது. விஷமுறிவு மருந்தும் இன்சுலினும் உள்ள குளிர்பதனக் குப்பி காசிமேட்டுக்குக் கடைசிப் படகில் வந்துள்ளது; அடையாறு மருத்துவமனையின் ஜெனரேட்டர் சில மணி நேரமே தாங்கும். கடற்கரை வழியே மோட்டார் சைக்கிள், வரைபடம் இல்லாமல் இருண்ட திருவல்லிக்கேணி வழியே ஆட்டோ, சாலைப் பாலம் போய்விட்டதால் கிண்டிக்கு ரயில், வெள்ளம் சூழ்ந்த சந்திப்புகள் மேல் ஆம்புலன்ஸ், கடைசித் தூரம் தண்ணீரில் நடந்து. | needs native review |
| `c.missions.cyclone-lifeline.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.cyclone-lifeline.goals.quiet.label` | No horn in the hospital zones | மருத்துவமனைப் பகுதிகளில் ஹாரன் வேண்டாம் | needs native review |
| `c.missions.cyclone-lifeline.goals.signals.label` | No red signals, on the road or the railway | சாலையிலும் ரயில் பாதையிலும் சிவப்பு சிக்னலைத் தாண்ட வேண்டாம் | needs native review |
| `c.missions.cyclone-lifeline.objectives.0.label` | Get on the motorbike at the harbour | துறைமுகத்தில் மோட்டார் சைக்கிளில் ஏறுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.1.label` | Collect the canister from the last boat | கடைசிப் படகிலிருந்து குப்பியை வாங்குங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.10.label` | Phase 5: fallen trees block the road. Carry the canister through the water to the gate | கட்டம் 5: விழுந்த மரங்கள் சாலையை மறிக்கின்றன. தண்ணீர் வழியே குப்பியை வாயில் வரை சுமந்து செல்லுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.2.label` | Phase 1: ride the coast road to Napier Bridge | கட்டம் 1: கடற்கரைச் சாலையில் நேப்பியர் பாலம் வரை ஓட்டுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.2.rough.0.label` | pothole | குழி | needs native review |
| `c.missions.cyclone-lifeline.objectives.2.rough.1.label` | pothole | குழி | needs native review |
| `c.missions.cyclone-lifeline.objectives.2.rough.2.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.cyclone-lifeline.objectives.2.rough.3.label` | pothole | குழி | needs native review |
| `c.missions.cyclone-lifeline.objectives.3.label` | Phase 2: switch to the auto waiting at the bridge | கட்டம் 2: பாலத்தில் காத்திருக்கும் ஆட்டோவுக்கு மாறுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.4.label` | Find Egmore station by the street boards: the map is dark | தெருப் பலகைகளைப் பார்த்து எழும்பூர் நிலையத்தைக் கண்டுபிடியுங்கள்: வரைபடம் இருட்டில் | needs native review |
| `c.missions.cyclone-lifeline.objectives.5.label` | Run to the platform | நடைமேடைக்கு ஓடுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.6.label` | Phase 3: take the cab of the Tambaram train | கட்டம் 3: தாம்பரம் ரயிலின் கேபினை எடுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.7.label` | Stop the train at the Guindy mark, within 4 m | கிண்டி குறியிலிருந்து 4 மீட்டருக்குள் ரயிலை நிறுத்துங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.8.label` | Phase 4: get in the ambulance outside Guindy station | கட்டம் 4: கிண்டி நிலையத்துக்கு வெளியே ஆம்புலன்ஸில் ஏறுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.hazards.0.label` | Flooded underpass: the engine will stall | வெள்ளம் நிறைந்த சுரங்கப்பாதை: இன்ஜின் நின்றுவிடும் | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.hazards.1.label` | Water rising at the junction | சந்திப்பில் தண்ணீர் உயர்கிறது | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.hazards.2.label` | Chest-deep water by the gate | வாயிலருகே மார்பளவு தண்ணீர் | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.label` | Drive to the hospital in Adyar: the underpass is flooded, take the high road | அடையாறு மருத்துவமனைக்கு ஓட்டுங்கள்: சுரங்கப்பாதையில் வெள்ளம், மேல் சாலையில் செல்லுங்கள் | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.rough.0.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.rough.1.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.cyclone-lifeline.objectives.9.rough.2.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.cyclone-lifeline.quietZones.0.label` | Hospital zone: no horns | மருத்துவமனைப் பகுதி: ஹாரன் கூடாது | needs native review |
| `c.missions.cyclone-lifeline.quietZones.1.label` | Hospital zone: no horns | மருத்துவமனைப் பகுதி: ஹாரன் கூடாது | needs native review |
| `c.missions.cyclone-lifeline.title` | Cyclone Lifeline | புயல் உயிர்நாடி | needs native review |
| `c.missions.cyclone-lifeline.where` | Kasimedu | காசிமேடு | needs native review |
| `c.missions.emergency-cab.brief` | The rain has stopped the roads and the regular driver of the Tambaram train has not reached Egmore. Ilango from the control room needs someone in the cab now. Stop at Kodambakkam for the stranded people, then bring the train into Guindy and stand it at the mark: the signals are working, and every red one counts. | மழையால் சாலைகள் நின்றுவிட்டன; தாம்பரம் ரயிலின் வழக்கமான ஓட்டுநர் எழும்பூருக்கு வரவில்லை. கட்டுப்பாட்டு அறையிலிருந்து இளங்கோவுக்கு இப்போதே கேபினில் ஒருவர் தேவை. சிக்கித் தவிப்பவர்களுக்காகக் கோடம்பாக்கத்தில் நிறுத்துங்கள், பிறகு ரயிலைக் கிண்டியில் குறியில் நிறுத்துங்கள்: சிக்னல்கள் இயங்குகின்றன, ஒவ்வொரு சிவப்பும் கணக்கில் வரும். | needs native review |
| `c.missions.emergency-cab.goals.first.label` | No retries | மறுமுயற்சி இல்லாமல் | needs native review |
| `c.missions.emergency-cab.goals.quick.label` | Finish in 15 minutes | 15 நிமிடங்களில் முடியுங்கள் | needs native review |
| `c.missions.emergency-cab.goals.signals.label` | No signals passed at danger | அபாய சிக்னலைத் தாண்ட வேண்டாம் | needs native review |
| `c.missions.emergency-cab.objectives.0.label` | Go to Chennai Egmore station | சென்னை எழும்பூர் நிலையத்துக்குச் செல்லுங்கள் | needs native review |
| `c.missions.emergency-cab.objectives.1.label` | Take the cab of the Tambaram train at the platform | நடைமேடையில் தாம்பரம் ரயிலின் கேபினை எடுங்கள் | needs native review |
| `c.missions.emergency-cab.objectives.2.label` | Stop at Kodambakkam for the stranded passengers | சிக்கித் தவிக்கும் பயணிகளுக்காகக் கோடம்பாக்கத்தில் நிறுத்துங்கள் | needs native review |
| `c.missions.emergency-cab.objectives.3.label` | Stand the train at the Guindy mark, within 8 m | கிண்டி குறியிலிருந்து 8 மீட்டருக்குள் ரயிலை நிறுத்துங்கள் | needs native review |
| `c.missions.emergency-cab.title` | Emergency Cab | அவசர கேபின் | needs native review |
| `c.missions.emergency-cab.where` | Chennai Egmore | சென்னை எழும்பூர் | needs native review |
| `c.missions.gst-convoy.brief` | Everything Nirmala has written leads to one armoured van leaving Guindy for the south tonight. Thangaraj, who drove this road for thirty years, has a city bus and a plan: keep the van in sight down GST Road past the airport, get ahead of it at Pallavaram, and block the road with the bus. | நிர்மலா எழுதிய அனைத்தும் இன்றிரவு கிண்டியிலிருந்து தெற்கே புறப்படும் ஒரு கவச வேனை நோக்கியே செல்கின்றன. முப்பது ஆண்டுகள் இந்தச் சாலையில் ஓட்டிய தங்கராஜிடம் ஒரு நகரப் பேருந்தும் ஒரு திட்டமும் உள்ளன: விமான நிலையத்தைத் தாண்டி ஜி.எஸ்.டி. சாலையில் வேனைக் கண்ணில் வைத்திருங்கள், பல்லாவரத்தில் அதை முந்துங்கள், பேருந்தால் சாலையை மறியுங்கள். | needs native review |
| `c.missions.gst-convoy.goals.first.label` | No retries | மறுமுயற்சி இல்லாமல் | needs native review |
| `c.missions.gst-convoy.goals.quick.label` | Finish in 16 minutes | 16 நிமிடங்களில் முடியுங்கள் | needs native review |
| `c.missions.gst-convoy.goals.quiet.label` | No police attention | போலீஸ் கவனம் கூடாது | needs native review |
| `c.missions.gst-convoy.objectives.0.label` | Meet Thangaraj at the bus depot, Guindy | கிண்டி பேருந்து டிப்போவில் தங்கராஜைச் சந்தியுங்கள் | needs native review |
| `c.missions.gst-convoy.objectives.1.label` | Take the city bus | நகரப் பேருந்தை எடுங்கள் | needs native review |
| `c.missions.gst-convoy.objectives.2.label` | Keep up with the armoured van down GST Road | ஜி.எஸ்.டி. சாலையில் கவச வேனுடன் இணையாகச் செல்லுங்கள் | needs native review |
| `c.missions.gst-convoy.objectives.3.label` | The van is boxed in: take down its crew | வேன் சிக்கிக்கொண்டது: அதன் ஆட்களை வீழ்த்துங்கள் | needs native review |
| `c.missions.gst-convoy.title` | GST Road Convoy | ஜி.எஸ்.டி. சாலை வாகன அணி | needs native review |
| `c.missions.gst-convoy.where` | Guindy | கிண்டி | needs native review |
| `c.missions.kasimedu-dawn.brief` | At sunrise the fishing harbour is all boats, ice and shouting, and nobody looks twice at a van loading crates that are not fish. Anthony's boat brought them in without knowing. Stop the men loading them, take their car, and lose the coastal patrol before the Marina. | சூரிய உதயத்தில் மீன்பிடித் துறைமுகம் படகுகள், ஐஸ், கூச்சல் நிறைந்தது; மீன் அல்லாத பெட்டிகளை ஏற்றும் வேனை யாரும் கவனிப்பதில்லை. ஆண்டனியின் படகு தெரியாமல் அவற்றைக் கொண்டு வந்துவிட்டது. ஏற்றுபவர்களைத் தடுங்கள், அவர்களின் காரை எடுங்கள், மெரினாவுக்கு முன் கடலோரக் காவலிடமிருந்து தப்புங்கள். | needs native review |
| `c.missions.kasimedu-dawn.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.kasimedu-dawn.goals.first.label` | No retries | மறுமுயற்சி இல்லாமல் | needs native review |
| `c.missions.kasimedu-dawn.goals.quick.label` | Finish in 9 minutes | 9 நிமிடங்களில் முடியுங்கள் | needs native review |
| `c.missions.kasimedu-dawn.objectives.0.label` | Walk along the harbour to the van | துறைமுகத்தின் ஓரமாக வேனை நோக்கி நடங்கள் | needs native review |
| `c.missions.kasimedu-dawn.objectives.1.label` | Stop the men loading the crates | பெட்டிகளை ஏற்றுபவர்களைத் தடுங்கள் | needs native review |
| `c.missions.kasimedu-dawn.objectives.2.label` | Take their car | அவர்களின் காரை எடுங்கள் | needs native review |
| `c.missions.kasimedu-dawn.objectives.3.label` | Lose the coastal patrol | கடலோரக் காவலிடமிருந்து தப்புங்கள் | needs native review |
| `c.missions.kasimedu-dawn.objectives.4.label` | Leave the car by the Marina and walk away | காரை மெரினா அருகே விட்டுவிட்டு நடந்து செல்லுங்கள் | needs native review |
| `c.missions.kasimedu-dawn.title` | Kasimedu Dawn | காசிமேடு விடியல் | needs native review |
| `c.missions.kasimedu-dawn.where` | Kasimedu | காசிமேடு | needs native review |
| `c.missions.koyambedu-4am.brief` | Four in the morning and the flower vans from the south have already come and gone. Kanmani's crates of jasmine are waiting in Anna Nagar and the market's best hour will not wait for them. On the way in, a syndicate that wants her stall has put men on the lane: do not stop for them. | அதிகாலை நான்கு மணி; தெற்கிலிருந்து வந்த பூ வேன்கள் வந்து போய்விட்டன. கண்மணியின் மல்லிகைப் பெட்டிகள் அண்ணா நகரில் காத்திருக்கின்றன; சந்தையின் சிறந்த நேரம் அவற்றுக்காகக் காத்திருக்காது. வழியில், அவளுடைய கடையைக் குறிவைக்கும் ஒரு கும்பல் சந்தில் ஆட்களை நிறுத்தியுள்ளது: அவர்களுக்காக நிற்காதீர்கள். | needs native review |
| `c.missions.koyambedu-4am.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.koyambedu-4am.goals.early.label` | Reach the stall with a minute to spare | ஒரு நிமிடம் மீதமிருக்கக் கடையை அடையுங்கள் | needs native review |
| `c.missions.koyambedu-4am.goals.quiet.label` | No police attention | போலீஸ் கவனம் கூடாது | needs native review |
| `c.missions.koyambedu-4am.objectives.0.label` | Get in Kanmani's goods auto in Anna Nagar | அண்ணா நகரில் கண்மணியின் சரக்கு ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.koyambedu-4am.objectives.1.label` | Load the jasmine crates on 2nd Avenue | 2வது அவென்யூவில் மல்லிகைப் பெட்டிகளை ஏற்றுங்கள் | needs native review |
| `c.missions.koyambedu-4am.objectives.2.label` | Bring the crates to Kanmani's stall before the market opens | சந்தை திறக்கும் முன் பெட்டிகளைக் கண்மணியின் கடைக்குக் கொண்டு வாருங்கள் | needs native review |
| `c.missions.koyambedu-4am.title` | 4 AM at Koyambedu | கோயம்பேட்டில் அதிகாலை 4 மணி | needs native review |
| `c.missions.koyambedu-4am.where` | Koyambedu | கோயம்பேடு | needs native review |
| `c.missions.master-reel.brief` | Someone has spoiled the cinema's copy of the new film and the first show is at dawn. The studio in Vadapalani has the master reel, and only a motorbike gets through Kodambakkam in time. The reel is old and the can is loose: every breaker and pothole shakes it. | புதிய படத்தின் திரையரங்குப் பிரதியை யாரோ கெடுத்துவிட்டார்கள்; முதல் காட்சி விடியற்காலையில். வடபழனி ஸ்டுடியோவில் மாஸ்டர் ரீல் உள்ளது; நேரத்துக்குள் கோடம்பாக்கத்தைக் கடக்க மோட்டார் சைக்கிளால் மட்டுமே முடியும். ரீல் பழையது, டப்பா தளர்வானது: ஒவ்வொரு வேகத்தடையும் குழியும் அதை உலுக்கும். | needs native review |
| `c.missions.master-reel.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.master-reel.goals.early.label` | Reach the cinema with 45 seconds to spare | 45 வினாடிகள் மீதமிருக்கத் திரையரங்கை அடையுங்கள் | needs native review |
| `c.missions.master-reel.goals.intact.label` | Arrive with the reel over 90% intact | ரீல் 90%க்கு மேல் சேதமின்றி வந்து சேருங்கள் | needs native review |
| `c.missions.master-reel.objectives.0.label` | Get on the motorbike outside the studio | ஸ்டுடியோவுக்கு வெளியே மோட்டார் சைக்கிளில் ஏறுங்கள் | needs native review |
| `c.missions.master-reel.objectives.1.label` | Collect the master reel at the studio gate, Arcot Road | ஆற்காடு சாலை, ஸ்டுடியோ வாயிலில் மாஸ்டர் ரீலை வாங்குங்கள் | needs native review |
| `c.missions.master-reel.objectives.2.label` | Take the reel to Minnal Cinemas before the curtain | காட்சி தொடங்கும் முன் ரீலை மின்னல் திரையரங்குக்குக் கொண்டு செல்லுங்கள் | needs native review |
| `c.missions.master-reel.objectives.2.rough.0.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.master-reel.objectives.2.rough.1.label` | pothole | குழி | needs native review |
| `c.missions.master-reel.objectives.2.rough.2.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.master-reel.objectives.2.rough.3.label` | pothole | குழி | needs native review |
| `c.missions.master-reel.objectives.2.rough.4.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.master-reel.objectives.2.rough.5.label` | pothole | குழி | needs native review |
| `c.missions.master-reel.title` | First Day, First Show | முதல் நாள், முதல் காட்சி | needs native review |
| `c.missions.master-reel.where` | Vadapalani | வடபழனி | needs native review |
| `c.missions.rigged-meter.brief` | Drivers at the Egmore stand are paying a dispatcher for fares that never come, and his meters run fast. Kanmani's cousin is one of them. Take an auto, follow the dispatcher to Perambur without him noticing, and then decide: tell the reporter Nirmala, or take the cut he offers. | எழும்பூர் ஸ்டாண்ட் ஓட்டுநர்கள் ஒருபோதும் வராத சவாரிகளுக்காக ஒரு டிஸ்பேச்சருக்குப் பணம் கொடுக்கிறார்கள்; அவனுடைய மீட்டர்கள் வேகமாக ஓடுகின்றன. கண்மணியின் உறவினரும் அவர்களில் ஒருவர். ஒரு ஆட்டோவை எடுத்து, அவன் கவனிக்காமல் பெரம்பூர் வரை பின்தொடருங்கள்; பிறகு முடிவு செய்யுங்கள்: நிருபர் நிர்மலாவிடம் சொல்வதா, அவன் தரும் பங்கை வாங்குவதா. | needs native review |
| `c.missions.rigged-meter.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.rigged-meter.goals.signals.label` | No red lights run | சிவப்பு விளக்கைத் தாண்ட வேண்டாம் | needs native review |
| `c.missions.rigged-meter.goals.unseen.label` | Never more than 40% suspicion | சந்தேகம் ஒருபோதும் 40%-ஐத் தாண்டக் கூடாது | needs native review |
| `c.missions.rigged-meter.objectives.0.label` | Walk to the auto stand by Egmore station | எழும்பூர் நிலையத்தருகே உள்ள ஆட்டோ ஸ்டாண்டுக்கு நடங்கள் | needs native review |
| `c.missions.rigged-meter.objectives.1.label` | Get in the auto at the stand | ஸ்டாண்டில் ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.rigged-meter.objectives.2.label` | Follow the dispatcher's scooter to Perambur, unseen | டிஸ்பேச்சரின் ஸ்கூட்டரைக் கண்ணில் படாமல் பெரம்பூர் வரை பின்தொடருங்கள் | needs native review |
| `c.missions.rigged-meter.objectives.2.pauses.0.label` | He stops for tea | அவன் டீக்கு நிற்கிறான் | needs native review |
| `c.missions.rigged-meter.objectives.2.pauses.1.label` | He takes a call at the signal | சிக்னலில் அவன் போனில் பேசுகிறான் | needs native review |
| `c.missions.rigged-meter.objectives.3.label` | He counts the drivers' money at the depot. What now? | டிப்போவில் அவன் ஓட்டுநர்களின் பணத்தை எண்ணுகிறான். இப்போது என்ன? | needs native review |
| `c.missions.rigged-meter.objectives.3.options.deal.detail` | Money now. His people will come for it later. | இப்போது பணம். பின்னர் அவனுடைய ஆட்கள் அதைத் தேடி வருவார்கள். | needs native review |
| `c.missions.rigged-meter.objectives.3.options.deal.label` | Take the cut he offers | அவன் தரும் பங்கை வாங்குங்கள் | needs native review |
| `c.missions.rigged-meter.objectives.3.options.expose.detail` | Reputation up, a small reward. He will remember you. | நற்பெயர் உயரும், சிறிய வெகுமதி. அவன் உங்களை மறக்க மாட்டான். | needs native review |
| `c.missions.rigged-meter.objectives.3.options.expose.label` | Tell Nirmala everything | நிர்மலாவிடம் எல்லாவற்றையும் சொல்லுங்கள் | needs native review |
| `c.missions.rigged-meter.objectives.press.label` | Meet Nirmala at the newspaper office, Anna Salai | அண்ணா சாலை செய்தித்தாள் அலுவலகத்தில் நிர்மலாவைச் சந்தியுங்கள் | needs native review |
| `c.missions.rigged-meter.title` | The Rigged Meter | மோசடி மீட்டர் | needs native review |
| `c.missions.rigged-meter.where` | Egmore | எழும்பூர் | needs native review |
| `c.missions.ther-thiruvizha.brief` | The temple car festival has closed half of Mylapore with barricades, drums and thousands of people. An old singer must reach the temple tank with the brass lamps for the evening's music, and the lamps must not be dented. The streets round the temple are a quiet zone: no horn, no fights, no hurry. | தேர் திருவிழாவால் தடுப்புகள், மேளங்கள், ஆயிரக்கணக்கான மக்களுடன் மயிலாப்பூரின் பாதி மூடப்பட்டுள்ளது. மாலைக் கச்சேரிக்கான பித்தளை விளக்குகளுடன் ஒரு வயதான பாடகி கோயில் குளத்தை அடைய வேண்டும்; விளக்குகளில் நெளிவு விழக்கூடாது. கோயிலைச் சுற்றியுள்ள தெருக்கள் அமைதிப் பகுதி: ஹாரன் இல்லை, சண்டை இல்லை, அவசரம் இல்லை. | needs native review |
| `c.missions.ther-thiruvizha.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.ther-thiruvizha.goals.intact.label` | The lamps over 85% intact | விளக்குகள் 85%க்கு மேல் சேதமின்றி | needs native review |
| `c.missions.ther-thiruvizha.goals.quiet.label` | No horn in the temple streets | கோயில் தெருக்களில் ஹாரன் வேண்டாம் | needs native review |
| `c.missions.ther-thiruvizha.objectives.0.label` | Get in the auto on Mandaveli Road | மந்தைவெளி சாலையில் ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.ther-thiruvizha.objectives.1.label` | Pick up the singer and her brass lamps | பாடகியையும் அவருடைய பித்தளை விளக்குகளையும் ஏற்றிக்கொள்ளுங்கள் | needs native review |
| `c.missions.ther-thiruvizha.objectives.2.hazards.0.label` | The procession fills the street | ஊர்வலம் தெருவை நிரப்புகிறது | needs native review |
| `c.missions.ther-thiruvizha.objectives.2.hazards.1.label` | Drums and dancers ahead | முன்னால் மேளமும் நடனக்காரர்களும் | needs native review |
| `c.missions.ther-thiruvizha.objectives.2.label` | Take her through the festival to the temple tank | திருவிழாக் கூட்டத்தின் வழியே அவரைக் கோயில் குளத்துக்கு அழைத்துச் செல்லுங்கள் | needs native review |
| `c.missions.ther-thiruvizha.objectives.2.rough.0.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.ther-thiruvizha.objectives.2.rough.1.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.ther-thiruvizha.quietZones.0.label` | Temple streets: no horns | கோயில் தெருக்கள்: ஹாரன் வேண்டாம் | needs native review |
| `c.missions.ther-thiruvizha.title` | Mylapore Ther Thiruvizha | மயிலாப்பூர் தேர் திருவிழா | needs native review |
| `c.missions.ther-thiruvizha.where` | Mylapore | மயிலாப்பூர் | needs native review |
| `c.missions.thinnai-dawn.brief` | Morning after the storm. Sitting on the thinnai of the old family house in Mylapore, with the dossier in your bag and the money from a year of fares, there is one thing left to decide: what all of it was for. | புயலுக்குப் பிந்தைய காலை. மயிலாப்பூரில் பழைய குடும்ப வீட்டின் திண்ணையில் அமர்ந்திருக்கிறீர்கள்; பையில் ஆவணக் கோப்பும் ஒரு வருடச் சவாரிகளின் பணமும். முடிவு செய்ய ஒன்றுதான் மிச்சம்: இவை அனைத்தும் எதற்காக. | needs native review |
| `c.missions.thinnai-dawn.briefIf.meter_deal` | The dispatcher's money is still in the bag. It feels heavier than it is. | டிஸ்பேச்சரின் பணம் இன்னும் பையில் இருக்கிறது. அது இருப்பதைவிடக் கனமாகத் தோன்றுகிறது. | needs native review |
| `c.missions.thinnai-dawn.briefIf.meter_exposed` | Nirmala has kept your name out of every story so far. | இதுவரை எந்தச் செய்தியிலும் நிர்மலா உங்கள் பெயரைச் சேர்க்கவில்லை. | needs native review |
| `c.missions.thinnai-dawn.objectives.0.label` | Walk to the old family house in Mylapore | மயிலாப்பூரில் உள்ள பழைய குடும்ப வீட்டுக்கு நடங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.1.label` | What was it all for? | இவை அனைத்தும் எதற்காக? | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.dossier.detail` | The whole story goes to print, your name with it. | முழுக் கதையும் அச்சுக்குப் போகும், உங்கள் பெயரோடு. | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.dossier.label` | Give Nirmala the dossier | ஆவணக் கோப்பை நிர்மலாவிடம் கொடுங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.house.detail` | The thinnai stays in the family. | திண்ணை குடும்பத்திடமே இருக்கும். | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.house.label` | Buy back the family house | குடும்ப வீட்டைத் திரும்ப வாங்குங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.union.detail` | Every driver at the stand gets a fair meter. | ஸ்டாண்டில் ஒவ்வொரு ஓட்டுநருக்கும் நேர்மையான மீட்டர். | needs native review |
| `c.missions.thinnai-dawn.objectives.1.options.union.label` | Fund the Perambur auto union | பெரம்பூர் ஆட்டோ சங்கத்துக்கு நிதி கொடுங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.door.label` | Open the door of the house | வீட்டின் கதவைத் திறங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.press.label` | Hand the dossier to Nirmala at the office | அலுவலகத்தில் நிர்மலாவிடம் ஆவணக் கோப்பை ஒப்படையுங்கள் | needs native review |
| `c.missions.thinnai-dawn.objectives.stand.label` | Tell Raja anna at the Perambur stand | பெரம்பூர் ஸ்டாண்டில் ராஜா அண்ணனிடம் சொல்லுங்கள் | needs native review |
| `c.missions.thinnai-dawn.title` | Dawn on the Thinnai | திண்ணையில் விடியல் | needs native review |
| `c.missions.thinnai-dawn.where` | Mylapore | மயிலாப்பூர் | needs native review |
| `cab.doors_green` | Doors closed. Signal green. Proceed. | கதவுகள் மூடின. சிக்னல் பச்சை. செல்லலாம். | needs native review |
| `cab.doors_wait` | Doors closed. Wait for the signal. | கதவுகள் மூடின. சிக்னலுக்குக் காத்திருங்கள். | needs native review |
| `cab.end_map` | End of the line on the map. Score {0}. | வரைபடத்தில் பாதை முடிந்தது. மதிப்பெண் {0}. | needs native review |
| `cab.far` | Stopped far from the mark | குறியிலிருந்து தொலைவில் நின்றீர்கள் | needs native review |
| `cab.good` | Good stop | நல்ல நிறுத்தம் | needs native review |
| `cab.missed` | Missed the stop at {0} | {0} நிறுத்தத்தைத் தவறவிட்டீர்கள் | needs native review |
| `cab.moved_open` | Moved with doors open | கதவு திறந்திருக்கும்போது ரயிலை நகர்த்திவிட்டீர்கள் | needs native review |
| `cab.overran` | Overran the platform | நடைமேடையைத் தாண்டிவிட்டீர்கள் | needs native review |
| `cab.overspeed` | Over the speed limit | வேக வரம்பை மீறினீர்கள் | needs native review |
| `cab.perfect` | Perfect stop | சரியான நிறுத்தம் | needs native review |
| `cab.short` | Stopped short of the mark | குறிக்கு முன்பே நின்றுவிட்டீர்கள் | needs native review |
| `cab.spad` | Signal passed at danger | சிவப்பு சிக்னலைத் தாண்டிவிட்டீர்கள் | needs native review |
| `cab.state.braking` | Braking {0} | பிரேக் {0} | needs native review |
| `cab.state.coasting` | Coasting | தானாக ஓடுகிறது | needs native review |
| `cab.state.done` | End of the line. Score {0} | பாதை முடிந்தது. மதிப்பெண் {0} | needs native review |
| `cab.state.doors` | Doors open. Passengers getting on and off. | கதவுகள் திறந்துள்ளன. பயணிகள் ஏறி இறங்குகிறார்கள். | needs native review |
| `cab.state.power` | Power {0} | இயக்கம் {0} | needs native review |
| `cab.state.standing` | Standing. Raise the lever to move off. | நிற்கிறது. நகர லீவரை உயர்த்துங்கள். | needs native review |
| `cab.stop_error` | {0} ({1}{2} m) | {0} ({1}{2} மீ) | needs native review |
| `char.arts_student.desc` | Sketches the city's old buildings. | நகரின் பழைய கட்டடங்களை வரைபவர். | needs native review |
| `char.arts_student.name` | Meena | மீனா | needs native review |
| `char.arts_student.role` | Arts student | கலை மாணவி | needs native review |
| `char.auto_driver.desc` | Twenty years on Chennai's roads, and a story for every one. | இருபது ஆண்டுகள் சென்னைச் சாலைகளில்; ஒவ்வொன்றுக்கும் ஒரு கதை. | needs native review |
| `char.auto_driver.name` | Murugan | முருகன் | needs native review |
| `char.auto_driver.role` | Auto driver | ஆட்டோ ஓட்டுநர் | needs native review |
| `char.back` | BACK | பின்செல் | needs native review |
| `char.baker.desc` | Fresh buns at five every morning. | தினமும் காலை ஐந்து மணிக்குச் சுடச்சுட பன். | needs native review |
| `char.baker.name` | Joseph | ஜோசப் | needs native review |
| `char.baker.role` | Baker | ரொட்டி சுடுபவர் | needs native review |
| `char.bank_employee_f.desc` | Counts faster than the machine. | இயந்திரத்தை விட வேகமாக எண்ணுவார். | needs native review |
| `char.bank_employee_f.name` | Deepa | தீபா | needs native review |
| `char.bank_employee_f.role` | Bank employee | வங்கி ஊழியர் | needs native review |
| `char.brawler.desc` | Big arms, short temper, soft heart for street dogs. | பெரிய கைகள், குறைந்த பொறுமை, தெரு நாய்களுக்கு இளகிய மனம். | needs native review |
| `char.brawler.name` | Maari | மாரி | needs native review |
| `char.brawler.role` | Brawler | சண்டைக்காரன் | needs native review |
| `char.bus_conductor.desc` | Whistle ready, change counted. | விசில் தயார், சில்லறை எண்ணப்பட்டது. | needs native review |
| `char.bus_conductor.name` | Pandian | பாண்டியன் | needs native review |
| `char.bus_conductor.role` | Bus conductor | பேருந்து நடத்துநர் | needs native review |
| `char.bus_driver.desc` | Steers a city bus through the rush hour. | நெரிசல் நேரத்திலும் நகரப் பேருந்தைச் செலுத்துபவர். | needs native review |
| `char.bus_driver.name` | Velu | வேலு | needs native review |
| `char.bus_driver.role` | Bus driver | பேருந்து ஓட்டுநர் | needs native review |
| `char.cab_driver.desc` | Airport runs and night shifts. | விமான நிலையப் பயணங்களும் இரவுப் பணியும். | needs native review |
| `char.cab_driver.name` | Saravanan | சரவணன் | needs native review |
| `char.cab_driver.role` | Cab driver | கார் ஓட்டுநர் | needs native review |
| `char.changed` | You are now {0} | இப்போது நீங்கள் {0} | needs native review |
| `char.cheat_unknown` | No character by that number or name | அந்த எண்ணிலோ பெயரிலோ கதாபாத்திரம் இல்லை | needs native review |
| `char.choose` | CHOOSE | தேர்ந்தெடு | needs native review |
| `char.coat_woman.desc` | Back from abroad, still wears the coat in Chennai heat. | வெளிநாட்டிலிருந்து திரும்பியவர், சென்னை வெயிலிலும் கோட். | needs native review |
| `char.coat_woman.name` | Shalini | ஷாலினி | needs native review |
| `char.coat_woman.role` | Lady in coat | கோட் அணிந்தவர் | needs native review |
| `char.college_student_f.desc` | Captain of the debate club. | விவாத மன்றத்தின் தலைவி. | needs native review |
| `char.college_student_f.name` | Divya | திவ்யா | needs native review |
| `char.college_student_f.role` | College student | கல்லூரி மாணவி | needs native review |
| `char.college_student_m.desc` | Late for class, never late for cricket. | வகுப்புக்குத் தாமதம், கிரிக்கெட்டுக்கு ஒருபோதும் இல்லை. | needs native review |
| `char.college_student_m.name` | Arun | அருண் | needs native review |
| `char.college_student_m.role` | College student | கல்லூரி மாணவர் | needs native review |
| `char.colours` | Colours | நிறங்கள் | needs native review |
| `char.construction_worker.desc` | Builds the city floor by floor. | நகரத்தை மாடி மாடியாகக் கட்டுபவர். | needs native review |
| `char.construction_worker.name` | Mani | மணி | needs native review |
| `char.construction_worker.role` | Construction worker | கட்டடத் தொழிலாளி | needs native review |
| `char.cyclist.desc` | Pedals the city, rain or shine. | மழையோ வெயிலோ, நகரெங்கும் சைக்கிளில். | needs native review |
| `char.cyclist.name` | Gokul | கோகுல் | needs native review |
| `char.cyclist.role` | Cyclist | சைக்கிள் ஓட்டுபவர் | needs native review |
| `char.delivery_rider.desc` | Knows every short cut between Adyar and Anna Nagar. | அடையாறு முதல் அண்ணா நகர் வரை எல்லாக் குறுக்கு வழிகளும் தெரியும். | needs native review |
| `char.delivery_rider.name` | Senthil | செந்தில் | needs native review |
| `char.delivery_rider.role` | Delivery rider | டெலிவரி ரைடர் | needs native review |
| `char.doctor_f.desc` | On call, always. | எப்போதும் அழைப்புக்குத் தயார். | needs native review |
| `char.doctor_f.name` | Fathima | ஃபாத்திமா | needs native review |
| `char.doctor_f.role` | Doctor | மருத்துவர் | needs native review |
| `char.elderly_man.desc` | Still knows every door number in his old beat. | பழைய பகுதியின் ஒவ்வொரு கதவு எண்ணும் இன்னும் நினைவில். | needs native review |
| `char.elderly_man.name` | Subramani | சுப்பிரமணி | needs native review |
| `char.elderly_man.role` | Retired postman | ஓய்வுபெற்ற தபால்காரர் | needs native review |
| `char.elderly_man_lungi.desc` | Full of stories of old Madras. | பழைய மெட்ராஸ் கதைகளின் களஞ்சியம். | needs native review |
| `char.elderly_man_lungi.name` | Muthu | முத்து | needs native review |
| `char.elderly_man_lungi.role` | Grandfather | தாத்தா | needs native review |
| `char.elderly_woman.desc` | Silk sarees and a sharp wit. | பட்டுப் புடவையும் கூர்மையான நகைச்சுவையும். | needs native review |
| `char.elderly_woman.name` | Kamala | கமலா | needs native review |
| `char.elderly_woman.role` | Grandmother | பாட்டி | needs native review |
| `char.elderly_woman_blue.desc` | Feeds every crow on the terrace. | மொட்டை மாடியில் எல்லாக் காகங்களுக்கும் உணவு. | needs native review |
| `char.elderly_woman_blue.name` | Pushpa | புஷ்பா | needs native review |
| `char.elderly_woman_blue.role` | Grandmother | பாட்டி | needs native review |
| `char.electrician.desc` | Has wired half the neighbourhood. | பாதி அக்கம்பக்கத்துக்கு மின்இணைப்பு கொடுத்தவர். | needs native review |
| `char.electrician.name` | Dinesh | தினேஷ் | needs native review |
| `char.electrician.role` | Electrician | மின் பணியாளர் | needs native review |
| `char.engineering_student.desc` | Fixes anything with wheels. | சக்கரம் உள்ள எதையும் சரிசெய்வார். | needs native review |
| `char.engineering_student.name` | Vignesh | விக்னேஷ் | needs native review |
| `char.engineering_student.role` | Engineering student | பொறியியல் மாணவர் | needs native review |
| `char.facility_staff.desc` | Keeps the whole office running. | முழு அலுவலகத்தையும் இயங்க வைப்பவர். | needs native review |
| `char.facility_staff.name` | Jaya | ஜெயா | needs native review |
| `char.facility_staff.role` | Facility staff | வசதிப் பணியாளர் | needs native review |
| `char.father.desc` | School runs every morning, cricket every evening. | காலையில் பள்ளிப் பயணம், மாலையில் கிரிக்கெட். | needs native review |
| `char.father.name` | Suresh | சுரேஷ் | needs native review |
| `char.father.role` | Father of two | இரு பிள்ளைகளின் தந்தை | needs native review |
| `char.flower_vendor.desc` | Jasmine strings by the temple gate. | கோயில் வாசலில் மல்லிகைச் சரங்கள். | needs native review |
| `char.flower_vendor.name` | Valli | வள்ளி | needs native review |
| `char.flower_vendor.role` | Flower seller | பூ விற்பவர் | needs native review |
| `char.fruit_vendor.desc` | Mangoes in summer, guavas all year. | கோடையில் மாம்பழம், ஆண்டு முழுதும் கொய்யா. | needs native review |
| `char.fruit_vendor.name` | Ayyanar | ஐயனார் | needs native review |
| `char.fruit_vendor.role` | Fruit vendor | பழ வியாபாரி | needs native review |
| `char.health_worker.desc` | Visits every street on her round. | தன் சுற்றில் ஒவ்வொரு தெருவுக்கும் செல்வார். | needs native review |
| `char.health_worker.name` | Malar | மலர் | needs native review |
| `char.health_worker.role` | Health worker | சுகாதாரப் பணியாளர் | needs native review |
| `char.hero.desc` | Home after years away, ready for whatever the city brings. | பல ஆண்டுகள் கழித்து ஊர் திரும்பியவர்; நகரம் தரும் எதற்கும் தயார். | needs native review |
| `char.hero.name` | Vetri | வெற்றி | needs native review |
| `char.hero.role` | Back in Madras | மீண்டும் மெட்ராஸில் | needs native review |
| `char.homemaker.desc` | Runs the house like a ship's captain. | கப்பல் தலைவி போல வீட்டை நடத்துபவர். | needs native review |
| `char.homemaker.name` | Lakshmi | லட்சுமி | needs native review |
| `char.homemaker.role` | Homemaker | இல்லத்தரசி | needs native review |
| `char.hr_professional.desc` | Listens first, speaks second. | முதலில் கேட்பார், பிறகுதான் பேசுவார். | needs native review |
| `char.hr_professional.name` | Sangeetha | சங்கீதா | needs native review |
| `char.hr_professional.role` | HR professional | மனிதவள அலுவலர் | needs native review |
| `char.it_professional_f.desc` | Spreadsheets by day, street food by night. | பகலில் விரிதாள்கள், இரவில் தெரு உணவு. | needs native review |
| `char.it_professional_f.name` | Priya | பிரியா | needs native review |
| `char.it_professional_f.role` | Product analyst | தயாரிப்பு ஆய்வாளர் | needs native review |
| `char.it_professional_m.desc` | Codes by day, explores the city by night. | பகலில் கோடிங், இரவில் நகரச் சுற்றல். | needs native review |
| `char.it_professional_m.name` | Pradeep | பிரதீப் | needs native review |
| `char.it_professional_m.role` | Software engineer | மென்பொருள் பொறியாளர் | needs native review |
| `char.jogger.desc` | Ten kilometres on the beach before breakfast. | காலை உணவுக்கு முன் கடற்கரையில் பத்து கிலோமீட்டர். | needs native review |
| `char.jogger.name` | Ashok | அசோக் | needs native review |
| `char.jogger.role` | Jogger | ஓட்டப் பயிற்சியாளர் | needs native review |
| `char.kurta_man.desc` | Pressed kurta, slow walk, knows every shortcut in the market. | மடிப்பு கலையாத குர்தா, நிதான நடை, சந்தையின் எல்லா குறுக்கு வழியும் தெரிந்தவர். | needs native review |
| `char.kurta_man.name` | Sekar | சேகர் | needs native review |
| `char.kurta_man.role` | Man in kurta | குர்தா அணிந்தவர் | needs native review |
| `char.load_failed` | That character could not be loaded | அந்தக் கதாபாத்திரத்தை ஏற்ற முடியவில்லை | needs native review |
| `char.loading` | Loading… | ஏற்றுகிறது… | needs native review |
| `char.lock.busy` | Stand still and out of a fight to change your character. | கதாபாத்திரத்தை மாற்ற சண்டையின்றி அசையாமல் நில்லுங்கள். | needs native review |
| `char.lock.swimming` | Come out of the water to change your character. | கதாபாத்திரத்தை மாற்ற நீரிலிருந்து வெளியே வாருங்கள். | needs native review |
| `char.lock.vehicle` | Get out of the vehicle to change your character. | கதாபாத்திரத்தை மாற்ற வாகனத்திலிருந்து இறங்குங்கள். | needs native review |
| `char.manager.desc` | Always on a call, always on time. | எப்போதும் அழைப்பில், எப்போதும் நேரத்தில். | needs native review |
| `char.manager.name` | Ramesh | ரமேஷ் | needs native review |
| `char.manager.role` | Manager | மேலாளர் | needs native review |
| `char.middle_aged_man.desc` | Sunday biryani is not negotiable. | ஞாயிறு பிரியாணியில் சமரசமே இல்லை. | needs native review |
| `char.middle_aged_man.name` | Shankar | சங்கர் | needs native review |
| `char.middle_aged_man.role` | Family man | குடும்பத் தலைவர் | needs native review |
| `char.middle_aged_woman.desc` | Knows every shop in T. Nagar. | தி. நகரின் ஒவ்வொரு கடையும் தெரியும். | needs native review |
| `char.middle_aged_woman.name` | Vasanthi | வசந்தி | needs native review |
| `char.middle_aged_woman.role` | Mother of three | மூன்று பிள்ளைகளின் தாய் | needs native review |
| `char.mother.desc` | School bags, office bags, shopping bags. | பள்ளிப் பை, அலுவலகப் பை, கடைப் பை. | needs native review |
| `char.mother.name` | Geetha | கீதா | needs native review |
| `char.mother.role` | Mother | தாய் | needs native review |
| `char.nurse.desc` | Twelve-hour shifts, steady hands. | பன்னிரண்டு மணி நேரப் பணி, உறுதியான கைகள். | needs native review |
| `char.nurse.name` | Anitha | அனிதா | needs native review |
| `char.nurse.role` | Nurse | செவிலியர் | needs native review |
| `char.office_assistant.desc` | Knows where every file is. | ஒவ்வொரு கோப்பும் எங்கே என்று தெரியும். | needs native review |
| `char.office_assistant.name` | Mohan | மோகன் | needs native review |
| `char.office_assistant.role` | Office assistant | அலுவலக உதவியாளர் | needs native review |
| `char.office_employee_m.desc` | Runs on filter coffee and deadlines. | ஃபில்டர் காபியும் காலக்கெடுவும்தான் அவரது எரிபொருள். | needs native review |
| `char.office_employee_m.name` | Ganesh | கணேஷ் | needs native review |
| `char.office_employee_m.role` | Office executive | அலுவலக நிர்வாகி | needs native review |
| `char.pharmacist.desc` | The calm voice behind the medical shop counter. | மருந்துக்கடை கவுண்டரின் அமைதியான குரல். | needs native review |
| `char.pharmacist.name` | Imran | இம்ரான் | needs native review |
| `char.pharmacist.role` | Pharmacist | மருந்தாளர் | needs native review |
| `char.plumber.desc` | Busiest when the monsoon arrives. | பருவமழை வந்தால் அவருக்கு ஓய்வே இல்லை. | needs native review |
| `char.plumber.name` | Ravi | ரவி | needs native review |
| `char.plumber.role` | Plumber | குழாய் பணியாளர் | needs native review |
| `char.police_constable.desc` | Calm, firm and patient, in uniform or out of it. | சீருடையிலும் வெளியிலும் அமைதி, உறுதி, பொறுமை. | needs native review |
| `char.police_constable.name` | Selvam | செல்வம் | needs native review |
| `char.police_constable.role` | Constable | காவலர் | needs native review |
| `char.police_inspector.desc` | Has seen everything twice. | எல்லாவற்றையும் இருமுறை பார்த்தவர். | needs native review |
| `char.police_inspector.name` | Durai | துரை | needs native review |
| `char.police_inspector.role` | Inspector | ஆய்வாளர் | needs native review |
| `char.police_officer.desc` | Twenty years on the beat and still first to the scene. | இருபது ஆண்டுகள் ரோந்து, இன்றும் முதலில் வந்து நிற்பவர். | needs native review |
| `char.police_officer.name` | Karthikeyan | கார்த்திகேயன் | needs native review |
| `char.police_officer.role` | Police officer | காவல் அதிகாரி | needs native review |
| `char.retired_man.desc` | Reads three newspapers before breakfast. | காலை உணவுக்கு முன் மூன்று செய்தித்தாள்கள் படிப்பார். | needs native review |
| `char.retired_man.name` | Natarajan | நடராஜன் | needs native review |
| `char.retired_man.role` | Retired bank clerk | ஓய்வுபெற்ற வங்கி எழுத்தர் | needs native review |
| `char.retired_woman.desc` | Morning music on the radio, always. | காலையில் வானொலியில் இசை, எப்போதும். | needs native review |
| `char.retired_woman.name` | Rukmini | ருக்மிணி | needs native review |
| `char.retired_woman.role` | Retired teacher | ஓய்வுபெற்ற ஆசிரியை | needs native review |
| `char.role_age` | {0} · {1} | {0} · வயது {1} | needs native review |
| `char.sanitation_worker_f.desc` | The street is clean when the city wakes, because of her. | நகரம் விழிக்கும்போது தெரு சுத்தமாக இருப்பது அவரால்தான். | needs native review |
| `char.sanitation_worker_f.name` | Muniyamma | முனியம்மா | needs native review |
| `char.sanitation_worker_f.role` | Sanitation worker | தூய்மைப் பணியாளர் | needs native review |
| `char.saree_woman.desc` | Never late, never flustered, never without an umbrella. | தாமதம் இல்லை, பதற்றம் இல்லை, குடை இல்லாமல் வெளியே இல்லை. | needs native review |
| `char.saree_woman.name` | Nithya | நித்யா | needs native review |
| `char.saree_woman.role` | Woman in saree | புடவை அணிந்தவர் | needs native review |
| `char.security_guard.desc` | Night shift, sharp eyes. | இரவுப் பணி, கூர்மையான பார்வை. | needs native review |
| `char.security_guard.name` | Rajendran | ராஜேந்திரன் | needs native review |
| `char.security_guard.role` | Security guard | பாதுகாவலர் | needs native review |
| `char.shopkeeper_f.desc` | Never forgets a customer's name. | வாடிக்கையாளர் பெயரை மறப்பதே இல்லை. | needs native review |
| `char.shopkeeper_f.name` | Revathi | ரேவதி | needs native review |
| `char.shopkeeper_f.role` | Shopkeeper | கடைக்காரர் | needs native review |
| `char.shopkeeper_m.desc` | His petty shop opens at six sharp. | அவரது பெட்டிக்கடை சரியாக ஆறு மணிக்குத் திறக்கும். | needs native review |
| `char.shopkeeper_m.name` | Raghavan | ராகவன் | needs native review |
| `char.shopkeeper_m.role` | Shopkeeper | கடைக்காரர் | needs native review |
| `char.start` | START | தொடங்கு | needs native review |
| `char.street_shop_owner.desc` | Sells everything except sleep. | தூக்கத்தைத் தவிர எல்லாம் விற்பார். | needs native review |
| `char.street_shop_owner.name` | Kumar | குமார் | needs native review |
| `char.street_shop_owner.role` | Street shop owner | தெருக்கடை உரிமையாளர் | needs native review |
| `char.striped_tee_man.desc` | Striped T-shirt, earphones in, always on the way somewhere. | கோடு போட்ட டீ-சர்ட், காதில் இயர்போன், எப்போதும் எங்கோ கிளம்பியபடி. | needs native review |
| `char.striped_tee_man.name` | Arjun | அர்ஜுன் | needs native review |
| `char.striped_tee_man.role` | Young man | இளைஞன் | needs native review |
| `char.tea_vendor.desc` | The strongest tea on the street, and the latest news. | தெருவின் கடுமையான டீயும் புதிய செய்தியும் அவரிடம். | needs native review |
| `char.tea_vendor.name` | Kannan | கண்ணன் | needs native review |
| `char.tea_vendor.role` | Tea stall owner | டீக்கடை உரிமையாளர் | needs native review |
| `char.teacher_f.desc` | Her old students still visit her. | பழைய மாணவர்கள் இன்னும் அவரைப் பார்க்க வருவார்கள். | needs native review |
| `char.teacher_f.name` | Saroja | சரோஜா | needs native review |
| `char.teacher_f.role` | Teacher | ஆசிரியை | needs native review |
| `char.temple_goer_f.desc` | Kolam at dawn, temple at dusk. | விடியலில் கோலம், அந்தியில் கோயில். | needs native review |
| `char.temple_goer_f.name` | Parvathi | பார்வதி | needs native review |
| `char.temple_goer_f.role` | Temple-goer | கோயில் பக்தர் | needs native review |
| `char.temple_goer_m.desc` | Never misses the evening prayer. | மாலை வழிபாட்டைத் தவறவிடுவதே இல்லை. | needs native review |
| `char.temple_goer_m.name` | Sivaraman | சிவராமன் | needs native review |
| `char.temple_goer_m.role` | Temple-goer | கோயில் பக்தர் | needs native review |
| `char.tiffin_vendor.desc` | Idli and vada ready before sunrise. | சூரிய உதயத்துக்கு முன்பே இட்லி, வடை தயார். | needs native review |
| `char.tiffin_vendor.name` | Bala | பாலா | needs native review |
| `char.tiffin_vendor.role` | Tiffin vendor | டிஃபன் வியாபாரி | needs native review |
| `char.tint.original` | Original colours | அசல் நிறங்கள் | needs native review |
| `char.tint.shade` | Colour set {0} | நிறத் தொகுப்பு {0} | needs native review |
| `char.title` | CHARACTER | கதாபாத்திரம் | needs native review |
| `char.tourist.desc` | Seeing the city with fresh eyes. | புதிய கண்களால் நகரைப் பார்ப்பவர். | needs native review |
| `char.tourist.name` | Vikram | விக்ரம் | needs native review |
| `char.tourist.role` | Traveller | பயணி | needs native review |
| `char.traffic_police.desc` | Keeps the junction moving in any weather. | எந்த வானிலையிலும் சந்திப்பை நகர வைப்பவர். | needs native review |
| `char.traffic_police.name` | Anbu | அன்பு | needs native review |
| `char.traffic_police.role` | Traffic officer | போக்குவரத்துக் காவலர் | needs native review |
| `char.vegetable_vendor.desc` | At the market before it opens. | சந்தை திறக்கும் முன்பே அங்கே இருப்பார். | needs native review |
| `char.vegetable_vendor.name` | Selvi | செல்வி | needs native review |
| `char.vegetable_vendor.role` | Vegetable vendor | காய்கறி வியாபாரி | needs native review |
| `char.woman_traditional.desc` | Rehearses with her students every evening. | தினமும் மாலையில் மாணவர்களுடன் பயிற்சி. | needs native review |
| `char.woman_traditional.name` | Ponni | பொன்னி | needs native review |
| `char.woman_traditional.role` | Dance teacher | நடன ஆசிரியை | needs native review |
| `char.working_professional_f.desc` | Takes the suburban train every day. | தினமும் புறநகர் ரயிலில் பயணம். | needs native review |
| `char.working_professional_f.name` | Kavitha | கவிதா | needs native review |
| `char.working_professional_f.role` | Working professional | பணிபுரியும் பெண் | needs native review |
| `char.young_man.desc` | Weekend rides along the coast road. | வார இறுதியில் கடற்கரைச் சாலைப் பயணம். | needs native review |
| `char.young_man.name` | Naveen | நவீன் | needs native review |
| `char.young_man.role` | Young man | இளைஞர் | needs native review |
| `char.young_professional_f.desc` | New job, new city, no fear. | புது வேலை, புது நகரம், பயமே இல்லை. | needs native review |
| `char.young_professional_f.name` | Nandhini | நந்தினி | needs native review |
| `char.young_professional_f.role` | Young professional | இளம் பணியாளர் | needs native review |
| `char.young_woman.desc` | Weekend photographer of the city's corners. | வார இறுதியில் நகரின் மூலைகளைப் படம் பிடிப்பவர். | needs native review |
| `char.young_woman.name` | Swathi | சுவாதி | needs native review |
| `char.young_woman.role` | Young woman | இளம்பெண் | needs native review |
| `cheat.activated` | Cheat activated | குறியீடு செயல்பட்டது | needs native review |
| `cheat.call` | CALL | அழை | needs native review |
| `cheat.calling` | Calling... | அழைக்கிறது... | needs native review |
| `cheat.cat.missions` | Missions | பணிகள் | needs native review |
| `cheat.cat.player` | Player | ஆட்டக்காரர் | needs native review |
| `cheat.cat.spawn` | Spawn | உருவாக்கு | needs native review |
| `cheat.cat.teleport` | Teleport | இடம் மாற்று | needs native review |
| `cheat.cat.time` | Time of day | நாளின் நேரம் | needs native review |
| `cheat.cat.vehicles` | Vehicles | வாகனங்கள் | needs native review |
| `cheat.cat.wanted` | Police | காவல்துறை | needs native review |
| `cheat.cat.weapons` | Weapons | ஆயுதங்கள் | needs native review |
| `cheat.cat.weather` | Weather | வானிலை | needs native review |
| `cheat.cat.world` | World | உலகம் | needs native review |
| `cheat.d.ammo` | Refills the ammo of every gun you carry. | உங்கள் துப்பாக்கிகளின் தோட்டாக்களை நிரப்பும். | needs native review |
| `cheat.d.armor` | Extra protection against hits (needs the armour system). | அடிகளுக்கு எதிரான கூடுதல் பாதுகாப்பு (கவச அமைப்பு தேவை). | needs native review |
| `cheat.d.backup` | Calls police officers to fight beside you (needs the ally system). | உங்களுடன் சேர்ந்து போராட காவலர்களை அழைக்கும் (உதவி அமைப்பு தேவை). | needs native review |
| `cheat.d.character` | LOOK: the next character. LOOK and a number (LOOK7) or a first name (LOOKMURUGAN) picks one. | LOOK: அடுத்த கதாபாத்திரம். LOOK உடன் ஒரு எண் (LOOK7) அல்லது பெயர் (LOOKMURUGAN) சேர்த்தால் அவரைத் தேர்ந்தெடுக்கும். | needs native review |
| `cheat.d.clear` | Stops the rain. | மழையை நிறுத்தும். | needs native review |
| `cheat.d.dawn` | Sets the clock to 05:45. | கடிகாரத்தை 05:45 க்கு மாற்றும். | needs native review |
| `cheat.d.day` | Sets the clock to 09:00. | கடிகாரத்தை 09:00 க்கு மாற்றும். | needs native review |
| `cheat.d.dusk` | Sets the clock to 18:15. | கடிகாரத்தை 18:15 க்கு மாற்றும். | needs native review |
| `cheat.d.explode_nearby` | Blows up the parked vehicles round you (not the one you drive). | உங்களைச் சுற்றி நிறுத்திய வாகனங்களை வெடிக்கச் செய்யும் (நீங்கள் ஓட்டுவதைத் தவிர). | needs native review |
| `cheat.d.explodecar` | Destroys your vehicle at once, with fire and a blast. | வாகனத்தை உடனே அழிக்கும்: தீயும் வெடிப்பும். | needs native review |
| `cheat.d.fastcar` | Toggles: the vehicle you drive gets a stronger engine and a higher top speed. | மாற்று: ஓட்டும் வாகனத்துக்கு வலுவான இயந்திரமும் அதிக வேகமும். | needs native review |
| `cheat.d.firepower` | Toggles: your guns never run dry. | மாற்று: உங்கள் துப்பாக்கிகளில் தோட்டா தீராது. | needs native review |
| `cheat.d.flipcar` | Stands your vehicle back on its wheels. | வாகனத்தை மீண்டும் சக்கரங்களில் நிறுத்தும். | needs native review |
| `cheat.d.fly` | Toggles: fly where you look through walls. Jump goes up, crouch goes down. | மாற்று: பார்க்கும் திசையில் சுவர்களையும் தாண்டிப் பறக்கலாம். | needs native review |
| `cheat.d.godmode` | Toggles: nothing can hurt you or knock you out; your vehicle stays clean. | மாற்று: உங்களை எதுவும் காயப்படுத்தாது; வாகனமும் சேதமடையாது. | needs native review |
| `cheat.d.guns` | Gives the bat, pistol, shotgun and SMG with full ammo. | மட்டை, துப்பாக்கிகள் அனைத்தும் முழு தோட்டாக்களுடன். | needs native review |
| `cheat.d.health` | Restores your health to 100. | உங்கள் ஆரோக்கியத்தை 100 ஆக்கும். | needs native review |
| `cheat.d.kaapi` | Run twice as fast for a minute. | ஒரு நிமிடம் இரு மடங்கு வேகத்தில் ஓடுங்கள். | needs native review |
| `cheat.d.kill_nearby` | Knocks out every armed fighter near you (not walkers). | அருகிலுள்ள ஆயுதமேந்திய சண்டையிடுவோரை வீழ்த்தும் (நடப்பவர்களை அல்ல). | needs native review |
| `cheat.d.lowgrav` | Toggles: high jumps and slow falls. | மாற்று: உயரமாகத் தாவலாம். | needs native review |
| `cheat.d.money` | Adds Rs 10,000. | ரூ 10,000 சேர்க்கும். | needs native review |
| `cheat.d.night` | Sets the clock to 22:00. | கடிகாரத்தை 22:00 க்கு மாற்றும். | needs native review |
| `cheat.d.nitro` | A 6 second burst of power for the vehicle you drive. | ஓட்டும் வாகனத்துக்கு 6 விநாடி கூடுதல் சக்தி. | needs native review |
| `cheat.d.noon` | Sets the clock to 12:30. | கடிகாரத்தை 12:30 க்கு மாற்றும். | needs native review |
| `cheat.d.nopolice` | Toggles: crimes never raise the wanted level. | மாற்று: குற்றங்கள் தேடப்படும் நிலையை உயர்த்தாது. | needs native review |
| `cheat.d.nowanted` | Clears the wanted level and sends the police away. | தேடப்படும் நிலையை நீக்கி காவல்துறையை அனுப்பும். | needs native review |
| `cheat.d.peds_none` | No walkers or crowds. | நடப்பவர்களும் கூட்டமும் இல்லை. | needs native review |
| `cheat.d.peds_normal` | Walkers and crowds as usual. | நடப்பவர்களும் கூட்டமும் வழக்கம்போல். | needs native review |
| `cheat.d.rain` | Makes it rain. | மழை பெய்யும். | needs native review |
| `cheat.d.repaircar` | Removes the dents and smoke from your vehicle. | வாகனத்தின் பள்ளங்களையும் புகையையும் நீக்கும். | needs native review |
| `cheat.d.rich` | Adds Rs 1,000,000. | ரூ 10,00,000 சேர்க்கும். | needs native review |
| `cheat.d.riot` | Every grown-up nearby starts a brawl (needs the riot system). | அருகிலுள்ள பெரியவர்கள் அனைவரும் சண்டையிடுவர் (கலவர அமைப்பு தேவை). | needs native review |
| `cheat.d.skipmission` | Counts the current mission part as done (half pay, no medal). | தற்போதைய பணிப் பகுதி முடிந்ததாகக் கணக்கிடும் (பாதி ஊதியம், பதக்கம் இல்லை). | needs native review |
| `cheat.d.slowmo` | Toggles: the game runs at 30 % speed. | மாற்று: ஆட்டம் 30 % வேகத்தில் ஓடும். | needs native review |
| `cheat.d.spawn` | Parks one in front of you, ready to get in. | உங்கள் முன் ஒன்றை நிறுத்தும்; ஏறலாம். | needs native review |
| `cheat.d.storm` | Thunder and heavy rain (needs the storm weather). | இடியும் கனமழையும் (புயல் வானிலை தேவை). | needs native review |
| `cheat.d.suicide` | Takes all your health: tests the knock-out and hospital flow. | உங்கள் ஆரோக்கியம் முழுவதும் போகும்: மருத்துவமனை வழியைச் சோதிக்க. | needs native review |
| `cheat.d.superpunch` | Toggles: every punch knocks people flat (needs the melee setting). | மாற்று: ஒவ்வொரு குத்தும் வீழ்த்தும் (குத்து அமைப்பு தேவை). | needs native review |
| `cheat.d.timefast` | A game hour passes in 12 seconds. | ஒரு விளையாட்டு மணி 12 விநாடியில் கடக்கும். | needs native review |
| `cheat.d.timenormal` | Back to the normal pace of the day. | நாள் மீண்டும் சாதாரண வேகத்தில். | needs native review |
| `cheat.d.timestop` | The time of day stays as it is. | நாளின் நேரம் மாறாமல் இருக்கும். | needs native review |
| `cheat.d.tp` | Teleports you there. | உங்களை அங்கு அனுப்பும். | needs native review |
| `cheat.d.traffic_high` | As much traffic as the streets allow. | தெருக்கள் அனுமதிக்கும் அளவு போக்குவரத்து. | needs native review |
| `cheat.d.traffic_low` | At most four vehicles on the road at a time. | ஒரே நேரத்தில் நான்கு வாகனங்கள் மட்டும். | needs native review |
| `cheat.d.traffic_none` | Empty streets. | வெறுமையான தெருக்கள். | needs native review |
| `cheat.d.train` | Brings a train to you (needs the train spawner). | உங்களிடம் ஒரு ரயிலை வரவழைக்கும் (ரயில் அமைப்பு தேவை). | needs native review |
| `cheat.d.unbreakable` | Toggles: the vehicle you drive takes no damage and never burns. | மாற்று: ஓட்டும் வாகனம் சேதமடையாது, எரியாது. | needs native review |
| `cheat.d.unlockall` | All weapons, full ammo, full health and Rs 100,000 for the shops. | எல்லா ஆயுதங்கள், முழு தோட்டாக்கள், முழு ஆரோக்கியம், கடைகளுக்கு ரூ 1,00,000. | needs native review |
| `cheat.d.wanted_1` | Sets the wanted level to 1 stars: the police respond. | தேடப்படும் நிலையை 1 நட்சத்திரமாக்கும்: காவல்துறை வரும். | needs native review |
| `cheat.d.wanted_2` | Sets the wanted level to 2 stars: the police respond. | தேடப்படும் நிலையை 2 நட்சத்திரமாக்கும்: காவல்துறை வரும். | needs native review |
| `cheat.d.wanted_3` | Sets the wanted level to 3 stars: the police respond. | தேடப்படும் நிலையை 3 நட்சத்திரமாக்கும்: காவல்துறை வரும். | needs native review |
| `cheat.d.wanted_4` | Sets the wanted level to 4 stars: the police respond. | தேடப்படும் நிலையை 4 நட்சத்திரமாக்கும்: காவல்துறை வரும். | needs native review |
| `cheat.d.wanted_5` | Sets the wanted level to 5 stars: the police respond. | தேடப்படும் நிலையை 5 நட்சத்திரமாக்கும்: காவல்துறை வரும். | needs native review |
| `cheat.delete` | DEL | அழி | needs native review |
| `cheat.disabled` | Cheats are off in Settings | அமைப்புகளில் குறியீடுகள் நிறுத்தப்பட்டுள்ளன | needs native review |
| `cheat.failed` | Could not do that here | இங்கே செய்ய முடியவில்லை | needs native review |
| `cheat.field_hint` | Dial a number | எண்ணை அழையுங்கள் | needs native review |
| `cheat.hangup` | HANG UP | வை | needs native review |
| `cheat.hints` | Show cheat hints: {0} | குறிப்புகளைக் காட்டு: {0} | needs native review |
| `cheat.n.ammo` | Full ammo | முழு தோட்டாக்கள் | needs native review |
| `cheat.n.armor` | Body armour | கவசம் | needs native review |
| `cheat.n.backup` | Police backup | காவல் உதவி | needs native review |
| `cheat.n.character` | Change character | கதாபாத்திரம் மாற்று | needs native review |
| `cheat.n.clear` | Weather: clear | வானிலை: தெளிவு | needs native review |
| `cheat.n.dawn` | Time: Dawn | நேரம்: விடியல் | needs native review |
| `cheat.n.day` | Time: Morning | நேரம்: காலை | needs native review |
| `cheat.n.dusk` | Time: Dusk | நேரம்: அந்தி | needs native review |
| `cheat.n.explode_nearby` | Explode nearby vehicles | அருகிலுள்ள வாகனங்களை வெடிக்கச் செய் | needs native review |
| `cheat.n.explodecar` | Explode vehicle | வாகனத்தை வெடிக்கச் செய் | needs native review |
| `cheat.n.fastcar` | Fast car | வேகமான வாகனம் | needs native review |
| `cheat.n.firepower` | Endless ammo | தீராத தோட்டாக்கள் | needs native review |
| `cheat.n.flipcar` | Flip upright | நிமிர்த்து | needs native review |
| `cheat.n.fly` | Fly (no clip) | பறக்க (தடையின்றி) | needs native review |
| `cheat.n.godmode` | Leave me alone | என்னை விடுங்கள் | needs native review |
| `cheat.n.guns` | All weapons | எல்லா ஆயுதங்களும் | needs native review |
| `cheat.n.health` | Full health | முழு ஆரோக்கியம் | needs native review |
| `cheat.n.kaapi` | Kaapi Rush | காபி வேகம் | needs native review |
| `cheat.n.kill_nearby` | Down nearby fighters | அருகிலுள்ள சண்டையிடுவோரை வீழ்த்து | needs native review |
| `cheat.n.lowgrav` | Low gravity | குறைந்த ஈர்ப்பு | needs native review |
| `cheat.n.money` | Money: Rs 10,000 | பணம்: ரூ 10,000 | needs native review |
| `cheat.n.night` | Time: Night | நேரம்: இரவு | needs native review |
| `cheat.n.nitro` | Nitro | நைட்ரோ | needs native review |
| `cheat.n.noon` | Time: Noon | நேரம்: நண்பகல் | needs native review |
| `cheat.n.nopolice` | No police | காவல் இல்லை | needs native review |
| `cheat.n.nowanted` | Clear wanted level | தேடலை நீக்கு | needs native review |
| `cheat.n.peds_none` | Pedestrians: none | பாதசாரிகள்: இல்லை | needs native review |
| `cheat.n.peds_normal` | Pedestrians: normal | பாதசாரிகள்: சாதாரணம் | needs native review |
| `cheat.n.rain` | Weather: rain | வானிலை: மழை | needs native review |
| `cheat.n.repaircar` | Repair vehicle | வாகனத்தைச் சரிசெய் | needs native review |
| `cheat.n.rich` | Money: Rs 1,000,000 | பணம்: ரூ 10,00,000 | needs native review |
| `cheat.n.riot` | Everyone fights | எல்லோரும் சண்டை | needs native review |
| `cheat.n.skipmission` | Skip this part | இந்தப் பகுதியைத் தவிர் | needs native review |
| `cheat.n.slowmo` | Slow motion | மெதுவான இயக்கம் | needs native review |
| `cheat.n.spawn_ambulance` | Spawn: Ambulance | உருவாக்கு: ஆம்புலன்ஸ் | needs native review |
| `cheat.n.spawn_auto` | Spawn: Auto-rickshaw | உருவாக்கு: ஆட்டோ | needs native review |
| `cheat.n.spawn_bus` | Spawn: City bus | உருவாக்கு: நகரப் பேருந்து | needs native review |
| `cheat.n.spawn_bus_lowfloor` | Spawn: Low-floor bus | உருவாக்கு: தாழ்தளப் பேருந்து | needs native review |
| `cheat.n.spawn_bus_mofussil` | Spawn: Mofussil bus | உருவாக்கு: வெளியூர்ப் பேருந்து | needs native review |
| `cheat.n.spawn_coupe` | Spawn: Sports coupe | உருவாக்கு: ஸ்போர்ட்ஸ் கூப் | needs native review |
| `cheat.n.spawn_cruiser_bike` | Spawn: Cruiser bike | உருவாக்கு: க்ரூசர் பைக் | needs native review |
| `cheat.n.spawn_bus_electric` | Spawn: Electric bus | உருவாக்கு: மின்சாரப் பேருந்து | needs native review |
| `cheat.n.spawn_bus_small` | Spawn: Small feeder bus | உருவாக்கு: சிறிய இணைப்புப் பேருந்து | needs native review |
| `cheat.n.spawn_bus_city_pink` | Spawn: Pink free bus | உருவாக்கு: இளஞ்சிவப்பு இலவசப் பேருந்து | needs native review |
| `cheat.n.spawn_bus_deluxe` | Spawn: Deluxe bus | உருவாக்கு: டீலக்ஸ் பேருந்து | needs native review |
| `cheat.n.spawn_bus_electric_ac` | Spawn: AC electric bus | உருவாக்கு: குளிர்சாதன மின்சாரப் பேருந்து | needs native review |
| `cheat.n.spawn_scooter` | Spawn: Scooter | உருவாக்கு: ஸ்கூட்டர் | needs native review |
| `cheat.n.spawn_moped` | Spawn: Moped | உருவாக்கு: மொபெட் | needs native review |
| `cheat.n.spawn_commuter_bike` | Spawn: Commuter motorbike | உருவாக்கு: கம்யூட்டர் பைக் | needs native review |
| `cheat.n.spawn_electric_suv` | Spawn: Electric SUV | உருவாக்கு: மின்சார எஸ்யூவி | needs native review |
| `cheat.n.spawn_gang` | Spawn: Gang car | உருவாக்கு: கும்பல் கார் | needs native review |
| `cheat.n.spawn_goods_carrier` | Spawn: Goods carrier | உருவாக்கு: சரக்கு வண்டி | needs native review |
| `cheat.n.spawn_hatch_a` | Spawn: Compact sedan A | உருவாக்கு: சிறிய செடான் ஏ | needs native review |
| `cheat.n.spawn_hatch_b` | Spawn: Hatchback B | உருவாக்கு: ஹேட்ச்பேக் பி | needs native review |
| `cheat.n.spawn_hatchback` | Spawn: Hatchback | உருவாக்கு: ஹேட்ச்பேக் | needs native review |
| `cheat.n.spawn_motorbike` | Spawn: Motorbike | உருவாக்கு: மோட்டார் சைக்கிள் | needs native review |
| `cheat.n.spawn_police` | Spawn: Police car | உருவாக்கு: காவல் கார் | needs native review |
| `cheat.n.spawn_race_car` | Spawn: Race car | உருவாக்கு: பந்தயக் கார் | needs native review |
| `cheat.n.spawn_saloon` | Spawn: Luxury saloon | உருவாக்கு: ஆடம்பர சலூன் | needs native review |
| `cheat.n.spawn_sedan` | Spawn: Sedan | உருவாக்கு: செடான் | needs native review |
| `cheat.n.spawn_sedan_b` | Spawn: Sedan B | உருவாக்கு: செடான் பி | needs native review |
| `cheat.n.spawn_share_auto` | Spawn: Share auto | உருவாக்கு: ஷேர் ஆட்டோ | needs native review |
| `cheat.n.spawn_sport_bike` | Spawn: Sport bike | உருவாக்கு: ஸ்போர்ட் பைக் | needs native review |
| `cheat.n.spawn_sport_coupe` | Spawn: Sport coupe | உருவாக்கு: ஸ்போர்ட் கூப் | needs native review |
| `cheat.n.spawn_sport_coupe_b` | Spawn: Sport coupe B | உருவாக்கு: ஸ்போர்ட் கூப் பி | needs native review |
| `cheat.n.spawn_super_gt` | Spawn: Super GT | உருவாக்கு: சூப்பர் ஜிடி | needs native review |
| `cheat.n.spawn_compact_coupe` | Spawn: Compact coupe | உருவாக்கு: சிறிய கூப் | needs native review |
| `cheat.n.spawn_widebody_coupe` | Spawn: Widebody coupe | உருவாக்கு: அகல உடல் கூப் | needs native review |
| `cheat.n.spawn_auto_chennai` | Spawn: Chennai auto | உருவாக்கு: சென்னை ஆட்டோ | needs native review |
| `cheat.n.spawn_suv` | Spawn: Luxury SUV | உருவாக்கு: ஆடம்பர எஸ்யூவி | needs native review |
| `cheat.n.spawn_taxi` | Spawn: Taxi | உருவாக்கு: டாக்ஸி | needs native review |
| `cheat.n.storm` | Weather: storm | வானிலை: புயல் | needs native review |
| `cheat.n.suicide` | Knock yourself out | தன்னை வீழ்த்து | needs native review |
| `cheat.n.superpunch` | Super punch | சூப்பர் குத்து | needs native review |
| `cheat.n.timefast` | Fast clock | வேகமான கடிகாரம் | needs native review |
| `cheat.n.timenormal` | Normal clock | சாதாரண கடிகாரம் | needs native review |
| `cheat.n.timestop` | Stop the clock | கடிகாரத்தை நிறுத்து | needs native review |
| `cheat.n.tp_airport` | Go to: Airport station | செல்: விமான நிலைய ரயில் நிலையம் | needs native review |
| `cheat.n.tp_avadi` | Go to: Avadi | செல்: ஆவடி | needs native review |
| `cheat.n.tp_beach_station` | Go to: Chennai Beach station | செல்: சென்னை கடற்கரை நிலையம் | needs native review |
| `cheat.n.tp_central` | Go to: Chennai Central | செல்: சென்னை சென்ட்ரல் | needs native review |
| `cheat.n.tp_chengalpattu` | Go to: Chengalpattu Junction | செல்: செங்கல்பட்டு சந்திப்பு | needs native review |
| `cheat.n.tp_egmore` | Go to: Chennai Egmore | செல்: சென்னை எழும்பூர் | needs native review |
| `cheat.n.tp_fort` | Go to: Chennai Fort station | செல்: சென்னை கோட்டை நிலையம் | needs native review |
| `cheat.n.tp_guindy` | Go to: Guindy | செல்: கிண்டி | needs native review |
| `cheat.n.tp_home` | Go to: Starting street | செல்: தொடக்கத் தெரு | needs native review |
| `cheat.n.tp_lighthouse` | Go to: Light House station | செல்: கலங்கரை விளக்கம் நிலையம் | needs native review |
| `cheat.n.tp_marina` | Go to: Marina Beach | செல்: மெரினா கடற்கரை | needs native review |
| `cheat.n.tp_mylapore` | Go to: Thirumayilai (Mylapore) | செல்: திருமயிலை (மயிலாப்பூர்) | needs native review |
| `cheat.n.tp_perambur` | Go to: Perambur | செல்: பெரம்பூர் | needs native review |
| `cheat.n.tp_tambaram` | Go to: Tambaram | செல்: தாம்பரம் | needs native review |
| `cheat.n.tp_tiruvottiyur` | Go to: Tiruvottiyur | செல்: திருவொற்றியூர் | needs native review |
| `cheat.n.tp_tnagar` | Go to: T. Nagar | செல்: தி. நகர் | needs native review |
| `cheat.n.tp_velachery` | Go to: Velachery | செல்: வேளச்சேரி | needs native review |
| `cheat.n.traffic_high` | Traffic: high | போக்குவரத்து: அதிகம் | needs native review |
| `cheat.n.traffic_low` | Traffic: low | போக்குவரத்து: குறைவு | needs native review |
| `cheat.n.traffic_none` | Traffic: none | போக்குவரத்து: இல்லை | needs native review |
| `cheat.n.train` | Train to ride | ஏறுவதற்கு ரயில் | needs native review |
| `cheat.n.unbreakable` | Unbreakable vehicle | உடையாத வாகனம் | needs native review |
| `cheat.n.unlockall` | Unlock everything | எல்லாம் திற | needs native review |
| `cheat.n.wanted_1` | Wanted level 1 | தேடப்படும் நிலை 1 | needs native review |
| `cheat.n.wanted_2` | Wanted level 2 | தேடப்படும் நிலை 2 | needs native review |
| `cheat.n.wanted_3` | Wanted level 3 | தேடப்படும் நிலை 3 | needs native review |
| `cheat.n.wanted_4` | Wanted level 4 | தேடப்படும் நிலை 4 | needs native review |
| `cheat.n.wanted_5` | Wanted level 5 | தேடப்படும் நிலை 5 | needs native review |
| `cheat.need_foot` | Get out of the vehicle first | முதலில் வாகனத்திலிருந்து இறங்குங்கள் | needs native review |
| `cheat.need_vehicle` | Get in a vehicle first | முதலில் வாகனத்தில் ஏறுங்கள் | needs native review |
| `cheat.no_results` | Nothing matches | எதுவும் பொருந்தவில்லை | needs native review |
| `cheat.not_available_tag` | not available | கிடைக்கவில்லை | needs native review |
| `cheat.off` | Off | நிறுத்தம் | needs native review |
| `cheat.on` | On | இயக்கம் | needs native review |
| `cheat.row` | Dialer: {0} | எண் பலகை: {0} | needs native review |
| `cheat.row_open` | Open | திற | needs native review |
| `cheat.tip` | Tap a hint to dial it | டயல் செய்ய ஒரு குறிப்பைத் தொடுங்கள் | needs native review |
| `cheat.toggle` | Cheats: {0} | ரகசிய குறியீடுகள்: {0} | needs native review |
| `cheat.unavailable` | Not available yet | இன்னும் கிடைக்கவில்லை | needs native review |
| `cheat.unknown` | The number you dialled is not in service. | நீங்கள் அழைத்த எண் சேவையில் இல்லை. | needs native review |
| `ctl.action` | ACTION | செயல் | needs native review |
| `ctl.block` | BLOCK | தடு | needs native review |
| `ctl.brake` | BRAKE | பிரேக் | needs native review |
| `ctl.dodge` | DODGE | விலகு | needs native review |
| `ctl.draw` | DRAW | எடு | needs native review |
| `ctl.exit` | EXIT | இறங்கு | needs native review |
| `ctl.exit_tip` | Exit | இறங்கு | needs native review |
| `ctl.fire` | FIRE | சுடு | needs native review |
| `ctl.get_out` | GET OUT | இறங்கு | needs native review |
| `ctl.hit` | HIT | அடி | needs native review |
| `ctl.kick` | KICK | உதை | needs native review |
| `ctl.vehicle_smoking` | Engine smoking | என்ஜினில் புகை | needs native review |
| `ctl.vehicle_fire` | FIRE! Get out now | தீ! உடனே இறங்கு | needs native review |
| `ctl.vehicle_burned` | Burned out | எரிந்துவிட்டது | needs native review |
| `ctl.gas` | GAS | வேகம் | needs native review |
| `ctl.gear_d` | D | D | needs native review |
| `ctl.gear_r` | R | R | needs native review |
| `ctl.handbrake` | HB | HB | needs native review |
| `ctl.handbrake_tip` | Handbrake | கை பிரேக் | needs native review |
| `ctl.hold_reverse` | hold to reverse | பின்னால் செல்ல பிடியுங்கள் | needs native review |
| `ctl.holster` | HOLSTER | உள்ளே வை | needs native review |
| `ctl.horn` | HORN | ஹாரன் | needs native review |
| `ctl.jump` | JUMP | குதி | needs native review |
| `ctl.punch` | PUNCH | குத்து | needs native review |
| `ctl.reverse` | REVERSE | பின்னால் | needs native review |
| `ctl.run` | RUN | ஓடு | needs native review |
| `ctl.siren` | SIREN | சைரன் | needs native review |
| `ctl.swing` | SWING | வீசு | needs native review |
| `ctl.view.driver` | Driver's view | ஓட்டுநர் இருக்கை பார்வை | needs native review |
| `cul.act.get_out` | GET OUT | வெளியேறு | needs native review |
| `cul.act.leave_shoes` | REMOVE SLIPPERS | செருப்பை விடு | needs native review |
| `cul.act.light_lamp` | LIGHT LAMP | விளக்கை ஏற்று | needs native review |
| `cul.act.swim` | SWIM | நீந்து | needs native review |
| `cul.journal.close_tip` | Close the journal | குறிப்பேட்டை மூடு | needs native review |
| `cul.journal.count` | {0} of {1} places visited | {1} இடங்களில் {0} இடங்களைப் பார்த்துள்ளீர்கள் | needs native review |
| `cul.journal.done` | Visit completed | முழுமையாகப் பார்த்தீர்கள் | needs native review |
| `cul.journal.empty` | Nothing is written here yet. Visit the places of the city and they fill in. | இங்கே இன்னும் எதுவும் எழுதப்படவில்லை. நகரின் இடங்களுக்குச் சென்றால் இது நிறையும். | needs native review |
| `cul.journal.locked` | A place to find in Chennai | சென்னையில் கண்டுபிடிக்க வேண்டிய ஓர் இடம் | needs native review |
| `cul.journal.locked_hint` | Visit it and it is written here. | அங்கே சென்றால் இங்கே எழுதப்படும். | needs native review |
| `cul.journal.title` | HERITAGE JOURNAL | பாரம்பரியக் குறிப்பேடு | needs native review |
| `cul.peace.no_violence` | Not here. This is a peaceful place. | இங்கே வேண்டாம். இது அமைதியான இடம். | needs native review |
| `cul.stop.anna-nagar-tower.line` | Built for the 1968 World Trade Fair; about 41 m tall with 12 floors. | 1968 உலக வர்த்தகக் கண்காட்சிக்காகக் கட்டப்பட்டது; சுமார் 41 மீ உயரம், 12 தளங்கள். | needs native review |
| `cul.stop.anna-nagar-tower.name` | Anna Nagar Tower | அண்ணா நகர் கோபுரம் | needs native review |
| `cul.stop.chennai-central.line` | Opened in 1873; the clock tower in the middle of the building was added around 1900. | 1873-இல் திறக்கப்பட்டது; கட்டடத்தின் நடுவில் உள்ள கடிகாரக் கோபுரம் 1900 வாக்கில் சேர்க்கப்பட்டது. | needs native review |
| `cul.stop.chennai-central.name` | Chennai Central | சென்னை சென்ட்ரல் | needs native review |
| `cul.stop.chennai-egmore.line` | Opened in 1908 in the Indo-Saracenic style, with Dravidian motifs. | 1908-இல் இந்தோ-சாராசெனிக் பாணியில், திராவிட வடிவங்களுடன் திறக்கப்பட்டது. | needs native review |
| `cul.stop.chennai-egmore.name` | Chennai Egmore | சென்னை எழும்பூர் | needs native review |
| `cul.stop.chennai-lighthouse.line` | Lit in 1977: a triangular concrete tower, 45.7 m tall, on the Marina. | 1977-இல் ஒளியூட்டப்பட்டது: மெரினாவில் உள்ள 45.7 மீ உயர முக்கோணக் கான்கிரீட் கோபுரம். | needs native review |
| `cul.stop.chennai-lighthouse.name` | Chennai Lighthouse | சென்னை மெரினா கலங்கரை விளக்கம் | needs native review |
| `cul.stop.kapaleeshwarar-tank.line` | The temple's stepped water tank, west of the temple. People walk its steps and watch the water; nobody goes in. | கோயிலின் மேற்கே உள்ள படிக்கட்டுக் குளம். படிகளில் நடக்கலாம், தண்ணீரைப் பார்க்கலாம்; யாரும் உள்ளே இறங்குவதில்லை. | needs native review |
| `cul.stop.kapaleeshwarar-tank.name` | Kapaleeshwarar Temple Tank | கபாலீசுவரர் கோயில் குளம் | needs native review |
| `cul.stop.kapaleeshwarar-temple.line` | A Dravidian temple in Mylapore; its seven-tier east gateway tower, built in 1906, is about 37 m tall. | மயிலாப்பூரில் உள்ள திராவிடக் கோயில்; 1906-இல் கட்டப்பட்ட அதன் ஏழு அடுக்குக் கிழக்கு கோபுரம் சுமார் 37 மீ உயரம். | needs native review |
| `cul.stop.kapaleeshwarar-temple.name` | Kapaleeshwarar Temple | கபாலீசுவரர் கோயில் | needs native review |
| `cul.stop.kathipara-junction.line` | A cloverleaf junction where the Inner Ring Road meets the Grand Southern Trunk Road. | உள் வட்டச் சாலையும் கிராண்ட் சதர்ன் டிரங்க் சாலையும் சந்திக்கும் நான்கிதழ் சந்திப்பு. | needs native review |
| `cul.stop.kathipara-junction.name` | Kathipara Junction | கத்திப்பாரா சந்திப்பு | needs native review |
| `cul.stop.marina-beach.line` | A long city beach on the Bay of Bengal. Walk the sand, swim in the shallows and stay inside the rope line. | வங்காள விரிகுடாவில் உள்ள நீண்ட நகரக் கடற்கரை. மணலில் நடக்கலாம், கரையோரம் நீந்தலாம்; கயிற்றுக் கோட்டுக்குள் இருங்கள். | needs native review |
| `cul.stop.marina-beach.name` | Marina Beach | மெரினா கடற்கரை | needs native review |
| `cul.stop.ripon-building.line` | Home of the Greater Chennai Corporation; its foundation stone was laid in 1909. | பெருநகர சென்னை மாநகராட்சியின் தலைமையகம்; அதன் அடிக்கல் 1909-இல் நாட்டப்பட்டது. | needs native review |
| `cul.stop.ripon-building.name` | Ripon Building | ரிப்பன் மாளிகை | needs native review |
| `cul.swim.bank` | Stay between the banks. | கரைகளுக்கு இடையே இருங்கள். | needs native review |
| `cul.swim.edge` | The map ends here. Swim back. | வரைபடம் இங்கே முடிகிறது. திரும்பி நீந்துங்கள். | needs native review |
| `cul.swim.energy` | ENERGY | சக்தி | needs native review |
| `cul.swim.energy_low` | ENERGY LOW | சக்தி குறைவு | needs native review |
| `cul.swim.exhausted` | You are exhausted | நீங்கள் சோர்ந்துவிட்டீர்கள் | needs native review |
| `cul.swim.exhausted_detail` | Reach the shore or you will drown. | கரையை அடையுங்கள், இல்லையெனில் மூழ்கிவிடுவீர்கள். | needs native review |
| `cul.swim.exhausted_plate` | EXHAUSTED | சோர்வு | needs native review |
| `cul.swim.hint` | Swim towards the shore to get out. | வெளியேற கரையை நோக்கி நீந்துங்கள். | needs native review |
| `cul.swim.hint_energy` | Swimming uses energy. Run out of it and you drown. | நீச்சலுக்குச் சக்தி தேவை. சக்தி தீர்ந்தால் மூழ்கிவிடுவீர்கள். | needs native review |
| `cul.swim.low` | Energy low | சக்தி குறைவு | needs native review |
| `cul.swim.low_detail` | Head for the shore now. | இப்போதே கரைக்குச் செல்லுங்கள். | needs native review |
| `cul.swim.not_here` | Not here: this water is not for swimming. | இங்கே வேண்டாம்: இந்தத் தண்ணீர் நீந்துவதற்கு அல்ல. | needs native review |
| `cul.swim.pulled_out` | Pulled out of the water. | தண்ணீரிலிருந்து வெளியே இழுக்கப்பட்டீர்கள். | needs native review |
| `cul.swim.rope` | Stay inside the rope line. | கயிற்றுக் கோட்டுக்குள் இருங்கள். | needs native review |
| `cul.temple.complete` | You have walked round the shrines | சன்னதிகளைச் சுற்றி வந்தீர்கள் | needs native review |
| `cul.temple.complete_detail` | A quiet visit. It is written in your heritage journal. | அமைதியான வருகை. அது உங்கள் பாரம்பரியக் குறிப்பேட்டில் எழுதப்பட்டது. | needs native review |
| `cul.temple.half` | Halfway round. | பாதி சுற்று முடிந்தது. | needs native review |
| `cul.temple.held` | Slippers off first, please | முதலில் செருப்பைக் கழற்றுங்கள் | needs native review |
| `cul.temple.held_detail` | Leave your slippers at the stand by the gate before you step inside. | உள்ளே செல்லும் முன் வாசலில் உள்ள அடுக்கில் செருப்பை விடுங்கள். | needs native review |
| `cul.temple.lamp` | The lamp is lit | விளக்கு ஏற்றப்பட்டது | needs native review |
| `cul.temple.lamp_detail` | Walk once round the shrines, keeping them on your right. | சன்னதிகளை வலப்பக்கம் வைத்து ஒரு முறை சுற்றி வாருங்கள். | needs native review |
| `cul.temple.shoes_off` | Your slippers are on the stand. | உங்கள் செருப்புகள் அடுக்கில் உள்ளன. | needs native review |
| `cul.temple.shoes_on` | You take your slippers back. Come again. | செருப்பை எடுத்துக்கொள்கிறீர்கள். மீண்டும் வாருங்கள். | needs native review |
| `cul.temple.vehicle_outside` | Please leave your vehicle outside the temple. | உங்கள் வாகனத்தைக் கோயிலுக்கு வெளியே விடுங்கள். | needs native review |
| `cul.temple.welcome` | Kapaleeshwarar Temple | கபாலீசுவரர் கோயில் | needs native review |
| `cul.temple.welcome_detail` | A place of worship. Please walk quietly, and leave your slippers at the stand by the gate. | இது வழிபாட்டு இடம். அமைதியாக நடந்து செல்லுங்கள்; செருப்பை அடுக்கில் விடுங்கள். | needs native review |
| `cul.toast.added` | Added to your heritage journal | பாரம்பரியக் குறிப்பேட்டில் சேர்க்கப்பட்டது | needs native review |
| `dlg.choice_wait` | Nothing happens until you decide. | நீங்கள் முடிவு செய்யும் வரை எதுவும் நடக்காது. | needs native review |
| `dlg.choose` | CHOOSE | தேர்ந்தெடு | needs native review |
| `dlg.close` | CLOSE | மூடு | needs native review |
| `dlg.continue` | CONTINUE | தொடர் | needs native review |
| `dlg.from_checkpoint` | from the checkpoint | சேமிப்புப் புள்ளியிலிருந்து | needs native review |
| `dlg.from_start` | from the start | தொடக்கத்திலிருந்து | needs native review |
| `dlg.go` | GO | செல் | needs native review |
| `dlg.health_line` | health {0} | உடல்நலம் {0} | needs native review |
| `dlg.heat` | police heat | போலீஸ் தேடல் | needs native review |
| `dlg.job_board` | Job board | வேலைப் பலகை | needs native review |
| `dlg.job_board_btn` | JOB BOARD | வேலைப் பலகை | needs native review |
| `dlg.jobs` | JOBS | வேலைகள் | needs native review |
| `dlg.leave` | LEAVE | வெளியேறு | needs native review |
| `dlg.play` | PLAY | விளையாடு | needs native review |
| `dlg.quit_job` | QUIT JOB | வேலையை விடு | needs native review |
| `dlg.retry` | RETRY | மீண்டும் முயல் | needs native review |
| `dlg.stages` | STAGES | நிலைகள் | needs native review |
| `dlg.stages_message` | Missions and finished stages, for the medal. A replay pays a quarter. | பதக்கத்துக்காகப் பணிகளும் முடித்த நிலைகளும். மீண்டும் விளையாடினால் கால் பங்கு சம்பளம். | needs native review |
| `dlg.stages_title` | Stages | நிலைகள் | needs native review |
| `dlg.start_over` | START OVER | முதலிலிருந்து தொடங்கு | needs native review |
| `dlg.stop` | STOP | நிறுத்து | needs native review |
| `dlg.take_job` | TAKE JOB | வேலையை எடு | needs native review |
| `dlg.the_stage` | The stage | இந்த நிலை | needs native review |
| `dlg.try_again` | {0}: try again {1}. | {0}: {1} மீண்டும் முயலுங்கள். | needs native review |
| `dlg.workout` | Workout | உடற்பயிற்சி | needs native review |
| `dlg.workout_message` | Tap LIFT while the needle is in the green: {0} reps. | முள் பச்சைப் பகுதியில் இருக்கும்போது 'தூக்கு' என்பதைத் தட்டுங்கள்: {0} முறை. | needs native review |
| `err.ground` | The ground's collider did not appear in {0} physics frames. | {0} இயற்பியல் சட்டங்களுக்குள் தரையின் மோதல் வடிவம் தோன்றவில்லை. | needs native review |
| `err.load` | Could not load {0}. | {0}-ஐ ஏற்ற முடியவில்லை. | needs native review |
| `err.start_loading` | Could not start loading {0}. | {0}-ஐ ஏற்றத் தொடங்க முடியவில்லை. | needs native review |
| `err.step_stopped` | Step {0} stopped with an error (see the log). | படி {0} பிழையுடன் நின்றுவிட்டது (பதிவைப் பாருங்கள்). | needs native review |
| `err.streets_start` | The streets round the start did not load. | தொடக்கத்தைச் சுற்றியுள்ள தெருக்கள் ஏற்றப்படவில்லை. | needs native review |
| `err.traffic` | The streets' traffic could not be worked out. | தெருக்களின் போக்குவரத்தைக் கணக்கிட முடியவில்லை. | needs native review |
| `err.unknown_step` | Unknown step {0}. | தெரியாத படி {0}. | needs native review |
| `err.vehicles_park` | The vehicles round the start did not park. | தொடக்கத்தைச் சுற்றியுள்ள வாகனங்கள் நிறுத்தப்படவில்லை. | needs native review |
| `event.bandh` | A bandh: shops are shutting and the main road is closed. | பந்த்: கடைகள் மூடப்படுகின்றன, பிரதான சாலை அடைக்கப்பட்டுள்ளது. | needs native review |
| `event.detour` | Road ahead blocked by a water-main repair. Find another way. | தண்ணீர்க் குழாய் பழுதுபார்ப்பால் முன்னால் சாலை அடைபட்டுள்ளது. வேறு வழியைப் பாருங்கள். | needs native review |
| `event.passenger_change` | The passenger changes their mind: somewhere nearer, please. | பயணி மனதை மாற்றிக்கொண்டார்: "கொஞ்சம் பக்கத்துலயே இறக்கிவிடுங்க." | needs native review |
| `event.procession` | A temple procession fills the road ahead. Slow down or go round. | கோயில் ஊர்வலம் முன்னால் சாலை முழுவதும் நிறைந்துள்ளது. மெதுவாகச் செல்லுங்கள் அல்லது சுற்றிப் போங்கள். | needs native review |
| `event.rain` | Rain starts. The road will be slick. | மழை தொடங்கிவிட்டது. சாலை வழுக்கும். | needs native review |
| `event.title.bandh` | Bandh | பந்த் | needs native review |
| `event.title.detour` | Detour | மாற்றுப்பாதை | needs native review |
| `event.title.other` | Event | நிகழ்வு | needs native review |
| `event.title.passenger_change` | Change of plan | திட்ட மாற்றம் | needs native review |
| `event.title.procession` | Procession | ஊர்வலம் | needs native review |
| `event.title.rain` | Rain | மழை | needs native review |
| `event.zone.bandh` | Bandh | பந்த் | needs native review |
| `event.zone.detour` | Road blocked | சாலை அடைப்பு | needs native review |
| `event.zone.procession` | Procession | ஊர்வலம் | needs native review |
| `fail.cargo_ruined` | The cargo is ruined | சரக்கு சேதமாகிவிட்டது | needs native review |
| `fail.job_abandoned` | Job abandoned | வேலையை விட்டுவிட்டீர்கள் | needs native review |
| `fail.out_of_time` | Out of time | நேரம் முடிந்துவிட்டது | needs native review |
| `fail.patient_lost` | The patient is lost | நோயாளியைக் காப்பாற்ற முடியவில்லை | needs native review |
| `fail.player_down` | You are down | நீங்கள் விழுந்துவிட்டீர்கள் | needs native review |
| `fail.spotted` | You were spotted | உங்களைப் பார்த்துவிட்டார்கள் | needs native review |
| `fail.story_abandoned` | Story abandoned | கதையை விட்டுவிட்டீர்கள் | needs native review |
| `fail.target_escaped` | They got away | அவர்கள் தப்பிவிட்டார்கள் | needs native review |
| `fail.too_many_crashes` | Too many crashes | மோதல்கள் மிக அதிகம் | needs native review |
| `fail.vehicle_destroyed` | The vehicle is wrecked | வண்டி நொறுங்கிவிட்டது | needs native review |
| `fare.both` | People getting off and on | மக்கள் இறங்கி ஏறுகிறார்கள் | needs native review |
| `fare.in.one` | Passenger getting in | பயணி ஏறுகிறார் | needs native review |
| `fare.in.other` | Passengers getting in | பயணிகள் ஏறுகிறார்கள் | needs native review |
| `fare.out.one` | Passenger getting out | பயணி இறங்குகிறார் | needs native review |
| `fare.out.other` | Passengers getting out | பயணிகள் இறங்குகிறார்கள் | needs native review |
| `fare.patient_in` | The patient is being loaded | நோயாளியை ஏற்றுகிறார்கள் | needs native review |
| `fare.patient_out` | The patient is being taken in | நோயாளியை உள்ளே அழைத்துச் செல்கிறார்கள் | needs native review |
| `flight.no_ammo` | Out of ammo | தோட்டாக்கள் தீர்ந்தன | needs native review |
| `flood.alert` | Flood alert: {0} | வெள்ள எச்சரிக்கை: {0} | needs native review |
| `flood.car.flooded` | Water too deep: the engine flooded. Get out and wade. | நீர் மிக ஆழம்: இன்ஜினில் நீர் புகுந்துவிட்டது. இறங்கி நடந்து செல்லுங்கள். | needs native review |
| `flood.car.restarted` | Out of the water: the engine starts again. | நீரிலிருந்து வெளியே: இன்ஜின் மீண்டும் இயங்குகிறது. | needs native review |
| `flood.car.stalled` | The engine stalled in the water. Push it to dry ground. | நீரில் இன்ஜின் நின்றுவிட்டது. உலர்ந்த இடத்திற்குத் தள்ளுங்கள். | needs native review |
| `flood.detail.0` | The water is draining away. Low streets stay wet for a while. | வெள்ளம் வடிந்து வருகிறது. தாழ்வான தெருக்கள் சிறிது நேரம் ஈரமாக இருக்கும். | needs native review |
| `flood.detail.1` | Drive slowly and stay off low roads. | மெதுவாக ஓட்டவும், தாழ்வான சாலைகளைத் தவிர்க்கவும். | needs native review |
| `flood.detail.2` | The subways are filling up. Use the bridges. | சுரங்கப்பாதைகள் நிரம்புகின்றன. மேம்பாலங்களைப் பயன்படுத்தவும். | needs native review |
| `flood.detail.3` | Knee-deep water in low areas. Two-wheelers may stall. | தாழ்வான பகுதிகளில் முழங்கால் அளவு நீர். இருசக்கர வாகனங்கள் நின்றுவிடலாம். | needs native review |
| `flood.detail.4` | The rivers are spilling over. Keep away from the banks. | ஆறுகள் கரைபுரண்டு ஓடுகின்றன. கரைகளில் இருந்து விலகி இருங்கள். | needs native review |
| `flood.detail.5` | Most of the city is under water. Head for high ground. | நகரின் பெரும்பகுதி நீரில் மூழ்கியுள்ளது. மேடான பகுதிகளுக்குச் செல்லுங்கள். | needs native review |
| `flood.mode.off` | Off | இல்லை | needs native review |
| `flood.mode.rain` | With the rain | மழையுடன் | needs native review |
| `flood.mode.stage` | Stage {0} | நிலை {0} | needs native review |
| `flood.phone.from` | Flood control | வெள்ளக் கட்டுப்பாட்டு மையம் | needs native review |
| `flood.rescue.camp_marker` | Relief camp | நிவாரண முகாம் | needs native review |
| `flood.rescue.need_vehicle` | The water is too deep for this. Bring a bus, an ambulance or an SUV. | இதற்கு நீர் மிக ஆழம். பேருந்து, ஆம்புலன்ஸ் அல்லது SUV கொண்டு வாருங்கள். | needs native review |
| `flood.rescue.picked` | {0} aboard (now {1}). Take them to the relief camp. | {0} பேர் ஏறினர் (மொத்தம் {1}). நிவாரண முகாமுக்கு அழைத்துச் செல்லுங்கள். | needs native review |
| `flood.rescue.saved` | {0} people are safe at the camp. You earned ₹{1}. | {0} பேர் முகாமில் பாதுகாப்பாக உள்ளனர். நீங்கள் ₹{1} சம்பாதித்தீர்கள். | needs native review |
| `flood.rescue.sos_marker` | SOS | உதவி | needs native review |
| `flood.rescue.title` | Flood rescue | வெள்ள மீட்பு | needs native review |
| `flood.roads.detail` | Potholes and mud where the water stood. Drive slowly: repairs will take about {0} days. | நீர் தேங்கிய இடங்களில் குழிகளும் சேறும். மெதுவாக ஓட்டவும்: பழுது பார்க்க சுமார் {0} நாட்கள் ஆகும். | needs native review |
| `flood.roads.title` | Roads damaged by the flood | வெள்ளத்தால் சாலைகள் சேதம் | needs native review |
| `flood.sos.detail` | {0} people are stranded in the water at {1}. Bring a bus, an ambulance or an SUV and take them to a relief camp. | {1}-இல் {0} பேர் நீரில் சிக்கியுள்ளனர். பேருந்து, ஆம்புலன்ஸ் அல்லது SUV கொண்டு வந்து நிவாரண முகாமுக்கு அழைத்துச் செல்லுங்கள். | needs native review |
| `flood.sos.title` | SOS: {0} | உதவி தேவை: {0} | needs native review |
| `flood.stage.0` | Water going down | வெள்ளம் வடிகிறது | needs native review |
| `flood.stage.1` | Heavy rain | கனமழை | needs native review |
| `flood.stage.2` | Subways filling | சுரங்கப்பாதைகள் நிரம்புகின்றன | needs native review |
| `flood.stage.3` | Knee-deep streets | முழங்கால் அளவு நீர் | needs native review |
| `flood.stage.4` | Rivers overflowing | ஆறுகள் கரைபுரளுகின்றன | needs native review |
| `flood.stage.5` | City under water | நகரம் வெள்ளத்தில் | needs native review |
| `flood.wade.chest` | Chest-deep water: too deep to walk far. Find high ground. | நெஞ்சளவு நீர்: அதிக தூரம் நடக்க முடியாது. மேடான இடத்தைத் தேடுங்கள். | needs native review |
| `flood.wade.knee` | Knee-deep water: walking slows down. | முழங்கால் அளவு நீர்: நடை மெதுவாகிறது. | needs native review |
| `flood.wade.waist` | Waist-deep water: very slow. Watch for open drains. | இடுப்பு அளவு நீர்: மிக மெதுவாக. திறந்த சாக்கடைகளைக் கவனியுங்கள். | needs native review |
| `flood.water` | In the water | நீரில் | needs native review |
| `gear.in_p` | In P: select D to drive or R to reverse | P-இல் உள்ளது: ஓட்ட D, பின்னால் செல்ல R தேர்ந்தெடுங்கள் | needs native review |
| `gear.stopping` | Stopping to shift to {0} | {0}-க்கு மாற நிற்கிறது | needs native review |
| `goods.canister.one` | the cold-chain canister | குளிர்பதனக் குப்பி | needs native review |
| `goods.canister.other` | the cold-chain canisters | குளிர்பதனக் குப்பிகள் | needs native review |
| `goods.cap.canister.one` | The cold-chain canister | குளிர்பதனக் குப்பி | needs native review |
| `goods.cap.canister.other` | The cold-chain canisters | குளிர்பதனக் குப்பிகள் | needs native review |
| `goods.cap.cash-bag.one` | The money | பணம் | needs native review |
| `goods.cap.cash-bag.other` | The money | பணம் | needs native review |
| `goods.cap.flowers.one` | The jasmine crate | மல்லிகைப் பெட்டி | needs native review |
| `goods.cap.flowers.other` | The jasmine crates | மல்லிகைப் பெட்டிகள் | needs native review |
| `goods.cap.food-bag.one` | The order | ஆர்டர் | needs native review |
| `goods.cap.food-bag.other` | The orders | ஆர்டர்கள் | needs native review |
| `goods.cap.harmonium.one` | The harmonium | ஹார்மோனியம் | needs native review |
| `goods.cap.harmonium.other` | The harmoniums | ஹார்மோனியங்கள் | needs native review |
| `goods.cap.medicine.one` | The medicine | மருந்து | needs native review |
| `goods.cap.medicine.other` | The medicine | மருந்துகள் | needs native review |
| `goods.cap.oxygen.one` | The oxygen cylinder | ஆக்சிஜன் சிலிண்டர் | needs native review |
| `goods.cap.oxygen.other` | The oxygen cylinders | ஆக்சிஜன் சிலிண்டர்கள் | needs native review |
| `goods.cap.parcel.one` | The parcel | பார்சல் | needs native review |
| `goods.cap.parcel.other` | The parcels | பார்சல்கள் | needs native review |
| `goods.cap.rations.one` | The sack of rations | ரேஷன் மூட்டை | needs native review |
| `goods.cap.rations.other` | The sacks of rations | ரேஷன் மூட்டைகள் | needs native review |
| `goods.cap.reel.one` | The film reel | படச்சுருள் | needs native review |
| `goods.cap.reel.other` | The film reels | படச்சுருள்கள் | needs native review |
| `goods.cap.the_goods` | The goods | சரக்கு | needs native review |
| `goods.cap.tiffin.one` | The lunch box | மதிய உணவுப் பெட்டி | needs native review |
| `goods.cap.tiffin.other` | The lunch boxes | மதிய உணவுப் பெட்டிகள் | needs native review |
| `goods.cap.vessel.one` | The sambar vessel | சாம்பார் பாத்திரம் | needs native review |
| `goods.cap.vessel.other` | The sambar vessels | சாம்பார் பாத்திரங்கள் | needs native review |
| `goods.cash-bag.one` | the money | பணம் | needs native review |
| `goods.cash-bag.other` | the money | பணம் | needs native review |
| `goods.collecting` | {0} being collected | {0} பெறப்படுகிறது | needs native review |
| `goods.flowers.one` | the jasmine crate | மல்லிகைப் பெட்டி | needs native review |
| `goods.flowers.other` | the jasmine crates | மல்லிகைப் பெட்டிகள் | needs native review |
| `goods.food-bag.one` | the order | ஆர்டர் | needs native review |
| `goods.food-bag.other` | the orders | ஆர்டர்கள் | needs native review |
| `goods.harmonium.one` | the harmonium | ஹார்மோனியம் | needs native review |
| `goods.harmonium.other` | the harmoniums | ஹார்மோனியங்கள் | needs native review |
| `goods.loading` | {0} being loaded | {0} ஏற்றப்படுகிறது | needs native review |
| `goods.medicine.one` | the medicine | மருந்து | needs native review |
| `goods.medicine.other` | the medicine | மருந்துகள் | needs native review |
| `goods.oxygen.one` | the oxygen cylinder | ஆக்சிஜன் சிலிண்டர் | needs native review |
| `goods.oxygen.other` | the oxygen cylinders | ஆக்சிஜன் சிலிண்டர்கள் | needs native review |
| `goods.parcel.one` | the parcel | பார்சல் | needs native review |
| `goods.parcel.other` | the parcels | பார்சல்கள் | needs native review |
| `goods.rations.one` | the sack of rations | ரேஷன் மூட்டை | needs native review |
| `goods.rations.other` | the sacks of rations | ரேஷன் மூட்டைகள் | needs native review |
| `goods.reel.one` | the film reel | படச்சுருள் | needs native review |
| `goods.reel.other` | the film reels | படச்சுருள்கள் | needs native review |
| `goods.the_goods` | the goods | சரக்கு | needs native review |
| `goods.tiffin.one` | the lunch box | மதிய உணவுப் பெட்டி | needs native review |
| `goods.tiffin.other` | the lunch boxes | மதிய உணவுப் பெட்டிகள் | needs native review |
| `goods.vessel.one` | the sambar vessel | சாம்பார் பாத்திரம் | needs native review |
| `goods.vessel.other` | the sambar vessels | சாம்பார் பாத்திரங்கள் | needs native review |
| `guide.accelerate` | Accelerate | வேகம் கூட்டுங்கள் | needs native review |
| `guide.action_pad` | Action: get in, talk, pick up, hand over | செயல்: ஏறுங்கள், பேசுங்கள், எடுங்கள், கொடுங்கள் | needs native review |
| `guide.action_touch` | Action: GET IN, TALK, PICK UP, HAND OVER, ENTER | செயல்: ஏறு, பேசு, எடு, கொடு, உள்ளே செல் | needs native review |
| `guide.big_button` | Big round button | பெரிய வட்டப் பொத்தான் | needs native review |
| `guide.brake_or_space` | S or Space | S அல்லது Space | needs native review |
| `guide.brake_reverse` | Brake; hold when stopped to reverse | பிரேக்; நின்றபின் அழுத்திப் பிடித்தால் பின்னால் செல்லும் | needs native review |
| `guide.drag_side` | Drag the {0} side | {0} பக்கத்தை இழுங்கள் | needs native review |
| `guide.exit_stopped` | Get out when stopped | வண்டி நின்றதும் இறங்குங்கள் | needs native review |
| `guide.foot.walk_run` | Walk; push to the edge to run | நடக்கலாம்; ஓட ஸ்டிக்கை ஓரம் வரை தள்ளுங்கள் | needs native review |
| `guide.gas` | Gas | வேகம் கூட்டுங்கள் | needs native review |
| `guide.get_out` | Get out | இறங்குங்கள் | needs native review |
| `guide.group.anywhere` | ANYWHERE | எப்போதும் | needs native review |
| `guide.group.driving` | DRIVING | ஓட்டும்போது | needs native review |
| `guide.group.foot` | ON FOOT | நடக்கும்போது | needs native review |
| `guide.group.train` | TRAIN CAB | ரயில் கேபின் | needs native review |
| `guide.horn` | Horn | ஹாரன் | needs native review |
| `guide.horn_pad` | Horn (siren on an ambulance or police car) | ஹாரன் (ஆம்புலன்ஸ் அல்லது போலீஸ் காரில் சைரன்) | needs native review |
| `guide.horn_touch` | Horn (SIREN on an ambulance or police car) | ஹாரன் (ஆம்புலன்ஸ் அல்லது போலீஸ் காரில் சைரன்) | needs native review |
| `guide.jobs` | The job board and your stages | வேலைப் பலகையும் உங்கள் நிலைகளும் | needs native review |
| `guide.jump` | Jump | குதியுங்கள் | needs native review |
| `guide.look` | Look round | சுற்றிப் பாருங்கள் | needs native review |
| `guide.mouse_drag` | Mouse drag | மவுஸை இழுக்கவும் | needs native review |
| `guide.or` | {0} or {1} | {0} அல்லது {1} | needs native review |
| `guide.pad.circle` | Circle | வட்டம் | needs native review |
| `guide.pad.cross` | Cross | குறுக்கு | needs native review |
| `guide.pad.select` | Select | Select | needs native review |
| `guide.pad.square` | Square | சதுரம் | needs native review |
| `guide.pad.start` | Start | Start | needs native review |
| `guide.pad.triangle` | Triangle | முக்கோணம் | needs native review |
| `guide.pad.view` | View | View | needs native review |
| `guide.pause` | Pause | இடைநிறுத்தம் | needs native review |
| `guide.pause_menu` | Pause: resume, change the time, weather, sound or the controls, or go to the title | இடைநிறுத்தம்: தொடரலாம்; நேரம், வானிலை, ஒலி, கட்டுப்பாடுகளை மாற்றலாம்; அல்லது தலைப்புத் திரைக்குச் செல்லலாம் | needs native review |
| `guide.run` | Run | ஓட | needs native review |
| `guide.side.left` | left | இடது | needs native review |
| `guide.side.right` | right | வலது | needs native review |
| `guide.slide_side` | Slide the {0} side | {0} பக்கத்தில் நகர்த்துங்கள் | needs native review |
| `guide.small_button` | Small button above it | அதற்கு மேலே உள்ள சிறிய பொத்தான் | needs native review |
| `guide.steer` | Steer | திருப்புங்கள் | needs native review |
| `guide.steer_touch` | Steer: touch anywhere, slide sideways; it centres itself | திருப்ப: எங்கு வேண்டுமானாலும் தொட்டுப் பக்கவாட்டில் நகர்த்துங்கள்; தானாக நடுவுக்கு வந்துவிடும் | needs native review |
| `guide.stick.left` | Left stick | இடது ஸ்டிக் | needs native review |
| `guide.stick.right` | Right stick | வலது ஸ்டிக் | needs native review |
| `guide.stick_appears` | A stick appears: walk; push to the edge to run | ஒரு ஸ்டிக் தோன்றும்: நடக்கலாம்; ஓட ஓரம் வரை தள்ளுங்கள் | needs native review |
| `guide.stick_appears_toggle` | A stick appears: walk; tap RUN to run | ஒரு ஸ்டிக் தோன்றும்: நடக்கலாம்; ஓட 'ஓடு' பொத்தானைத் தட்டுங்கள் | needs native review |
| `guide.touch_side` | Touch the {0} side | {0} பக்கத்தைத் தொடுங்கள் | needs native review |
| `guide.walk` | Walk | நடக்க | needs native review |
| `hill.board` | Ghat road: {0} hairpin bends | மலைச் சாலை: {0} கொண்டை ஊசி வளைவுகள் | needs native review |
| `hill.falls` | Thendral Falls | தென்றல் அருவி | needs native review |
| `hill.falls.relax` | Stand still by the water a while and listen. | சற்று நேரம் நீரருகே அமைதியாக நின்று கேளுங்கள். | needs native review |
| `hill.falls.rested` | Calm and rested. | அமைதியாக, ஓய்வாக. | needs native review |
| `hill.falls.trickle` | Only a thin flow now: the falls run full from November to January. | இப்போது மெல்லிய ஓட்டம் மட்டுமே: நவம்பர் முதல் ஜனவரி வரை அருவி நிறைந்து ஓடும். | needs native review |
| `hill.greeting` | {0} hairpin bends ahead. Use a low gear and sound the horn at the bends. | முன்னால் {0} கொண்டை ஊசி வளைவுகள். குறைந்த கியரில் ஓட்டி, வளைவுகளில் ஒலி எழுப்புங்கள். | needs native review |
| `hill.hairpin` | Hairpin {0}/{1} | கொண்டை ஊசி வளைவு {0}/{1} | needs native review |
| `hill.name` | Kurinji Hill | குறிஞ்சி மலை | needs native review |
| `hill.place.falls` | Waterfall | அருவி | needs native review |
| `hill.place.viewpoint` | View point | காட்சி முனை | needs native review |
| `hill.road` | Kurinji Ghat Road | குறிஞ்சி மலைப் பாதை | needs native review |
| `hill.viewpoint` | View point | காட்சி முனை | needs native review |
| `hud.cargo` | Cargo | சரக்கு | needs native review |
| `hud.go_inside` | GO INSIDE | உள்ளே செல் | needs native review |
| `hud.goals_met` | {0} of {1} goals | {1} இலக்குகளில் {0} | needs native review |
| `hud.jobs` | JOBS | வேலைகள் | needs native review |
| `hud.km` | {0} km | {0} கி.மீ | needs native review |
| `hud.lift` | LIFT | தூக்கு | needs native review |
| `hud.m` | {0} m | {0} மீ | needs native review |
| `hud.medal.bronze` | Bronze | வெண்கலம் | needs native review |
| `hud.medal.gold` | Gold | தங்கம் | needs native review |
| `hud.medal.silver` | Silver | வெள்ளி | needs native review |
| `hud.medal_line` | {0} medal | {0} பதக்கம் | needs native review |
| `hud.noticed` | Noticed | கவனிக்கப்பட்டது | needs native review |
| `hud.patient` | Patient | நோயாளி | needs native review |
| `hud.pause` | PAUSE | இடைநிறுத்து | needs native review |
| `hud.replay` | (replay) | (மீண்டும் விளையாடியது) | needs native review |
| `hud.stages` | Stages {0}/{1} | நிலைகள் {0}/{1} | needs native review |
| `hud.take` | TAKE | ஏற்றுக்கொள் | needs native review |
| `hud.world_text` | {0} roads · {1} chunks | {0} சாலைகள் · {1} பகுதிகள் | needs native review |
| `intro.city` | Chennai | சென்னை | needs native review |
| `intro.skip` | Tap or press a key to skip | தவிர்க்கத் தொடவும் அல்லது ஒரு விசையை அழுத்தவும் | needs native review |
| `intro.stamp` | {0} · {1} | {0} · {1} | needs native review |
| `item.bajji` | Bajji | பஜ்ஜி | needs native review |
| `item.balloon_game` | Balloon shooting | பலூன் சுடுதல் | needs native review |
| `item.banana` | Banana | வாழைப்பழம் | needs native review |
| `item.biscuit` | Biscuit | பிஸ்கட் | needs native review |
| `item.brinjal` | Brinjal | கத்தரிக்காய் | needs native review |
| `item.bun` | Bun | பன் | needs native review |
| `item.cabbage` | Cabbage | முட்டைக்கோஸ் | needs native review |
| `item.coconut` | Coconut | தேங்காய் | needs native review |
| `item.coffee` | Coffee | காபி | needs native review |
| `item.corn` | Roasted corn | சுட்ட சோளம் | needs native review |
| `item.crab` | Crab | நண்டு | needs native review |
| `item.dosa` | Dosa | தோசை | needs native review |
| `item.filter_coffee` | Filter coffee | ஃபில்டர் காபி | needs native review |
| `item.fish_fry` | Fish fry | மீன் வறுவல் | needs native review |
| `item.greens` | Greens | கீரை | needs native review |
| `item.idli` | Idli | இட்லி | needs native review |
| `item.jasmine` | Jasmine | மல்லிகை | needs native review |
| `item.juice` | Juice | ஜூஸ் | needs native review |
| `item.kite` | Kite | பட்டம் | needs native review |
| `item.lemon` | Lemon | எலுமிச்சை | needs native review |
| `item.marigold` | Marigold | செண்டுமல்லி | needs native review |
| `item.meals` | Meals | சாப்பாடு | needs native review |
| `item.murukku` | Murukku | முறுக்கு | needs native review |
| `item.onion` | Onion | வெங்காயம் | needs native review |
| `item.peanut` | Boiled peanuts | வேர்க்கடலை | needs native review |
| `item.pomfret` | Pomfret | வவ்வால் மீன் | needs native review |
| `item.pongal` | Pongal | பொங்கல் | needs native review |
| `item.potato` | Potato | உருளைக்கிழங்கு | needs native review |
| `item.prawn` | Prawns | இறால் | needs native review |
| `item.raw_mango` | Raw mango | மாங்காய் | needs native review |
| `item.rose` | Rose | ரோஜா | needs native review |
| `item.sardine` | Sardines | மத்தி | needs native review |
| `item.seer_fish` | Seer fish | வஞ்சிரம் | needs native review |
| `item.sundal` | Sundal | சுண்டல் | needs native review |
| `item.tea` | Tea | டீ | needs native review |
| `item.tender_coconut` | Tender coconut | இளநீர் | needs native review |
| `item.tomato` | Tomato | தக்காளி | needs native review |
| `item.vadai` | Vadai | வடை | needs native review |
| `jack.say.help` | Help! Somebody help! | ஐயோ! யாராவது காப்பாத்துங்க! | needs native review |
| `jack.say.my_car` | Hey! That's my car! | டேய்! அது என் வண்டி! | needs native review |
| `jack.say.take_it` | Okay, okay! Take it, take it! | சரி சரி! எடுத்துக்கோ, எடுத்துக்கோ! | needs native review |
| `jack.say.thief` | Thief! Stop, thief! | திருடன்! திருடன்! பிடிங்க! | needs native review |
| `job.avoid_kept` | Kept off {0}: +{1}% | {0}-ஐத் தவிர்த்தீர்கள்: +{1}% | needs native review |
| `job.avoid_stuck` | Stuck on {0} for {1} s: -{2}% | {0}-இல் {1} வினாடி சிக்கினீர்கள்: -{2}% | needs native review |
| `job.needs_rep` | Needs reputation {0} | நற்பெயர் {0} தேவை | needs native review |
| `job.note.bumps.one` | {n} bump: -{pct}% | {n} மோதல்: -{pct}% | needs native review |
| `job.note.bumps.other` | {n} bumps: -{pct}% | {n} மோதல்கள்: -{pct}% | needs native review |
| `job.note.bumps_only.one` | {n} bump | {n} மோதல் | needs native review |
| `job.note.bumps_only.other` | {n} bumps | {n} மோதல்கள் | needs native review |
| `job.note.carried.one` | {n} passenger carried, ₹{fares} in fares | {n} பயணி ஏற்றப்பட்டார், கட்டணம் ₹{fares} | needs native review |
| `job.note.carried.other` | {n} passengers carried, ₹{fares} in fares | {n} பயணிகள் ஏற்றப்பட்டனர், கட்டணம் ₹{fares} | needs native review |
| `job.note.late.one` | {n} stop late: -{pct}% | {n} நிறுத்தம் தாமதம்: -{pct}% | needs native review |
| `job.note.late.other` | {n} stops late: -{pct}% | {n} நிறுத்தங்கள் தாமதம்: -{pct}% | needs native review |
| `job.note.left` | {0} left waiting with a seat free | இடம் இருந்தும் {0} பேர் காத்திருக்க விடப்பட்டனர் | needs native review |
| `job.note.missed` | {0} carried past their stop | {0} பேரை அவர்கள் இறங்க வேண்டிய இடத்தைத் தாண்டிக் கொண்டுசென்றீர்கள் | needs native review |
| `job.note.parcel` | Parcel undamaged: +25% | பார்சல் சேதமில்லை: +25% | needs native review |
| `job.note.rating` | {0}★ rating: {1}₹{2} tip | {0}★ மதிப்பீடு: {1}₹{2} டிப்ஸ் | needs native review |
| `job.note.reached` | Reached {0} | {0} சென்றடைந்தீர்கள் | needs native review |
| `job.note.shift_up` | Shift time up | ஷிஃப்ட் நேரம் முடிந்தது | needs native review |
| `job.note.smooth` | Smooth ride: +20% | சுமுகமான பயணம்: +20% | needs native review |
| `job.note.time_left` | {0}% of the time left | {0}% நேரம் மீதம் | needs native review |
| `job.offered_only` | Offered {0} only | {0} மட்டும் கிடைக்கும் | needs native review |
| `ko.bill` | Hospital bill | மருத்துவமனைக் கட்டணம் | needs native review |
| `ko.bill_amount` | ₹{0} | ₹{0} | needs native review |
| `ko.hospital` | Nearest hospital | அருகிலுள்ள மருத்துவமனை | needs native review |
| `ko.hospital_at` | Nearest hospital · {0} | அருகிலுள்ள மருத்துவமனை · {0} | needs native review |
| `ko.hospital_government` | Government Hospital | அரசு மருத்துவமனை | needs native review |
| `ko.keep` | You keep | உங்களிடம் இருப்பவை | needs native review |
| `ko.keep_list` | Weapons · the rest of your cash · the stage, from its start | ஆயுதங்கள் · மீதிப் பணம் · கட்டம், தொடக்கத்திலிருந்து | needs native review |
| `ko.load_save` | LOAD SAVE | சேமிப்பைத் திற | needs native review |
| `ko.title` | Knocked out | மயக்கம் | needs native review |
| `ko.title_drowned` | Drowned | நீரில் மூழ்கினீர்கள் | needs native review |
| `ko.wake_at` | You wake up at | நீங்கள் கண் விழிக்கும் இடம் | needs native review |
| `ko.wake_up` | WAKE UP | கண் விழி | needs native review |
| `ko.waking` | Waking up… | கண் விழிக்கிறீர்கள்… | needs native review |
| `life.change_clothes` | You change into the {0}. Your mother says it needs ironing. | நீங்கள் {0} அணிகிறீர்கள். அம்மா, "அயன் பண்ணனும்" என்கிறார். | needs native review |
| `life.escalator` | The escalator is jammed with families taking a group photo on every step. Ten minutes to go up one floor. | நகரும் படிக்கட்டின் ஒவ்வொரு படியிலும் குடும்பங்கள் குரூப் ஃபோட்டோ எடுப்பதால் நெரிசல். ஒரு மாடி ஏறப் பத்து நிமிடம் ஆகிறது. | needs native review |
| `life.film.filter-coffee-kadhal.genre` | Romance | காதல் | needs native review |
| `life.film.filter-coffee-kadhal.plot` | Two rival coffee-stall owners on the same street fall in love during a week of monsoon rain. | ஒரே தெருவில் உள்ள இரண்டு போட்டி காபிக் கடைக்காரர்கள், ஒரு வாரம் பெய்யும் பருவமழையில் காதலில் விழுகிறார்கள். | needs native review |
| `life.film.filter-coffee-kadhal.scene.0` | A song in the rain, under one shared umbrella with a hole in it. | ஓட்டை விழுந்த ஒரே குடையின் கீழ், மழையில் ஒரு பாட்டு. | needs native review |
| `life.film.filter-coffee-kadhal.scene.1` | They argue over chicory for ten full minutes, then hold hands. | சிக்கரியைப் பற்றிப் பத்து நிமிடம் முழுக்கச் சண்டை போட்டுவிட்டு, பிறகு கைகோர்க்கிறார்கள். | needs native review |
| `life.film.filter-coffee-kadhal.title` | Filter Coffee Kadhal | ஃபில்டர் காபி காதல் | needs native review |
| `life.film.roundtana-thunder.genre` | Action drama | ஆக்ஷன் நாடகம் | needs native review |
| `life.film.roundtana-thunder.plot` | A soft-spoken bus conductor stands up to the gang that hoards the neighbourhood's water tankers. | மென்மையாகப் பேசும் ஒரு பேருந்து நடத்துநர், ஊரின் தண்ணீர் லாரிகளைப் பதுக்கும் கும்பலை எதிர்த்து நிற்கிறார். | needs native review |
| `life.film.roundtana-thunder.scene.0` | The conductor stops a runaway tanker with one punch-ticket. | ஓடிப்போன தண்ணீர் லாரியை நடத்துநர் ஒரே டிக்கெட் பஞ்சில் நிறுத்துகிறார். | needs native review |
| `life.film.roundtana-thunder.scene.1` | Slow-motion walk through a water-pipe shower, three times. | தண்ணீர்க் குழாய் மழையில் ஸ்லோ மோஷன் நடை, மூன்று முறை. | needs native review |
| `life.film.roundtana-thunder.title` | Roundtana Thunder | ரவுண்டானா தண்டர் | needs native review |
| `life.film.sambar-sunday.genre` | Family comedy | குடும்பக் காமெடி | needs native review |
| `life.film.sambar-sunday.plot` | Three generations of one family fight over the last vada at a cousin's wedding lunch. | ஒரு குடும்பத்தின் மூன்று தலைமுறையினர், ஒரு உறவினர் கல்யாண விருந்தில் கடைசி வடைக்காகச் சண்டை போடுகிறார்கள். | needs native review |
| `life.film.sambar-sunday.scene.0` | Grandfather hides the vada inside his turban. | தாத்தா வடையைத் தன் தலைப்பாகைக்குள் ஒளித்து வைக்கிறார். | needs native review |
| `life.film.sambar-sunday.scene.1` | The bride's uncle starts a sambar-tasting contest that nobody asked for. | மணப்பெண்ணின் மாமா யாருமே கேட்காத சாம்பார் ருசிப் போட்டியைத் தொடங்குகிறார். | needs native review |
| `life.film.sambar-sunday.title` | Sambar Sunday | சாம்பார் சண்டே | needs native review |
| `life.film_line` | {0} ({1}). {2} | {0} ({1}). {2} | needs native review |
| `life.film_over` | {0} is over at {1}. | {0} படம் {1}-க்கு முடிகிறது. | needs native review |
| `life.free_socks` | BUY 1 GET 1*: your free item is a pair of socks (*see small print). | ஒன்று வாங்கினால் ஒன்று இலவசம்*: உங்கள் இலவசப் பொருள் ஒரு ஜோடி சாக்ஸ் (*விதிமுறைகளைப் பாருங்கள்). | needs native review |
| `life.free_socks_again` | The free item is socks again; you already have socks. | இலவசப் பொருள் மறுபடியும் சாக்ஸ்தான்; உங்களிடம் ஏற்கெனவே சாக்ஸ் இருக்கிறது. | needs native review |
| `life.gym_pass` | A day pass is ₹{0}. The trainer suggests push-ups at home. | ஒரு நாள் அனுமதி ₹{0}. பயிற்சியாளர் வீட்டிலேயே புஷ்-அப் செய்யச் சொல்கிறார். | needs native review |
| `life.healthy` | The doctor checks you over: perfectly healthy. The nurse gives you a lollipop anyway. | மருத்துவர் பரிசோதிக்கிறார்: முழு ஆரோக்கியம். இருந்தாலும் செவிலியர் உங்களுக்கு ஒரு லாலிபாப் கொடுக்கிறார். | needs native review |
| `life.moment.end` | The credits roll and half the hall is already outside, discussing the climax. | டைட்டில் கார்டு ஓடுகிறது; பாதி அரங்கம் ஏற்கெனவே வெளியே நின்று க்ளைமாக்ஸைப் பற்றிப் பேசிக்கொண்டிருக்கிறது. | needs native review |
| `life.moment.entry` | The hero's entry: the whole hall whistles, and paper confetti rains from the back rows. | ஹீரோ என்ட்ரி: அரங்கமே விசில் அடிக்கிறது, பின் வரிசைகளிலிருந்து காகிதத் துண்டுகள் மழையாகப் பொழிகின்றன. | needs native review |
| `life.moment.interval` | INTERVAL. Everyone rushes the snack counter at once, as if the popcorn might run out. | இன்டர்வெல். பாப்கார்ன் தீர்ந்துவிடுமோ என்பது போல எல்லோரும் ஒரே நேரத்தில் தின்பண்டக் கவுண்ட்டருக்கு ஓடுகிறார்கள். | needs native review |
| `life.moment.phone` | Someone's phone rings, loudly. He answers: "I'm in the theatre, the hero just came. Call me at the interval." | யாரோ ஒருவரின் போன் உரக்க அடிக்கிறது. அவர் எடுத்துச் சொல்கிறார்: "தியேட்டர்ல இருக்கேன், ஹீரோ இப்பதான் வந்தாரு. இன்டர்வெல்ல கூப்பிடு." | needs native review |
| `life.no_film` | No such film. | அப்படி ஒரு படம் இல்லை. | needs native review |
| `life.no_popcorn` | No money for popcorn. Your neighbour offers you one piece. | பாப்கார்னுக்குப் பணம் இல்லை. பக்கத்து இருக்கைக்காரர் உங்களுக்கு ஒரே ஒரு துண்டு தருகிறார். | needs native review |
| `life.not_for_sale` | Not for sale. | விற்பனைக்கு இல்லை. | needs native review |
| `life.not_ill` | You are not ill. The man behind you in the queue asks if you will give him your token. | உங்களுக்கு உடம்பு சரியில்லை என்று ஒன்றுமில்லை. வரிசையில் பின்னால் நிற்பவர், "உங்க டோக்கனை எனக்குத் தருவீங்களா?" என்று கேட்கிறார். | needs native review |
| `life.outfit.everyday` | Everyday shirt and trousers | தினசரி சட்டை, பேண்ட் | needs native review |
| `life.outfit.festival` | Green festival shirt | பச்சைப் பண்டிகைச் சட்டை | needs native review |
| `life.outfit.lower.everyday` | everyday shirt and trousers | தினசரி சட்டை, பேண்ட் | needs native review |
| `life.outfit.lower.festival` | green festival shirt | பச்சைப் பண்டிகைச் சட்டை | needs native review |
| `life.outfit.lower.maroon-shirt` | maroon silk-cotton shirt | மரூன் நிற பட்டுப்பருத்திச் சட்டை | needs native review |
| `life.outfit.lower.mustard-kurta` | mustard kurta | கடுகு நிறக் குர்தா | needs native review |
| `life.outfit.lower.track-suit` | blue track suit | நீல நிற டிராக் சூட் | needs native review |
| `life.outfit.maroon-shirt` | Maroon silk-cotton shirt | மரூன் நிற பட்டுப்பருத்திச் சட்டை | needs native review |
| `life.outfit.mustard-kurta` | Mustard kurta | கடுகு நிறக் குர்தா | needs native review |
| `life.outfit.track-suit` | Blue track suit | நீல நிற டிராக் சூட் | needs native review |
| `life.outfit_bought` | You buy the {0} and wear it out of the shop. {1} | நீங்கள் {0} வாங்கி, கடையிலிருந்து அதை அணிந்தபடியே வெளியே வருகிறீர்கள். {1} | needs native review |
| `life.outfit_costs` | The {0} is ₹{1}. You have ₹{2}. | {0} விலை ₹{1}. உங்களிடம் ₹{2} இருக்கிறது. | needs native review |
| `life.own` | You already own the {0}. | {0} ஏற்கெனவே உங்களிடம் இருக்கிறது. | needs native review |
| `life.popcorn` | Popcorn, ₹{0}. By the time you are back, your neighbour has eaten a third of it. | பாப்கார்ன், ₹{0}. நீங்கள் திரும்பி வருவதற்குள் பக்கத்து இருக்கைக்காரர் மூன்றில் ஒரு பங்கைச் சாப்பிட்டுவிட்டார். | needs native review |
| `life.queue_done` | Three hours, one token number and four new friends in the queue later, you are treated for free. | மூன்று மணி நேரம், ஒரு டோக்கன் எண், வரிசையில் நான்கு புது நண்பர்கள் - அதன் பிறகு இலவசமாகச் சிகிச்சை கிடைக்கிறது. | needs native review |
| `life.reps.low` | {0} of {1} good reps. The trainer says you lifted more selfies than weights. Not counted. | {1}-இல் {0} சரியான முறை. பயிற்சியாளர், "நீங்க எடையை விட செல்ஃபியைத்தான் அதிகம் தூக்கினீங்க" என்கிறார். கணக்கில் சேராது. | needs native review |
| `life.reps.rest` | {0} of {1} good reps. You already trained today: rest days build muscle too. Come back tomorrow. | {1}-இல் {0} சரியான முறை. இன்று ஏற்கெனவே பயிற்சி செய்துவிட்டீர்கள்; ஓய்வு நாட்களும் தசையை வளர்க்கும். நாளை வாருங்கள். | needs native review |
| `life.reps.top` | {0} of {1} good reps. Already at top fitness: the trainer asks you to demonstrate for the new joiners. | {1}-இல் {0} சரியான முறை. ஏற்கெனவே உச்ச உடல் தகுதியில் இருக்கிறீர்கள்; புதிதாகச் சேர்ந்தவர்களுக்குச் செய்து காட்டச் சொல்கிறார் பயிற்சியாளர். | needs native review |
| `life.reps.up` | {0} of {1} good reps. Fitness {2}/{3}: sprinting is {4}% faster. | {1}-இல் {0} சரியான முறை. உடல் தகுதி {2}/{3}: ஓட்டம் {4}% வேகமாகிறது. | needs native review |
| `life.sleep` | You sleep until {0}. The neighbour's pressure cooker whistles you awake, fully rested. Game saved. | நீங்கள் {0} வரை தூங்குகிறீர்கள். பக்கத்து வீட்டு குக்கர் விசில் உங்களை எழுப்புகிறது; நன்றாக ஓய்வெடுத்துவிட்டீர்கள். ஆட்டம் சேமிக்கப்பட்டது. | needs native review |
| `life.snack.bajji-plate` | Bajji plate | பஜ்ஜி தட்டு | needs native review |
| `life.snack.corn-cup` | Masala corn cup | மசாலா கார்ன் கப் | needs native review |
| `life.snack.filter-coffee` | Filter coffee | ஃபில்டர் காபி | needs native review |
| `life.snack_bought` | {0}: +{1} health. | {0}: +{1} உடல்நலம். | needs native review |
| `life.snack_costs` | {0} is ₹{1}. You have ₹{2}. | {0} விலை ₹{1}. உங்களிடம் ₹{2} இருக்கிறது. | needs native review |
| `life.sold_out` | Sold out. | தீர்ந்துவிட்டது. | needs native review |
| `life.ticket_costs` | A ticket is ₹{0}. You have ₹{1}. | டிக்கெட் ₹{0}. உங்களிடம் ₹{1} இருக்கிறது. | needs native review |
| `life.treat_ambulance` | You came in with the ambulance, so the staff treat you free. A bandage, a tetanus shot and a lecture about helmets. | நீங்கள் ஆம்புலன்ஸில் வந்ததால் இலவசமாகச் சிகிச்சை அளிக்கிறார்கள். ஒரு கட்டு, ஒரு டெட்டனஸ் ஊசி, ஹெல்மெட் பற்றி ஒரு அறிவுரை. | needs native review |
| `life.treat_costs` | Treatment costs ₹{0} and you have ₹{1}. The free counter is always open, if you can wait. | சிகிச்சைக்கு ₹{0} ஆகும்; உங்களிடம் ₹{1} இருக்கிறது. காத்திருக்க முடிந்தால் இலவசக் கவுண்ட்டர் எப்போதும் திறந்திருக்கும். | needs native review |
| `life.treat_paid` | Bandaged and patched up for ₹{0}. The doctor writes "rest" on the prescription in very large letters. | ₹{0}-க்குக் கட்டுப்போட்டுச் சரிசெய்தார்கள். மருத்துவர் மருந்துச் சீட்டில் "ஓய்வு" என்று பெரிய எழுத்தில் எழுதுகிறார். | needs native review |
| `life.wait` | You wait until {0}. | {0} வரை காத்திருக்கிறீர்கள். | needs native review |
| `life.wait_lobby` | You wait in the lobby for the {0} show. | {0} காட்சிக்காக லாபியில் காத்திருக்கிறீர்கள். | needs native review |
| `life.walk_in` | You walk in just as the {0} show starts. | {0} காட்சி தொடங்கும் நேரத்திலேயே உள்ளே நுழைகிறீர்கள். | needs native review |
| `loading.close` | CLOSE | மூடு | needs native review |
| `loading.dots` | {0}… | {0}… | needs native review |
| `loading.fail` | Could not load | ஏற்ற முடியவில்லை | needs native review |
| `loading.fail_step` | Could not finish: {0} | முடிக்க முடியவில்லை: {0} | needs native review |
| `loading.film.0` | The Marina at golden hour | பொன்மாலைப் பொழுதில் மெரினா | needs native review |
| `loading.film.1` | Auto rickshaws on Anna Salai | அண்ணா சாலையில் ஆட்டோக்கள் | needs native review |
| `loading.film.2` | When the monsoon comes | பருவமழை வரும்போது | needs native review |
| `loading.film.3` | A temple tower at dusk | அந்தி வேளையில் ஒரு கோபுரம் | needs native review |
| `loading.film.4` | Chennai Central, the night trains | சென்னை சென்ட்ரல், இரவு ரயில்கள் | needs native review |
| `loading.film.5` | The temple tank at night | இரவில் கோயில் குளம் | needs native review |
| `loading.gl_start` | Started on the OpenGL renderer: the last starts on Vulkan did not finish. SETTINGS can change it back. | OpenGL ரெண்டரருடன் தொடங்கியது: Vulkan உடன் கடந்த தொடக்கங்கள் முடியவில்லை. SETTINGS-இல் மாற்றலாம். | needs native review |
| `loading.retry` | TRY AGAIN | மீண்டும் முயற்சி | needs native review |
| `loading.safe_start` | Safe start: the last start did not finish (it stopped at: {0}). Low graphics this time. | பாதுகாப்பான தொடக்கம்: கடந்த முறை ஏற்றுதல் முடியவில்லை (நின்ற இடம்: {0}). இம்முறை குறைந்த கிராபிக்ஸ். | needs native review |
| `loading.slow` | Still working on: {0} ({1} s). A slow phone can need a minute. | இன்னும் நடந்துகொண்டிருக்கிறது: {0} ({1} வினாடி). மெதுவான போனுக்கு ஒரு நிமிடம் ஆகலாம். | needs native review |
| `loading.slow_default` | loading | ஏற்றுகிறது | needs native review |
| `loading.slow_last` | Still working on: {0} ({1} s), last: {2}. A slow phone can need a minute. | இன்னும் நடந்துகொண்டிருக்கிறது: {0} ({1} வினாடி), கடைசியாக: {2}. மெதுவான போனுக்கு ஒரு நிமிடம் ஆகலாம். | needs native review |
| `loading.starting` | Starting the game | விளையாட்டு தொடங்குகிறது | needs native review |
| `loading.step.0` | Reading the map of Chennai | சென்னை வரைபடத்தைப் படிக்கிறது | needs native review |
| `loading.step.1` | Reading the streets | தெருக்களைப் படிக்கிறது | needs native review |
| `loading.step.2` | Building the streets around you | உங்களைச் சுற்றியுள்ள தெருக்களை உருவாக்குகிறது | needs native review |
| `loading.step.3` | Parking the vehicles | வாகனங்களை நிறுத்துகிறது | needs native review |
| `loading.step.4` | Running the trains | ரயில்களை ஓடவிடுகிறது | needs native review |
| `loading.tip.0` | Chennai was called Madras until 1996. | 1996 வரை சென்னையை மெட்ராஸ் என்று அழைத்தார்கள். | needs native review |
| `loading.tip.1` | Tap RUN to run; it stops when you let go of the stick. | ஓட 'ஓடு' பொத்தானைத் தட்டுங்கள்; ஸ்டிக்கை விட்டால் நின்றுவிடும். | needs native review |
| `loading.tip.2` | Chennai Central railway station opened in 1873. | சென்னை சென்ட்ரல் ரயில் நிலையம் 1873-இல் திறக்கப்பட்டது. | needs native review |
| `loading.tip.3` | Change the time of day or the weather from PAUSE or SETTINGS. | நேரத்தையும் வானிலையையும் 'இடைநிறுத்து' அல்லது 'அமைப்புகள்' பகுதியில் மாற்றலாம். | needs native review |
| `loading.tip.4` | Marina Beach is one of the longest urban beaches in the world. | உலகின் மிக நீளமான நகரக் கடற்கரைகளில் மெரினாவும் ஒன்று. | needs native review |
| `map.close` | CLOSE | மூடு | needs native review |
| `map.credit_estimated` | {0}, estimated heights and widths | {0}, உயரங்களும் அகலங்களும் மதிப்பீடு | needs native review |
| `map.drawing` | Drawing the map... | வரைபடத்தை வரைகிறது... | needs native review |
| `map.kind.character` | Character | நபர் | needs native review |
| `map.kind.contact` | Work | வேலை | needs native review |
| `map.kind.dropoff` | Drop off | இறக்கும் இடம் | needs native review |
| `map.kind.fight` | Fight | சண்டை | needs native review |
| `map.kind.mission` | Mission | பணி | needs native review |
| `map.kind.pickup` | Pick up | ஏற்றும் இடம் | needs native review |
| `map.kind.place` | Place | இடம் | needs native review |
| `map.kind.target` | Target | இலக்கு | needs native review |
| `map.kind.vehicle` | Vehicle | வாகனம் | needs native review |
| `map.me` | ME | நான் | needs native review |
| `map.north` | N | வ | needs native review |
| `map.title` | MAP | வரைபடம் | needs native review |
| `menu.pause.character` | Character | கதாபாத்திரம் | needs native review |
| `menu.pause.journal` | HERITAGE JOURNAL | பாரம்பரியக் குறிப்பேடு | needs native review |
| `menu.pause.phone` | PHONE | ஃபோன் | needs native review |
| `menu.pause.resume` | RESUME | தொடர் | needs native review |
| `menu.pause.tip` | Pause | இடைநிறுத்து | needs native review |
| `menu.pause.title` | PAUSED | இடைநிறுத்தம் | needs native review |
| `menu.settings.instant` | Changes apply instantly | மாற்றங்கள் உடனே பொருந்தும் | needs native review |
| `menu.settings.open_controller` | OPEN CONTROLLER TUNING | கன்ட்ரோலர் அமைப்பைத் திற | needs native review |
| `menu.settings.reset_tab` | RESET THIS TAB | இந்தப் பகுதியை மீட்டமை | needs native review |
| `menu.settings.tab_access` | ACCESS | அணுகல் | needs native review |
| `menu.settings.tab_audio` | AUDIO | ஒலி | needs native review |
| `menu.settings.tab_camera` | CAMERA | கேமரா | needs native review |
| `menu.settings.tab_controller` | CONTROLLER | கன்ட்ரோலர் | needs native review |
| `menu.settings.tab_touch` | TOUCH | தொடு | needs native review |
| `msn.aboard` | {0}/{1} aboard | {0}/{1} பேர் உள்ளே | needs native review |
| `msn.all_complete` | All stages complete | எல்லா நிலைகளும் முடிந்தன | needs native review |
| `msn.all_complete_detail` | Free roam: the city is yours. | சுதந்திரமாகச் சுற்றுங்கள்: நகரம் உங்களுடையது. | needs native review |
| `msn.all_done_detail` | Every stage is complete. The city is yours. | எல்லா நிலைகளும் முடிந்தன. நகரம் உங்களுடையது. | needs native review |
| `msn.avoided` | {sp}· {s} s on {name} | {sp}· {name}-இல் {s} வினாடி | needs native review |
| `msn.back_checkpoint` | {0}: back to the checkpoint | {0}: சேமிப்புப் புள்ளிக்குத் திரும்புகிறது | needs native review |
| `msn.best` | best ₹{0} | சிறந்தது ₹{0} | needs native review |
| `msn.board_default` | Everyday work around the city. Failing a job costs a fine and reputation, never the game. Reputation {0}. | நகரைச் சுற்றிய அன்றாட வேலைகள். வேலையில் தோற்றால் அபராதமும் நற்பெயர் இழப்பும் மட்டுமே, ஆட்டம் முடியாது. நற்பெயர் {0}. | needs native review |
| `msn.board_on_job` | On the job: {0}. Quitting costs ₹{1} and reputation. | வேலையில் இருக்கிறீர்கள்: {0}. விட்டுவிட்டால் ₹{1} அபராதமும் நற்பெயர் இழப்பும். | needs native review |
| `msn.bump` | Bump! | மோதல்! | needs native review |
| `msn.bump_cost` | That will cost you | இது உங்களுக்குச் செலவாகும் | needs native review |
| `msn.bump_patient` | Careful with the patient | நோயாளி இருக்கிறார், கவனம் | needs native review |
| `msn.bumps.one` | {sp}· {n} bump | {sp}· {n} மோதல் | needs native review |
| `msn.bumps.other` | {sp}· {n} bumps | {sp}· {n} மோதல்கள் | needs native review |
| `msn.checkpoint` | Checkpoint | சேமிப்புப் புள்ளி | needs native review |
| `msn.checkpoint_detail` | A retry starts here | மீண்டும் முயன்றால் இங்கிருந்து தொடங்கும் | needs native review |
| `msn.clock_detail` | {0} for the whole job | வேலை முழுவதற்கும் {0} | needs native review |
| `msn.clock_running` | The clock is running | நேரம் ஓடிக்கொண்டிருக்கிறது | needs native review |
| `msn.clothes` | Change clothes | உடை மாற்று | needs native review |
| `msn.complete_detail` | {0} · +₹{1}{2}{3} | {0} · +₹{1}{2}{3} | needs native review |
| `msn.drive_to_end` | Drive on to {0}, the end of the route | பாதையின் முடிவான {0} வரை தொடர்ந்து ஓட்டுங்கள் | needs native review |
| `msn.drive_to_start` | Drive to the start; the clock starts there. {0} | தொடக்கத்துக்கு ஓட்டுங்கள்; நேரம் அங்கிருந்து தொடங்கும். {0} | needs native review |
| `msn.drive_to_start_at` | Drive to the start of the route at {0}; the clock starts there | {0} என்ற இடத்தில் உள்ள பாதையின் தொடக்கத்துக்கு ஓட்டுங்கள்; நேரம் அங்கிருந்து தொடங்கும் | needs native review |
| `msn.drop_where` | Drop the passenger where they asked | பயணி கேட்ட இடத்தில் இறக்கிவிடுங்கள் | needs native review |
| `msn.escalator` | Take the escalator up | நகரும் படிக்கட்டில் மேலே செல்லுங்கள் | needs native review |
| `msn.escalator_detail` | Ten minutes, usually | பொதுவாகப் பத்து நிமிடம் | needs native review |
| `msn.fare_plus` | Fare +₹{0} | கட்டணம் +₹{0} | needs native review |
| `msn.film_detail` | ₹{0} · next show {1} | ₹{0} · அடுத்த காட்சி {1} | needs native review |
| `msn.film_label` | {0} ({1}) | {0} ({1}) | needs native review |
| `msn.fine` | Fine ₹{0}. | அபராதம் ₹{0}. | needs native review |
| `msn.finish_job_first` | Finish or quit the current job first | முதலில் இப்போதைய வேலையை முடியுங்கள் அல்லது விடுங்கள் | needs native review |
| `msn.free_counter` | Free counter | இலவசக் கவுண்ட்டர் | needs native review |
| `msn.get_back_in` | Get back in the {0} | மீண்டும் {0}-இல் ஏறுங்கள் | needs native review |
| `msn.get_in` | Get in the {0} | {0}-இல் ஏறுங்கள் | needs native review |
| `msn.half_pay` | {0} · half pay now | {0} · இப்போது பாதிச் சம்பளம் | needs native review |
| `msn.jammed` | {0} is jammed | {0} நெரிசலில் உள்ளது | needs native review |
| `msn.jammed_detail` | Cross it, don't drive along it: time on it cuts the pay | குறுக்கே கடந்து செல்லுங்கள், அதிலேயே ஓட்டாதீர்கள்: அதில் இருக்கும் நேரம் சம்பளத்தைக் குறைக்கும் | needs native review |
| `msn.job_complete` | {0} complete | {0} முடிந்தது | needs native review |
| `msn.job_failed` | Job failed | வேலை தோல்வியடைந்தது | needs native review |
| `msn.job_failed_detail` | {0}. {1}Reputation {2}. The city still needs drivers: try again from the board. | {0}. {1}நற்பெயர் {2}. நகரத்துக்கு இன்னும் ஓட்டுநர்கள் தேவை: பலகையிலிருந்து மீண்டும் முயலுங்கள். | needs native review |
| `msn.job_meta` | {0} · up to ₹{1} · {2} min | {0} · ₹{1} வரை · {2} நிமிடம் | needs native review |
| `msn.job_panel` | Job · {0}{1}{2} | வேலை · {0}{1}{2} | needs native review |
| `msn.job_panel_share` | Job · {0} · {1}/{2} aboard · ₹{3}{4} | வேலை · {0} · {1}/{2} பேர் உள்ளே · ₹{3}{4} | needs native review |
| `msn.job_result` | +₹{0} · {1}{2} · {3} s · reputation {4}{5}. {6}. | +₹{0} · {1}{2} · {3} வினாடி · நற்பெயர் {4}{5}. {6}. | needs native review |
| `msn.label_note` | {0} · {1} | {0} · {1} | needs native review |
| `msn.medal_suffix` | {sp}· {m} medal | {sp}· {m} பதக்கம் | needs native review |
| `msn.missed_detail` | They got off further on and paid nothing | அவர்கள் தள்ளிப்போய் இறங்கினார்கள்; பணம் தரவில்லை | needs native review |
| `msn.missed_stop` | Missed their stop | அவர்கள் இறங்க வேண்டிய இடத்தைத் தவறவிட்டீர்கள் | needs native review |
| `msn.mission` | Mission | பணி | needs native review |
| `msn.mission_complete` | {0} complete | {0} முடிந்தது | needs native review |
| `msn.not_now` | Not now. | இப்போது முடியாது. | needs native review |
| `msn.nothing` | Nothing to do. | செய்ய ஒன்றுமில்லை. | needs native review |
| `msn.on_this_job` | On this job now | இப்போது இந்த வேலையில் இருக்கிறீர்கள் | needs native review |
| `msn.owned` | Owned | வாங்கியது | needs native review |
| `msn.panel_mission` | Mission · {0} | பணி · {0} | needs native review |
| `msn.panel_replay` | Replay · {0} | மீண்டும் · {0} | needs native review |
| `msn.panel_stage` | Stage {0} · {1} | நிலை {0} · {1} | needs native review |
| `msn.panel_strand` | {0} {1}/{2} · {3} | {0} {1}/{2} · {3} | needs native review |
| `msn.passed_detail` | There was a free seat: that costs reputation | இடம் காலியாக இருந்தது: இது நற்பெயரைக் குறைக்கும் | needs native review |
| `msn.passed_waiting` | Passed someone waiting | காத்திருந்தவரைத் தாண்டிவிட்டீர்கள் | needs native review |
| `msn.passenger_in` | Passenger in | பயணி ஏறினார் | needs native review |
| `msn.pay_replay` | replay pays ₹{0} | மீண்டும் விளையாடினால் ₹{0} | needs native review |
| `msn.pay_up_to` | up to ₹{0} | ₹{0} வரை | needs native review |
| `msn.playing_now` | Playing now | இப்போது விளையாடுகிறீர்கள் | needs native review |
| `msn.popcorn` | Popcorn | பாப்கார்ன் | needs native review |
| `msn.price` | ₹{0} | ₹{0} | needs native review |
| `msn.queue_hours` | {0} hours in the queue | வரிசையில் {0} மணி நேரம் | needs native review |
| `msn.rep_plus` | {sp}· reputation +{g} | {sp}· நற்பெயர் +{g} | needs native review |
| `msn.reps_try` | {0} good reps: Selva did four. Try again. | {0} சரியான முறை: செல்வா நான்கு செய்தார். மீண்டும் முயலுங்கள். | needs native review |
| `msn.shift_over` | {0} shift over | {0} ஷிஃப்ட் முடிந்தது | needs native review |
| `msn.sleep` | Sleep until {0} | {0} வரை தூங்கு | needs native review |
| `msn.sleep_detail` | {0} hours · saves the game | {0} மணி நேரம் · ஆட்டம் சேமிக்கப்படும் | needs native review |
| `msn.snack_detail` | ₹{0} · +{1} health | ₹{0} · +{1} உடல்நலம் | needs native review |
| `msn.stage_complete` | Stage {0} complete | நிலை {0} முடிந்தது | needs native review |
| `msn.stage_meta` | {0} · {1}{2} | {0} · {1}{2} | needs native review |
| `msn.stage_notice` | Stage {0}: {1} | நிலை {0}: {1} | needs native review |
| `msn.starts_again` | {0} starts again | {0} மீண்டும் தொடங்குகிறது | needs native review |
| `msn.stop_drop` | Stop here: a passenger gets off | இங்கே நிறுத்துங்கள்: ஒரு பயணி இறங்குகிறார் | needs native review |
| `msn.stop_let_in` | Stop here to let them in | அவர்களை ஏற்ற இங்கே நிறுத்துங்கள் | needs native review |
| `msn.stop_wait` | {0}: wait {1} s | {0}: {1} வினாடி காத்திருங்கள் | needs native review |
| `msn.story_detail` | +₹{0} · {1} | +₹{0} · {1} | needs native review |
| `msn.story_done` | {0}: done | {0}: முடிந்தது | needs native review |
| `msn.story_label` | Story: {0} | கதை: {0} | needs native review |
| `msn.story_over` | {0} is over; ask again at the place | {0} முடிந்துவிட்டது; அந்த இடத்தில் மீண்டும் கேளுங்கள் | needs native review |
| `msn.story_tag` | Story | கதை | needs native review |
| `msn.treat_fee` | ₹{0} at your health | உங்கள் உடல்நிலைக்கு ₹{0} | needs native review |
| `msn.treat_free` | Free after the ambulance | ஆம்புலன்ஸில் வந்ததால் இலவசம் | needs native review |
| `msn.treatment` | Treatment | சிகிச்சை | needs native review |
| `msn.waving` | Someone is waving at the kerb: pull up beside them | யாரோ சாலை ஓரத்தில் கை காட்டுகிறார்கள்: அவர்கள் அருகே நிறுத்துங்கள் | needs native review |
| `msn.wearing` | Wearing: {0} | அணிந்திருப்பது: {0} | needs native review |
| `msn.workout` | Workout: {0} reps | உடற்பயிற்சி: {0} முறை | needs native review |
| `msn.workout_detail` | Day pass ₹{0} · fitness {1}/{2} | ஒரு நாள் அனுமதி ₹{0} · உடல் தகுதி {1}/{2} | needs native review |
| `ow.not_now` | NOT NOW | இப்போது வேண்டாம் | needs native review |
| `ow.open_detail` | People with work are on the map as letters. Go and talk to them, in any order. | வேலை தருபவர்கள் வரைபடத்தில் எழுத்துகளாக உள்ளனர். எந்த வரிசையிலும் சென்று பேசுங்கள். | needs native review |
| `ow.pay` | Pay ₹{0} | கூலி ₹{0} | needs native review |
| `ow.role.character` | Someone in the city | நகரத்தில் ஒருவர் | needs native review |
| `ow.role.durai` | Mechanic | மெக்கானிக் | needs native review |
| `ow.role.padma` | Carnatic singer | கர்நாடக இசைப் பாடகி | needs native review |
| `ow.role.selvi` | Caterer | சமையல் ஒப்பந்தக்காரர் | needs native review |
| `ow.skip` | SKIP THIS PART | இந்தப் பகுதியைத் தவிர் | needs native review |
| `ow.strand.family` | Family | வீடு | needs native review |
| `ow.strand.prologue` | Prologue | முன்னுரை | needs native review |
| `ow.strand.seva` | Seva | சேவை | needs native review |
| `ow.strand.street` | Street | தெரு | needs native review |
| `ow.strand_pos` | {0} {1}/{2} | {0} {1}/{2} | needs native review |
| `ow.talk` | TALK | பேசு | needs native review |
| `ow.trust` | Trust {0} | நம்பிக்கை {0} | needs native review |
| `ow.wait_note` | {0} only does this from {1} to {2}. WAIT lets the hours pass. | {0} இதை {1} முதல் {2} வரை மட்டுமே செய்கிறார். காத்திரு என்றால் நேரம் கடந்துவிடும். | needs native review |
| `quality.explain.high` | full resolution, long shadows, full traffic | முழுத் தெளிவுத்திறன், நீண்ட நிழல்கள், முழுப் போக்குவரத்து | needs native review |
| `quality.explain.low` | 65% resolution, flat lighting, less traffic | 65% தெளிவுத்திறன், தட்டை ஒளி, குறைந்த போக்குவரத்து | needs native review |
| `quality.explain.medium` | 80% resolution, short shadows, fewer people | 80% தெளிவுத்திறன், குட்டையான நிழல்கள், குறைவான மக்கள் | needs native review |
| `quality.high` | High | உயர்வு | needs native review |
| `quality.low` | Low | குறைவு | needs native review |
| `quality.medium` | Medium | நடுத்தரம் | needs native review |
| `rail.aspect.green` | green | பச்சை | needs native review |
| `rail.aspect.red` | red | சிவப்பு | needs native review |
| `rail.aspect.yellow` | yellow | மஞ்சள் | needs native review |
| `rail.at` | At {0} | {0}-இல் | needs native review |
| `rail.board.arrives` | {0} · {1} min | {0} · {1} நிமி | needs native review |
| `rail.board.arrives_at` | {0} {1} · {2} min | {0} {1} · {2} நிமி | needs native review |
| `rail.board.booking_office` | BOOKING OFFICE | பயணச்சீட்டு அலுவலகம் | needs native review |
| `rail.board.col_arrives` | ARRIVES | சேரும் நேரம் | needs native review |
| `rail.board.col_due` | DUE | வருகை | needs native review |
| `rail.board.col_pf` | PF | நடை | needs native review |
| `rail.board.col_to` | TO | செல்லுமிடம் | needs native review |
| `rail.board.header` | {0}   {1}   {2} | {0}   {1}   {2} | needs native review |
| `rail.board.pf` | PF {0} | நடைமேடை {0} | needs native review |
| `rail.board.platforms.one` | 1 PLATFORM | 1 நடைமேடை | needs native review |
| `rail.board.platforms.other` | {n} PLATFORMS | {n} நடைமேடைகள் | needs native review |
| `rail.board_toast` | Train to {0} · ticket ₹{1} · next: {2} | {0} செல்லும் ரயில் · டிக்கெட் ₹{1} · அடுத்தது: {2} | needs native review |
| `rail.cab_title` | {0} · to {1} | {0} · {1} நோக்கி | needs native review |
| `rail.cant_board` | Can't board: {0} | ஏற முடியாது: {0} | needs native review |
| `rail.continues` | The line continues to {0} beyond the map. | இந்தப் பாதை வரைபடத்துக்கு அப்பால் {0} வரை செல்கிறது. | needs native review |
| `rail.driving_to` | You are driving to {0}. Raise the lever when the doors close; stop at the red STOP board. Keep HOLD pressed while moving. | நீங்கள் {0} நோக்கி ஓட்டுகிறீர்கள். கதவுகள் மூடியதும் லீவரை உயர்த்துங்கள்; சிவப்பு STOP பலகையில் நிறுத்துங்கள். ஓடும்போது HOLD-ஐ அழுத்திப் பிடித்திருங்கள். | needs native review |
| `rail.end_of_line` | end of the line | கடைசி நிறுத்தம் | needs native review |
| `rail.every` | {0} · every {1} min | {0} · ஒவ்வொரு {1} நிமிடத்துக்கும் | needs native review |
| `rail.hud.arrives` | {0} {1} ({2} min) | {0} {1} ({2} நிமி) | needs native review |
| `rail.hud.close` | CLOSE | மூடு | needs native review |
| `rail.hud.doors_closed` | Doors closed | கதவுகள் மூடியுள்ளன | needs native review |
| `rail.hud.doors_open` | Doors open | கதவுகள் திறந்துள்ளன | needs native review |
| `rail.hud.drive` | DRIVE | ஓட்டு | needs native review |
| `rail.hud.emg` | EMG | அவசரம் | needs native review |
| `rail.hud.horn` | HORN | ஹாரன் | needs native review |
| `rail.hud.leave_cab` | LEAVE CAB | கேபினை விடு | needs native review |
| `rail.hud.platforms.one` | 1 platform | 1 நடைமேடை | needs native review |
| `rail.hud.platforms.other` | {n} platforms | {n} நடைமேடைகள் | needs native review |
| `rail.hud.ride_leaves` | Leaves in {0} s · {1} | {0} வினாடியில் புறப்படும் · {1} | needs native review |
| `rail.hud.ride_leaves_end` | Leaves in {0} s | {0} வினாடியில் புறப்படும் | needs native review |
| `rail.hud.ride_next` | {0}: {1} · {2} | {0}: {1} · {2} | needs native review |
| `rail.hud.ride_next_end` | {0}: {1} · arrives {2} | {0}: {1} · {2}-க்கு சேரும் | needs native review |
| `rail.hud.score` | Score {0} | மதிப்பெண் {0} | needs native review |
| `rail.hud.signal` | Signal {0} · limit {1} | சிக்னல் {0} · வரம்பு {1} | needs native review |
| `rail.hud.sit` | SIT | உட்கார் | needs native review |
| `rail.hud.stand` | STAND | எழு | needs native review |
| `rail.hud.station_facts` | {0} · PF {1}: {2} · {3} | {0} · நடைமேடை {1}: {2} · {3} | needs native review |
| `rail.hud.station_facts_end` | {0} · PF {1}: {2} | {0} · நடைமேடை {1}: {2} | needs native review |
| `rail.hud.step_off` | STEP OFF | இறங்கு | needs native review |
| `rail.hud.timetable` | TIMETABLE | நேரப்பட்டியல் | needs native review |
| `rail.hud.view` | VIEW | பார்வை | needs native review |
| `rail.leave_cab_hint` | Stop at a platform and open the doors to leave the cab. | கேபினிலிருந்து இறங்க, நடைமேடையில் நிறுத்திக் கதவுகளைத் திறங்கள். | needs native review |
| `rail.lines_note` | Lines (headways estimated, not the real timetable): | பாதைகள் (இடைவெளிகள் மதிப்பீடு, உண்மையான நேரப்பட்டியல் அல்ல): | needs native review |
| `rail.next` | Next: {0} | அடுத்தது: {0} | needs native review |
| `rail.next_train` | Next train: {0}, {1} | அடுத்த ரயில்: {0}, {1} | needs native review |
| `rail.no_trains` | No trains | ரயில் இல்லை | needs native review |
| `rail.reason.beyond` | This train's next stop is beyond the map (towards {0}). | இந்த ரயிலின் அடுத்த நிறுத்தம் வரைபடத்துக்கு அப்பால் ({0} பக்கம்). | needs native review |
| `rail.reason.doors_closing` | The doors are closing. | கதவுகள் மூடிக்கொண்டிருக்கின்றன. | needs native review |
| `rail.reason.not_standing` | The train is not standing here. | ரயில் இங்கே நிற்கவில்லை. | needs native review |
| `rail.reason.terminates` | This train terminates here. | இந்த ரயில் இங்கே முடிகிறது. | needs native review |
| `rail.reason.ticket` | A ticket costs ₹{0}. | டிக்கெட் விலை ₹{0}. | needs native review |
| `rail.ride_end` | {0}: end of the ride. {1} | {0}: பயணம் முடிந்தது. {1} | needs native review |
| `rail.row` | {0}   PF {1}   {2}   {3} | {0}   நடைமேடை {1}   {2}   {3} | needs native review |
| `rail.run_score` | Score {0} for this run. | இந்தப் பயணத்தின் மதிப்பெண் {0}. | needs native review |
| `rail.score_line` | {0}{1} {2} | {0}{1} {2} | needs native review |
| `rail.station` | {0} station | {0} நிலையம் | needs native review |
| `rail.status.arriving` | Arriving | வருகிறது | needs native review |
| `rail.status.due` | Due | இதோ வருகிறது | needs native review |
| `rail.status.min` | {0} min | {0} நிமிடம் | needs native review |
| `rail.status.on_platform` | On platform | நடைமேடையில் உள்ளது | needs native review |
| `rail.terminates_at` | This train terminates at {0}. | இந்த ரயில் {0}-இல் முடிகிறது. | needs native review |
| `rail.timetable` | Timetable | நேரப்பட்டியல் | needs native review |
| `rail.to_mark` | {0} m to the stop mark | நிறுத்தக் குறிக்கு {0} மீ | needs native review |
| `rail.train_to` | Train to {0} | {0} செல்லும் ரயில் | needs native review |
| `rail.wait_next` | Wait for the next station: you can step off when the train stops. | அடுத்த நிலையம் வரை காத்திருங்கள்: ரயில் நின்றதும் இறங்கலாம். | needs native review |
| `rail.pa.arriving` | May I have your attention, please. Train number {0}, the {1} from {2} to {3}, is arriving on platform {4}. | பயணிகளின் கனிவான கவனத்திற்கு. வண்டி எண் {0}, {2} {3} செல்லும் {1}, நடைமேடை எண் {4}-இல் வந்துகொண்டிருக்கிறது. | needs native review |
| `rail.pa.departs` | May I have your attention, please. Train number {0}, the {1} to {2}, will leave from platform {3} shortly. | பயணிகளின் கனிவான கவனத்திற்கு. வண்டி எண் {0}, {2} செல்லும் {1}, நடைமேடை எண் {3}-இலிருந்து சிறிது நேரத்தில் புறப்படும். | needs native review |
| `rail.pa.terminates` | May I have your attention, please. Train number {0}, the {1} from {2}, is arriving on platform {3}. This train ends here. | பயணிகளின் கனிவான கவனத்திற்கு. {2} வரும் வண்டி எண் {0}, {1}, நடைமேடை எண் {3}-இல் வந்துகொண்டிருக்கிறது. இந்த ரயில் இங்கேயே நிறைவடைகிறது. | needs native review |
| `rail.pa.metro` | The Metro train towards {0} is arriving on platform {1}. | {0} நோக்கிச் செல்லும் மெட்ரோ ரயில், நடைமேடை எண் {1}-இல் வந்துகொண்டிருக்கிறது. | needs native review |
| `rail.pa.metro_ends` | The Metro train is arriving on platform {0}. This is the last station. | மெட்ரோ ரயில் நடைமேடை எண் {0}-இல் வந்துகொண்டிருக்கிறது. இதுவே கடைசி நிலையம். | needs native review |
| `rail.pa.next` | Next station: {0} ({1}). Doors open on the {2}. | அடுத்த நிலையம்: {0} ({1}). கதவுகள் {2} பக்கம் திறக்கும். | needs native review |
| `rail.pa.next_last` | Next station: {0} ({1}), the last stop. Doors open on the {2}. | அடுத்த நிலையம்: {0} ({1}), கடைசி நிலையம். கதவுகள் {2} பக்கம் திறக்கும். | needs native review |
| `rail.pa.kind.suburban` | suburban local | புறநகர் மின்சார ரயில் | needs native review |
| `rail.pa.kind.mrts` | MRTS train | பறக்கும் ரயில் | needs native review |
| `rail.pa.kind.express` | express | விரைவு ரயில் | needs native review |
| `rail.pa.side.left` | left | இடது | needs native review |
| `rail.pa.side.right` | right | வலது | needs native review |
| `rail.pa.place.arakkonam` | Arakkonam | அரக்கோணம் | needs native review |
| `rail.pa.place.gummidipoondi` | Gummidipoondi | கும்மிடிப்பூண்டி | needs native review |
| `rail.pa.place.sullurpeta` | Sullurpeta | சூளூர்பேட்டை | needs native review |
| `rail.pa.place.howrah_junction` | Howrah Junction | ஹவுரா சந்திப்பு | needs native review |
| `rail.pa.place.hyderabad_deccan_nampally` | Hyderabad Deccan Nampally | ஹைதராபாத் டெக்கான் நாம்பள்ளி | needs native review |
| `rail.pa.place.mysuru` | Mysuru | மைசூரு | needs native review |
| `rail.pa.place.hazrat_nizamuddin` | Hazrat Nizamuddin | ஹஸ்ரத் நிஜாமுதீன் | needs native review |
| `rail.pa.place.tirupati` | Tirupati | திருப்பதி | needs native review |
| `set.boot_log` | Start log: {0} s to the title (tap to copy) | தொடக்கப் பதிவு: தலைப்புக்கு {0} வினாடி (நகலெடுக்கத் தட்டவும்) | needs native review |
| `set.button_opacity` | Button opacity: {0}% | பொத்தான் தெளிவுத்தன்மை: {0}% | needs native review |
| `set.button_size` | Buttons: {0} | பொத்தான்கள்: {0} | needs native review |
| `set.graphics` | Graphics: {0} | கிராஃபிக்ஸ்: {0} | needs native review |
| `set.graphics.auto` | Auto ({0}) | தானியங்கி ({0}) | needs native review |
| `set.invert_y` | Invert look Y: {0} | மேல்-கீழ் பார்வையைத் தலைகீழாக்கு: {0} | needs native review |
| `set.language` | Language: {0} | மொழி: {0} | needs native review |
| `set.left_handed` | Left-handed: {0} | இடக்கை: {0} | needs native review |
| `set.look_speed` | Look speed: {0}x | பார்வை வேகம்: {0}x | needs native review |
| `set.minimap` | Minimap: {0} | சிறு வரைபடம்: {0} | needs native review |
| `set.minimap.north` | north up | வடக்கு மேலே | needs native review |
| `set.minimap.turns` | turns with you | உங்களுடன் திரும்பும் | needs native review |
| `set.night` | Night brightness: {0} | இரவு ஒளிர்வு: {0} | needs native review |
| `set.night.bright` | Bright | பிரகாசம் | needs native review |
| `set.night.dark` | Dark | இருள் | needs native review |
| `set.night.normal` | Normal | இயல்பு | needs native review |
| `set.off` | Off | ஆஃப் | needs native review |
| `set.on` | On | ஆன் | needs native review |
| `set.perf_overlay` | Performance overlay: {0} | செயல்திறன் திரை: {0} | needs native review |
| `set.renderer` | Renderer: {0} (from the next start) | ரெண்டரர்: {0} (அடுத்த தொடக்கத்திலிருந்து) | needs native review |
| `set.renderer.gl` | OpenGL | OpenGL | needs native review |
| `set.renderer.vulkan` | Vulkan | Vulkan | needs native review |
| `set.run` | Run: {0} | ஓட்டம்: {0} | needs native review |
| `set.run.edge` | push stick to edge | ஸ்டிக்கை ஓரம் வரை தள்ளவும் | needs native review |
| `set.run.tap` | tap RUN | 'ஓடு' பொத்தானைத் தட்டவும் | needs native review |
| `set.size.large` | Large | பெரியது | needs native review |
| `set.size.medium` | Medium | நடுத்தரம் | needs native review |
| `set.size.small` | Small | சிறியது | needs native review |
| `set.sound` | Sound: {0} | ஒலி: {0} | needs native review |
| `set.time` | Time: {0} ({1}) | நேரம்: {0} ({1}) | needs native review |
| `set.vibration` | Vibration: {0} | அதிர்வு: {0} | needs native review |
| `set.weather` | Weather: {0} | வானிலை: {0} | needs native review |
| `sound.more_free` | {0} more recordings are CC0 or public domain (OpenGameArt, Wikimedia Commons); thanks to their authors. | மேலும் {0} ஒலிப்பதிவுகள் CC0 அல்லது பொதுச் சொத்து (OpenGameArt, Wikimedia Commons); அவற்றை உருவாக்கியவர்களுக்கு நன்றி. | needs native review |
| `sound.synth` | The other {0} sounds are synthesised for this game. | மற்ற {0} ஒலிகள் இந்த ஆட்டத்துக்காகவே உருவாக்கப்பட்டவை. | needs native review |
| `sound.thanks` | Sound recordings, with thanks: | ஒலிப்பதிவுகள், நன்றியுடன்: | needs native review |
| `time.evening` | Evening | மாலை | needs native review |
| `time.morning` | Morning | காலை | needs native review |
| `time.night` | Night | இரவு | needs native review |
| `time.noon` | Noon | மதியம் | needs native review |
| `title.back` | BACK | பின் செல் | needs native review |
| `title.continue_line` | {0} · ₹{1} · {2} of {3} stages | {0} · ₹{1} · {3} நிலைகளில் {2} முடிந்தது | needs native review |
| `title.credit_prefix` | Map data | வரைபடத் தரவு | needs native review |
| `title.free_roam` | Free roam | சுதந்திரமாகச் சுற்றலாம் | needs native review |
| `title.row.about` | ABOUT | பற்றி | needs native review |
| `title.row.continue` | CONTINUE | தொடர் | needs native review |
| `title.row.controls` | CONTROLS | கட்டுப்பாடுகள் | needs native review |
| `title.row.new_game` | NEW GAME | புதிய ஆட்டம் | needs native review |
| `title.row.quit` | QUIT | வெளியேறு | needs native review |
| `title.row.settings` | SETTINGS | அமைப்புகள் | needs native review |
| `title.stage` | Stage {0} | நிலை {0} | needs native review |
| `title.sub.about` | Credits and map data | நன்றியுரையும் வரைபடத் தரவும் | needs native review |
| `title.sub.controls` | Touch controls on foot and driving | நடக்கும்போதும் ஓட்டும்போதும் தொடு கட்டுப்பாடுகள் | needs native review |
| `title.sub.new_game` | Begin in Chennai: Stage 1 | சென்னையில் தொடங்குங்கள்: நிலை 1 | needs native review |
| `title.sub.new_game_named` | Begin in Chennai: Stage 1, {0} | சென்னையில் தொடங்குங்கள்: நிலை 1, {0} | needs native review |
| `title.sub.settings` | Time of day, weather and sound | நேரம், வானிலை, ஒலி | needs native review |
| `title.sub.start_again` | Start again from Stage 1 | நிலை 1-இலிருந்து மீண்டும் தொடங்குங்கள் | needs native review |
| `toast.careful` | Careful | கவனம் | needs native review |
| `toast.drop_back` | Drop back | கொஞ்சம் பின்னால் இருங்கள் | needs native review |
| `toast.graphics_detail` | It ran at {0} fps. Change it in Settings → Graphics. | {0} fps-இல் ஓடியது. அமைப்புகள் → கிராஃபிக்ஸில் மாற்றலாம். | needs native review |
| `toast.graphics_lowered` | Graphics lowered to {0} | கிராஃபிக்ஸ் {0} நிலைக்குக் குறைக்கப்பட்டது | needs native review |
| `toast.heat_detail` | They may remember this | இதை அவர்கள் நினைவில் வைத்திருக்கலாம் | needs native review |
| `toast.heat_raised` | Police heat +{0} | போலீஸ் தேடல் +{0} | needs native review |
| `toast.load_shaking` | The load is shaking: smooth and slow | சுமை ஆடுகிறது: மெதுவாக, சீராக ஓட்டுங்கள் | needs native review |
| `toast.noticing` | He is noticing you | அவர் உங்களைக் கவனிக்கிறார் | needs native review |
| `toast.stop_first` | Stop the vehicle first | முதலில் வண்டியை நிறுத்துங்கள் | needs native review |
| `toast.too_far_take` | Too far to take over | பிடிக்க முடியாத அளவு தொலைவு | needs native review |
| `toast.door_blocked` | No room to open the door | கதவைத் திறக்க இடமில்லை | needs native review |
| `toast.carjack_resisted` | Shoved back — the driver got away | பின்னால் தள்ளப்பட்டீர்கள் — ஓட்டுநர் தப்பினார் | needs native review |
| `veh.label.ambulance` | Ambulance | ஆம்புலன்ஸ் | needs native review |
| `veh.label.auto` | Auto-rickshaw | ஆட்டோ | needs native review |
| `veh.label.bike` | Motorbike | மோட்டார் பைக் | needs native review |
| `veh.label.bus` | City bus | நகரப் பேருந்து | needs native review |
| `veh.label.car` | Hatchback | ஹேட்ச்பேக் கார் | needs native review |
| `veh.noun.ambulance` | ambulance | ஆம்புலன்ஸ் | needs native review |
| `veh.noun.auto` | auto-rickshaw | ஆட்டோ | needs native review |
| `veh.noun.bike` | motorbike | மோட்டார் பைக் | needs native review |
| `veh.noun.bus` | city bus | நகரப் பேருந்து | needs native review |
| `veh.noun.car` | hatchback | ஹேட்ச்பேக் கார் | needs native review |
| `weather.clear` | Clear | தெளிவு | needs native review |
| `weather.rain` | Rain | மழை | needs native review |
| `weather.storm` | Storm | இடியுடன் மழை | needs native review |
| `c.missions.morning-walk.title` | Morning walk | காலை நடை | needs native review |
| `c.missions.morning-walk.brief` | Stretch your legs. Walk down the street to the marker. | கொஞ்சம் கால் நீட்டுங்கள். தெருவில் நடந்து இலக்கு வரை போங்கள். | needs native review |
| `c.missions.morning-walk.objectives.0.label` | Walk to the marker | இலக்கு வரை நடந்து செல்லுங்கள் | needs native review |
| `c.missions.borrowed-wheels.title` | Borrowed wheels | இரவல் வண்டி | needs native review |
| `c.missions.borrowed-wheels.brief` | Your cousin left his hatchback on the street. Take it across town to Kilpauk Garden Road. | உங்கள் மச்சான் தன் ஹேட்ச்பேக் காரைத் தெருவில் விட்டுப் போயிருக்கிறார். அதை ஊரின் மறுபக்கம் கீழ்ப்பாக்கம் கார்டன் சாலைக்கு எடுத்துச் செல்லுங்கள். | needs native review |
| `c.missions.borrowed-wheels.objectives.0.label` | Get in the hatchback | ஹேட்ச்பேக் காரில் ஏறுங்கள் | needs native review |
| `c.missions.borrowed-wheels.objectives.1.label` | Drive to Kilpauk Garden Road, Kilpauk | கீழ்ப்பாக்கம் கார்டன் சாலைக்கு ஓட்டிச் செல்லுங்கள், கீழ்ப்பாக்கம் | needs native review |
| `c.missions.auto-shift.title` | Auto shift | ஆட்டோ ஷிஃப்ட் | needs native review |
| `c.missions.auto-shift.brief` | Cover a friend's auto in Perambur for one fare. Pick the passenger up and drop them in Amirthammal Colony before they lose patience. | பெரம்பூரில் நண்பனின் ஆட்டோவை ஒரு சவாரிக்கு ஓட்டுங்கள். பயணியை ஏற்றி, அவர் பொறுமை இழக்கும் முன் அமிர்தம்மாள் காலனியில் இறக்கிவிடுங்கள். | needs native review |
| `c.missions.auto-shift.objectives.0.label` | Get in the auto-rickshaw | ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.auto-shift.objectives.1.label` | Pick up the passenger | பயணியை ஏற்றுங்கள் | needs native review |
| `c.missions.auto-shift.objectives.2.label` | Drop the passenger | பயணியை இறக்கிவிடுங்கள் | needs native review |
| `c.missions.parcel-run.title` | Parcel run | பார்சல் சவாரி | needs native review |
| `c.missions.parcel-run.brief` | Three parcels, three addresses between Chetpet and Nungambakkam, and the clock is running on each one. | மூன்று பார்சல், சேத்துப்பட்டுக்கும் நுங்கம்பாக்கத்துக்கும் இடையில் மூன்று முகவரிகள்; ஒவ்வொன்றுக்கும் நேரம் ஓடிக்கொண்டிருக்கிறது. | needs native review |
| `c.missions.parcel-run.objectives.0.label` | Get in a car | காரில் ஏறுங்கள் | needs native review |
| `c.missions.parcel-run.objectives.1.label` | Deliver parcel 1 of 3, Mc Nichols Road | 3 பார்சல்களில் முதலாவதைக் கொடுங்கள், மெக்நிக்கல்ஸ் சாலை | needs native review |
| `c.missions.parcel-run.objectives.2.label` | Deliver parcel 2 of 3, Nungambakkam | 3 பார்சல்களில் இரண்டாவதைக் கொடுங்கள், நுங்கம்பாக்கம் | needs native review |
| `c.missions.parcel-run.objectives.3.label` | Deliver parcel 3 of 3, Spur Tank Road | 3 பார்சல்களில் மூன்றாவதைக் கொடுங்கள், ஸ்பர் டேங்க் சாலை | needs native review |
| `c.missions.cross-town.title` | Cross-town dash | ஊரைக் கடக்கும் ஓட்டம் | needs native review |
| `c.missions.cross-town.brief` | Corner to corner across Anna Nagar, as fast as the streets allow. | அண்ணா நகரின் ஒரு முனையிலிருந்து மறு முனை வரை, தெருக்கள் அனுமதிக்கும் வேகத்தில். | needs native review |
| `c.missions.cross-town.objectives.0.label` | Get in a car | காரில் ஏறுங்கள் | needs native review |
| `c.missions.cross-town.objectives.1.label` | Drive to the start line | தொடக்கக் கோட்டுக்கு ஓட்டிச் செல்லுங்கள் | needs native review |
| `c.missions.cross-town.objectives.2.label` | Race to the finish | முடிவுக்கோடு வரை பந்தயமாக ஓட்டுங்கள் | needs native review |
| `c.missions.bike-courier.title` | Two-wheel courier | இருசக்கர கூரியர் | needs native review |
| `c.missions.bike-courier.brief` | Lunch boxes go cold fast. Take the motorbike and make both drops on time. | மதிய உணவுப் பெட்டிகள் சீக்கிரம் ஆறிவிடும். மோட்டார் பைக்கை எடுத்து இரண்டு இடங்களிலும் நேரத்தில் கொடுத்துவிடுங்கள். | needs native review |
| `c.missions.bike-courier.objectives.0.label` | Get on a motorbike | மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.bike-courier.objectives.1.label` | Collect the lunch boxes, Jeenis Road, Saidapet | மதிய உணவுப் பெட்டிகளை வாங்குங்கள், ஜீனிஸ் சாலை, சைதாப்பேட்டை | needs native review |
| `c.missions.bike-courier.objectives.2.label` | First drop, Jothiammal Nagar | முதல் இடம், ஜோதியம்மாள் நகர் | needs native review |
| `c.missions.bike-courier.objectives.3.label` | Second drop, Saidapet | இரண்டாவது இடம், சைதாப்பேட்டை | needs native review |
| `c.missions.park-trouble.title` | Park trouble | பூங்காவில் தொல்லை | needs native review |
| `c.missions.park-trouble.brief` | Three thugs are shaking down walkers in Tower Park. No weapons, just fists. Sort them out. | டவர் பூங்காவில் நடப்பவர்களை மூன்று ரவுடிகள் மிரட்டிப் பணம் பறிக்கிறார்கள். ஆயுதம் வேண்டாம், கைகளே போதும். அவர்களைக் கவனித்துக்கொள்ளுங்கள். | needs native review |
| `c.missions.park-trouble.objectives.0.label` | Go to Tower Park | டவர் பூங்காவுக்குச் செல்லுங்கள் | needs native review |
| `c.missions.park-trouble.objectives.1.label` | Beat the three thugs (HIT) | மூன்று ரவுடிகளையும் அடித்து வீழ்த்துங்கள் (அடி) | needs native review |
| `c.missions.bike-thieves.title` | Bike thieves | பைக் திருடர்கள் | needs native review |
| `c.missions.bike-thieves.brief` | A stolen motorbike is being stripped on a back street off Jawaharlal Nehru Road in Vadapalani, and two of the gang are armed. You have a pistol now: FIRE shoots where you look. | வடபழனியில் ஜவஹர்லால் நேரு சாலையை ஒட்டிய ஒரு பின்தெருவில் திருடிய மோட்டார் பைக்கைப் பிரித்துக்கொண்டிருக்கிறார்கள்; கும்பலில் இருவரிடம் ஆயுதம் இருக்கிறது. இப்போது உங்களிடம் ஒரு துப்பாக்கி இருக்கிறது: 'சுடு' நீங்கள் பார்க்கும் இடத்தில் சுடும். | needs native review |
| `c.missions.bike-thieves.objectives.0.label` | Find the thieves, off Jawaharlal Nehru Road | ஜவஹர்லால் நேரு சாலை அருகே திருடர்களைக் கண்டுபிடியுங்கள் | needs native review |
| `c.missions.bike-thieves.objectives.1.label` | Take down the thieves | திருடர்களை வீழ்த்துங்கள் | needs native review |
| `c.missions.bike-thieves.objectives.2.label` | Get on a motorbike | மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.bike-thieves.objectives.3.label` | Ride it back to its owner on Arcot Road | ஆற்காடு சாலையில் இருக்கும் அதன் உரிமையாளரிடம் ஓட்டிச் சென்று சேருங்கள் | needs native review |
| `c.missions.godown-raid.title` | Godown raid | கிடங்கு சோதனை | needs native review |
| `c.missions.godown-raid.brief` | The gang keeps its takings in a godown in the Ambattur Industrial Estate, far across town. Four guards, all armed. Use the corners. | கும்பல் தன் வசூல் பணத்தை ஊரின் மறுபக்கம் உள்ள அம்பத்தூர் தொழிற்பேட்டையில் ஒரு கிடங்கில் வைத்திருக்கிறது. நான்கு காவலர்கள், எல்லோரிடமும் ஆயுதம். மூலைகளைப் பயன்படுத்துங்கள். | needs native review |
| `c.missions.godown-raid.objectives.0.label` | Get to the godown, Ambit Park Road, Ambattur | கிடங்குக்குச் செல்லுங்கள், ஆம்பிட் பார்க் சாலை, அம்பத்தூர் | needs native review |
| `c.missions.godown-raid.objectives.1.label` | Clear out the guards | காவலர்களை அகற்றுங்கள் | needs native review |
| `c.missions.roundtana-showdown.title` | Roundtana showdown | ரவுண்டானா மோதல் | needs native review |
| `c.missions.roundtana-showdown.brief` | The boss is waiting at the Roundtana with his best men. End it. | தலைவன் தன் சிறந்த ஆட்களுடன் ரவுண்டானாவில் காத்திருக்கிறான். இதை முடித்துவிடுங்கள். | needs native review |
| `c.missions.roundtana-showdown.objectives.0.label` | Go to the Roundtana | ரவுண்டானாவுக்குச் செல்லுங்கள் | needs native review |
| `c.missions.roundtana-showdown.objectives.1.label` | Defeat the boss and his men | தலைவனையும் அவன் ஆட்களையும் வீழ்த்துங்கள் | needs native review |
| `c.missions.courier-chase.title` | Courier chase | கூரியரைத் துரத்துங்கள் | needs native review |
| `c.missions.courier-chase.brief` | With the boss gone, three gangs want his streets. The Manjal Puli (Yellow Tigers) send a rider down Peters Road in Royapettah with the week's protection money. Take a car and stop him. | தலைவன் போனபின், அவன் தெருக்களுக்கு மூன்று கும்பல்கள் ஆசைப்படுகின்றன. மஞ்சள் புலிகள் அந்த வாரத்தின் மிரட்டல் பணத்துடன் ஒரு ஆளை ராயப்பேட்டை பீட்டர்ஸ் சாலையில் அனுப்புகிறார்கள். ஒரு காரை எடுத்து அவனை நிறுத்துங்கள். | needs native review |
| `c.missions.courier-chase.objectives.0.label` | Go to Peters Road, Royapettah | ராயப்பேட்டை பீட்டர்ஸ் சாலைக்குச் செல்லுங்கள் | needs native review |
| `c.missions.courier-chase.objectives.1.label` | Get in a car | காரில் ஏறுங்கள் | needs native review |
| `c.missions.courier-chase.objectives.2.label` | Wait on Peters Road for the courier | பீட்டர்ஸ் சாலையில் கூரியருக்காகக் காத்திருங்கள் | needs native review |
| `c.missions.courier-chase.objectives.3.label` | Catch the courier: pull up beside him | கூரியரைப் பிடியுங்கள்: அவன் பக்கத்திலேயே ஓட்டிச் செல்லுங்கள் | needs native review |
| `c.missions.courier-chase.objectives.4.label` | Take the money back to the tea shop, Triplicane High Road | பணத்தைத் திருவல்லிக்கேணி நெடுஞ்சாலையில் உள்ள டீக்கடையில் திருப்பிக் கொடுங்கள் | needs native review |
| `c.missions.tea-shop.title` | Protection money | மிரட்டல் பணம் | needs native review |
| `c.missions.tea-shop.brief` | A tea shop owner in the Flower Bazaar paid the Manjal Puli for years. Now the Neela Nandu (Blue Crabs) want a cut too, and four of them are walking up the street. Stand with him. He keeps an old shotgun under the counter for you. | பூ பஜாரில் உள்ள ஒரு டீக்கடைக்காரர் வருடக்கணக்கில் மஞ்சள் புலிகளுக்குப் பணம் கொடுத்து வந்தார். இப்போது நீல நண்டுகளும் பங்கு கேட்கின்றன; அவர்களில் நால்வர் தெருவில் நடந்து வருகிறார்கள். அவருக்குத் துணையாக நில்லுங்கள். உங்களுக்காக அவர் கல்லாவுக்குக் கீழே ஒரு பழைய துப்பாக்கி வைத்திருக்கிறார். | needs native review |
| `c.missions.tea-shop.objectives.0.label` | Wait at the tea shop, Audiappa Naicken Street | டீக்கடையில் காத்திருங்கள், ஆடியப்ப நாயக்கன் தெரு | needs native review |
| `c.missions.tea-shop.objectives.1.label` | Send the racket packing | அந்த மிரட்டல் கும்பலை விரட்டியடியுங்கள் | needs native review |
| `c.missions.drive-by.title` | Hot wheels | சூடான சக்கரங்கள் | needs native review |
| `c.missions.drive-by.brief` | Word is out that you took the Neela Nandu's money. A friend left you a motorbike on KMS Street; the crew is waiting by it. Get on and ride for the Marina beach road. | நீல நண்டுகளின் பணத்தை நீங்கள் எடுத்த செய்தி பரவிவிட்டது. ஒரு நண்பர் உங்களுக்காகக் கே.எம்.எஸ். தெருவில் ஒரு மோட்டார் பைக்கை விட்டுச் சென்றிருக்கிறார்; அதன் அருகிலேயே ஆட்கள் காத்திருக்கிறார்கள். ஏறி மெரினா கடற்கரைச் சாலைக்கு ஓட்டிச் செல்லுங்கள். | needs native review |
| `c.missions.drive-by.objectives.0.label` | Go to KMS Street, Triplicane | கே.எம்.எஸ். தெருவுக்குச் செல்லுங்கள், திருவல்லிக்கேணி | needs native review |
| `c.missions.drive-by.objectives.1.label` | Get on the motorbike | மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.drive-by.objectives.2.label` | Ride to the beach road before they get you | அவர்கள் பிடிப்பதற்குள் கடற்கரைச் சாலைக்கு ஓட்டிச் செல்லுங்கள் | needs native review |
| `c.missions.snake-pit.title` | Snake pit | பாம்புப் புற்று | needs native review |
| `c.missions.snake-pit.brief` | The Pachai Paambu (Green Snakes) of Egmore have been arming both sides. Their hideout is a back street off Pantheon Road. Six of them, with shotguns and an SMG. Clear it out. | எழும்பூரின் பச்சைப் பாம்புகள் இரு தரப்புக்கும் ஆயுதம் கொடுத்து வருகின்றன. அவர்களின் மறைவிடம் பாந்தியன் சாலையை ஒட்டிய ஒரு பின்தெரு. ஆறு பேர், துப்பாக்கிகளுடனும் ஒரு SMG-யுடனும். அந்த இடத்தைச் சுத்தம் செய்யுங்கள். | needs native review |
| `c.missions.snake-pit.objectives.0.label` | Find the hideout, Egmore | மறைவிடத்தைக் கண்டுபிடியுங்கள், எழும்பூர் | needs native review |
| `c.missions.snake-pit.objectives.1.label` | Clear out the hideout | மறைவிடத்தைச் சுத்தம் செய்யுங்கள் | needs native review |
| `c.missions.turf-war.title` | Turf war | எல்லைப் போர் | needs native review |
| `c.missions.turf-war.brief` | The Manjal Puli boss has called every crew he has left to the bus junction in T. Nagar to finish this. So have you. | இதை முடித்துவிட, மஞ்சள் புலி தலைவன் மீதமுள்ள எல்லாக் கும்பல்களையும் தி. நகர் பேருந்து சந்திப்புக்கு அழைத்திருக்கிறான். நீங்களும் அங்கே போகிறீர்கள். | needs native review |
| `c.missions.turf-war.objectives.0.label` | Go to the bus junction, T. Nagar | தி. நகர் பேருந்து சந்திப்புக்குச் செல்லுங்கள் | needs native review |
| `c.missions.turf-war.objectives.1.label` | Win the turf war | எல்லைப் போரில் வெல்லுங்கள் | needs native review |
| `c.missions.stadium-biryani.title` | Biryani for the dressing room | டிரெஸ்ஸிங் ரூமுக்கு பிரியாணி | needs native review |
| `c.missions.stadium-biryani.brief` | Match day at Chepauk. A kitchen near Egmore station has forty parcels of biryani for the dressing room and its delivery rider has flu. The toss is soon: ride, and don't stop for tea. | சேப்பாக்கத்தில் போட்டி நாள். எழும்பூர் ரயில் நிலையம் அருகே உள்ள ஒரு சமையலறையில் டிரெஸ்ஸிங் ரூமுக்கான நாற்பது பிரியாணி பார்சல்கள் தயார்; அதை எடுத்துச் செல்லும் ஆளுக்குக் காய்ச்சல். டாஸ் இன்னும் கொஞ்ச நேரத்தில்: வேகமாகப் போங்கள், டீ குடிக்க நிற்காதீர்கள். | needs native review |
| `c.missions.stadium-biryani.objectives.0.label` | Get on a motorbike | மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.stadium-biryani.objectives.1.label` | Collect the biryani near Egmore station | எழும்பூர் ரயில் நிலையம் அருகே பிரியாணியை வாங்குங்கள் | needs native review |
| `c.missions.stadium-biryani.objectives.2.label` | Deliver it to the stadium gate, Wallajah Road | அதை மைதான வாசலில் கொடுங்கள், வாலாஜா சாலை | needs native review |
| `c.missions.stadium-biryani.objectives.3.label` | Last box to the scorers, Victoria Hostel Road | கடைசிப் பெட்டியை ஸ்கோர் எழுதுபவர்களிடம் கொடுங்கள், விக்டோரியா ஹாஸ்டல் சாலை | needs native review |
| `c.missions.wedding-party.title` | Muhurtham | முகூர்த்தம் | needs native review |
| `c.missions.wedding-party.brief` | Selvi akka's niece gets married in Mylapore this morning and the hired van never came. Three of the family are waiting on Westcott Road in their silks. Take the auto by the clock tower and get them to the mandapam before the muhurtham. | செல்வி அக்காவின் மருமகளுக்கு இன்று காலை மயிலாப்பூரில் கல்யாணம்; வாடகை வேன் வரவே இல்லை. குடும்பத்தில் மூன்று பேர் பட்டுப்புடவை, வேட்டியுடன் வெஸ்ட்காட் சாலையில் காத்திருக்கிறார்கள். கடிகாரக் கோபுரம் அருகே உள்ள ஆட்டோவை எடுத்து, முகூர்த்தத்துக்குள் அவர்களை மண்டபத்தில் சேர்த்துவிடுங்கள். | needs native review |
| `c.missions.wedding-party.objectives.0.label` | Get in the auto by the clock tower | கடிகாரக் கோபுரம் அருகே உள்ள ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.wedding-party.objectives.1.label` | Pick up the wedding party on Westcott Road | வெஸ்ட்காட் சாலையில் கல்யாணக் குழுவை ஏற்றுங்கள் | needs native review |
| `c.missions.wedding-party.objectives.2.label` | Get them to the mandapam on North Mada Street, Mylapore | மயிலாப்பூர் வடக்கு மாட வீதியில் உள்ள மண்டபத்தில் அவர்களைச் சேர்த்துவிடுங்கள் | needs native review |
| `c.missions.planted-chain.title` | Hot property | சூடான சொத்து | needs native review |
| `c.missions.planted-chain.brief` | Lakshmi, who sells jasmine by the temple near Elliot's Beach, wants a word. As she talks, someone slips a gold chain into your pocket and a constable starts shouting. Lose the police, then hand the chain in at the temple office. | எலியட்ஸ் கடற்கரை அருகே கோயில் பக்கத்தில் மல்லிகைப்பூ விற்கும் லட்சுமி உங்களிடம் பேச வேண்டும் என்கிறார். அவர் பேசிக்கொண்டிருக்கும்போது யாரோ ஒரு தங்கச் சங்கிலியை உங்கள் பாக்கெட்டில் போட்டுவிடுகிறார்கள்; ஒரு காவலர் கத்தத் தொடங்குகிறார். போலீஸிடமிருந்து தப்பி, சங்கிலியைக் கோயில் அலுவலகத்தில் ஒப்படையுங்கள். | needs native review |
| `c.missions.planted-chain.objectives.0.label` | Meet Lakshmi at her flower stall, Besant Nagar 2nd Avenue | லட்சுமியை அவர் பூக்கடையில் சந்தியுங்கள், பெசன்ட் நகர் 2-வது அவென்யூ | needs native review |
| `c.missions.planted-chain.objectives.1.label` | Someone planted a stolen chain on you: lose the police | யாரோ திருடிய சங்கிலியை உங்கள் மேல் போட்டுவிட்டார்கள்: போலீஸிடமிருந்து தப்புங்கள் | needs native review |
| `c.missions.planted-chain.objectives.2.label` | Hand the chain in at the temple office, Besant Nagar | சங்கிலியைக் கோயில் அலுவலகத்தில் ஒப்படையுங்கள், பெசன்ட் நகர் | needs native review |
| `c.missions.mumbai-mail.title` | The Mumbai Mail | மும்பை மெயில் | needs native review |
| `c.missions.mumbai-mail.brief` | Padma Raghavan, a Carnatic singer with a concert in Mumbai tomorrow, has missed her ride and her train leaves Central soon. A car is parked on North Mada Street. Pick her up on South Mada Street and get her to Chennai Central. | நாளை மும்பையில் கச்சேரி வைத்திருக்கும் கர்நாடக இசைப் பாடகி பத்மா ராகவன் தன் வண்டியைத் தவறவிட்டுவிட்டார்; அவர் ரயில் சென்ட்ரலிலிருந்து இன்னும் கொஞ்ச நேரத்தில் புறப்படுகிறது. வடக்கு மாட வீதியில் ஒரு கார் நிற்கிறது. தெற்கு மாட வீதியில் அவரை ஏற்றிக்கொண்டு சென்னை சென்ட்ரலில் சேர்த்துவிடுங்கள். | needs native review |
| `c.missions.mumbai-mail.objectives.0.label` | Get in the car on North Mada Street | வடக்கு மாட வீதியில் உள்ள காரில் ஏறுங்கள் | needs native review |
| `c.missions.mumbai-mail.objectives.1.label` | Pick up the singer on South Mada Street | தெற்கு மாட வீதியில் பாடகியை ஏற்றுங்கள் | needs native review |
| `c.missions.mumbai-mail.objectives.2.label` | Drop her at Chennai Central, EVR Periyar Salai | அவரைச் சென்னை சென்ட்ரலில் இறக்கிவிடுங்கள், ஈ.வெ.ரா. பெரியார் சாலை | needs native review |
| `c.missions.beach-road-brawl.title` | Beach road brawl | கடற்கரைச் சாலைச் சண்டை | needs native review |
| `c.missions.beach-road-brawl.brief` | A gang is robbing delivery riders on the beach road at Santhome. Five of them, bats and fists. Police patrols are thick on the beach road, so leave the guns holstered and settle it by hand. | சாந்தோம் கடற்கரைச் சாலையில் ஒரு கும்பல் டெலிவரி செய்பவர்களைக் கொள்ளையடிக்கிறது. ஐந்து பேர், பேட்டுகளும் கைகளும். கடற்கரைச் சாலையில் போலீஸ் ரோந்து அதிகம்; துப்பாக்கியை உறையிலேயே வையுங்கள், கைகளாலேயே தீர்த்துவிடுங்கள். | needs native review |
| `c.missions.beach-road-brawl.objectives.0.label` | Go to Kamarajar Salai, the beach road at Santhome | காமராஜர் சாலைக்குச் செல்லுங்கள், சாந்தோம் கடற்கரைச் சாலை | needs native review |
| `c.missions.beach-road-brawl.objectives.1.label` | Beat the gang robbing the riders | டெலிவரி செய்பவர்களைக் கொள்ளையடிக்கும் கும்பலை அடித்து வீழ்த்துங்கள் | needs native review |
| `c.missions.harmonium-thief.title` | The harmonium thief | ஹார்மோனியம் திருடன் | needs native review |
| `c.missions.harmonium-thief.brief` | Padma's accompanist sent her harmonium ahead on a suburban train, and a thief has taken it off at Egmore. Walk to Park station, take the train one stop to Egmore, then catch him on the motorbike outside the station. | பத்மாவின் பக்கவாத்தியக்காரர் அவருடைய ஹார்மோனியத்தை ஒரு புறநகர் ரயிலில் முன்னதாக அனுப்பினார்; எழும்பூரில் ஒரு திருடன் அதை எடுத்துக்கொண்டு போய்விட்டான். பார்க் ரயில் நிலையத்துக்கு நடந்து செல்லுங்கள், ரயிலில் ஒரு நிறுத்தம் தள்ளி எழும்பூர் போங்கள், பிறகு நிலையத்துக்கு வெளியே மோட்டார் பைக்கில் அவனைப் பிடியுங்கள். | needs native review |
| `c.missions.harmonium-thief.objectives.0.label` | Walk to Park station | பார்க் ரயில் நிலையத்துக்கு நடந்து செல்லுங்கள் | needs native review |
| `c.missions.harmonium-thief.objectives.1.label` | Take a train from Park to Chennai Egmore (BOARD on the platform) | பார்க்கிலிருந்து சென்னை எழும்பூருக்கு ரயிலில் செல்லுங்கள் (நடைமேடையில் 'ஏறு') | needs native review |
| `c.missions.harmonium-thief.objectives.2.label` | Step off and get on the motorbike outside Egmore station | இறங்கி, எழும்பூர் நிலையத்துக்கு வெளியே உள்ள மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.harmonium-thief.objectives.3.label` | Catch the thief on EVR Periyar Salai | ஈ.வெ.ரா. பெரியார் சாலையில் திருடனைப் பிடியுங்கள் | needs native review |
| `c.missions.harmonium-thief.objectives.4.label` | Bring the harmonium back to Egmore station | ஹார்மோனியத்தை எழும்பூர் நிலையத்துக்குக் கொண்டு வாருங்கள் | needs native review |
| `c.jobs.ambulance-run.title` | Ambulance run | ஆம்புலன்ஸ் ஓட்டம் | needs native review |
| `c.jobs.ambulance-run.brief` | A patient needs a hospital now. Use the SIREN to clear the traffic, and drive smoothly: every bump hurts. | ஒரு நோயாளிக்கு இப்போதே மருத்துவமனை வேண்டும். போக்குவரத்தை விலக்க சைரனைப் பயன்படுத்துங்கள்; மெதுவாக, சீராக ஓட்டுங்கள்: ஒவ்வொரு குலுக்கலும் வலிக்கும். | needs native review |
| `c.jobs.ambulance-run.stops.0.label` | Pick up the patient | நோயாளியை ஏற்றுங்கள் | needs native review |
| `c.jobs.ambulance-run.stops.1.label` | Drive the patient to the hospital | நோயாளியை மருத்துவமனைக்கு ஓட்டிச் செல்லுங்கள் | needs native review |
| `c.jobs.courier.title` | Courier delivery | கூரியர் டெலிவரி | needs native review |
| `c.jobs.courier.brief` | Collect a parcel from the post office and get it across town on the motorbike. No damage earns a bonus. | அஞ்சலகத்தில் ஒரு பார்சலை வாங்கி, மோட்டார் பைக்கில் ஊரின் மறுபக்கம் கொண்டு சேருங்கள். சேதமில்லாமல் கொடுத்தால் போனஸ் கிடைக்கும். | needs native review |
| `c.jobs.courier.stops.0.label` | Collect the parcel at the post office, Vada Agaram Road, Choolaimedu | 8-வது தெருவில் உள்ள அஞ்சலகத்தில் பார்சலை வாங்குங்கள் | needs native review |
| `c.jobs.courier.stops.1.label` | Deliver the parcel, NGO Colony | 5-வது தெருவில் பார்சலைக் கொடுங்கள் | needs native review |
| `c.jobs.cab-ride.title` | Cab ride | டாக்ஸி சவாரி | needs native review |
| `c.jobs.cab-ride.brief` | A passenger is waiting for a car. The fare goes by distance; a smooth ride earns a tip. | ஒரு பயணி காருக்காகக் காத்திருக்கிறார். கட்டணம் தூரத்தைப் பொறுத்தது; சுமுகமாக ஓட்டினால் டிப்ஸ் கிடைக்கும். | needs native review |
| `c.jobs.cab-ride.stops.0.label` | Pick up the passenger | பயணியை ஏற்றுங்கள் | needs native review |
| `c.jobs.cab-ride.stops.1.label` | Drop the passenger, Ayanavaram | பயணியை 4-வது அவென்யூவில் இறக்கிவிடுங்கள் (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.bus-route.title` | Bus route | பேருந்து வழித்தடம் | needs native review |
| `c.jobs.bus-route.brief` | Drive the city bus round its loop. Stop at every stop in order and keep to the timetable. | நகரப் பேருந்தை அதன் வட்டப் பாதையில் ஓட்டுங்கள். ஒவ்வொரு நிறுத்தத்திலும் வரிசையாக நின்று, நேரப்பட்டியலைப் பின்பற்றுங்கள். | needs native review |
| `c.jobs.bus-route.stops.0.label` | Bus stop 1 of 4, Velachery Main Road, Guindy | 4 நிறுத்தங்களில் 1-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.bus-route.stops.1.label` | Bus stop 2 of 4, Velachery Main Road | 4 நிறுத்தங்களில் 2-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.bus-route.stops.2.label` | Bus stop 3 of 4, Velachery Main Road | 4 நிறுத்தங்களில் 3-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.bus-route.stops.3.label` | Bus stop 4 of 4, Velachery Main Road | 4 நிறுத்தங்களில் 4-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.hospital-transfer.title` | Hospital transfer | மருத்துவமனை மாற்றம் | needs native review |
| `c.jobs.hospital-transfer.brief` | A stable patient needs moving between hospitals for a scan. Less rush, but a smooth ride matters even more. | உடல்நிலை சீராக உள்ள ஒரு நோயாளியை ஸ்கேனுக்காக ஒரு மருத்துவமனையிலிருந்து இன்னொன்றுக்கு மாற்ற வேண்டும். அவசரம் குறைவு, ஆனால் சீரான பயணம் இன்னும் முக்கியம். | needs native review |
| `c.jobs.hospital-transfer.stops.0.label` | Collect the patient at the hospital, Tank Bund Road, Mahalinga Puram | 6-வது மெயின் ரோட்டில் உள்ள மருத்துவமனையில் நோயாளியை ஏற்றுங்கள் | needs native review |
| `c.jobs.hospital-transfer.stops.1.label` | Transfer to the hospital | நோயாளியை மருத்துவமனையில் சேர்த்துவிடுங்கள் | needs native review |
| `c.jobs.food-delivery.title` | Lunch rush | மதிய உணவு அவசரம் | needs native review |
| `c.jobs.food-delivery.brief` | Three hot lunches from one kitchen to three homes. Ride fast, ride clean. | ஒரே சமையலறையிலிருந்து மூன்று வீடுகளுக்கு மூன்று சூடான மதிய உணவுகள். வேகமாகவும் ஒழுங்காகவும் ஓட்டுங்கள். | needs native review |
| `c.jobs.food-delivery.stops.0.label` | Collect the orders, South Mada Street, Mylapore | ஆர்டர்களை வாங்குங்கள், 2-வது அவென்யூ, மேற்கு அண்ணா நகர் | needs native review |
| `c.jobs.food-delivery.stops.1.label` | Delivery 1 of 3, Santhome | 3 டெலிவரிகளில் முதலாவது | needs native review |
| `c.jobs.food-delivery.stops.2.label` | Delivery 2 of 3, Devadi Street, Mylapore | 3 டெலிவரிகளில் இரண்டாவது, 5-வது தெரு | needs native review |
| `c.jobs.food-delivery.stops.3.label` | Delivery 3 of 3, Mandaveli Road, Mylapore | 3 டெலிவரிகளில் மூன்றாவது, 6-வது மெயின் ரோடு | needs native review |
| `c.jobs.medicine-run.title` | Medicine run | மருந்து சவாரி | needs native review |
| `c.jobs.medicine-run.brief` | A hospital ward has run short. Take a box of medicine from the chemist, quickly. | ஒரு மருத்துவமனை வார்டில் மருந்து தீர்ந்துவிட்டது. மருந்துக் கடையிலிருந்து ஒரு பெட்டி மருந்தை சீக்கிரம் எடுத்துச் செல்லுங்கள். | needs native review |
| `c.jobs.medicine-run.stops.0.label` | Collect the medicine, Tana street, Purasawalkam | 1-வது மெயின் ரோட்டில் மருந்தை வாங்குங்கள் | needs native review |
| `c.jobs.medicine-run.stops.1.label` | Deliver to the hospital | மருத்துவமனையில் கொடுங்கள் | needs native review |
| `c.jobs.share-auto.title` | Share auto | ஷேர் ஆட்டோ | needs native review |
| `c.jobs.share-auto.brief` | Run a share auto down 2nd Avenue, Thirumangalam to Anna Nagar East. People wave it down anywhere: pull up beside them to let them in (4 seats), and stop where each one asks to get off. Fares are small (about ₹10 plus ₹5 a km each, estimated); missing a drop or passing people by costs reputation. | 2-வது அவென்யூவில் திருமங்கலத்திலிருந்து கிழக்கு அண்ணா நகர் வரை ஒரு ஷேர் ஆட்டோவை ஓட்டுங்கள். மக்கள் எங்கு வேண்டுமானாலும் கை காட்டி நிறுத்துவார்கள்: அவர்கள் பக்கத்தில் நிறுத்தி ஏற்றுங்கள் (4 இருக்கைகள்); ஒவ்வொருவரும் கேட்கும் இடத்தில் நிறுத்தி இறக்குங்கள். கட்டணம் சிறியது (ஒருவருக்கு ஏறத்தாழ ₹10 + கி.மீ.க்கு ₹5, மதிப்பீடு); இறக்க வேண்டிய இடத்தைத் தவறவிட்டாலோ ஆட்களைத் தாண்டிச் சென்றாலோ நற்பெயர் குறையும். | needs native review |
| `c.jobs.share-auto.stops.0.label` | End of the route at Anna Nagar East | வழித்தடத்தின் முடிவு, கிழக்கு அண்ணா நகர் | needs native review |
| `c.jobs.share-auto.share.name` | 2nd Avenue, Anna Nagar West | 2-வது அவென்யூ, மேற்கு அண்ணா நகர் | needs native review |
| `c.jobs.tower-park-visit.title` | Tower Park visitor | டவர் பூங்கா பார்வையாளர் | needs native review |
| `c.jobs.tower-park-visit.brief` | A visitor wants to see Anna Nagar Tower Park before it closes. Take them to the gate. | ஒரு பார்வையாளர் அண்ணா நகர் டவர் பூங்கா மூடுவதற்குள் அதைப் பார்க்க விரும்புகிறார். அவரை வாசலில் கொண்டுபோய்ச் சேருங்கள். | needs native review |
| `c.jobs.tower-park-visit.stops.0.label` | Pick up the visitor, Anna Salai (Mount Road), Teynampet | பார்வையாளரை ஏற்றுங்கள், 2-வது அவென்யூ, மேற்கு அண்ணா நகர் | needs native review |
| `c.jobs.tower-park-visit.stops.1.label` | Drop them at the park gate, Poes Garden | அவரை அண்ணா நகர் டவர் பூங்காவில் இறக்கிவிடுங்கள் | needs native review |
| `c.jobs.evening-bus.title` | Evening bus, the other way | மாலைப் பேருந்து, எதிர்த் திசையில் | needs native review |
| `c.jobs.evening-bus.brief` | The same loop backwards at the busy hour. Tighter timetable, more people waiting. | அதே வட்டப் பாதை, எதிர்த் திசையில், கூட்டமான நேரத்தில். இறுக்கமான நேரப்பட்டியல், காத்திருப்பவர்கள் அதிகம். | needs native review |
| `c.jobs.evening-bus.stops.0.label` | Bus stop 1 of 4, Avvai Thiru Nagar | 4 நிறுத்தங்களில் 1-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.evening-bus.stops.1.label` | Bus stop 2 of 4 | 4 நிறுத்தங்களில் 2-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.evening-bus.stops.2.label` | Bus stop 3 of 4 | 4 நிறுத்தங்களில் 3-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.evening-bus.stops.3.label` | Bus stop 4 of 4 | 4 நிறுத்தங்களில் 4-வது, 4-வது அவென்யூ (சாந்தி காலனி சாலை) | needs native review |
| `c.jobs.marina-evening.title` | Marina evening drive | மெரினா மாலைப் பயணம் | needs native review |
| `c.jobs.marina-evening.brief` | Take a friend from T. Nagar to Marina Beach for the evening breeze. Anna Salai is jammed at this hour: cross it, don't drive along it. Evenings only (16:00–20:30); the clock starts at the pick-up. | ஒரு நண்பரை தி. நகரிலிருந்து மாலைக் காற்றுக்காக மெரினா கடற்கரைக்கு அழைத்துச் செல்லுங்கள். இந்த நேரத்தில் அண்ணா சாலையில் நெரிசல்: குறுக்கே கடந்து செல்லுங்கள், அதிலேயே ஓட்டாதீர்கள். மாலை நேரத்தில் மட்டும் (16:00–20:30); நண்பரை ஏற்றும்போது நேரம் தொடங்கும். | needs native review |
| `c.jobs.marina-evening.stops.0.label` | Pick up your friend on Sir Thyagaraya Road, T. Nagar | உங்கள் நண்பரை ஏற்றுங்கள், சர் தியாகராய சாலை, தி. நகர் | needs native review |
| `c.jobs.marina-evening.stops.1.label` | Drop them at Marina Beach, on the beach road | அவரை மெரினா கடற்கரையில் கடற்கரைச் சாலையில் இறக்கிவிடுங்கள் | needs native review |
| `c.jobs.marina-evening.avoid.name` | Anna Salai | அண்ணா சாலை | needs native review |
| `c.jobs.egmore-transfer.title` | Egmore hospital transfer | எழும்பூர் மருத்துவமனை மாற்றம் | needs native review |
| `c.jobs.egmore-transfer.brief` | A stable patient moves from a hospital in Egmore to one in Royapettah for treatment, through central Chennai. Use the SIREN; three bumps end the run. | உடல்நிலை சீராக உள்ள ஒரு நோயாளி சிகிச்சைக்காக எழும்பூர் மருத்துவமனையிலிருந்து ராயப்பேட்டை மருத்துவமனைக்கு, சென்னையின் மையப் பகுதி வழியாக மாற்றப்படுகிறார். சைரனைப் பயன்படுத்துங்கள்; மூன்று முறை மோதினால் ஓட்டம் முடிந்துவிடும். | needs native review |
| `c.jobs.egmore-transfer.stops.0.label` | Collect the patient at the hospital on Pantheon Road, Egmore | பாந்தியன் சாலை மருத்துவமனையில் நோயாளியை ஏற்றுங்கள், எழும்பூர் | needs native review |
| `c.jobs.egmore-transfer.stops.1.label` | Transfer to the hospital on Conron Smith Road, Royapettah | கான்ரான் ஸ்மித் சாலை மருத்துவமனையில் சேர்த்துவிடுங்கள், ராயப்பேட்டை | needs native review |
| `c.jobs.mount-road-bus.title` | Mount Road bus | மவுண்ட் ரோடு பேருந்து | needs native review |
| `c.jobs.mount-road-bus.brief` | Drive the bus up Anna Salai from Teynampet towards Thousand Lights, stopping at four real stops in order. Keep to the timetable in the heaviest traffic in town. | தேனாம்பேட்டையிலிருந்து ஆயிரம் விளக்கு நோக்கி அண்ணா சாலையில் பேருந்தை ஓட்டி, நான்கு உண்மையான நிறுத்தங்களில் வரிசையாக நில்லுங்கள். ஊரிலேயே மிக நெரிசலான போக்குவரத்தில் நேரப்பட்டியலைப் பின்பற்றுங்கள். | needs native review |
| `c.jobs.mount-road-bus.stops.0.label` | Bus stop 1 of 4: SIET | 4 நிறுத்தங்களில் 1-வது: SIET | needs native review |
| `c.jobs.mount-road-bus.stops.1.label` | Bus stop 2 of 4: DMS | 4 நிறுத்தங்களில் 2-வது: DMS | needs native review |
| `c.jobs.mount-road-bus.stops.2.label` | Bus stop 3 of 4: US Embassy | 4 நிறுத்தங்களில் 3-வது: அமெரிக்கத் தூதரகம் | needs native review |
| `c.jobs.mount-road-bus.stops.3.label` | Bus stop 4 of 4: Thousand Lights | 4 நிறுத்தங்களில் 4-வது: ஆயிரம் விளக்கு | needs native review |
| `c.gangs.puli.name` | Manjal Puli | மஞ்சள் புலி | needs native review |
| `c.gangs.puli.meaning` | Yellow Tigers | மஞ்சள் புலிகள் | needs native review |
| `c.gangs.nandu.name` | Neela Nandu | நீல நண்டு | needs native review |
| `c.gangs.nandu.meaning` | Blue Crabs | நீல நண்டுகள் | needs native review |
| `c.gangs.paambu.name` | Pachai Paambu | பச்சைப் பாம்பு | needs native review |
| `c.gangs.paambu.meaning` | Green Snakes | பச்சைப் பாம்புகள் | needs native review |
| `c.places.home.name` | Home | வீடு | needs native review |
| `c.places.hospital.name` | Sugam Hospital | சுகம் மருத்துவமனை | needs native review |
| `c.places.gym.name` | Thol Power Gym | தோள் பவர் ஜிம் | needs native review |
| `c.places.mall.name` | Vaanavil Mall | வானவில் மால் | needs native review |
| `c.places.cinema.name` | Minnal Cinemas | மின்னல் சினிமாஸ் | needs native review |
| `c.stories.paati-checkup.title` | Paati's check-up | பாட்டியின் மருத்துவப் பரிசோதனை | needs native review |
| `c.stories.paati-checkup.brief` | Your grandmother has a check-up at Sugam Hospital and has been ready since six in the morning. Drive her there, and home again before her TV serial starts. | உங்கள் பாட்டிக்கு சுகம் மருத்துவமனையில் பரிசோதனை; காலை ஆறு மணியிலிருந்தே தயாராக இருக்கிறார். அவரை அங்கே கூட்டிச் சென்று, அவருடைய டிவி சீரியல் தொடங்கும் முன் வீட்டுக்குக் கொண்டுவந்து சேருங்கள். | needs native review |
| `c.stories.paati-checkup.ending` | Paati gives you ₹400 and the rest of her tiffin. The doctor's advice for you: fewer vadas. | பாட்டி உங்களுக்கு ₹400-உம் மீதமுள்ள டிஃபனும் தருகிறார். மருத்துவர் உங்களுக்குச் சொன்ன அறிவுரை: வடை கொஞ்சம் குறையுங்கள். | needs native review |
| `c.stories.paati-checkup.steps.0.label` | Get in a car: Paati is waiting | காரில் ஏறுங்கள்: பாட்டி காத்திருக்கிறார் | needs native review |
| `c.stories.paati-checkup.steps.1.label` | Drive Paati to Sugam Hospital. Gently: she is holding a tiffin box | பாட்டியை சுகம் மருத்துவமனைக்கு ஓட்டிச் செல்லுங்கள். மெதுவாக: அவர் டிஃபன் பாக்ஸைப் பிடித்திருக்கிறார் | needs native review |
| `c.stories.paati-checkup.steps.2.label` | Walk Paati in for her check-up (ENTER Sugam Hospital) | பாட்டியைப் பரிசோதனைக்கு உள்ளே கூட்டிச் செல்லுங்கள் (சுகம் மருத்துவமனையில் 'உள்ளே செல்') | needs native review |
| `c.stories.paati-checkup.steps.3.label` | Drive Paati home before her serial starts | சீரியல் தொடங்கும் முன் பாட்டியை வீட்டுக்குக் கூட்டிச் செல்லுங்கள் | needs native review |
| `c.stories.gym-bet.title` | Selva's gym bet | செல்வாவின் ஜிம் பந்தயம் | needs native review |
| `c.stories.gym-bet.brief` | Your friend Selva bets you can't match his four good reps, then beat him to the juice shop on foot. Loser buys the sugarcane juice. | உங்கள் நண்பர் செல்வா, தன்னுடைய நான்கு சரியான முறைகளுக்கு நீங்கள் ஈடுகொடுக்க முடியாது என்றும், பிறகு நடந்தே ஜூஸ் கடைக்கு அவரை முந்த முடியாது என்றும் பந்தயம் கட்டுகிறார். தோற்றவர் கரும்புச் சாறு வாங்கித் தர வேண்டும். | needs native review |
| `c.stories.gym-bet.ending` | Selva pays for the juice and the bet, and books a rematch for next week. | செல்வா ஜூஸுக்கும் பந்தயத்துக்கும் பணம் கொடுத்து, அடுத்த வாரம் மறுபோட்டிக்குத் தேதி வைக்கிறார். | needs native review |
| `c.stories.gym-bet.steps.0.label` | Match Selva: 4 good reps out of 5 (in the gym) | செல்வாவுக்கு ஈடு கொடுங்கள்: 5-இல் 4 சரியான முறை (ஜிம்மில்) | needs native review |
| `c.stories.gym-bet.steps.1.label` | Race Selva to the juice shop, on foot | செல்வாவுடன் நடந்தே ஜூஸ் கடைக்குப் பந்தயம் ஓடுங்கள் | needs native review |
| `c.stories.first-show.title` | First day, first show | முதல் நாள், முதல் காட்சி | needs native review |
| `c.stories.first-show.brief` | Ravi got two tickets for the first show of a new film at Minnal Cinemas. Pick him up on the motorbike and get there before the hero's entry. | ரவிக்கு மின்னல் சினிமாஸில் புதுப் படத்தின் முதல் காட்சிக்கு இரண்டு டிக்கெட் கிடைத்திருக்கிறது. மோட்டார் பைக்கில் அவரை ஏற்றிக்கொண்டு, ஹீரோ என்ட்ரிக்கு முன் அங்கே போய்ச் சேருங்கள். | needs native review |
| `c.stories.first-show.ending` | Ravi pays you back for the petrol. He has already booked the second show. | ரவி பெட்ரோல் செலவைத் திருப்பிக் கொடுக்கிறார். இரண்டாவது காட்சிக்கும் ஏற்கெனவே டிக்கெட் எடுத்துவிட்டார். | needs native review |
| `c.stories.first-show.steps.0.label` | Get on a motorbike: the show starts soon | மோட்டார் பைக்கில் ஏறுங்கள்: காட்சி சீக்கிரம் தொடங்கப் போகிறது | needs native review |
| `c.stories.first-show.steps.1.label` | Pick up Ravi (he is still choosing a shirt) | ரவியை ஏற்றுங்கள் (அவர் இன்னும் சட்டை தேர்ந்தெடுத்துக்கொண்டிருக்கிறார்) | needs native review |
| `c.stories.first-show.steps.2.label` | Ride to Minnal Cinemas before the hero's entry | ஹீரோ என்ட்ரிக்கு முன் மின்னல் சினிமாஸ் வரை ஓட்டிச் செல்லுங்கள் | needs native review |
| `c.stories.first-show.steps.3.label` | Go in for the first show (ENTER Minnal Cinemas) | முதல் காட்சிக்கு உள்ளே போங்கள் (மின்னல் சினிமாஸில் 'உள்ளே செல்') | needs native review |
| `c.missions.hall-ticket.where` | Triplicane | திருவல்லிக்கேணி | needs native review |
| `c.missions.hall-ticket.title` | Hall Ticket | ஹால் டிக்கெட் | needs native review |
| `c.missions.hall-ticket.brief` | A student's entrance exam starts at nine and the gates shut on the stroke. The lodge to the exam centre on Greams Road is across the city at rush hour. Get there on time, and if the gate has shut, the side gate on Pathari Road stays open for a few minutes more. | ஒரு மாணவனின் நுழைவுத் தேர்வு ஒன்பது மணிக்குத் தொடங்குகிறது; மணி அடிக்கும்போதே வாசல் மூடிவிடும். தங்கும் விடுதியிலிருந்து கிரீம்ஸ் சாலையில் உள்ள தேர்வு மையம் ஊரின் மறுபக்கம், அதுவும் அலுவலக நேர நெரிசலில். நேரத்துக்குப் போய்ச் சேருங்கள்; வாசல் மூடியிருந்தால், பத்தாரி சாலையில் உள்ள பக்கவாட்டு வாசல் இன்னும் சில நிமிடங்கள் திறந்திருக்கும். | needs native review |
| `c.missions.hall-ticket.quietZones.0.label` | Hospital zone: no horns | மருத்துவமனைப் பகுதி: ஹாரன் கூடாது | needs native review |
| `c.missions.hall-ticket.goals.early.label` | Reach the gate with 2 minutes to spare | 2 நிமிடம் மீதமிருக்கும்போது வாசலை அடையுங்கள் | needs native review |
| `c.missions.hall-ticket.goals.quiet.label` | No horn in the hospital zone | மருத்துவமனைப் பகுதியில் ஹாரன் அடிக்கக் கூடாது | needs native review |
| `c.missions.hall-ticket.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.hall-ticket.objectives.0.label` | Get in the auto outside the lodge | விடுதிக்கு வெளியே உள்ள ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.hall-ticket.objectives.1.label` | Pick up the student at the lodge | விடுதியில் மாணவனை ஏற்றுங்கள் | needs native review |
| `c.missions.hall-ticket.objectives.2.label` | Drive to the exam centre gate, Greams Road | தேர்வு மைய வாசலுக்கு ஓட்டிச் செல்லுங்கள், கிரீம்ஸ் சாலை | needs native review |
| `c.missions.hall-ticket.objectives.side.label` | The gate has shut: run to the side gate, Pathari Road | வாசல் மூடிவிட்டது: பக்கவாட்டு வாசலுக்கு ஓடுங்கள், பத்தாரி சாலை | needs native review |
| `c.missions.sambar-sixty.where` | Mylapore | மயிலாப்பூர் | needs native review |
| `c.missions.sambar-sixty.title` | Sambar for Sixty | அறுபது பேருக்குச் சாம்பார் | needs native review |
| `c.missions.sambar-sixty.brief` | Sixty guests, one wedding hall, and a vessel of sambar that must arrive hot and not half-spilled. The lane through the back streets is short and rough; the main road is smooth and long. Watch the stability meter: every breaker and pothole takes some. | அறுபது விருந்தினர், ஒரு கல்யாண மண்டபம், சூடாகவும் பாதி சிந்தாமலும் போய்ச் சேர வேண்டிய ஒரு பாத்திரச் சாம்பார். பின்தெருக்கள் வழியாகப் போகும் சந்து குறுகியது, கரடுமுரடானது; பிரதான சாலை சீரானது, ஆனால் நீளமானது. நிலைத்தன்மை அளவைக் கவனியுங்கள்: ஒவ்வொரு வேகத்தடையும் குழியும் கொஞ்சம் குறைக்கும். | needs native review |
| `c.missions.sambar-sixty.goals.intact.label` | Arrive with the vessel over 90% intact | பாத்திரம் 90%-க்கு மேல் சேதமில்லாமல் போய்ச் சேருங்கள் | needs native review |
| `c.missions.sambar-sixty.goals.hot.label` | Arrive with 90 seconds to spare | 90 வினாடி மீதமிருக்கும்போது போய்ச் சேருங்கள் | needs native review |
| `c.missions.sambar-sixty.objectives.0.label` | Get in the goods auto behind the caterer's | சமையல்காரர் கடைக்குப் பின்னால் இருக்கும் சரக்கு ஆட்டோவில் ஏறுங்கள் | needs native review |
| `c.missions.sambar-sixty.objectives.1.label` | Load the sambar vessel at the caterer's kitchen | சமையலறையில் சாம்பார் பாத்திரத்தை ஏற்றுங்கள் | needs native review |
| `c.missions.sambar-sixty.objectives.2.label` | Deliver the vessel to the wedding hall, Venkatakrishna Road | பாத்திரத்தைக் கல்யாண மண்டபத்தில் சேர்த்துவிடுங்கள், வேங்கடகிருஷ்ணா சாலை | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.0.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.1.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.2.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.3.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.4.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.5.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.6.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.7.label` | speed breaker | வேகத்தடை | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.8.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.9.label` | pothole | குழி | needs native review |
| `c.missions.sambar-sixty.objectives.2.rough.10.label` | pothole | குழி | needs native review |
| `c.missions.wrong-number.where` | Thousand Lights | ஆயிரம் விளக்கு | needs native review |
| `c.missions.wrong-number.title` | Wrong Number | தவறான எண் | needs native review |
| `c.missions.wrong-number.brief` | A call to the wrong number, and a stranger's voice sounding afraid: a parcel runner is carrying something that is not his, and he keeps changing scooters. Follow him down Mount Road without being noticed, then decide what to do with what you learn. | தவறான எண்ணுக்கு ஒரு அழைப்பு; யாரோ ஒருவரின் குரலில் பயம்: ஒரு பார்சல் ஓட்டுநர் தனக்குச் சொந்தமில்லாத ஏதோ ஒன்றை எடுத்துச் செல்கிறான், ஸ்கூட்டர்களை மாற்றிக்கொண்டே இருக்கிறான். அவனைக் கவனிக்கப்படாமல் மவுண்ட் ரோடு வழியாகப் பின்தொடருங்கள்; பிறகு தெரிந்ததை வைத்து என்ன செய்வது என்று முடிவு செய்யுங்கள். | needs native review |
| `c.missions.wrong-number.goals.unseen.label` | Never more than 40% suspicion | சந்தேகம் ஒருபோதும் 40%-ஐத் தாண்டக் கூடாது | needs native review |
| `c.missions.wrong-number.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.wrong-number.goals.quick.label` | Finish in 10 minutes | 10 நிமிடத்தில் முடியுங்கள் | needs native review |
| `c.missions.wrong-number.objectives.0.label` | Get on the motorbike | மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.wrong-number.objectives.1.label` | Wait at the junction on Mount Road where the runner appears | ஓட்டுநர் தோன்றும் மவுண்ட் ரோடு சந்திப்பில் காத்திருங்கள் | needs native review |
| `c.missions.wrong-number.objectives.2.label` | Follow the parcel runner to the drop-off, unseen | பார்சல் ஓட்டுநரைக் கவனிக்கப்படாமல் அவன் இறக்கும் இடம் வரை பின்தொடருங்கள் | needs native review |
| `c.missions.wrong-number.objectives.2.pauses.0.label` | He swaps scooters in a side lane | அவன் ஒரு பக்கச் சந்தில் ஸ்கூட்டரை மாற்றுகிறான் | needs native review |
| `c.missions.wrong-number.objectives.2.pauses.1.label` | He swaps scooters in a side lane | அவன் ஒரு பக்கச் சந்தில் ஸ்கூட்டரை மாற்றுகிறான் | needs native review |
| `c.missions.wrong-number.objectives.2.pauses.2.label` | He swaps scooters in a side lane | அவன் ஒரு பக்கச் சந்தில் ஸ்கூட்டரை மாற்றுகிறான் | needs native review |
| `c.missions.wrong-number.objectives.3.label` | He has dropped the envelope. What now? | அவன் உறையைப் போட்டுவிட்டுப் போய்விட்டான். இப்போது என்ன செய்வது? | needs native review |
| `c.missions.wrong-number.objectives.3.options.report.label` | Report it to the police station | காவல் நிலையத்தில் புகார் செய்யுங்கள் | needs native review |
| `c.missions.wrong-number.objectives.3.options.report.detail` | Reputation up, a small reward. | நற்பெயர் கூடும், சிறு வெகுமதி கிடைக்கும். | needs native review |
| `c.missions.wrong-number.objectives.3.options.take.label` | Take the envelope | உறையை எடுத்துக்கொள்ளுங்கள் | needs native review |
| `c.missions.wrong-number.objectives.3.options.take.detail` | More money, and a star of police heat. Something later reacts. | அதிகப் பணம், ஒரு நட்சத்திர போலீஸ் தேடல். பின்னால் ஏதோ ஒன்று எதிர்வினையாற்றும். | needs native review |
| `c.missions.wrong-number.objectives.station.label` | Take it to the police station, Nandanam Main Road | காவல் நிலையத்தில் ஒப்படையுங்கள், நந்தனம் மெயின் ரோடு | needs native review |
| `c.missions.monsoon-night.where` | Santhome | சாந்தோம் | needs native review |
| `c.missions.monsoon-night.title` | Monsoon Night | பருவமழை இரவு | needs native review |
| `c.missions.monsoon-night.brief` | The northeast monsoon has broken over the coast and a patient needs the hospital in Alwarpet. The shortest road floods first; the minimap shows the water. Re-route early and drive smoothly: the patient feels every jolt. | வடகிழக்குப் பருவமழை கடற்கரைப் பகுதியில் கொட்டத் தொடங்கிவிட்டது; ஒரு நோயாளிக்கு ஆழ்வார்பேட்டை மருத்துவமனை வேண்டும். குறுகிய சாலைதான் முதலில் வெள்ளத்தில் மூழ்கும்; சிறு வரைபடம் தண்ணீரைக் காட்டும். சீக்கிரமே வழியை மாற்றுங்கள், சீராக ஓட்டுங்கள்: நோயாளி ஒவ்வொரு குலுக்கலையும் உணர்வார். | needs native review |
| `c.missions.monsoon-night.goals.health.label` | Patient health above 70% | நோயாளியின் உடல்நலம் 70%-க்கு மேல் இருக்க வேண்டும் | needs native review |
| `c.missions.monsoon-night.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.monsoon-night.objectives.0.label` | Get in the ambulance | ஆம்புலன்ஸில் ஏறுங்கள் | needs native review |
| `c.missions.monsoon-night.objectives.1.label` | Pick up the patient on Santhome High Road | சாந்தோம் நெடுஞ்சாலையில் நோயாளியை ஏற்றுங்கள் | needs native review |
| `c.missions.monsoon-night.objectives.2.label` | Take the patient to the hospital, TTK Road | நோயாளியை மருத்துவமனைக்குக் கொண்டு செல்லுங்கள், டி.டி.கே. சாலை | needs native review |
| `c.missions.monsoon-night.objectives.2.hazards.0.label` | Underpass on the shortest road | குறுகிய சாலையில் உள்ள சுரங்கப்பாதை | needs native review |
| `c.missions.monsoon-night.objectives.2.hazards.1.label` | Low junction ahead | முன்னால் தாழ்வான சந்திப்பு | needs native review |
| `c.missions.monsoon-night.objectives.2.hazards.2.label` | The long way floods last | நீளமான வழிதான் கடைசியில் மூழ்கும் | needs native review |
| `c.missions.the-bandh.where` | Egmore | எழும்பூர் | needs native review |
| `c.missions.the-bandh.title` | The Bandh | பந்த் | needs native review |
| `c.missions.the-bandh.brief` | A general strike has shut the main roads and every shop. Three urgent deliveries must still cross the city before noon, and the only doors open are the back ones. Use the lanes and the beach road; the shut roads show red on the minimap. | ஒரு பொது வேலைநிறுத்தம் பிரதான சாலைகளையும் எல்லாக் கடைகளையும் மூடிவிட்டது. இருந்தாலும் மூன்று அவசரப் பார்சல்கள் மதியத்துக்குள் ஊரைக் கடந்தாக வேண்டும்; திறந்திருப்பவை பின்வாசல்கள் மட்டுமே. சந்துகளையும் கடற்கரைச் சாலையையும் பயன்படுத்துங்கள்; மூடிய சாலைகள் சிறு வரைபடத்தில் சிவப்பாகத் தெரியும். | needs native review |
| `c.missions.the-bandh.briefIf.took_envelope` | The envelope's owners know your bike now. Keep clear of the police. | உறையின் சொந்தக்காரர்களுக்கு இப்போது உங்கள் பைக் தெரிந்துவிட்டது. போலீஸிடமிருந்து விலகியிருங்கள். | needs native review |
| `c.missions.the-bandh.goals.quiet.label` | No police attention | போலீஸ் கவனம் கூடாது | needs native review |
| `c.missions.the-bandh.goals.clean.label` | No crashes | மோதல் கூடாது | needs native review |
| `c.missions.the-bandh.goals.fast.label` | All three delivered in 12 minutes | மூன்றையும் 12 நிமிடத்தில் கொடுத்துவிடுங்கள் | needs native review |
| `c.missions.the-bandh.objectives.0.label` | Get on the motorbike behind the depot | கிடங்குக்குப் பின்னால் உள்ள மோட்டார் பைக்கில் ஏறுங்கள் | needs native review |
| `c.missions.the-bandh.objectives.1.label` | Collect the three urgent parcels at the depot's back door, Pantheon Road | கிடங்கின் பின்வாசலில் மூன்று அவசரப் பார்சல்களை வாங்குங்கள், பாந்தியன் சாலை | needs native review |
| `c.missions.the-bandh.objectives.1.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.1.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.1.hazards.2.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.2.label` | Back door 1, Bharathi Salai: the medicine | பின்வாசல் 1, பாரதி சாலை: மருந்து | needs native review |
| `c.missions.the-bandh.objectives.2.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.2.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.2.hazards.2.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.3.label` | Back door 2, Buchi Babu Street: the lunch box | பின்வாசல் 2, புச்சிபாபு தெரு: மதிய உணவுப் பெட்டி | needs native review |
| `c.missions.the-bandh.objectives.3.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.3.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.3.hazards.2.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.4.label` | Back door 3, the beach road: the parcel | பின்வாசல் 3, கடற்கரைச் சாலை: பார்சல் | needs native review |
| `c.missions.the-bandh.objectives.4.hazards.0.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.4.hazards.1.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `c.missions.the-bandh.objectives.4.hazards.2.label` | Bandh: road shut | பந்த்: சாலை மூடப்பட்டுள்ளது | needs native review |
| `msn.on_foot` | get out and walk | இறங்கி நடந்து செல்லுங்கள் | needs native review |
| `ow.contact.amma` | Amma and Paati | அம்மா, பாட்டி | needs native review |
| `ow.contact.anthony` | Anthony | ஆண்டனி | needs native review |
| `ow.contact.divya` | Divya | திவ்யா | needs native review |
| `ow.contact.durai` | "Spanner" Durai | "ஸ்பானர்" துரை | needs native review |
| `ow.contact.ilango` | Ilango | இளங்கோ | needs native review |
| `ow.contact.kanmani` | Kanmani | கண்மணி | needs native review |
| `ow.contact.nirmala` | Nirmala | நிர்மலா | needs native review |
| `ow.contact.padma` | Padma Raghavan | பத்மா ராகவன் | needs native review |
| `ow.contact.raja` | Raja anna | ராஜா அண்ணா | needs native review |
| `ow.contact.selva` | Selva | செல்வா | needs native review |
| `ow.contact.selvi` | Selvi akka | செல்வி அக்கா | needs native review |
| `ow.contact.thangaraj` | Thangaraj | தங்கராஜ் | needs native review |
| `ow.hours` | {0} to {1} | {0} முதல் {1} வரை | needs native review |
| `ow.leave` | LEAVE MISSION | பணியை விடு | needs native review |
| `ow.left_detail` | The contact still has it for you. | அவர் இன்னும் அதை உங்களுக்காக வைத்திருக்கிறார். | needs native review |
| `ow.left_title` | Mission left | பணி விடப்பட்டது | needs native review |
| `ow.msg.anna-salai-blackout` | The cyclone has taken the signals out. We need drivers. | புயலால் சிக்னல்கள் செயலிழந்துவிட்டன. எங்களுக்கு ஓட்டுநர்கள் தேவை. | needs native review |
| `ow.msg.auto-shift` | One fare in Perambur. Come to the stand. | பெரம்பூரில் ஒரு சவாரி. ஸ்டாண்டுக்கு வா. | needs native review |
| `ow.msg.bike-courier` | Lunch boxes are waiting. Bring the bike. | சாப்பாட்டுப் பெட்டிகள் காத்திருக்கின்றன. பைக்கைக் கொண்டு வா. | needs native review |
| `ow.msg.default` | There is work for you: {0}. Come by. | உங்களுக்கு வேலை இருக்கிறது: {0}. வாருங்கள். | needs native review |
| `ow.msg.gst-convoy` | The van leaves Guindy tonight. I have a bus. | வேன் இன்றிரவு கிண்டியிலிருந்து புறப்படுகிறது. என்னிடம் ஒரு பேருந்து இருக்கிறது. | needs native review |
| `ow.msg.kasimedu-dawn` | My boat brought in something that is not fish. Come at sunrise. | என் படகு மீன் அல்லாத ஒன்றைக் கொண்டு வந்துவிட்டது. சூரிய உதயத்தில் வாருங்கள். | needs native review |
| `ow.msg.koyambedu-4am` | The jasmine is in Anna Nagar and the market opens at five. | மல்லிகை அண்ணா நகரில் இருக்கிறது, சந்தை ஐந்து மணிக்குத் திறக்கும். | needs native review |
| `ow.msg.monsoon-night` | The rain is coming. We need a driver tonight. | மழை வருகிறது. இன்றிரவு ஓட்டுநர் தேவை. | needs native review |
| `ow.msg.mumbai-mail` | You drove at the wedding. I have a train to catch. | கல்யாணத்தில் நீங்கள் ஓட்டினீர்கள். நான் ஒரு ரயிலைப் பிடிக்க வேண்டும். | needs native review |
| `ow.msg.parcel-run` | Three parcels in Chetpet, the boy is sick. | சேத்துப்பட்டில் மூன்று பார்சல்கள், பையனுக்கு உடம்பு சரியில்லை. | needs native review |
| `ow.msg.park-trouble` | Your auto is fixed. Come by the workshop, there is trouble in the park. | உன் ஆட்டோ சரியாகிவிட்டது. பட்டறைக்கு வா, பூங்காவில் பிரச்சினை. | needs native review |
| `ow.msg.planted-chain` | Someone wants you in trouble. Meet me in Thousand Lights. | யாரோ உங்களை சிக்கலில் மாட்ட நினைக்கிறார்கள். ஆயிரம் விளக்கில் சந்தியுங்கள். | needs native review |
| `ow.new_offer` | {0} has work for you | {0} உங்களுக்கு வேலை வைத்திருக்கிறார் | needs native review |
| `ow.new_offer_detail` | {0} · {1}. Find them on the map. | {0} · {1}. வரைபடத்தில் பாருங்கள். | needs native review |
| `ow.notice_strand` | {0} {1}/{2}: {3} | {0} {1}/{2}: {3} | needs native review |
| `ow.open_title` | The city is open | நகரம் திறந்துவிட்டது | needs native review |
| `ow.role.amma` | Family | குடும்பம் | needs native review |
| `ow.role.anthony` | Boat owner | படகு உரிமையாளர் | needs native review |
| `ow.role.divya` | Nurse | செவிலியர் | needs native review |
| `ow.role.ilango` | Flood control room | வெள்ளக் கட்டுப்பாட்டு அறை | needs native review |
| `ow.role.kanmani` | Flower trader | பூ வியாபாரி | needs native review |
| `ow.role.nirmala` | Crime reporter | குற்றச் செய்தியாளர் | needs native review |
| `ow.role.raja` | Auto stand leader | ஆட்டோ ஸ்டாண்ட் தலைவர் | needs native review |
| `ow.role.thangaraj` | Retired highway driver | ஓய்வுபெற்ற நெடுஞ்சாலை ஓட்டுநர் | needs native review |
| `ow.season_note` | {0} needs a different season for this one. Come back later in the year. | இதற்கு {0}க்கு வேறு பருவம் வேண்டும். ஆண்டின் பிற்பகுதியில் வாருங்கள். | needs native review |
| `ow.start` | START | தொடங்கு | needs native review |
| `ow.strand.act1` | Act I: Dawn Hustle | அங்கம் 1: காலைப் போராட்டம் | needs native review |
| `ow.strand.act2` | Act II: Harbour and Rail | அங்கம் 2: துறைமுகமும் ரயிலும் | needs native review |
| `ow.strand.act3` | Act III: Northeast Monsoon | அங்கம் 3: வடகிழக்குப் பருவமழை | needs native review |
| `ow.strand.act4` | Act IV: Southern Gateway | அங்கம் 4: தென் திசை | needs native review |
| `ow.strand.kitchens` | Kitchens | கல்யாண சாப்பாடு | needs native review |
| `ow.strand.sabha` | Sabha | சபா | needs native review |
| `ow.strand.stand` | The Stand | ஸ்டாண்ட் | needs native review |
| `ow.strand.truth` | Truth | உண்மை | needs native review |
| `ow.street_note` | This strand has fights. You can leave it: the rest of the city never needs it. | இந்தக் கதையில் சண்டைகள் உண்டு. இதை விட்டுவிடலாம்: மற்ற நகரத்துக்கு இது தேவையில்லை. | needs native review |
| `ow.talk_to` | TALK · {0} | பேசு · {0} | needs native review |
| `ow.wait` | WAIT | காத்திரு | needs native review |
| `ow.waited` | Time passes | நேரம் கடக்கிறது | needs native review |
| `phone.answer` | ANSWER | எடு | needs native review |
| `phone.app.cheats` | CHEATS | ரகசியக் குறிகள் | needs native review |
| `phone.app.jobs` | VELAI · JOBS | வேலை | needs native review |
| `phone.app.journal` | JOURNAL | பதிவேடு | needs native review |
| `phone.app.map` | MAP | வரைபடம் | needs native review |
| `phone.app_name` | KAIPESI | கைப்பேசி | needs native review |
| `phone.busy` | Finish what you are doing first | முதலில் இப்போதையதை முடியுங்கள் | needs native review |
| `phone.cheat_off` | {0} wore off | {0} முடிந்தது | needs native review |
| `phone.checklist` | CHECKLIST | பட்டியல் | needs native review |
| `phone.checklist_header` | Madras 24/7: {0} % done | மெட்ராஸ் 24/7: {0} % முடிந்தது | needs native review |
| `phone.decline` | DECLINE | நிராகரி | needs native review |
| `phone.empty` | Nothing here yet. | இன்னும் எதுவும் இல்லை. | needs native review |
| `phone.hang_up` | HANG UP | துண்டி | needs native review |
| `phone.home` | HOME | முகப்பு | needs native review |
| `phone.incoming_call` | INCOMING CALL | அழைப்பு வருகிறது | needs native review |
| `phone.later` | LATER | பிறகு | needs native review |
| `phone.locked` | Opens after {0} | {0} முடிந்ததும் திறக்கும் | needs native review |
| `phone.messages` | MESSAGES | செய்திகள் | needs native review |
| `phone.messages_button` | MESSAGES | செய்திகள் | needs native review |
| `phone.missed` | Missed call from {0} | {0} அழைத்தார், எடுக்கவில்லை | needs native review |
| `phone.missed_detail` | Their message waits in MESSAGES. | அவர்களின் செய்தி செய்திகளில் காத்திருக்கிறது. | needs native review |
| `phone.missions` | MISSIONS | பணிகள் | needs native review |
| `phone.missions_header` | Each strand keeps its own order; play them in any order you like. | ஒவ்வொரு கதைக்கும் அதன் வரிசை; எந்தக் கதையையும் எப்போதும் விளையாடலாம். | needs native review |
| `phone.money` | Kaasu: ₹{0} | காசு: ₹{0} | needs native review |
| `phone.next` | Next: {0}, from {1} | அடுத்து: {0}, {1} இடமிருந்து | needs native review |
| `phone.next_auto` | Next: {0} | அடுத்து: {0} | needs native review |
| `phone.ok` | OK | சரி | needs native review |
| `phone.on_call` | ON CALL | அழைப்பில் | needs native review |
| `phone.on_my_way` | ON MY WAY | வருகிறேன் | needs native review |
| `phone.open` | PHONE | ஃபோன் | needs native review |
| `phone.part.characters` | Chennai characters | சென்னை மனிதர்கள் | needs native review |
| `phone.part.collectibles` | Heritage and collectibles | பாரம்பரியமும் சேகரிப்புகளும் | needs native review |
| `phone.part.property` | Businesses and homes | தொழில்களும் வீடுகளும் | needs native review |
| `phone.part.strands` | Story strands | கதைகள் | needs native review |
| `phone.part.trials` | Time trials | நேரப் போட்டிகள் | needs native review |
| `phone.part.work` | Work ladders | வேலை நிலைகள் | needs native review |
| `phone.part_count` | {0} of {1} done | {1}இல் {0} முடிந்தது | needs native review |
| `phone.part_later` | Comes later | பின்னர் வரும் | needs native review |
| `phone.percent_of` | {0} % of {1} % | {1} %இல் {0} % | needs native review |
| `phone.replay` | REPLAY | மீண்டும் | needs native review |
| `phone.route_none` | {0} is on your map | {0} உங்கள் வரைபடத்தில் உள்ளது | needs native review |
| `phone.route_set` | Route set to {0} | {0} வரை வழி அமைக்கப்பட்டது | needs native review |
| `phone.strand_done` | Finished. | முடிந்தது. | needs native review |
| `phone.weather_clear` | No rain | மழை இல்லை | needs native review |
| `phone.weather_rain` | Raining | மழை பெய்கிறது | needs native review |
| `place.act.buy` | BUY ₹{0} | வாங்கு ₹{0} | needs native review |
| `place.act.drink` | DRINK ₹{0} | குடி ₹{0} | needs native review |
| `place.act.eat` | EAT ₹{0} | சாப்பிடு ₹{0} | needs native review |
| `place.act.play` | PLAY ₹{0} | விளையாடு ₹{0} | needs native review |
| `place.act.ride` | RIDE ₹{0} | சவாரி ₹{0} | needs native review |
| `place.kind.beach_stalls` | Beach stalls | கடற்கரைக் கடைகள் | needs native review |
| `place.kind.bus_stand` | Bus stand | பேருந்து நிலையம் | needs native review |
| `place.kind.coffee_mess` | Mess | மெஸ் | needs native review |
| `place.kind.marina_boats` | Fishing boats | மீன்பிடி படகுகள் | needs native review |
| `place.kind.marina_carousel` | Merry-go-round | குதிரை ராட்டினம் | needs native review |
| `place.kind.marina_corn` | Corn and sundal | சோளம், சுண்டல் | needs native review |
| `place.kind.marina_fish_stalls` | Fish stalls | மீன் கடைகள் | needs native review |
| `place.kind.marina_games` | Balloon shooting | பலூன் சுடுதல் | needs native review |
| `place.kind.marina_wheel` | Giant wheel | ராட்டினம் | needs native review |
| `place.kind.market_shed` | Vegetable market | காய்கறி மார்க்கெட் | needs native review |
| `place.kind.park` | Park | பூங்கா | needs native review |
| `place.kind.shore_shrine` | Shore shrine | கடற்கரைக் கோயில் | needs native review |
| `place.kind.tea_kadai` | Tea stall | டீ கடை | needs native review |
| `place.price` | ₹{0} / {1} | ₹{0} / {1} | needs native review |
| `place.toast.ate` | You ate: {0} | சாப்பிட்டது: {0} | needs native review |
| `place.toast.basket` | In the basket: {0} {1} · {2} | கூடையில்: {0} {1} · {2} | needs native review |
| `place.toast.bought` | Bought: {0} | வாங்கியது: {0} | needs native review |
| `place.toast.drank` | You drank: {0} | குடித்தது: {0} | needs native review |
| `place.toast.full` | The basket is full | கூடை நிறைந்துவிட்டது | needs native review |
| `place.toast.health` | +{0} health | +{0} உடல்நலம் | needs native review |
| `place.toast.played` | Six shots, four balloons: {0} | ஆறு சுடல், நான்கு பலூன்கள்: {0} | needs native review |
| `place.toast.poor` | Not enough money: ₹{0} | பணம் போதாது: ₹{0} | needs native review |
| `place.toast.ride` | Enjoy the ride: {0} | சவாரி மகிழுங்கள்: {0} | needs native review |
| `place.toast.ride_full` | Every seat is taken: wait for the next turn | இடம் இல்லை: அடுத்த சுற்றுக்குக் காத்திருங்கள் | needs native review |
| `remap.action` | Action / enter | செயல் / ஏறு | needs native review |
| `remap.block` | Block | தடு | needs native review |
| `remap.brake` | Brake / reverse | பிரேக் / பின்னோக்கி | needs native review |
| `remap.camera` | Camera view | கேமரா பார்வை | needs native review |
| `remap.crouch` | Crouch | குனி | needs native review |
| `remap.dodge` | Dodge | விலகு | needs native review |
| `remap.doors` | Bus doors | பேருந்துக் கதவுகள் | needs native review |
| `remap.driver_view` | Driver view | ஓட்டுநர் பார்வை | needs native review |
| `remap.emergency` | Emergency brake | அவசரப் பிரேக் | needs native review |
| `remap.exit` | Exit vehicle | வாகனத்திலிருந்து இறங்கு | needs native review |
| `remap.fire` | Fire | சுடு | needs native review |
| `remap.gas` | Gas | வேகம் | needs native review |
| `remap.handbrake` | Handbrake | கைப் பிரேக் | needs native review |
| `remap.handle` | Vigilance handle | விழிப்புக் கைப்பிடி | needs native review |
| `remap.hit` | Hit | அடி | needs native review |
| `remap.horn` | Horn | ஹாரன் | needs native review |
| `remap.jobs` | Jobs | வேலைகள் | needs native review |
| `remap.jump` | Jump | குதி | needs native review |
| `remap.kick` | Kick | உதை | needs native review |
| `remap.leave` | Leave cab | கேபினை விட்டு வெளியேறு | needs native review |
| `remap.lock` | Lock-on switch | இலக்கை மாற்று | needs native review |
| `remap.look` | Look | சுற்றிப் பார் | needs native review |
| `remap.look_back` | Look back | பின்னால் பார் | needs native review |
| `remap.map` | City map | நகர வரைபடம் | needs native review |
| `remap.move` | Move | நகர்வு | needs native review |
| `remap.notch_down` | Notch down | வேகப் படி கீழே | needs native review |
| `remap.notch_up` | Notch up | வேகப் படி மேலே | needs native review |
| `remap.phone` | Phone | தொலைபேசி | needs native review |
| `remap.run` | Run | ஓடு | needs native review |
| `remap.steer` | Steer | திருப்பு | needs native review |
| `remap.weapon` | Weapon | ஆயுதம் | needs native review |
| `saves.empty` | Empty | காலி | needs native review |
| `saves.empty_auto` | Saved after every job | ஒவ்வொரு வேலைக்குப் பிறகும் சேமிக்கப்படும் | needs native review |
| `saves.empty_title` | Start a new game here | இங்கே புதிய ஆட்டம் தொடங்கலாம் | needs native review |
| `saves.hours_ago` | {0} h ago | {0} மணி நேரம் முன் | needs native review |
| `saves.hours_minutes` | {0} h {1} min | {0} மணி {1} நிமி | needs native review |
| `saves.just_now` | Just now | இப்போதுதான் | needs native review |
| `saves.load` | LOAD | ஏற்று | needs native review |
| `saves.minutes_ago` | {0} min ago | {0} நிமிடம் முன் | needs native review |
| `saves.no_place` | Chennai | சென்னை | needs native review |
| `saves.overwrite` | OVERWRITE | மாற்று | needs native review |
| `saves.played_line` | {0} played · {1} | {0} ஆடியது · {1} | needs native review |
| `saves.save_here` | SAVE HERE | இங்கே சேமி | needs native review |
| `saves.slot` | SLOT {0} | இடம் {0} | needs native review |
| `saves.stage_line` | {0} · ₹{1} | {0} · ₹{1} | needs native review |
| `saves.sure` | SURE? | உறுதியா? | needs native review |
| `saves.toast_deleted` | Slot {0} deleted | இடம் {0} நீக்கப்பட்டது | needs native review |
| `saves.toast_failed` | Could not save | சேமிக்க முடியவில்லை | needs native review |
| `saves.toast_load_failed` | Could not load this save | இந்தச் சேமிப்பை ஏற்ற முடியவில்லை | needs native review |
| `saves.toast_loaded` | Loaded slot {0} | இடம் {0} ஏற்றப்பட்டது | needs native review |
| `saves.toast_loaded_auto` | Loaded the autosave | தானியங்கிச் சேமிப்பு ஏற்றப்பட்டது | needs native review |
| `saves.toast_new` | New game in slot {0} | இடம் {0}-இல் புதிய ஆட்டம் | needs native review |
| `saves.toast_saved` | Saved to slot {0} | இடம் {0}-இல் சேமிக்கப்பட்டது | needs native review |
| `saves.too_new` | Newer save | புதிய பதிப்புச் சேமிப்பு | needs native review |
| `saves.too_new_detail` | Saved by a newer version of the game | ஆட்டத்தின் புதிய பதிப்பில் சேமித்தது | needs native review |
| `saves.yesterday` | Yesterday | நேற்று | needs native review |
| `set.auto` | Auto | தானியங்கு | needs native review |
| `set.battery` | Battery saver: {0} | பேட்டரி சேமிப்பு: {0} | needs native review |
| `set.chase_distance` | Chase distance: {0}% | பின்தொடர் தூரம்: {0}% | needs native review |
| `set.display` | Display: {0} | திரை: {0} | needs native review |
| `set.display.borderless` | Borderless | எல்லையற்றது | needs native review |
| `set.display.fullscreen` | Fullscreen | முழுத்திரை | needs native review |
| `set.display.windowed` | Windowed | சாளரம் | needs native review |
| `set.draw_distance` | Draw distance: {0}% | காட்சி தூரம்: {0}% | needs native review |
| `set.flood` | Flood: {0} | வெள்ளம்: {0} | needs native review |
| `set.fov` | Field of view: {0}° | பார்வைக் கோணம்: {0}° | needs native review |
| `set.fps.auto` | Auto ({0}) | தானியங்கு ({0}) | needs native review |
| `set.fps.unlimited` | Unlimited | வரம்பில்லை | needs native review |
| `set.fps_cap` | Frame-rate cap: {0} | பிரேம் வரம்பு: {0} | needs native review |
| `set.hud_scale` | HUD scale: {0}% | திரை அளவு: {0}% | needs native review |
| `set.motion_blur` | Motion blur: {0} | இயக்க மங்கல்: {0} | needs native review |
| `set.reduced_motion` | Reduced motion: {0} | குறைந்த அசைவு: {0} | needs native review |
| `set.res_scale` | Resolution scale: {0}% | தெளிவுத்திறன்: {0}% | needs native review |
| `set.shadows` | Shadows: {0} | நிழல்கள்: {0} | needs native review |
| `set.shadows.full` | Full | முழு | needs native review |
| `set.shadows.near` | Near | அருகில் | needs native review |
| `set.shake` | Screen shake: {0} | திரை அதிர்வு: {0} | needs native review |
| `set.shake.full` | Full | முழு | needs native review |
| `set.shake.low` | Low | குறைவு | needs native review |
| `set.smoothing` | Camera smoothing: {0}% | கேமரா மென்மை: {0}% | needs native review |
| `set.traffic` | Traffic density: {0}% | போக்குவரத்து அடர்த்தி: {0}% | needs native review |
| `set.vol.ambience` | City ambience: {0}% | நகரச் சூழல் ஒலி: {0}% | needs native review |
| `set.vol.effects` | Effects: {0}% | விளைவுகள்: {0}% | needs native review |
| `set.vol.master` | Master volume: {0}% | மொத்த ஒலி: {0}% | needs native review |
| `set.vol.music` | Music: {0}% | இசை: {0}% | needs native review |
| `set.vol.ui` | Menu sounds: {0}% | மெனு ஒலிகள்: {0}% | needs native review |
| `set.vol.voices` | Voices and crowd: {0}% | குரல்கள், கூட்டம்: {0}% | needs native review |
| `set.vsync` | VSync: {0} | VSync: {0} | needs native review |
| `set.walkers` | Pedestrian density: {0}% | பாதசாரிகள் அடர்த்தி: {0}% | needs native review |
| `title.row.saves` | SAVES | சேமிப்புகள் | needs native review |
| `title.sub.saves` | Load a saved game | சேமித்த ஆட்டத்தை ஏற்று | needs native review |
| `toast.busted_detail` | {0} · {1} · weapons taken. Released outside {2}. | {0} · {1} · ஆயுதங்கள் பறிமுதல். {2} வெளியே விடுவிக்கப்பட்டீர்கள். | needs native review |
| `toast.drawn_melee` | HIT swings it | அடி அழுத்தினால் வீசும் | needs native review |
| `toast.drawn_rounds` | {0} rounds · FIRE shoots | {0} குண்டுகள் · சுடு அழுத்தினால் சுடும் | needs native review |
| `toast.holstered` | Weapon away | ஆயுதம் உள்ளே | needs native review |
| `toast.holstered_detail` | Hands free. DRAW (Q, pad Y) takes it out. | கைகள் காலி. எடு (Q, பேட் Y) மீண்டும் எடுக்கும். | needs native review |
| `toast.ko_woke` | Woke up at {0}. Hospital bill ₹{1}. The stage starts again. | {0}-இல் கண் விழித்தீர்கள். மருத்துவமனைக் கட்டணம் ₹{1}. கட்டம் மீண்டும் தொடங்குகிறது. | needs native review |
| `toast.ko_woke_free` | Woke up at {0}. The stage starts again. | {0}-இல் கண் விழித்தீர்கள். கட்டம் மீண்டும் தொடங்குகிறது. | needs native review |
| `toast.ko_place_in` | the hospital in {0} | {0} பகுதி மருத்துவமனை | needs native review |
| `toast.ko_place_nearest` | the nearest hospital | அருகிலுள்ள மருத்துவமனை | needs native review |
| `tune.curve` | Response curve | பதில் வளைவு | needs native review |
| `tune.curve.dynamic` | Dynamic | இயக்க | needs native review |
| `tune.curve.linear` | Linear | நேர் | needs native review |
| `tune.curve.precise` | Precise | துல்லிய | needs native review |
| `tune.fixed` | This key cannot be changed; the stick can. | இந்த விசையை மாற்ற முடியாது; ஸ்டிக்கை மாற்றலாம். | needs native review |
| `tune.hints` | Button hints | பொத்தான் குறிப்புகள் | needs native review |
| `tune.hints.keyboard` | Keyboard | விசைப்பலகை | needs native review |
| `tune.hints.playstation` | PlayStation | PlayStation | needs native review |
| `tune.hints.xbox` | Xbox | Xbox | needs native review |
| `tune.hints_note` | Auto follows the pad or keyboard you pressed last. | தானாக: கடைசியாக அழுத்திய கேம்பேட் அல்லது விசைப்பலகையைப் பின்பற்றும். | needs native review |
| `tune.kind_button` | Press a button for this one. | இதற்கு ஒரு பொத்தானை அழுத்துங்கள். | needs native review |
| `tune.kind_stick` | Push a stick for this one. | இதற்கு ஒரு ஸ்டிக்கைத் தள்ளுங்கள். | needs native review |
| `tune.left_dead` | Left stick deadzone | இடது ஸ்டிக் செயலற்ற பகுதி | needs native review |
| `tune.look_h` | Look speed, horizontal | பார்வை வேகம், கிடைமட்டம் | needs native review |
| `tune.look_v` | Look speed, vertical | பார்வை வேகம், செங்குத்து | needs native review |
| `tune.mode.drive` | Driving | ஓட்டுதல் | needs native review |
| `tune.mode.foot` | On foot | நடந்து | needs native review |
| `tune.mode.train` | Train cab | ரயில் கேபின் | needs native review |
| `tune.next` | Next | அடுத்த | needs native review |
| `tune.page.buttons` | Buttons | பொத்தான்கள் | needs native review |
| `tune.page.setup` | Presets | முன்னமைவுகள் | needs native review |
| `tune.page.sticks` | Sticks | ஸ்டிக்குகள் | needs native review |
| `tune.page_of` | {0}/{1} | {0}/{1} | needs native review |
| `tune.percent` | {0}% | {0}% | needs native review |
| `tune.preset.default` | Default | இயல்பு | needs native review |
| `tune.preset.racer` | Racer | பந்தயம் | needs native review |
| `tune.preset.southpaw` | Southpaw | இடக்கை | needs native review |
| `tune.preset_set` | Preset: {0} | முன்னமைவு: {0} | needs native review |
| `tune.presets` | Presets | முன்னமைவுகள் | needs native review |
| `tune.prev` | Prev | முந்தைய | needs native review |
| `tune.reserved` | {0} is kept for pause or walking. | {0} இடைநிறுத்தம் அல்லது நடப்பதற்காக வைக்கப்பட்டுள்ளது. | needs native review |
| `tune.right_dead` | Right stick deadzone | வலது ஸ்டிக் செயலற்ற பகுதி | needs native review |
| `tune.rumble` | Rumble strength | அதிர்வு வலிமை | needs native review |
| `tune.test_dead` | Push {0}%: inside the dead zone. | தள்ளல் {0}%: செயலற்ற பகுதிக்குள். | needs native review |
| `tune.test_idle` | Move a stick, or drag over the circle. | ஒரு ஸ்டிக்கை நகர்த்துங்கள், அல்லது வட்டத்தின் மேல் இழுங்கள். | needs native review |
| `tune.test_text` | Push {0}% → move {1}% | தள்ளல் {0}% → நகர்வு {1}% | needs native review |
| `tune.title` | Controller | கட்டுப்பாடு | needs native review |
| `tune.trigger` | Trigger threshold | டிரிகர் வரம்பு | needs native review |
| `unit.bunch` | bunch | கட்டு | needs native review |
| `unit.cup` | cup | கப் | needs native review |
| `unit.glass` | glass | கிளாஸ் | needs native review |
| `unit.kg` | kg | கிலோ | needs native review |
| `unit.piece` | piece | ஒன்று | needs native review |
| `unit.plate` | plate | பிளேட் | needs native review |
| `unit.round` | round | சுற்று | needs native review |
| `unit.string` | string | முழம் | needs native review |
| `ctl.camera` | CAMERA | கேமரா | needs native review |
| `ctl.camera_tip` | Change the camera view (C) | கேமரா பார்வையை மாற்று (C) | needs native review |
| `ctl.look` | LOOK | பார் | needs native review |
| `ctl.look_tip` | Hold to glance back (V) | பின்னால் பார்க்க அழுத்திப் பிடிக்கவும் (V) | needs native review |
| `ctl.steer_left` | LEFT | இடது | needs native review |
| `ctl.steer_right` | RIGHT | வலது | needs native review |
| `ctl.view.chase` | Chase camera | பின்தொடர் கேமரா | needs native review |
| `ctl.view.bonnet` | Bonnet camera | பானட் கேமரா | needs native review |
| `ctl.view.helmet` | Helmet camera | ஹெல்மெட் கேமரா | needs native review |
| `ctl.view.top` | Top-down camera | மேலிருந்து பார்க்கும் கேமரா | needs native review |
| `menu.pause.city_map` | CITY MAP | நகர வரைபடம் | needs native review |
| `menu.pause.settings` | SETTINGS | அமைப்புகள் | needs native review |
| `menu.pause.title_screen` | TITLE | தொடக்கத் திரை | needs native review |
| `menu.settings.title` | SETTINGS | அமைப்புகள் | needs native review |
| `menu.settings.tab_game` | GAME | விளையாட்டு | needs native review |
| `menu.settings.tab_graphics` | GRAPHICS | கிராஃபிக்ஸ் | needs native review |
| `menu.settings.back` | BACK | பின்செல் | needs native review |
| `menu.settings.guide` | HOW TO PLAY | எப்படி விளையாடுவது | needs native review |
| `set.steering` | Steering: {0} | திசைமாற்றி: {0} | needs native review |
| `set.steering.ring` | Ring | வளையம் | needs native review |
| `set.steering.wheel` | Wheel | சக்கரம் | needs native review |
| `set.steering.arrows` | Arrows | அம்புகள் | needs native review |
| `set.handbrake_button` | Handbrake button: {0} | கைப்பிரேக் பொத்தான்: {0} | needs native review |
| `set.reverse` | Reverse: {0} | பின்னோக்கி: {0} | needs native review |
| `set.reverse.both` | Hold brake and D/R | பிரேக் பிடி, D/R | needs native review |
| `set.reverse.pill` | D/R only | D/R மட்டும் | needs native review |
| `set.reverse.hold` | Hold brake only | பிரேக் பிடி மட்டும் | needs native review |
| `set.steer_sensitivity` | Steering sensitivity: {0} | திசைமாற்ற உணர்திறன்: {0} | needs native review |
| `set.sens.low` | Low | குறைவு | needs native review |
| `set.sens.medium` | Medium | நடுத்தரம் | needs native review |
| `set.sens.high` | High | அதிகம் | needs native review |
| `set.mirror` | Mirror: {0} | கண்ணாடி: {0} | needs native review |
| `map.search` | Search a street, a station, a place | தெரு, நிலையம், இடம் தேடு | needs native review |
| `map.layer.roads` | Roads | சாலைகள் | needs native review |
| `map.layer.rail` | Rail & Metro | ரயில், மெட்ரோ | needs native review |
| `map.layer.jobs` | Jobs | வேலைகள் | needs native review |
| `map.layer.places` | Places | இடங்கள் | needs native review |
| `map.layer.homes` | Homes for sale | விற்பனைக்கு வீடுகள் | needs native review |
| `map.layer.jams` | Jams | நெரிசல் | needs native review |
| `map.kind.home` | Home for sale | விற்பனைக்கு வீடு | needs native review |
| `map.kind.jam` | Traffic jam | போக்குவரத்து நெரிசல் | needs native review |
| `map.set_route` | SET ROUTE | வழி அமை | needs native review |
| `map.route` | ROUTE | வழி | needs native review |
| `map.north_up` | North up | வடக்கு மேலே | needs native review |
| `map.heading_up` | Heading up | செல்லும் திசை மேலே | needs native review |
| `nav.arrive` | Arrive | சேருமிடம் | needs native review |
| `nav.left` | {0} left · {1} min | {0} மீதம் · {1} நிமி | needs native review |
| `nav.arrived_tag` | ARRIVED | சேர்ந்தது | needs native review |
| `nav.arrived_title` | DESTINATION REACHED | இலக்கு அடைந்தது | needs native review |
| `nav.arrived_detail` | Navigation complete | வழிகாட்டல் முடிந்தது | needs native review |
| `bjob.fail.skips` | {0} stops skipped: the route is not done | {0} நிறுத்தங்களைத் தவறவிட்டீர்கள்: வழித்தடம் முடியவில்லை | needs native review |
| `bjob.hud.bay_rule` | Bay: stop with the front door within {0} m of the pole, kerb side | நிறுத்தம்: முன் கதவு கம்பத்திலிருந்து {0} மீ-க்குள், நடைபாதைப் பக்கம் நிறுத்துங்கள் | needs native review |
| `bjob.hud.boarding` | Boarding {0} · alighting {1} · {2} s | ஏறுபவர் {0} · இறங்குபவர் {1} · {2} வி | needs native review |
| `bjob.hud.close_doors` | Everyone is aboard: close the doors and go | எல்லோரும் ஏறிவிட்டனர்: கதவுகளை மூடிப் புறப்படுங்கள் | needs native review |
| `bjob.hud.done` | Route done: {0} of {1} points | வழித்தடம் முடிந்தது: {1}-இல் {0} புள்ளிகள் | needs native review |
| `bjob.hud.doors_rule` | Doors only when stopped | நின்றபின் மட்டுமே கதவுகள் | needs native review |
| `bjob.hud.early` | Timetable: {0} early (wait, do not run early) | நேர அட்டவணை: {0} முன்னதாக (காத்திருங்கள்) | needs native review |
| `bjob.hud.late` | Timetable: {0} late | நேர அட்டவணை: {0} தாமதம் | needs native review |
| `bjob.hud.score` | {0} pts · fares ₹{1} · {2} aboard · skips {3}/{4} | புள்ளி {0} · கட்டணம் ₹{1} · உள்ளே {2} · தவறியவை {4}-இல் {3} | needs native review |
| `bjob.hud.slow_rule` | Next stop: slow to {0} km/h within {1} m | அடுத்த நிறுத்தம்: {1} மீ-க்குள் {0} கி.மீ/ம வேகத்துக்குக் குறையுங்கள் | needs native review |
| `bjob.hud.stop` | Stop {0}/{1} {2} · {3} m | நிறுத்தம் {0}/{1} {2} · {3} மீ | needs native review |
| `bjob.hud.unnamed` | Bus stop | பேருந்து நிறுத்தம் | needs native review |
| `bjob.note.bay_far` | front door {0} m from the pole | முன் கதவு கம்பத்திலிருந்து {0} மீ | needs native review |
| `bjob.note.bay_good` | in the bay ({0} m) | நிறுத்தத்தில் சரியாக ({0} மீ) | needs native review |
| `bjob.note.doors_moving` | doors opened while moving | ஓடும்போது கதவு திறக்கப்பட்டது | needs native review |
| `bjob.note.dwell_done` | everyone on and off | எல்லோரும் ஏறி இறங்கினர் | needs native review |
| `bjob.note.early` | {0} s early | {0} வி முன்னதாக | needs native review |
| `bjob.note.fast_stop` | over {0} km/h near the stop | நிறுத்தம் அருகே {0} கி.மீ/ம-க்கு மேல் | needs native review |
| `bjob.note.fast_zone` | over {0} km/h in a quiet zone | அமைதி மண்டலத்தில் {0} கி.மீ/ம-க்கு மேல் | needs native review |
| `bjob.note.hit_person` | hit a person | ஒருவர் மீது மோதல் | needs native review |
| `bjob.note.hit_vehicle` | crashed | விபத்து | needs native review |
| `bjob.note.late` | {0} s late | {0} வி தாமதம் | needs native review |
| `bjob.note.left_behind` | doors shut early: {0} could not get on or off | கதவு முன்பே மூடியது: {0} பேர் ஏறவோ இறங்கவோ முடியவில்லை | needs native review |
| `bjob.note.moving_open` | drove off with the doors open | கதவு திறந்தபடி புறப்பட்டது | needs native review |
| `bjob.note.on_time` | on time | சரியான நேரம் | needs native review |
| `bjob.note.points` | {0}{1} {2} | {0}{1} {2} | needs native review |
| `bjob.note.skipped` | skipped {0} | {0} தவறவிடப்பட்டது | needs native review |
| `bjob.note.too_soon` | doors shut {0} s too soon | கதவு {0} வி முன்பே மூடியது | needs native review |
| `bjob.note.wrong_side` | pole on the wrong side | கம்பம் தவறான பக்கம் | needs native review |
| `saves.autosave` | AUTOSAVE | தானியங்கி | needs native review |
| `saves.autosave_note` | Autosave after every job | ஒவ்வொரு வேலைக்குப் பிறகும் தானாகச் சேமிக்கும் | needs native review |
| `saves.back` | BACK | பின்செல் | needs native review |
| `saves.damaged` | Damaged save | சேதமான சேமிப்பு | needs native review |
| `saves.damaged_detail` | This file could not be read | இந்தக் கோப்பைப் படிக்க முடியவில்லை | needs native review |
| `saves.days_ago` | {0} days ago | {0} நாள் முன் | needs native review |
| `saves.delete` | DELETE | நீக்கு | needs native review |
| `saves.empty_pause` | Save your game here | உங்கள் ஆட்டத்தை இங்கே சேமிக்கலாம் | needs native review |
| `saves.new_game` | NEW GAME | புதிய ஆட்டம் | needs native review |
| `saves.title` | SAVES | சேமிப்புகள் | needs native review |
| `saves.toast_saving` | Saving… | சேமிக்கிறது… | needs native review |
| `set.opening` | Opening film: {0} | தொடக்கப் படம்: {0} | needs native review |
| `set.opening.full` | Full | முழுமையாக | needs native review |
| `set.opening.short` | Short | சுருக்கமாக | needs native review |
| `tjob.act.bus` | BUS JOB | பேருந்து வேலை | needs native review |
| `tjob.act.train` | TRAIN JOB | ரயில் வேலை | needs native review |
| `tjob.done_body` | {0} of {1} points · {2} · ₹{3} paid | {1}-இல் {0} புள்ளிகள் · {2} · ₹{3} கொடுக்கப்பட்டது | needs native review |
| `tjob.done_title` | {0}: done | {0}: முடிந்தது | needs native review |
| `tjob.doors` | OPEN DOORS | கதவைத் திற | needs native review |
| `tjob.doors_close` | CLOSE DOORS | கதவை மூடு | needs native review |
| `tjob.doors_stop_first` | Stop the bus before opening the doors | கதவைத் திறக்கும் முன் பேருந்தை நிறுத்துங்கள் | needs native review |
| `tjob.fail.left_bus` | You left the bus | பேருந்தை விட்டுச் சென்றீர்கள் | needs native review |
| `tjob.fail.left_cab` | You left the cab before the last station | கடைசி நிலையத்துக்கு முன் ஓட்டுநர் அறையை விட்டீர்கள் | needs native review |
| `tjob.fail.passed` | The train ran past {0} | ரயில் {0}-ஐத் தாண்டிச் சென்றது | needs native review |
| `tjob.failed_title` | Job failed | வேலை தோல்வி | needs native review |
| `tjob.go_bus` | Get in the bus waiting before {0} | {0}-க்கு முன் காத்திருக்கும் பேருந்தில் ஏறுங்கள் | needs native review |
| `tjob.go_train` | Go to the platform at {0} and DRIVE the next train from its front cab | {0} நடைமேடைக்குச் சென்று அடுத்த ரயிலை முன் அறையிலிருந்து ஓட்டுங்கள் | needs native review |
| `tjob.hud.board` | Take a train at {0} (DRIVE at the front cab) and drive to {1} | {0}-இல் ரயிலை எடுத்து (முன் அறையில் DRIVE) {1} வரை ஓட்டுங்கள் | needs native review |
| `tjob.hud.get_in` | Get in the bus | பேருந்தில் ஏறுங்கள் | needs native review |
| `tjob.hud.rules` | Stop at every platform, keep the timetable, hold the vigilance handle, obey the signals | ஒவ்வொரு நடைமேடையிலும் நிறுத்துங்கள், நேரத்தைக் காப்பாற்றுங்கள், விழிப்புக் கைப்பிடியைப் பிடியுங்கள், சிக்னலுக்குக் கீழ்ப்படியுங்கள் | needs native review |
| `tjob.hud.score` | Score {0}/{1} · vigilance trips {2} | புள்ளி {0}/{1} · விழிப்பு நிறுத்தங்கள் {2} | needs native review |
| `tjob.hud.stop` | Stop {0}/{1} {2} · mark {3} m | நிறுத்தம் {0}/{1} {2} · குறி {3} மீ | needs native review |
| `tjob.no_data` | This job is not in the map data | இந்த வேலை வரைபடத் தரவில் இல்லை | needs native review |
| `tjob.no_medal` | no medal | பதக்கம் இல்லை | needs native review |
| `tjob.not_now` | NOT NOW | இப்போது வேண்டாம் | needs native review |
| `tjob.note.vigilance` | vigilance brake | விழிப்புப் பிரேக் | needs native review |
| `tjob.ok` | OK | சரி | needs native review |
| `tjob.quit` | QUIT | விலகு | needs native review |
| `tjob.retry` | RETRY | மீண்டும் | needs native review |
| `tjob.rules.bus` | Stop in the bay at every stop (front door within {0} m of the pole, kerb side). Open the doors only when stopped and wait while people get on and off. Slow to {1} km/h near stops and in quiet zones. Keep to the timetable. No crashes. More than {2} skipped stops fails the job. Fares for every passenger, pay and a medal at the end. | ஒவ்வொரு நிறுத்தத்திலும் சரியாக நிறுத்துங்கள் (முன் கதவு கம்பத்திலிருந்து {0} மீ-க்குள், நடைபாதைப் பக்கம்). நின்றபின் மட்டுமே கதவைத் திறந்து, மக்கள் ஏறி இறங்கும் வரை காத்திருங்கள். நிறுத்தங்கள் அருகிலும் அமைதி மண்டலங்களிலும் {1} கி.மீ/ம-க்குக் குறையுங்கள். நேர அட்டவணையைக் காப்பாற்றுங்கள். விபத்து வேண்டாம். {2}-க்கு மேல் நிறுத்தங்களைத் தவறவிட்டால் வேலை தோல்வி. ஒவ்வொரு பயணிக்கும் கட்டணம், முடிவில் ஊதியமும் பதக்கமும். | needs native review |
| `tjob.rules.train` | Drive from the cab and stop on the mark at every platform. Open doors cut the power. Keep to the timetable, hold the vigilance handle and obey the signals. Pay and a medal at the end. | ஓட்டுநர் அறையிலிருந்து ஓட்டி, ஒவ்வொரு நடைமேடையிலும் குறியில் நிறுத்துங்கள். கதவுகள் திறந்திருந்தால் சக்தி கிடைக்காது. நேர அட்டவணை, விழிப்புக் கைப்பிடி, சிக்னல்கள். முடிவில் ஊதியமும் பதக்கமும். | needs native review |
| `tjob.skip` | SKIP | தவிர் | needs native review |
| `tjob.skipped` | Job skipped: ₹{0} paid, no medal | வேலை தவிர்க்கப்பட்டது: ₹{0}, பதக்கம் இல்லை | needs native review |
| `tjob.start` | START | தொடங்கு | needs native review |
| `work.bus-21g-guindy.brief` | The Anna Salai half of the 21G, from Guindy to the High Court stop. | 21G-இன் அண்ணா சாலைப் பகுதி, கிண்டியிலிருந்து உயர் நீதிமன்ற நிறுத்தம் வரை. | needs native review |
| `work.bus-21g-guindy.title` | Route 21G: Guindy to Broadway | வழித்தடம் 21G: கிண்டி முதல் பிராட்வே வரை | needs native review |
| `work.bus-21g-tambaram.brief` | Drive the whole 21G from Tambaram down GST Road and Anna Salai to the High Court stop near Broadway. | தாம்பரத்திலிருந்து ஜி.எஸ்.டி சாலை, அண்ணா சாலை வழியாக பிராட்வே அருகே உயர் நீதிமன்ற நிறுத்தம் வரை முழு 21G-ஐ ஓட்டுங்கள். | needs native review |
| `work.bus-21g-tambaram.title` | Route 21G: Tambaram to Broadway | வழித்தடம் 21G: தாம்பரம் முதல் பிராட்வே வரை | needs native review |
| `work.train-beach-tambaram.brief` | The whole line from Chennai Beach to Tambaram, from the cab. | சென்னை கடற்கரையிலிருந்து தாம்பரம் வரை முழு வழியையும் ஓட்டுநர் அறையிலிருந்து. | needs native review |
| `work.train-beach-tambaram.title` | Suburban: Beach to Tambaram | புறநகர் ரயில்: கடற்கரை முதல் தாம்பரம் வரை | needs native review |
| `work.train-egmore-guindy.brief` | Drive a Tambaram train from Chennai Egmore to Guindy, stopping at every station. | எழும்பூரிலிருந்து கிண்டி வரை தாம்பரம் ரயிலை ஒவ்வொரு நிலையத்திலும் நிறுத்தி ஓட்டுங்கள். | needs native review |
| `work.train-egmore-guindy.title` | Suburban: Egmore to Guindy | புறநகர் ரயில்: எழும்பூர் முதல் கிண்டி வரை | needs native review |
| `works.sign.ahead` | ROAD WORK AHEAD | முன்னால் சாலைப் பணி | needs native review |
| `works.sign.sorry` | WORK IN PROGRESS - SORRY FOR THE TROUBLE | பணி நடைபெறுகிறது - சிரமத்திற்கு வருந்துகிறோம் | needs native review |
| `works.sign.footpath` | FOOTPATH CLOSED - USE OTHER SIDE | நடைபாதை மூடப்பட்டுள்ளது - மறுபக்கம் செல்லவும் | needs native review |
| `works.sign.slow` | GO SLOW - KEEP RIGHT | மெதுவாகச் செல்லவும் - வலப்புறம் செல்லவும் | needs native review |
| `about.models` | 3D models, changed for this game: | 3D மாதிரிகள், இந்த விளையாட்டுக்காக மாற்றப்பட்டவை: | needs native review |
| `toast.witness` | Someone saw that | யாரோ அதைப் பார்த்துவிட்டார்கள் | needs native review |
| `toast.witness_detail` | They will call the police in {0} s. Get {1} m away. | {0} வினாடியில் காவல்துறையை அழைப்பார்கள். {1} மீ தூரம் செல்லுங்கள். | needs native review |
| `toast.armoury_theft` | Gun taken from the police station | காவல் நிலையத்திலிருந்து துப்பாக்கி எடுக்கப்பட்டது | needs native review |
| `toast.armoury_theft_detail` | The station saw you. Two stars: get away. | நிலையம் உங்களைப் பார்த்தது. இரண்டு நட்சத்திரங்கள்: தப்பி ஓடுங்கள். | needs native review |
| `toast.picked_up` | Picked up: {0} | எடுத்தது: {0} | needs native review |
| `toast.picked_rounds` | +{0} rounds · {1} carried | +{0} குண்டுகள் · {1} கையில் | needs native review |
| `toast.picked_melee` | HIT swings it | HIT அழுத்தி வீசுங்கள் | needs native review |
| `guide.hit` | Hit (fight) | அடி (சண்டை) | needs native review |
| `guide.fire` | Fire (with a gun) | சுடு (துப்பாக்கியுடன்) | needs native review |
| `guide.weapon` | Change weapon | ஆயுதம் மாற்று | needs native review |
| `guide.run_toggle` | Run on or off | ஓட்டம் ஆன் அல்லது ஆஃப் | needs native review |
| `guide.dpad` | D-pad {0} | D-pad {0} | needs native review |
| `guide.map` | City map | நகர வரைபடம் | needs native review |
| `guide.jobs_board` | Job board | வேலைப் பலகை | needs native review |
| `guide.phone` | Phone | தொலைபேசி | needs native review |
| `guide.handbrake` | Handbrake | கைப் பிரேக் | needs native review |
| `guide.camera` | Camera view | கேமரா காட்சி | needs native review |
| `guide.look_back` | Look back (hold) | பின்னால் பார் (அழுத்திப் பிடி) | needs native review |
| `guide.doors` | Bus doors (bus job) | பேருந்துக் கதவுகள் (பேருந்து வேலை) | needs native review |
| `pad.map_hint` | Left stick move · X pick · A press · LB/RB zoom · Y centre · B close | இடது ஸ்டிக் நகர்த்து · X தேர்வு · A அழுத்து · LB/RB பெரிதாக்கு · Y மையம் · B மூடு | needs native review |
| `transit.out_of_service` | OUT OF SERVICE | சேவையில் இல்லை | needs native review |
| `transit.strip.at` | At stop | நிறுத்தத்தில் | needs native review |
| `transit.strip.eta` | {0} m · {1} min | {0} மீ · {1} நிமி | needs native review |
| `transit.strip.last` | Last stop | கடைசி நிறுத்தம் | needs native review |
| `transit.strip.next` | Next stop | அடுத்த நிறுத்தம் | needs native review |
| `transit.strip.now` | arriving | வந்துவிட்டது | needs native review |
| `transit.strip.via` | via | வழி | needs native review |
| `signage.stop.header` | Bus Stop | பேருந்து நிறுத்தம் | needs native review |
| `signage.flyover` | Flyover | மேம்பாலம் | needs native review |
| `signage.brand.kadalalai_silks.name` | Kadalalai Silks | கடலலை சில்க்ஸ் | needs native review |
| `signage.brand.kadalalai_silks.slogan` | Wedding silks, woven by hand | கல்யாணப் பட்டு, கைத்தறி அழகு | needs native review |
| `signage.brand.mazhaithuli_tea.name` | Mazhaithuli Tea | மழைத்துளி டீ | needs native review |
| `signage.brand.mazhaithuli_tea.slogan` | Every sip as fresh as rain | ஒவ்வொரு மிடறும் மழை போல் புதுசு | needs native review |
| `signage.brand.uruthi_cement.name` | Uruthi Cement | உறுதி சிமெண்ட் | needs native review |
| `signage.brand.uruthi_cement.slogan` | Strong for generations | தலைமுறைகளுக்கும் உறுதி | needs native review |
| `signage.brand.pachaikili_paints.name` | Pachaikili Paints | பச்சைக்கிளி பெயிண்ட்ஸ் | needs native review |
| `signage.brand.pachaikili_paints.slogan` | A new colour for every wall | ஒவ்வொரு சுவருக்கும் புது வண்ணம் | needs native review |
| `signage.brand.nilavoli_jewellers.name` | Nilavoli Jewellers | நிலவொளி ஜுவல்லர்ஸ் | needs native review |
| `signage.brand.nilavoli_jewellers.slogan` | Gold for every festival | ஒவ்வொரு விழாவுக்கும் தங்கம் | needs native review |
| `signage.brand.kaalai_coffee.name` | Kaalai Filter Coffee | காலை ஃபில்டர் காபி | needs native review |
| `signage.brand.kaalai_coffee.slogan` | A fragrant start to the day | மணக்கும் காலைப் பொழுது | needs native review |
| `signage.brand.vayal_rice.name` | Vayal Rice | வயல் அரிசி | needs native review |
| `signage.brand.vayal_rice.slogan` | Straight from the delta fields | டெல்டா வயலிலிருந்து நேரடியாக | needs native review |
| `signage.brand.poonsolai_mattress.name` | Poonsolai Mattress | பூஞ்சோலை மெத்தை | needs native review |
| `signage.brand.poonsolai_mattress.slogan` | Sleep in peace | நிம்மதியான தூக்கம் | needs native review |
| `signage.brand.minveli_mobiles.name` | Minveli Mobiles | மின்வெளி மொபைல்ஸ் | needs native review |
| `signage.brand.minveli_mobiles.slogan` | New phones, easy instalments | புதிய போன், எளிய தவணை | needs native review |
| `signage.brand.ezhuthaani_academy.name` | Ezhuthaani Academy | எழுத்தாணி அகாடமி | needs native review |
| `signage.brand.ezhuthaani_academy.slogan` | Coaching for entrance exams | நுழைவுத் தேர்வுப் பயிற்சி | needs native review |
| `signage.brand.thinai_homes.name` | Thinai Homes | திணை ஹோம்ஸ் | needs native review |
| `signage.brand.thinai_homes.slogan` | Your home in the heart of the city | நகரின் நடுவில் உங்கள் வீடு | needs native review |
| `signage.brand.inippagam_sweets.name` | Inippagam Sweets | இனிப்பகம் ஸ்வீட்ஸ் | needs native review |
| `signage.brand.inippagam_sweets.slogan` | Deepavali specials are ready | தீபாவளி ஸ்பெஷல் தயார் | needs native review |
| `signage.brand.nalavazhvu_hospital.name` | Nalavazhvu Hospital | நலவாழ்வு மருத்துவமனை | needs native review |
| `signage.brand.nalavazhvu_hospital.slogan` | 24-hour emergency care | 24 மணி நேர அவசர சிகிச்சை | needs native review |
| `signage.psa.helmet` | Wear a helmet, save a life | தலைக்கவசம் அணிவீர், உயிர் காப்பீர் | needs native review |
| `signage.psa.water` | Save every drop of water | ஒவ்வொரு துளி நீரையும் சேமிப்போம் | needs native review |
| `signage.psa.clean` | Keep Chennai clean | சென்னையைச் சுத்தமாக வைப்போம் | needs native review |
| `signage.psa.slow` | Slow down, your family is waiting | மெதுவாகச் செல்லுங்கள், குடும்பம் காத்திருக்கிறது | needs native review |
| `signage.psa.trees` | Plant a tree, welcome the rain | மரம் நடுவோம், மழை பெறுவோம் | needs native review |
| `signage.shop.murugan_stores` | Sri Murugan Stores | ஸ்ரீ முருகன் ஸ்டோர்ஸ் | needs native review |
| `signage.shop.lakshmi_textiles` | Lakshmi Textiles | லட்சுமி டெக்ஸ்டைல்ஸ் | needs native review |
| `signage.shop.amman_medicals` | Amman Medicals | அம்மன் மெடிக்கல்ஸ் | needs native review |
| `signage.shop.selvam_hardwares` | Selvam Hardwares | செல்வம் ஹார்டுவேர்ஸ் | needs native review |
| `signage.shop.ganesh_electricals` | Ganesh Electricals | கணேஷ் எலக்ட்ரிகல்ஸ் | needs native review |
| `signage.shop.new_bakery` | New Bakery | நியூ பேக்கரி | needs native review |
| `signage.shop.raja_tailors` | Raja Tailors | ராஜா டெய்லர்ஸ் | needs native review |
| `signage.shop.vetri_mobiles` | Vetri Mobiles | வெற்றி மொபைல்ஸ் | needs native review |
| `signage.shop.annai_fancy` | Annai Fancy Stores | அன்னை ஃபேன்சி ஸ்டோர்ஸ் | needs native review |
| `signage.shop.gomathi_tiffin` | Gomathi Tiffin Centre | கோமதி டிபன் சென்டர் | needs native review |
| `tune.back` | Back | பின் | needs native review |
| `tune.bound` | Set to {0}. | {0} அமைக்கப்பட்டது. | needs native review |
| `tune.cancel` | Cancel | ரத்து | needs native review |
| `tune.capture` | Press a button or key for “{0}”. Start or Esc cancels. | “{0}” க்கு ஒரு பொத்தான் அல்லது விசையை அழுத்துங்கள். Start அல்லது Esc ரத்து செய்யும். | needs native review |
| `tune.capture_stick` | Push the stick for “{0}”. Start or Esc cancels. | “{0}” க்கு ஸ்டிக்கைத் தள்ளுங்கள். Start அல்லது Esc ரத்து செய்யும். | needs native review |
| `tune.cleared` | Set to {0}; {1} now has no button. | {0} அமைக்கப்பட்டது; {1} க்கு இப்போது பொத்தான் இல்லை. | needs native review |
| `tune.hints.auto` | Auto | தானாக | needs native review |
| `tune.listening` | Listening… | காத்திருக்கிறது… | needs native review |
| `tune.preset.precision` | Precision | துல்லியம் | needs native review |
| `tune.swapped` | Set to {0}; swapped with {1}. | {0} அமைக்கப்பட்டது; {1} உடன் மாற்றப்பட்டது. | needs native review |
| `wake.opening_title` | You wake up in Chennai | சென்னையில் கண் விழிக்கிறீர்கள் | needs native review |
| `shop.close` | CLOSE | மூடு | needs native review |
| `shop.act.shop` | SHOP | கடை | needs native review |
| `shop.act.petrol` | PETROL | பெட்ரோல் | needs native review |
| `shop.act.fill` | FILL ₹{0} | நிரப்பு ₹{0} | needs native review |
| `shop.kind.fruit` | Fruit stall | பழக்கடை | needs native review |
| `shop.kind.juice` | Juice shop | ஜூஸ் கடை | needs native review |
| `shop.kind.vegetables` | Vegetable shop | காய்கறிக் கடை | needs native review |
| `shop.kind.fish` | Fish stall | மீன் கடை | needs native review |
| `shop.kind.snacks` | Snacks and sweets | தின்பண்டம், இனிப்பு | needs native review |
| `shop.kind.tea` | Tea kadai | டீக்கடை | needs native review |
| `shop.kind.grocery` | Grocery | மளிகைக் கடை | needs native review |
| `shop.kind.medical` | Medical shop | மருந்துக் கடை | needs native review |
| `shop.kind.mobile` | Mobile and electronics | மொபைல், எலக்ட்ரானிக்ஸ் | needs native review |
| `shop.kind.carrom` | Carrom club | கேரம் கிளப் | needs native review |
| `shop.kind.bakery` | Bakery | பேக்கரி | needs native review |
| `shop.kind.textiles` | Textiles | ஜவுளிக் கடை | needs native review |
| `shop.kind.hardware` | Hardware | ஹார்டுவேர் கடை | needs native review |
| `shop.kind.salon` | Salon | சலூன் | needs native review |
| `shop.kind.tailor` | Tailor | தையல் கடை | needs native review |
| `shop.kind.flowers` | Flower stall | பூக்கடை | needs native review |
| `shop.kind.books` | Books and stationery | புத்தகக் கடை | needs native review |
| `shop.kind.footwear` | Footwear | செருப்புக் கடை | needs native review |
| `shop.kind.repair` | Vehicle repair | வாகனப் பழுது பார்ப்பு | needs native review |
| `shop.kind.petrol` | Petrol bunk | பெட்ரோல் பங்க் | needs native review |
| `shop.detail.health` | +{0} health | +{0} உடல்நலம் | needs native review |
| `shop.detail.service` | Done on the spot | உடனே செய்யப்படும் | needs native review |
| `shop.detail.prize` | One round; a win pays ₹{0} | ஒரு ஆட்டம்; வென்றால் ₹{0} | needs native review |
| `shop.detail.bag` | Into the bag ({0} held) | பையில் ({0} உள்ளது) | needs native review |
| `shop.detail.bag_heal` | Into the bag ({0} held); use later: +{1} health | பையில் ({0} உள்ளது); பிறகு: +{1} உடல்நலம் | needs native review |
| `shop.detail.can` | {0} L for an empty tank ({1} held) | காலி டேங்குக்கு {0} லி ({1} உள்ளது) | needs native review |
| `shop.petrol.full` | Full tank | டேங்க் நிறைய | needs native review |
| `shop.petrol.worth` | Petrol for ₹{0} | ₹{0}க்கு பெட்ரோல் | needs native review |
| `shop.petrol.none` | Bring your vehicle to the pump | வாகனத்தை பம்ப் அருகே கொண்டு வாருங்கள் | needs native review |
| `shop.petrol.tank_full` | The tank is full | டேங்க் நிறைந்துள்ளது | needs native review |
| `shop.petrol.litres` | {0} L at ₹{1} a litre | லிட்டர் ₹{1}க்கு {0} லி | needs native review |
| `shop.toast.won` | You won the round: ₹{0} | ஆட்டத்தில் வெற்றி: ₹{0} | needs native review |
| `shop.toast.lost` | You lost the round | ஆட்டத்தில் தோல்வி | needs native review |
| `shop.toast.done` | Done: {0} | முடிந்தது: {0} | needs native review |
| `shop.toast.filled` | Filled {0} L of petrol | {0} லி பெட்ரோல் நிரப்பப்பட்டது | needs native review |
| `fuel.pour` | POUR CAN | கேனை ஊற்று | needs native review |
| `fuel.low_toast` | Petrol is low: find a bunk | பெட்ரோல் குறைவு: பங்க் தேடுங்கள் | needs native review |
| `fuel.empty_toast` | Out of petrol: push it, pour a can or take another vehicle | பெட்ரோல் தீர்ந்தது: தள்ளுங்கள், கேன் ஊற்றுங்கள் அல்லது வேறு வாகனம் | needs native review |
| `fuel.low_line` | LOW · bunk {0} km | குறைவு · பங்க் {0} கி.மீ | needs native review |
| `fuel.empty_line` | EMPTY · hold GAS to push | காலி · தள்ள GAS அழுத்திப் பிடி | needs native review |
| `fuel.poured` | Poured {0} L from the can | கேனிலிருந்து {0} லி ஊற்றப்பட்டது | needs native review |
| `item.apple` | Apple | ஆப்பிள் | needs native review |
| `item.pomegranate` | Pomegranate | மாதுளை | needs native review |
| `item.sugarcane_juice` | Sugarcane juice | கரும்புச் சாறு | needs native review |
| `item.lime_soda` | Lime soda | எலுமிச்சை சோடா | needs native review |
| `item.water_bottle` | Water bottle | தண்ணீர் பாட்டில் | needs native review |
| `item.samosa` | Samosa | சமோசா | needs native review |
| `item.snack_pack` | Snack packet | தின்பண்டப் பொட்டலம் | needs native review |
| `item.sweet_box` | Box of sweets | இனிப்புப் பெட்டி | needs native review |
| `item.rice_bag` | Rice, 5 kg bag | அரிசி, 5 கிலோ பை | needs native review |
| `item.dal` | Dal | பருப்பு | needs native review |
| `item.cooking_oil` | Cooking oil | சமையல் எண்ணெய் | needs native review |
| `item.soap` | Soap | சோப்பு | needs native review |
| `item.first_aid` | First-aid kit | முதலுதவிப் பெட்டி | needs native review |
| `item.bandage` | Bandage | கட்டுத்துணி | needs native review |
| `item.ors` | ORS drink | ஓ.ஆர்.எஸ் பானம் | needs native review |
| `item.pain_balm` | Pain balm | வலி தைலம் | needs native review |
| `item.earphones` | Earphones | இயர்போன் | needs native review |
| `item.charger` | Phone charger | போன் சார்ஜர் | needs native review |
| `item.power_bank` | Power bank | பவர் பேங்க் | needs native review |
| `item.torch` | Torch | டார்ச் | needs native review |
| `item.carrom_game` | Carrom round | கேரம் ஆட்டம் | needs native review |
| `item.puff` | Veg puff | வெஜ் பஃப் | needs native review |
| `item.cake` | Cake slice | கேக் துண்டு | needs native review |
| `item.bread` | Bread | ரொட்டி | needs native review |
| `item.towel` | Towel | துண்டு | needs native review |
| `item.lungi` | Lungi | லுங்கி | needs native review |
| `item.shirt` | Shirt | சட்டை | needs native review |
| `item.saree` | Saree | புடவை | needs native review |
| `item.rope` | Rope | கயிறு | needs native review |
| `item.bucket` | Bucket | வாளி | needs native review |
| `item.tool_kit` | Tool kit | கருவிப் பெட்டி | needs native review |
| `item.haircut` | Haircut | முடி வெட்டுதல் | needs native review |
| `item.shave` | Shave | சவரம் | needs native review |
| `item.stitched_shirt` | Stitched shirt | தைத்த சட்டை | needs native review |
| `item.button_fix` | Button fixed | பொத்தான் தைப்பு | needs native review |
| `item.newspaper` | Newspaper | செய்தித்தாள் | needs native review |
| `item.notebook` | Notebook | நோட்டுப் புத்தகம் | needs native review |
| `item.city_map` | City map | நகர வரைபடம் | needs native review |
| `item.novel` | Novel | நாவல் | needs native review |
| `item.slippers` | Slippers | செருப்பு | needs native review |
| `item.sandals` | Sandals | சாண்டல் | needs native review |
| `item.engine_oil` | Engine oil | இன்ஜின் ஆயில் | needs native review |
| `item.spark_plug` | Spark plug | ஸ்பார்க் பிளக் | needs native review |
| `item.puncture_kit` | Puncture kit | பஞ்சர் கிட் | needs native review |
| `item.petrol_can` | Petrol can, 5 L | பெட்ரோல் கேன், 5 லி | needs native review |
| `unit.bottle` | bottle | பாட்டில் | needs native review |
| `unit.packet` | packet | பொட்டலம் | needs native review |
| `unit.box` | box | பெட்டி | needs native review |
| `unit.bag` | bag | பை | needs native review |
| `unit.litre` | litre | லிட்டர் | needs native review |
| `unit.kit` | kit | பெட்டி | needs native review |
| `unit.turn` | turn | முறை | needs native review |
| `unit.pair` | pair | ஜோடி | needs native review |
| `unit.can` | can | கேன் | needs native review |
| `prop.broom` | Broom | துடைப்பம் | needs native review |
| `prop.ladle` | Ladle | கரண்டி | needs native review |
| `prop.pan` | Frying pan | வாணலி | needs native review |
| `prop.chappal` | Chappal | செருப்பு | needs native review |
| `prop.umbrella` | Umbrella | குடை | needs native review |
| `prop.racket` | Racket | ராக்கெட் | needs native review |
| `prop.stool` | Plastic stool | பிளாஸ்டிக் ஸ்டூல் | needs native review |
| `prop.tiffin` | Tiffin box | டிபன் பாக்ஸ் | needs native review |
| `prop.dried_fish` | Dried fish | கருவாடு | needs native review |
| `prop.banana_stem` | Banana stem | வாழைத்தண்டு | needs native review |
| `prop.coconut` | Tender coconut | இளநீர் | needs native review |
| `prop.mop` | Wet mop | ஈர மாப் | needs native review |
| `prop.cooker_pot` | Pressure cooker pot | குக்கர் பாத்திரம் | needs native review |
| `prop.pillow` | Cotton pillow | தலையணை | needs native review |
| `prop.bucket` | Plastic bucket | பிளாஸ்டிக் வாளி | needs native review |
| `prop.chapati_pin` | Chapati roller | சப்பாத்தி உருளை | needs native review |
| `brawl.trouble` | Trouble | வம்பு | needs native review |
| `brawl.trouble_detail` | He wants a fight. Walk away, or stand and fight. | சண்டைக்கு வருகிறான். விலகிச் செல்லுங்கள், அல்லது எதிர்த்து நில்லுங்கள். | needs native review |
| `brawl.cash` | +₹{0} | +₹{0} | needs native review |
| `brawl.cash_detail` | Picked up off the ground. | தரையிலிருந்து எடுத்தது. | needs native review |
| `brawl.cash_seen` | Someone saw you take it. | நீங்கள் எடுத்ததை யாரோ பார்த்தார்கள். | needs native review |
| `brawl.broke` | {0} broke | {0} உடைந்தது | needs native review |
| `brawl.skill_up` | Brawl Lv {0}: {1} | சண்டை நிலை {0}: {1} | needs native review |
| `brawl.skill.1` | Street Brawler | தெருச் சண்டைக்காரர் | needs native review |
| `brawl.skill.2` | Fast Hands | வேகக் கைகள் | needs native review |
| `brawl.skill.3` | Prop Disarm | ஆயுதம் தட்டிப் பறிப்பு | needs native review |
| `brawl.skill.4` | Crowd Bowling | கூட்டத்தைத் தள்ளும் அடி | needs native review |
| `brawl.skill.5` | Prop Master | பொருள் சண்டை வல்லுநர் | needs native review |
| `brawl.skill_detail.1` | Land hits and counters to build street brawl skill. | அடிகள் மற்றும் பதிலடிகள் மூலம் சண்டைத் திறனை உயர்த்தவும். | needs native review |
| `brawl.skill_detail.2` | 12% faster punches and prop swings. | குத்துகளும் பொருள் வீச்சுகளும் 12% வேகமாகும். | needs native review |
| `brawl.skill_detail.3` | Counters and combo finishers knock props out of enemy hands. | பதிலடிகளும் இறுதி அடிகளும் எதிரி கையிலுள்ள பொருளைத் தட்டிவிடும். | needs native review |
| `brawl.skill_detail.4` | Finishers and running kicks bowl nearby foes over. | இறுதி அடிகளும் ஓடி உதைப்பும் அருகிலுள்ள எதிரிகளை வீழ்த்தும். | needs native review |
| `brawl.skill_detail.5` | +25% knockback and +2 hits per street prop. | +25% தள்ளு விசை மற்றும் பொருட்களுக்கு +2 கூடுதல் அடி. | needs native review |
| `act.fly` | FLY | பற | needs native review |
| `flight.up` | UP | மேலே | needs native review |
| `flight.down` | DOWN | கீழே | needs native review |
| `flight.fire` | FIRE | சுடு | needs native review |
| `flight.readout` | {0} m · {1} km/h | {0} மீ · {1} கிமீ/ம | needs native review |
| `flight.ceiling` | As high as it goes here | இங்கே இதுவே அதிக உயரம் | needs native review |
| `flight.land_first` | Land first | முதலில் தரையிறங்குங்கள் | needs native review |
| `flight.crashed_title` | Helicopter down | ஹெலிகாப்டர் விழுந்தது | needs native review |
| `flight.crashed_detail` | It will be back on its pad soon. | விரைவில் அது தன் தளத்துக்குத் திரும்பும். | needs native review |
| `police_heli.arrived_title` | Police helicopter | காவல்துறை ஹெலிகாப்டர் | needs native review |
| `police_heli.arrived_detail` | Keep out of its searchlight. | அதன் தேடொளியில் சிக்காதீர்கள். | needs native review |
| `police_heli.warn_title` | Marksman aiming! | குறிபார்த்துச் சுடப்போகிறார்! | needs native review |
| `police_heli.warn_detail` | Get under cover: roofs and walls stop the shots. | மறைவிடம் தேடுங்கள்: கூரைகளும் சுவர்களும் குண்டுகளைத் தடுக்கும். | needs native review |
| `police_heli.down_title` | Police helicopter down | காவல்துறை ஹெலிகாப்டர் விழுந்தது | needs native review |
| `police_heli.down_detail` | It crashed and is burning. Keep clear of the fire. | அது மோதி எரிகிறது. தீயிலிருந்து விலகி இருங்கள். | needs native review |
| `shop.act.use` | USE {0} | பயன்படுத்து {0} | needs native review |
| `shop.toast.used` | Used: {0} | பயன்படுத்தப்பட்டது: {0} | needs native review |
| `act.climb` | CLIMB | ஏறு | needs native review |
| `act.climb_down` | CLIMB DOWN | இறங்கு | needs native review |
| `weapon.fists` | Fists | கைகள் | needs native review |
| `weapon.bat` | Cricket bat | கிரிக்கெட் மட்டை | needs native review |
| `weapon.pistol` | Pistol | கைத்துப்பாக்கி | needs native review |
| `weapon.revolver` | Revolver | ரிவால்வர் | needs native review |
| `weapon.country_pistol` | Country-made pistol | நாட்டுத் துப்பாக்கி | needs native review |
| `weapon.shotgun` | Pump shotgun | பம்ப் ஷாட்கன் | needs native review |
| `weapon.coach_gun` | Double-barrel shotgun | இரட்டைக் குழல் துப்பாக்கி | needs native review |
| `weapon.smg` | SMG | சிறு இயந்திரத் துப்பாக்கி | needs native review |
| `weapon.carbine` | Carbine | கார்பைன் | needs native review |
| `weapon.service_rifle` | Service rifle | சேவை ரைஃபிள் | needs native review |
| `weapon.hunting_rifle` | Bolt-action rifle | வேட்டை ரைஃபிள் | needs native review |
| `weapon_short.pistol` | Pistol | துப்பாக்கி | needs native review |
| `weapon_short.revolver` | Revolver | ரிவால்வர் | needs native review |
| `weapon_short.country_pistol` | Country | நாட்டு | needs native review |
| `weapon_short.shotgun` | Shotgun | ஷாட்கன் | needs native review |
| `weapon_short.coach_gun` | Double | இரட்டை | needs native review |
| `weapon_short.smg` | SMG | SMG | needs native review |
| `weapon_short.carbine` | Carbine | கார்பைன் | needs native review |
| `weapon_short.service_rifle` | Rifle | ரைஃபிள் | needs native review |
| `weapon_short.hunting_rifle` | Hunter | வேட்டை | needs native review |
| `hud.reload` | RELOAD | நிரப்பு | needs native review |
| `wheel.hands_free` | Hands free | வெறுங்கை | needs native review |
| `plane.throttle_up` | THROTTLE + | த்ராட்டில் + | needs native review |
| `plane.throttle_down` | THROTTLE - | த்ராட்டில் - | needs native review |
| `plane.flaps` | FLAPS | படல்கள் | needs native review |
| `plane.flaps_n` | FLAPS {0} | படல்கள் {0} | needs native review |
| `plane.gear` | GEAR | சக்கரம் | needs native review |
| `plane.gear_down` | GEAR DOWN | சக்கரம் கீழே | needs native review |
| `plane.gear_up` | GEAR UP | சக்கரம் மேலே | needs native review |
| `plane.radio` | RADIO: {0} | ரேடியோ: {0} | needs native review |
| `plane.wheel_brake` | BRAKE | பிரேக் | needs native review |
| `plane.readout` | {0} km/h · {1} m · THR {2}% | {0} கிமீ/ம · {1} மீ · த்ராட்டில் {2}% | needs native review |
| `plane.stall` | STALL! Nose down, more power | நிலைதவறல்! மூக்கைக் கீழே, சக்தி கூட்டு | needs native review |
| `plane.crashed_title` | Aeroplane down | விமானம் விழுந்தது | needs native review |
| `plane.crashed_detail` | It will be back at its stand soon. | விரைவில் அது நிறுத்துமிடத்துக்குத் திரும்பும். | needs native review |
| `plane.stop_first` | Stop on the ground first | முதலில் தரையில் நிறுத்துங்கள் | needs native review |
| `cheat.n.tp_plane` | Go to: the aeroplane at the airport | செல்: விமான நிலையத்தில் விமானம் | needs native review |
| `home.clothes` | CLOTHES | உடை மாற்று | needs native review |
| `home.stories` | STORIES | கதைகள் | needs native review |
| `home.stories_title` | Stories at home | வீட்டில் கதைகள் | needs native review |
| `home.tv_on` | TV ON | டிவி இயக்கு | needs native review |
| `home.tv_off` | TV OFF | டிவி நிறுத்து | needs native review |
| `home.close` | CLOSE | மூடு | needs native review |
| `home.move_hint` | Tap an empty spot to move it, or ROTATE or REMOVE it | காலியான இடத்தைத் தொட்டு நகர்த்தவும், அல்லது திருப்பவும், அகற்றவும் | needs native review |
| `home.removed_gift` | Removed. It came with the home, so nothing is paid back. | அகற்றப்பட்டது. வீட்டுடன் வந்ததால் பணம் திரும்பக் கிடைக்காது. | needs native review |
| `home.month_1` | JAN | ஜன | needs native review |
| `home.month_2` | FEB | பிப் | needs native review |
| `home.month_3` | MAR | மார் | needs native review |
| `home.month_4` | APR | ஏப் | needs native review |
| `home.month_5` | MAY | மே | needs native review |
| `home.month_6` | JUN | ஜூன் | needs native review |
| `home.month_7` | JUL | ஜூலை | needs native review |
| `home.month_8` | AUG | ஆக | needs native review |
| `home.month_9` | SEP | செப் | needs native review |
| `home.month_10` | OCT | அக் | needs native review |
| `home.month_11` | NOV | நவ | needs native review |
| `home.month_12` | DEC | டிச | needs native review |
