# Godot Chennai: realistic Tamil Nadu vehicles shortlist (Sketchfab)

- Date: 27 Nov 2026
- Status: Accepted (owner, 27 Nov 2026: "I approved the design. All vehicle is good"). Build waits until the owner has reviewed the
  second prototype (`2026-11-27-godot-madras-247-world-kit.md`). No model file downloaded or built; the game is unchanged.
- Scope: `godot-chennai/assets/vehicles/` (picks would replace script-built vehicles of G-90 to G-93 and the
  legacy motorbike, and add new types). Pipeline as for the animals (G-576), to go in
  `godot-chennai/tools/blender/vehicles/`.
- Review page with previews: https://claude.ai/artifact/PMc6dzgKVCqK1EtRd6sbNp (private to the owner)

## Summary
Searched the Sketchfab public API (downloadable, licence filter CC BY and CC0) for 16 vehicle types, looked
at the preview sheets, and kept 48 candidates in 18 slots (A to R). On 27 Nov 2026 every candidate was
listed as CC BY 4.0 and offered a glTF download to the owner's token (the download link was requested, the
file was not fetched). No CC0 model made the list.

Top picks: A1, B1, D1, E1, F1, H1, I1, J1, K1, L1, M1, N1, P1, Q1.

## Findings
- **Gaps:** no six-seat passenger share auto, no Splendor, no TVS XL, no good Indian ambulance and no Indian
  water tanker found. Suggested: keep our `share_auto`; D1 as the commuter bike; reshape G1 or build the XL by
  script; repaint a van as the ambulance; model a tank on the M1 lorry cab and chassis.
- **TNSTC/SETC:** the exact matches come from an uploader named like a game, with no description. Suggested:
  keep our intercity and mofussil buses.
- **Brands:** `godot-chennai/AGENTS.md` bans brands, logos, real business names and insignia, so badges,
  lettering, emblems and real plates must be removed in the build. Body shapes remain likenesses of real makes:
  owner's call.
- **G-90** ("no downloaded mesh is in the game") would need a new decision when picks are built.
- **Unknown until download:** whether wheels and lamps are separate parts. Photo-scans likely have fused wheels.
- **New types** (Pulsar, scooty, XL, cycle, MPV, lorry, police jeep, tanker) may have no physics entry yet.
  Fitting them would mean copying the nearest existing handling spec; the driving controls stay as they are.
- **Key file:** `APIKEY` holds a label before the 32-character key, so only the key is passed as
  `SKETCHFAB_TOKEN`.

## Shortlist
"Origin" is a reading of each listing. "No warning found" is not proof of authorship.

### A. Auto-rickshaw, yellow and black
Replaces: auto_rickshaw. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| A1 **top** | [Low Poly Autorickshaw aka TukTuk](https://sketchfab.com/3d-models/none-c7c87455ad014b3f9fc8c9fb2d164a61) | Nirmal.Justin | 4.8k | yes, 2.0 MB | no warning found | Closest to a Chennai auto in black and yellow. Low-poly with one texture, so check it up close. |
| A2 | [Chennai Auto](https://sketchfab.com/3d-models/none-d9d910b23dc94b22be33c88dd957103c) | Mithun_Rajan | 5.5k | yes, 0.1 MB | no warning found | Made as a Chennai auto. Its artist calls it stylized, and it looks flat. |
| A3 | [Auto Rickshaw](https://sketchfab.com/3d-models/none-44776bcb34e04c1a8b9c18a70376304e) | rSquare | 12.6k | yes, 2.2 MB | no warning found | Bright toy-like colours. A practice model. |

### B. Auto-rickshaw, green
Replaces: new paint, same physics as the auto. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| B1 **top** | [Autorikshaw - Indian Tuk Tuk](https://sketchfab.com/3d-models/none-5775d012693741008acff9dad410e92d) | bhagathartworks | 8.1k | yes, 1.8 MB | no warning found | Green with a yellow hood and worn paint. The best balance of realism and size. |
| B2 | [Auto Rickshaw(Tuk-Tuk) Model Lookdepth.](https://sketchfab.com/3d-models/none-6fee9e1cd3974ad1a705c3697d9aa52d) | ITZ_KING_COBRA_(IT'Z JP) | 501.0k | yes, 9.5 MB | no warning found | Very detailed with weathering. 501k faces, so it needs heavy reduction. |
| B3 | [Indian Auto Rickshaw, Ahmedabad, Gujarat, India](https://sketchfab.com/3d-models/none-9075b08e08b149f099f601c3a239cfa1) | Doron Altaratz | 116.7k | yes, 21.9 MB | no warning found | Street scan from Ahmedabad. As a scan, its wheels are likely fused to the body. |

### C. Share auto
Replaces: share_auto. Gap. I found no six-seat passenger share auto. I suggest keeping ours for now.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| C1 | [Ape Car Piaggio - Threewheel - Game ready](https://sketchfab.com/3d-models/none-8727ae5094694183adf2f04ee1a67685) | arca_done | 974.2k | yes, 18.6 MB | no warning found | Ape three-wheeler with a goods bed. Only the cab would be usable, with our benches and hood added. |
| C2 | [Piaggio Ape 50](https://sketchfab.com/3d-models/none-ad3b7b35ff674dc8bea02acec144ddf6) | hakonbraga | 84.3k | yes, 22.6 MB | no warning found | Scan of a small Italian Ape 50. Wrong body for a share auto. |

### D. Commuter bike (Splendor type)
Replaces: motorbike. No Splendor found. D1 is the nearest plain 125 cc commuter.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| D1 **top** | [125cc Naked Motorcycle](https://sketchfab.com/3d-models/none-c8c2a4c00c464c99969b1fc7503b14d2) | Peter Tilley | 189.5k | yes, 44.2 MB | no warning found | Detailed 125 cc naked bike with textures, which its artist based on a Yamaha YBR 125. |
| D2 | [Yamaha Motorcycle Fz 16](https://sketchfab.com/3d-models/none-c522b1bae9c2425db12d435ecb5e8783) | Javier.Herrera | 37.0k | yes, 1.0 MB | no warning found | Yamaha FZ16. Sportier, with materials only. |

### E. Sports commuter (Pulsar type)
Replaces: new. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| E1 **top** | [pulsar 135 ls](https://sketchfab.com/3d-models/none-36d04d99171e4d59b540c25d8650dbd5) | e-restrepo1114 | 24.4k | yes, 19.3 MB | origin unverified | Pulsar 135 with textures. Reads well. |
| E2 | [Pulsar 135 Ls 2](https://sketchfab.com/3d-models/none-accbf2048c9344718791588b70d2ebf8) | e-restrepo1114 | 24.3k | yes, 0.3 MB | origin unverified | Same bike in green without textures. |
| E3 | [Bajaj pulsar 150](https://sketchfab.com/3d-models/none-06fac75c72ed4780a19034447c81e72c) | @ShreyanshChaurasia_12 | 14.1k | yes, 5.2 MB | origin unverified | Pulsar 150. Plainer surfaces. |

### F. Scooty
Replaces: new. Usable, not strong.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| F1 **top** | [Activa scooty 3d model fts](https://sketchfab.com/3d-models/none-de84863d474d4276ae52ff9ab72337bb) | Sunny khude 3d model | 15.0k | yes, 0.6 MB | origin unverified | Activa shape. Small and clean. |
| F2 | [TVS Jupiter Grande Scooter](https://sketchfab.com/3d-models/none-ec06d06938f24660bb244712ac82f1ad) | Shyam Barange | 75.0k | yes, 20.1 MB | origin unverified | TVS Jupiter scan with its patch of ground. Wheels are likely fused to the body. |

### G. TVS XL
Replaces: new. Gap. I found no TVS XL. G1 is a nearby moped and would need its frame and carrier reshaped.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| G1 | [Moped 1.0](https://sketchfab.com/3d-models/none-ac24586375694256b2371ec35bd8260c) | berat55tr | 15.6k | yes, 0.3 MB | no warning found | Small moped with a rear carrier. No textures. |

### H. Cycle
Replaces: new. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| H1 **top** | [Bicycle Collection Free](https://sketchfab.com/3d-models/none-980b7f6ddcfb434cbd347d919ddbef06) | Nicholas-3D | 200.5k | yes, 38.0 MB | no warning found | Black vintage roadster with mudguards, close to an Indian roadster. 200k faces, so it needs reduction. Thin spokes need care. |
| H2 | [Cycle Bike Lowpoly](https://sketchfab.com/3d-models/none-24f877a58bf24f11a72c6da508225528) | 00amza | 2.1k | yes, 1.1 MB | no warning found | Light roadster at 2k faces. Good for traffic. |
| H3 | [Old bicycle](https://sketchfab.com/3d-models/none-5b55b189c3ec4cc3baf427ca937afa84) | stanislau.see | 45.8k | yes, 20.4 MB | origin unverified | Rusty roadster with textures. |

### I. Hatchback
Replaces: hatchback. Usable. Several of the best-looking uploads failed the licence check (see Rejected).

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| I1 **top** | [Suzuki Wagon R](https://sketchfab.com/3d-models/none-2c4546a55d2142e29b67e9b84a4b50e3) | r34maxpro | 71.4k | yes, 3.9 MB | origin unverified | Wagon R, tall-boy shape, clean. |
| I2 | [Suzuki Cultus 3D Car Model – Game Ready](https://sketchfab.com/3d-models/none-54c710029ecb47e19615d0bab019c9e2) | Saad Khalid | 93.0k | yes, 4.8 MB | no warning found | Suzuki Cultus (old Swift shape). Clean. |
| I3 | [Hyundai Santro](https://sketchfab.com/3d-models/none-d43347a799a84674a7d1543e60732298) | @ShreyanshChaurasia_12 | 50.0k | yes, 2.0 MB | origin unverified | Hyundai Santro. One texture, so surfaces may be soft up close. |
| I4 | [1999 Suzuki Karimun DX/Wagon R Wide](https://sketchfab.com/3d-models/none-6624ba695a2d4ed2a552ea4cb88f857e) | untitled.vvti | 46.7k | yes, 2.1 MB | no warning found | First-generation Wagon R (Indonesian version). The artist says not to resell it. |

### J. Sedan
Replaces: sedan, taxi. Usable.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| J1 **top** | [Suzuki Swift Dzire](https://sketchfab.com/3d-models/none-885c8f08674f48d7a54706fee791402f) | r34maxpro | 209.5k | yes, 3.7 MB | origin unverified | Dzire, a familiar taxi shape. Materials only. |
| J2 | [2008 Honda City V AT](https://sketchfab.com/3d-models/none-65e2974c74254021b027b223190418e8) | Palma123 JAAT | 334.2k | yes, 7.8 MB | origin unverified | 2008 Honda City with textures. |

### K. Innova-type MPV
Replaces: new (nearest physics: suv). Good shapes. Read the notes on both artists' terms before picking.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| K1 **top** | [2013 - 2015 Toyota Kijang Innova 2.5 V [KUN40R]](https://sketchfab.com/3d-models/none-43a8142b29d542de817e9f64f5ec1846) | untitled.vvti | 214.5k | yes, 7.6 MB | no warning found | 2013 Innova. The artist says they built it from scratch, remaking a paid model that had leaked. Please weigh that. |
| K2 | [2011 - 13 Toyota Kijang Innova 2.0 G [TGN40]](https://sketchfab.com/3d-models/none-3069bcbb3ee843a0bd2aa148c7a43130) | untitled.vvti | 90.5k | yes, 4.3 MB | no warning found | 2011 Innova, lighter. The artist asks for credit or a permission request for animations, and says not to resell it. |
| K3 | [2005 - 2008 Innova V 2.7 [TGN41]](https://sketchfab.com/3d-models/none-57ae7a0f70b14ee0a65e82ae754c5b4b) | untitled.vvti | 1.2k | yes, 0.6 MB | no warning found | 1.2k-face version for distant traffic only. |

### L. Tata Ace
Replaces: goods_carrier. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| L1 **top** | [TATA ACE](https://sketchfab.com/3d-models/none-a7d929f5c0c74838984fcfb6641c4612) | rmihir560 | 2.5k | yes, 0.1 MB | origin unverified | Complete with drop-side deck. 2.5k faces. |
| L2 | [TATA ACE MODEL](https://sketchfab.com/3d-models/none-2118cccc5bfe4112a23f966121c084bf) | ppetrickshiv | 1.6M | yes, 28.1 MB | no warning found | Detailed cab at 1.6M faces. Needs heavy reduction, and the deck may need building. |

### M. Lorry
Replaces: new. Good choices.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| M1 **top** | [Indian Truck](https://sketchfab.com/3d-models/none-8c7650b96d6846de8cc54391ab16cf20) | AFJAL ANSARI | 208.0k | yes, 408.9 MB | no warning found | Painted Indian lorry with a high body, very true to the road. A 409 MB download with 73 textures, so it needs a big reduction. |
| M2 | [Ashok Leyland Truck](https://sketchfab.com/3d-models/none-86953a02719f42f1bd2278b20c8807ac) | Meshmill | 4.9k | yes, 0.6 MB | origin unverified | Ashok Leyland flatbed with one texture. Light. |
| M3 | [TATA TRUCK](https://sketchfab.com/3d-models/none-52bb6a5e030c4fde8c3e0ee977447f4f) | @ShreyanshChaurasia_12 | 50.0k | yes, 2.4 MB | origin unverified | Tata lorry with a stake body. One texture. |

### N. Chennai city bus (MTC type)
Replaces: bus_city. Usable after a repaint. I saw none in true Chennai city colours.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| N1 **top** | [Indian blue bus](https://sketchfab.com/3d-models/none-ae98e2fb5c9648359e71c1cc23345d6e) | HXOBLADE | 242.4k | yes, 2.3 MB | origin unverified | Kerala-style bus listing separate wheels and doors. Needs Chennai colours. The licence is set to CC BY, but the description tells users to check it and limits redistribution. |
| N2 | [tnstc old  bus](https://sketchfab.com/3d-models/none-3cad9be97ed74e19b3ffd2926fde3cee) | Meshmill | 583 | yes, 0.8 MB | origin unverified | Cream and maroon Tamil Nadu shape at 583 faces. The preview shows no wheels. |
| N3 | [2008 Ashok Leyland Viking Bus](https://sketchfab.com/3d-models/none-4daaa992332f43419f85783a120cea44) | Kevin studio Ltd | 74.7k | yes, 0.8 MB | origin unverified | White Ashok Leyland Viking (Sri Lankan). Materials only. |

### O. TNSTC and SETC buses
Replaces: bus_intercity, bus_mofussil. I suggest keeping our buses. The two exact matches have doubtful origins.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| O1 | [Tamilnadu TNSTC Bus 2009-2014](https://sketchfab.com/3d-models/none-e6841dcaa4dd4cf8ba62170539179c7a) | Car Simulator 2-Preview | 4.3k | yes, 4.0 MB | origin doubtful | TNSTC green. No description, and the uploader's name reads like a game's. |
| O2 | [Tamilnadu SETC Bus 2017-2026](https://sketchfab.com/3d-models/none-2d6367ce1a894af3bf7359df94ef9f96) | Car Simulator 2-Preview | 4.1k | yes, 2.8 MB | origin doubtful | SETC white. Same uploader and the same doubt. |
| O3 | [Balaji Bus 3d model](https://sketchfab.com/3d-models/none-57e04a7aac6b4a62983bdf87dfa99608) | Meshmill | 877 | yes, 0.5 MB | origin unverified | Private mofussil bus with painted sides, 877 faces. Tagged as a bus-game mod. |

### P. Ambulance
Replaces: ambulance. Weak. I found no good Indian ambulance, so any pick needs Indian paint.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| P1 **top** | [Japanese Ambulance Van](https://sketchfab.com/3d-models/none-8785bdc40ea64f19907bcefe86aabb11) | Pavel Gorbachev | 5.3k | yes, 0.1 MB | no warning found | High-roof van its artist based on the Toyota Himedic. Flat materials. |
| P2 | [MARUTI SUZUKI EECO](https://sketchfab.com/3d-models/none-c213330eb27d472e81fe7afdaf25bebf) | rmihir560 | 3.5k | yes, 2.4 MB | origin unverified | Maruti Eeco, a familiar Indian shape. Needs a roof beacon and paint. |
| P3 | [Ambulance 1](https://sketchfab.com/3d-models/none-1b51ba24cf4a4cd5b945b3a6143d9939) | Han66st | 2.1k | yes, 0.2 MB | no warning found | Simple van at 2k faces. |

### Q. Police jeep
Replaces: new. Usable after a repaint. I would add plain police colours and a light bar, with no insignia.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| Q1 **top** | [Bolero](https://sketchfab.com/3d-models/none-9f1e594c45e24012b50992bbfeeecda0) | Waseem Kadri | 34.9k | yes, 26.7 MB | origin unverified | Bolero, a familiar police shape. Textured. |
| Q2 | [Indian Police Jeep](https://sketchfab.com/3d-models/none-60ece47d1a6b48fab121b26706a9bae2) | koltesoham | 103.2k | yes, 1.8 MB | no warning found | Made as an Indian police jeep. Blocky. |
| Q3 | [Mahindra Scorpio](https://sketchfab.com/3d-models/none-027c4f62a76e402c8540e3e7670b583e) | r34maxpro | 76.2k | yes, 2.6 MB | origin unverified | Mahindra Scorpio. The preview shows rough textures. |

### R. Water tanker
Replaces: new. Gap. I found no Indian water tanker. I suggest the M1 lorry cab and chassis with a tank I model.

| ID | Model | Artist | Faces | Download | Origin | Notes |
|---|---|---|---|---|---|---|
| R1 | [Magirus D serie water tanker](https://sketchfab.com/3d-models/none-b4959e523eec4b3584de3d0354a36012) | Randonavt | 119.3k | yes, 14.3 MB | no warning found | German Magirus with a water tank. Right idea, wrong cab. |
| R2 | [Kraz 250 water tanker](https://sketchfab.com/3d-models/none-069732fbdcc649a4b203eccc3aef3310) | Randonavt | 120.0k | yes, 19.7 MB | no warning found | Ukrainian KrAZ 250. Heavy six-wheeler, wrong cab. |
| R3 | [Indian Oil Tanker Truck](https://sketchfab.com/3d-models/none-2984eb6da4f0471091875207b1cf4a81) | Car Simulator 2-Preview | 1.6k | yes, 1.7 MB | origin doubtful | Indian oil tanker with a company livery. Same doubtful uploader as O1. |

## Rejected on licence or origin
- **Alto 800, WagonR, Swift Dzire and Ciaz by BHP3D.** Their descriptions say they were exported from GTA San Andreas mods, so the CC BY label may not be the uploader's to give. They also forbid use as input to generative AI programs (NoAI).
- **Maruti Eeco by BHP3D.** Described as exported from the maker's online showroom, with the same NoAI term.
- **Vespa Piaggio Bravo moped by Fredrik Johansen.** Tagged NoAI. An AI agent would do this build, so I left it out.
- **Bus Simulator India packs by Villanueva-Jonatan-326.** The names suggest vehicles taken from a game.
- **Tata Ace 2011 by BML Palms Authority.** Nearly the same face count as L2, with the same material count and file size, and uploaded 16 months later. It looks like a copy.

## Recommendation
Pick from A to R on the review page. Then build only those in headless Blender, photograph each in Godot beside
its Sketchfab preview, check wheel positions and ground clearance against the current physics, and publish a
second review page. Nothing replaces the game's vehicles before approval.

## Open questions
1. Which IDs to build?
2. Are real-make body shapes acceptable once badges and lettering are removed?
3. For the gaps (share auto, TVS XL, water tanker): keep or build our own by script, or skip them?
4. K1 (remake of a leaked paid model, by its artist's own account) and K2 (extra terms from the artist):
   use either?
