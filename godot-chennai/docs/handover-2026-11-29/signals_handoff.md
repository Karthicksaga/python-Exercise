# signals track handoff (G-770..G-779)
Status (resumed): search + download done; processing next.
- Search done (Sketchfab API, CC BY only turned up; no CC0 hits). Cache: D:/chennai-asset-cache/SIG1..SIG5 (untrusted, glTF).
  - SIG1 kunkun "Traffic Signal" 477c3368 CC BY 28.7k tris: mast arm + 3 heads, lenses separate objects (rusty look).
  - SIG2 Pieter Ferreira "Traffic Light" 19a17659 CC BY 2136 tris: kerb pole, 2k textures, lenses baked in emissive map (noai tag: author's no-AI-training request).
  - SIG3 Ronata "Traffic light" 8a9e4ed8 CC BY 3.4k tris: pole + base + 3-aspect head + ped head, lens quads separate; pole is 10 m, rescale ~0.55.
  - SIG4 Alt "Traffic Lights [Street Assets Vol. 02]" ab3efdd2 CC BY: Korean arm light 2.6k + ped light 1.3k, 2k textures. (shortlist only)
  - SIG5 Signalrenders "300mm Sinowatcher Traffic Signal Housings" 13b67a64 CC BY 8.5k: real Asian 300mm heads (3-aspect = 3 stacked housings), no pole -> compose with procedural pole/arm (noai tag).
- Facing convention in signal_heads.gd: head faces local -Z after Basis(UP, atan2(dir.x,dir.y)); +X local = left of travel. Plan: GLB faces +Z, game applies facing.
- Design: GLB nodes Body, BodyFar, LensR/LensA/LensG; switch SignalHeads.model_id := "" (off).
- Scripts in D:/tmp-build/scr/ (search.py, detail.py, dl.py, inspect.py, wb.py).
- GLBs built (tools/blender/signals/build_signals.py -> assets/real/signals/): sig1_mast_kunkun (body 3278 tris), sig2_kerb_ferreira (1622), sig5_kerb_sinowatcher (1813, Sinowatcher head + procedural pole). SIG3/SIG4 shortlist only. Next: SignalHeads model switch, tests, renders, review page.
- Brief change (coordinator): ship recommended model by default, old heads stay as fallback via switch; page = 'what we chose', no questions. Tests (tests/scene/test_signal_heads.gd) pass 5/68 with switch default off; to flip default + move GLBs to assets/vehicles/signals/ after renders. Shot tool: tests/tools/signals_shot.gd.
- Decision: shipping kerb_sinowatcher default (assets/vehicles/signals/); alternates in assets/real/signals; lens aspect via UV.x (COLOR was zero); tests 5/71 pass. Re-rendering shots; then review page + docs + full run_tests.
- DONE except full run_tests (slot-game held 35+ min by another agent's video capture; my earlier full run got 137 ok, 2 unrelated FAIL: test_asset_licences::test_no_asset_cites_mixamo, test_clearway::test_a_siding_where_a_train_stands_is_cleared; ended without Results line). Filtered signal_heads 5 tests/71 assertions ok. sync --check fails on people.json / OFL.txt (not mine). Nothing committed. Files: src/vehicles/traffic/signal_heads.gd, tests/scene/test_signal_heads.gd, tests/tools/signals_{shot,stage,lens_probe}.gd, tools/blender/signals/build_signals.py, assets/vehicles/signals/, assets/real/signals/. Fragment: review.html, licences.md, decision.md, readme_row.md; suggestions/2026-11-29-godot-traffic-signals-prototype.md.
