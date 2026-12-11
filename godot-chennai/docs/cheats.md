# Cheat phone book

Cheats are entered on the in-game phone's dialer (pause menu, row Dialer; on a desktop the backtick or F1 key). Dial the **number**, or dial the **word** on the keypad letters (for example WANTED5 is 9268335). Neither is listed in the phone's own screens; Settings, `Show cheat hints` (default off) shows this list inside the dialer.

Source of truth: `assets/cheats/cheats.json`. Keep this table in step with it (a test checks every number is listed here). Using any cheat marks the save (`chennai-cheats-v1`, `used: true`); `CheatState.counts_for_stats()` is false from then on.

| Number | Word | Code digits | Cheat | Category | Wired |
|---|---|---|---|---|---|
| 1-555-0100 | HEALTH | 432584 | Full health | player | yes |
| 1-555-0101 | ARMOR | 27667 | Body armour | player | no (not available yet) |
| 1-555-0102 | GODMODE | 4636633 | Leave me alone | player | yes |
| 1-555-0103 | SUICIDE | 7842433 | Knock yourself out | player | yes |
| 1-555-0104 | MONEY | 66639 | Money: Rs 10,000 | player | yes |
| 1-555-0105 | RICH | 7424 | Money: Rs 1,000,000 | player | yes |
| 1-555-0106 | WANTED1 | 9268331 | Wanted level 1 | wanted | yes |
| 1-555-0107 | WANTED2 | 9268332 | Wanted level 2 | wanted | yes |
| 1-555-0108 | WANTED3 | 9268333 | Wanted level 3 | wanted | yes |
| 1-555-0109 | WANTED4 | 9268334 | Wanted level 4 | wanted | yes |
| 1-555-0110 | WANTED5 | 9268335 | Wanted level 5 | wanted | yes |
| 1-555-0111 | NOWANTED | 66926833 | Clear wanted level | wanted | yes |
| 1-555-0112 | NOPOLICE | 66765423 | No police | wanted | yes |
| 1-555-0113 | GUNS | 4867 | All weapons | weapons | yes |
| 1-555-0114 | AMMO | 2666 | Full ammo | weapons | yes |
| 1-555-0115 | FIREPOWER | 347376937 | Endless ammo | weapons | yes |
| 1-555-0116 | UNLOCKALL | 865625255 | Unlock everything | weapons | yes |
| 1-555-0117 | FASTCAR | 3278227 | Fast car | vehicles | yes |
| 1-555-0118 | NITRO | 64876 | Nitro | vehicles | yes |
| 1-555-0119 | REPAIRCAR | 737247227 | Repair vehicle | vehicles | yes |
| 1-555-0120 | EXPLODECAR | 3975633227 | Explode vehicle | vehicles | yes |
| 1-555-0121 | FLIPCAR | 3547227 | Flip upright | vehicles | yes |
| 1-555-0122 | UNBREAKABLE | 86273252253 | Unbreakable vehicle | vehicles | yes |
| 1-555-0123 | BOOMALL | 2666255 | Explode nearby vehicles | vehicles | yes |
| 1-555-0124 | KILLALL | 5455255 | Down nearby fighters | weapons | no (not available yet) |
| 1-555-0125 | BACKUP | 222587 | Police backup | wanted | no (not available yet) |
| 1-555-0126 | RIOT | 7468 | Everyone fights | world | no (not available yet) |
| 1-555-0127 | LOWGRAV | 5694728 | Low gravity (toggle; the phone branch's Moon Jump, G-1452) | player | yes |
| 1-555-0128 | SUPERPUNCH | 7873778624 | Super punch | weapons | no (not available yet) |
| 1-555-0129 | TRAIN | 87246 | Train to ride | teleport | no (not available yet) |
| 1-555-0130 | SPAWNHATCHBACK | 77296428242225 | Spawn: Hatchback | spawn | yes |
| 1-555-0131 | SPAWNTAXI | 772968294 | Spawn: Taxi | spawn | yes |
| 1-555-0132 | SPAWNPOLICE | 77296765423 | Spawn: Police car | spawn | yes |
| 1-555-0133 | SPAWNGANG | 772964264 | Spawn: Gang car | spawn | yes |
| 1-555-0134 | SPAWNAUTO | 772962886 | Spawn: Auto-rickshaw | spawn | yes |
| 1-555-0135 | SPAWNMOTORBIKE | 77296668672453 | Spawn: Motorbike | spawn | yes |
| 1-555-0136 | SPAWNAMBULANCE | 77296262852623 | Spawn: Ambulance | spawn | yes |
| 1-555-0137 | SPAWNBUS | 77296287 | Spawn: City bus | spawn | yes |
| 1-555-0138 | SPAWNSALOON | 77296725666 | Spawn: Luxury saloon | spawn | yes |
| 1-555-0139 | SPAWNSUV | 77296788 | Spawn: Luxury SUV | spawn | yes |
| 1-555-0140 | SPAWNCOUPE | 7729626873 | Spawn: Sports coupe | spawn | yes |
| 1-555-0141 | SPAWNRACECAR | 772967223227 | Spawn: Race car | spawn | yes |
| 1-555-0142 | SPAWNSEDAN | 7729673326 | Spawn: Sedan | spawn | yes |
| 1-555-0143 | SPAWNSHAREAUTO | 77296742732886 | Spawn: Share auto | spawn | yes |
| 1-555-0144 | SPAWNGOODSCARRIER | 77296466372277437 | Spawn: Goods carrier | spawn | yes |
| 1-555-0145 | SPAWNBUSLOWFLOOR | 7729628756935667 | Spawn: Low-floor bus | spawn | yes |
| 1-555-0146 | SPAWNBUSMOFUSSIL | 7729628766387745 | Spawn: Mofussil bus | spawn | yes |
| 1-555-0147 | SPAWNHATCH1 | 77296428241 | Spawn: Compact sedan A | spawn | yes |
| 1-555-0148 | SPAWNHATCH2 | 77296428242 | Spawn: Hatchback B | spawn | yes |
| 1-555-0149 | SPAWNSEDAN2 | 77296733262 | Spawn: Sedan B | spawn | yes |
| 1-555-0150 | SPAWNELECTRICSUV | 7729635328742788 | Spawn: Electric SUV | spawn | yes |
| 1-555-0151 | SPAWNSPORTCOUPE2 | 7729677678268732 | Spawn: Sport coupe B | spawn | yes |
| 1-555-0152 | SPAWNSUPERGT | 772967873748 | Spawn: Super GT | spawn | yes |
| 1-555-0153 | SPAWNTRUCK1 | 77296878251 | Spawn: Flatbed truck | spawn | yes |
| 1-555-0154 | SPAWNTRUCK2 | 77296878252 | Spawn: Cargo truck | spawn | yes |
| 1-555-0155 | SPAWNSPORTCOUPE | 772967767826873 | Spawn: Sport coupe | spawn | yes |
| 1-555-0156 | SPAWNSPORTBIKE | 77296776782453 | Spawn: Sport bike | spawn | yes |
| 1-555-0157 | SPAWNCRUISERBIKE | 7729627847372453 | Spawn: Cruiser bike | spawn | yes |
| 1-555-0158 | NIGHT | 64448 | Time: Night | time | yes |
| 1-555-0159 | DAY | 329 | Time: Morning | time | yes |
| 1-555-0160 | NOON | 6666 | Time: Noon | time | yes |
| 1-555-0161 | DUSK | 3875 | Time: Dusk | time | yes |
| 1-555-0162 | DAWN | 3296 | Time: Dawn | time | yes |
| 1-555-0163 | TIMEFAST | 84633278 | Fast clock | time | yes |
| 1-555-0164 | TIMESTOP | 84637867 | Stop the clock | time | yes |
| 1-555-0165 | TIMENORMAL | 8463667625 | Normal clock | time | yes |
| 1-555-0166 | RAIN | 7246 | Weather: rain | weather | yes |
| 1-555-0167 | CLEAR | 25327 | Weather: clear | weather | yes |
| 1-555-0168 | STORM | 78676 | Weather: storm | weather | no (not available yet) |
| 1-555-0169 | TRAFFICHIGH | 87233424444 | Traffic: high | world | yes |
| 1-555-0170 | TRAFFICLOW | 8723342569 | Traffic: low | world | yes |
| 1-555-0171 | TRAFFICNONE | 87233426663 | Traffic: none | world | yes |
| 1-555-0172 | PEDSNONE | 73376663 | Pedestrians: none | world | yes |
| 1-555-0173 | PEDSNORMAL | 7337667625 | Pedestrians: normal | world | yes |
| 1-555-0174 | SLOWMO | 756966 | Slow motion | world | yes |
| 1-555-0175 | FLY | 359 | Fly (no clip) | world | yes |
| 1-555-0176 | SKIPMISSION | 75476477466 | Skip this part | missions | yes |
| 1-555-0177 | TPHOME | 874663 | Go to: Starting street | teleport | yes |
| 1-555-0178 | TPMARINA | 87627462 | Go to: Marina Beach | teleport | yes |
| 1-555-0179 | TPTNAGAR | 87862427 | Go to: T. Nagar | teleport | yes |
| 1-555-0180 | TPCENTRAL | 872368725 | Go to: Chennai Central | teleport | yes |
| 1-555-0181 | TPEGMORE | 87346673 | Go to: Chennai Egmore | teleport | yes |
| 1-555-0182 | TPBEACH | 8723224 | Go to: Chennai Beach station | teleport | yes |
| 1-555-0183 | TPFORT | 873678 | Go to: Chennai Fort station | teleport | yes |
| 1-555-0184 | TPLIGHTHOUSE | 875444846873 | Go to: Light House station | teleport | yes |
| 1-555-0185 | TPMYLAPORE | 8769527673 | Go to: Thirumayilai (Mylapore) | teleport | yes |
| 1-555-0186 | TPGUINDY | 87484639 | Go to: Guindy | teleport | yes |
| 1-555-0187 | TPVELACHERY | 87835224379 | Go to: Velachery | teleport | yes |
| 1-555-0188 | TPAIRPORT | 872477678 | Go to: Airport station | teleport | yes |
| 1-555-0189 | TPTAMBARAM | 8782622726 | Go to: Tambaram | teleport | yes |
| 1-555-0190 | TPPERAMBUR | 8773726287 | Go to: Perambur | teleport | yes |
| 1-555-0191 | TPAVADI | 8728234 | Go to: Avadi | teleport | yes |
| 1-555-0192 | TPTIRUVOTTIYUR | 87847886884987 | Go to: Tiruvottiyur | teleport | yes |
| 1-555-0193 | TPCHENGALPATTU | 87243642572888 | Go to: Chengalpattu Junction | teleport | yes |
| 1-555-0194 | SPAWNCOMPACTCOUPE | 77296266722826873 | Spawn: Compact coupe | spawn | yes |
| 1-555-0195 | SPAWNWIDEBODYCOUPE | 772969433263926873 | Spawn: Widebody coupe | spawn | yes |
| 1-555-0196 | SPAWNAUTOCHENNAI | 7729628862436624 | Spawn: Chennai auto | spawn | yes |
| 1-555-0197 | LOOK | 5665 | Change character (LOOK alone: the next one; LOOK and a number or a name picks one, see below) | player | yes |
| 1-555-0198 | KAAPI | 52274 | Kaapi Rush: run twice as fast for a minute (the phone branch's code, G-1452) | player | yes |
| 1-555-0199 | SPAWNBUSELECTRIC | 7729628735328742 | Spawn: Electric bus | spawn | yes |
| 1-555-0200 | SPAWNBUSSMALL | 7729628776255 | Spawn: Small feeder bus | spawn | yes |
| 1-555-0201 | SPAWNSCOOTER | 772967266837 | Spawn: Scooter | spawn | yes |
| 1-555-0202 | SPAWNMOPED | 7729666733 | Spawn: Moped | spawn | yes |
| 1-555-0203 | SPAWNCOMMUTERBIKE | 77296266688372453 | Spawn: Commuter motorbike | spawn | yes |
| 1-555-0204 | SPAWNBUSCITYPINK | 7729628724897465 | Spawn: Pink free bus | spawn | yes |
| 1-555-0205 | SPAWNBUSDELUXE | 77296287335893 | Spawn: Deluxe bus | spawn | yes |
| 1-555-0206 | SPAWNBUSELECTRICAC | 772962873532874222 | Spawn: AC electric bus | spawn | yes |

### Picking a character with LOOK (G-1084)

LOOK takes what follows it: **LOOK** alone switches to the next character of the CHARACTER screen; **LOOK** and a number picks that character (1 is the hero, 2 the next card, and so on: LOOK7 is 56657 on the keypad, or dial 1-555-0197 then 7); **LOOK** and a first name picks by name on the keypad letters (LOOKMURUGAN is 56656878426). It works only on foot (not in a vehicle, swimming, knocked down or mid-blow) and only offers adults, like the screen. The choice is saved like a choice on the screen.

