# Buildings standing on roads: audit

Run 2026-11-28 on `world/` (1,779,054 buildings, 148,367 carriageways). Share = part of a building's footprint on a carriageway (road centre line buffered by half its width). Measurement only; nothing was changed. Made by `tools/geo/scripts/road_overlap_audit.py`.

## By source

| Source | Buildings | under 2 % | 2-10 % | 10-30 % | 30-60 % | over 60 % | 10 % or more |
|---|---|---|---|---|---|---|---|
| osm | 391,283 | 26,137 | 24,027 | 6,258 | 601 | 106 | **6,965** |
| overture | 761,518 | 47,770 | 34,808 | 110 | 17 | 1 | **128** |
| google | 601,697 | 83,653 | 40,138 | 270 | 17 | 0 | **287** |
| microsoft | 24,556 | 6,775 | 1,725 | 31 | 3 | 0 | **34** |

## Is the road's width guessed?

For buildings with 10 % or more on a road: the road covering most of it had its width tagged in OSM, or guessed from its class (a guessed width that is too wide puts the road under correct buildings).

| Source | Width tagged | Width guessed |
|---|---|---|
| osm | 485 | 6,480 |
| added | 0 | 449 |

## The worst 60

| # | Source | On road | Area m² | Road | Width | x, z | lat, lng |
|---|---|---|---|---|---|---|---|
| 1 | osm | 100 % | 45 | Kodambakkam – Sriperumbudur Road | guessed | -16269, 11409 | 12.98240, 80.05989 |
| 2 | osm | 100 % | 1065 | Outer Ring Road | tagged | -17004, -6128 | 13.14011, 80.05310 |
| 3 | osm | 100 % | 34 | Kavingar Bharathidasan Road | guessed | 4389, 5521 | 13.03535, 80.25063 |
| 4 | osm | 100 % | 1137 | Outer Ring Road | tagged | -14699, 2153 | 13.06564, 80.07438 |
| 5 | osm | 100 % | 42 | Tambaram Eastern Bypass Road | guessed | -8602, 21590 | 12.89083, 80.13068 |
| 6 | osm | 100 % | 45 | Kodambakkam – Sriperumbudur Road | guessed | -7152, 7153 | 13.02068, 80.14407 |
| 7 | osm | 100 % | 21 | Anna Salai (Mount Road) | guessed | 3389, 5893 | 13.03200, 80.24139 |
| 8 | osm | 100 % | 40 | Anna Salai (Mount Road) | guessed | 3265, 5951 | 13.03149, 80.24025 |
| 9 | osm | 100 % | 65 | Esplanade | guessed | 8126, -234 | 13.08710, 80.28512 |
| 10 | osm | 100 % | 1200 | Outer Ring Road | tagged | -14086, 17218 | 12.93016, 80.08004 |
| 11 | osm | 100 % | 70 | Thiruvalluvar Road | guessed | 5374, 10964 | 12.98640, 80.25972 |
| 12 | osm | 100 % | 240 | service | tagged | 301, 12505 | 12.97254, 80.21288 |
| 13 | osm | 100 % | 44 | Anna Salai (Mount Road) | guessed | 2600, 6408 | 13.02737, 80.23411 |
| 14 | osm | 100 % | 28 | Major Mukund Varadharajan Salai | tagged | -3382, 18462 | 12.91897, 80.17888 |
| 15 | osm | 100 % | 1176 | Outer Ring Road | tagged | 3212, -18803 | 13.25410, 80.23976 |
| 16 | osm | 100 % | 78 | Anna Main Road | guessed | -1587, 5320 | 13.03715, 80.19545 |
| 17 | osm | 100 % | 25 | Mount - Medavakkam Road | guessed | -2953, 15812 | 12.94280, 80.18284 |
| 18 | osm | 100 % | 107 | tertiary | guessed | 1717, 3313 | 13.05521, 80.22595 |
| 19 | osm | 99 % | 72 | 6th Main Road | tagged | 391, 12600 | 12.97169, 80.21371 |
| 20 | osm | 99 % | 189 | 6th Main Road | tagged | 323, 12591 | 12.97176, 80.21308 |
| 21 | osm | 98 % | 58 | residential | guessed | -6546, 3466 | 13.05383, 80.14966 |
| 22 | osm | 96 % | 2532 | Jawaharlal Nehru Road (100 Feet Road) | guessed | -1238, -1258 | 13.09632, 80.19867 |
| 23 | osm | 94 % | 548 | Kalaingar Karunanidhi Salai | guessed | 2333, 20487 | 12.90076, 80.23164 |
| 24 | osm | 93 % | 24 | residential | guessed | -4244, -5975 | 13.13873, 80.17092 |
| 25 | osm | 92 % | 100 | 6th Main Road | tagged | 777, 12674 | 12.97102, 80.21727 |
| 26 | osm | 91 % | 102 | residential | guessed | 3406, 2117 | 13.06596, 80.24155 |
| 27 | osm | 89 % | 196 | 6th Main Road | tagged | 359, 12594 | 12.97174, 80.21341 |
| 28 | osm | 89 % | 325 | service | tagged | 279, 12502 | 12.97257, 80.21267 |
| 29 | osm | 87 % | 116 | Tondiarpet High Road | tagged | 3485, -4943 | 13.12945, 80.24228 |
| 30 | osm | 85 % | 40 | New Avadi Road | guessed | -261, -1827 | 13.10143, 80.20769 |
| 31 | osm | 84 % | 29 | service | guessed | 7755, -369 | 13.08832, 80.28170 |
| 32 | osm | 83 % | 110 | Kadappa Road | tagged | 224, -5087 | 13.13075, 80.21217 |
| 33 | osm | 83 % | 21 | primary_link | guessed | -13465, 4786 | 13.04195, 80.08578 |
| 34 | osm | 78 % | 83 | residential | guessed | -4734, 1092 | 13.07518, 80.16639 |
| 35 | osm | 78 % | 25 | Kodambakkam – Sriperumbudur Road | guessed | -7825, 7647 | 13.01623, 80.13785 |
| 36 | osm | 77 % | 2846 | Chennai - Ennore Road | guessed | 10306, -9649 | 13.17177, 80.30526 |
| 37 | osm | 76 % | 89 | tertiary | guessed | -1525, -10212 | 13.17683, 80.19602 |
| 38 | osm | 76 % | 52 | Pattaravakam ROB | tagged | -4042, -3535 | 13.11679, 80.17278 |
| 39 | osm | 75 % | 164 | Anna Salai (Mount Road) | guessed | 2276, 6553 | 13.02606, 80.23112 |
| 40 | osm | 75 % | 29 | residential | guessed | -2331, -5908 | 13.13813, 80.18858 |
| 41 | osm | 75 % | 53 | residential | guessed | -715, 17041 | 12.93175, 80.20350 |
| 42 | osm | 74 % | 289 | residential | guessed | 1170, 570 | 13.07987, 80.22091 |
| 43 | osm | 74 % | 110 | Perambur High Road | guessed | 4398, -2360 | 13.10623, 80.25070 |
| 44 | osm | 73 % | 68 | Mount - Medavakkam Road | guessed | -2954, 15825 | 12.94268, 80.18282 |
| 45 | osm | 73 % | 140 | 6th Main Road | tagged | 651, 12650 | 12.97124, 80.21611 |
| 46 | osm | 71 % | 184 | 6th Main Road | tagged | 463, 12632 | 12.97140, 80.21437 |
| 47 | osm | 70 % | 126 | Mayor Ramanathan Road (Spur Tank Road) | guessed | 4033, 1548 | 13.07108, 80.24733 |
| 48 | osm | 70 % | 43 | residential | guessed | -6008, -2233 | 13.10508, 80.15463 |
| 49 | osm | 70 % | 140 | Major Mukund Varadharajan Salai | tagged | 1114, 12217 | 12.97513, 80.22038 |
| 50 | osm | 70 % | 24 | residential | guessed | -11046, 24909 | 12.86098, 80.10812 |
| 51 | osm | 70 % | 26 | residential | guessed | 446, 27448 | 12.83816, 80.21422 |
| 52 | osm | 69 % | 70 | Anna Salai (Mount Road) | guessed | 3214, 5970 | 13.03131, 80.23977 |
| 53 | osm | 69 % | 70 | residential | guessed | -3174, -2138 | 13.10422, 80.18080 |
| 54 | osm | 69 % | 97 | Medavakkam - Mambakkam - Sembakkam Road | guessed | -7335, 37330 | 12.74928, 80.14238 |
| 55 | osm | 68 % | 5981 | Vadapalani Flyover | guessed | 209, 3820 | 13.05065, 80.21203 |
| 56 | osm | 68 % | 105 | 10th Street | tagged | -2165, 12472 | 12.97284, 80.19011 |
| 57 | osm | 68 % | 4385 | Grand Southern Trunk Road | tagged | -3625, 10814 | 12.98775, 80.17663 |
| 58 | osm | 68 % | 431 | 6th Main Road | tagged | 301, 12556 | 12.97208, 80.21288 |
| 59 | osm | 67 % | 36 | residential | guessed | 8934, -6736 | 13.14557, 80.29259 |
| 60 | osm | 67 % | 41 | Darkas Road | guessed | -18107, 14549 | 12.95416, 80.04292 |
