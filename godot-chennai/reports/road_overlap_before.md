# Buildings standing on roads: audit

Run 2026-11-28 on `world/` (1,781,054 buildings, 148,367 carriageways). Share = part of a building's footprint on a carriageway (road centre line buffered by half its width). Measurement only; nothing was changed. Made by `tools/geo/scripts/road_overlap_audit.py`.

## By source

| Source | Buildings | under 2 % | 2-10 % | 10-30 % | 30-60 % | over 60 % | 10 % or more |
|---|---|---|---|---|---|---|---|
| osm | 391,283 | 28,093 | 53,683 | 44,445 | 5,528 | 577 | **50,550** |
| overture | 762,654 | 23,459 | 41,392 | 58,127 | 19,282 | 398 | **77,807** |
| google | 602,434 | 22,667 | 45,598 | 81,714 | 52,954 | 2,039 | **136,707** |
| microsoft | 24,683 | 794 | 1,491 | 3,758 | 5,452 | 375 | **9,585** |

## Is the road's width guessed?

For buildings with 10 % or more on a road: the road covering most of it had its width tagged in OSM, or guessed from its class (a guessed width that is too wide puts the road under correct buildings).

| Source | Width tagged | Width guessed |
|---|---|---|
| osm | 478 | 50,072 |
| added | 1,434 | 222,665 |

## The worst 60

| # | Source | On road | Area m² | Road | Width | x, z | lat, lng |
|---|---|---|---|---|---|---|---|
| 1 | osm | 100 % | 200 | Alandur Road | guessed | 72, 8426 | 13.00922, 80.21077 |
| 2 | google | 100 % | 228 | Veppampattu Overbridge | guessed | -23085, -4262 | 13.12333, 79.99696 |
| 3 | osm | 100 % | 42 | Tambaram Eastern Bypass Road | guessed | -8602, 21590 | 12.89083, 80.13068 |
| 4 | osm | 100 % | 21 | Anna Salai (Mount Road) | guessed | 3389, 5893 | 13.03200, 80.24139 |
| 5 | osm | 100 % | 80 | living_street | guessed | 8255, -1565 | 13.09907, 80.28632 |
| 6 | osm | 100 % | 41 | Kodambakkam – Sriperumbudur Road | guessed | -8659, 8113 | 13.01204, 80.13015 |
| 7 | osm | 100 % | 1176 | Outer Ring Road | tagged | 3212, -18803 | 13.25410, 80.23976 |
| 8 | osm | 100 % | 1200 | Outer Ring Road | tagged | -14086, 17218 | 12.93016, 80.08004 |
| 9 | osm | 100 % | 77 | residential | guessed | -16, -4259 | 13.12330, 80.20995 |
| 10 | osm | 100 % | 548 | Kalaingar Karunanidhi Salai | guessed | 2333, 20487 | 12.90076, 80.23164 |
| 11 | osm | 100 % | 1065 | Outer Ring Road | tagged | -17004, -6128 | 13.14011, 80.05310 |
| 12 | osm | 100 % | 78 | Anna Main Road | guessed | -1587, 5320 | 13.03715, 80.19545 |
| 13 | osm | 100 % | 39 | Suryanarayana Street | guessed | 9087, -4197 | 13.12274, 80.29400 |
| 14 | osm | 100 % | 72 | Ebrahim Sahib Street | guessed | 8563, -2034 | 13.10329, 80.28916 |
| 15 | osm | 100 % | 36 | residential | guessed | 8934, -6736 | 13.14557, 80.29259 |
| 16 | osm | 100 % | 45 | Kodambakkam – Sriperumbudur Road | guessed | -16269, 11409 | 12.98240, 80.05989 |
| 17 | osm | 100 % | 107 | Jeeva Street | guessed | -6083, -2228 | 13.10504, 80.15394 |
| 18 | osm | 100 % | 45 | Kodambakkam – Sriperumbudur Road | guessed | -7152, 7153 | 13.02068, 80.14407 |
| 19 | osm | 100 % | 70 | residential | guessed | -3174, -2138 | 13.10422, 80.18080 |
| 20 | osm | 100 % | 44 | Anna Salai (Mount Road) | guessed | 2600, 6408 | 13.02737, 80.23411 |
| 21 | osm | 100 % | 102 | residential | guessed | 3406, 2117 | 13.06596, 80.24155 |
| 22 | osm | 100 % | 123 | Anna Salai (Mount Road) | guessed | 6674, 1834 | 13.06851, 80.27172 |
| 23 | google | 100 % | 1407 | Perungalathur Maempalam | tagged | -12513, 19821 | 12.90674, 80.09457 |
| 24 | google | 100 % | 95 | residential | guessed | -15457, -4117 | 13.12203, 80.06739 |
| 25 | osm | 100 % | 29 | residential | guessed | -2331, -5908 | 13.13813, 80.18858 |
| 26 | microsoft | 100 % | 200 | Chennai - Ennore Road | guessed | 10148, -9014 | 13.16607, 80.30379 |
| 27 | google | 100 % | 342 | Perungalathur Maempalam | tagged | -12453, 19849 | 12.90650, 80.09512 |
| 28 | osm | 100 % | 240 | service | tagged | 301, 12505 | 12.97254, 80.21288 |
| 29 | osm | 100 % | 28 | Saiva Muthiah Mudali Street | guessed | 8441, -1987 | 13.10287, 80.28803 |
| 30 | osm | 100 % | 30 | Madhangakuppam Road | guessed | -2564, -5439 | 13.13391, 80.18642 |
| 31 | osm | 100 % | 2846 | Chennai - Ennore Road | guessed | 10306, -9649 | 13.17177, 80.30526 |
| 32 | osm | 100 % | 103 | Jeeva Street | guessed | -6099, -2245 | 13.10519, 80.15379 |
| 33 | osm | 100 % | 43 | residential | guessed | -6008, -2233 | 13.10508, 80.15463 |
| 34 | osm | 100 % | 24 | residential | guessed | -4244, -5975 | 13.13873, 80.17092 |
| 35 | osm | 100 % | 70 | Thiruvalluvar Road | guessed | 5374, 10964 | 12.98640, 80.25972 |
| 36 | osm | 100 % | 20 | residential | guessed | 12923, -15775 | 13.22687, 80.32942 |
| 37 | osm | 100 % | 34 | Kavingar Bharathidasan Road | guessed | 4389, 5521 | 13.03535, 80.25063 |
| 38 | osm | 100 % | 71 | Manapakkam Main Road | guessed | -7002, 8239 | 13.01091, 80.14545 |
| 39 | osm | 100 % | 40 | Anna Salai (Mount Road) | guessed | 3265, 5951 | 13.03149, 80.24025 |
| 40 | osm | 100 % | 104 | Kodambakkam – Sriperumbudur Road | guessed | -8507, 8049 | 13.01261, 80.13156 |
| 41 | osm | 100 % | 28 | residential | guessed | -794, -1623 | 13.09959, 80.20277 |
| 42 | microsoft | 100 % | 499 | trunk_link | guessed | -4866, -15746 | 13.22661, 80.16517 |
| 43 | osm | 100 % | 65 | Esplanade | guessed | 8126, -234 | 13.08710, 80.28512 |
| 44 | osm | 100 % | 28 | Major Mukund Varadharajan Salai | tagged | -3382, 18462 | 12.91897, 80.17888 |
| 45 | google | 100 % | 62 | Street Number 2 | guessed | 7023, -3179 | 13.11359, 80.27494 |
| 46 | osm | 100 % | 53 | residential | guessed | -715, 17041 | 12.93175, 80.20350 |
| 47 | microsoft | 100 % | 81 | residential | guessed | 823, 7108 | 13.02108, 80.21769 |
| 48 | osm | 100 % | 27 | Rasappa Chetty Street | guessed | 7584, -107 | 13.08596, 80.28012 |
| 49 | osm | 100 % | 20 | residential | guessed | -721, -1796 | 13.10115, 80.20344 |
| 50 | osm | 100 % | 30 | tertiary | guessed | -5218, 12235 | 12.97497, 80.16192 |
| 51 | osm | 100 % | 1137 | Outer Ring Road | tagged | -14699, 2153 | 13.06564, 80.07438 |
| 52 | osm | 100 % | 25 | Mount - Medavakkam Road | guessed | -2953, 15812 | 12.94280, 80.18284 |
| 53 | osm | 100 % | 21 | residential | guessed | -808, -1624 | 13.09960, 80.20264 |
| 54 | osm | 100 % | 25 | Kodambakkam – Sriperumbudur Road | guessed | -7825, 7647 | 13.01623, 80.13785 |
| 55 | google | 100 % | 148 | residential | guessed | -6077, -5583 | 13.13521, 80.15399 |
| 56 | osm | 100 % | 107 | tertiary | guessed | 1717, 3313 | 13.05521, 80.22595 |
| 57 | osm | 100 % | 74 | Thiruvalluvar Saalai | guessed | -3092, 1060 | 13.07547, 80.18155 |
| 58 | osm | 99 % | 56 | trunk | guessed | 5850, -3243 | 13.11417, 80.26411 |
| 59 | osm | 99 % | 86 | residential | guessed | -128, 1040 | 13.07565, 80.20892 |
| 60 | osm | 99 % | 58 | residential | guessed | -6546, 3466 | 13.05383, 80.14966 |
