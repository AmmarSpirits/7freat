# HAFRIYAT – Development Log

Persistent log for the hourly development loop. Read this first at the start of every iteration.
Godot project: `godot/` (Godot 4.7.2). Branch: `godot-port-hq`. Remote: `origin`.

## How to test
- Full regression: `Godot_v4.7.2-stable_linux.x86_64 --headless --path godot --fixed-fps 60 -- --autotest` (must report 0 failed).
- GPU screenshots (Windows binary): `-- --autotest --envshots --shots=DIR` (HQ + grounds), add `--brands` for the Aramco/restaurant tour (day + night). `--perf` measures uncapped fps and GPU time per graphics preset; `--perf --perfdiag` adds a per-feature GPU cost breakdown (MSAA, SSAO, glow, shadows, LOD) and a primitive count per world node.
- Characters: `scenes/dev/rig_test.tscn -- --out=DIR --only=a,b` (pose close-ups); sculpt with `tools/sculpt_characters.py`, bake with `tools/bake_characters.gd`.
- Export: `taskkill.exe /IM HAFRIYAT.exe /F`, then `--headless --export-release "Windows Desktop" build/windows/HAFRIYAT.exe`; run the autotest on the exe too.
- Kill stray Godot processes by name (`ps -eo pid,comm | awk '$2 ~ /^Godot/'`), never with `pkill -f` (it matches the shell's own command line).

## Completed
- Godot port, municipality HQ opening, characters (commit 94fe3fa).
- Character clothing fixes (skin patches on thobes, headcloth holes, cloth/robe weight transfer, vest), HQ ground floor (plinth), interior decor, planting beds and landscaping (c3f8dfd).
- **Iteration 1 – Aramco station** (block (0,1), corner of Al-Takhassusi St and King Abdullah Rd, opposite the HQ gate):
  - `scripts/environment/brands.gd` → `Brands.aramco()`: canopy with "aramco / أرامكو" fascia and the blue/green stripe, floodlit at night (two spot lights + glowing panels); two pump islands with 4 dispensers (91 / 95 / diesel holsters, displays, hoses), payment terminals, bollards, extinguishers, bins; price pylon (91 2.18, 95 2.33, diesel 1.66 SAR/L); mini market with glazing, fridges, parking bays and wheel stops; prayer room and restroom annex; air & water post; gas-cylinder cage; dropped-kerb driveways (in from north and east, out to east) with painted arrows.
  - Signage is text in the brand colours: no reproduced logo artwork.
  - Rest of the block: a kerbed lawn with palms and two villas.
  - Autotest: exactly one station; the truck drives in over the kerb onto the forecourt and back out to the road (154 checks).
- **Iteration 2 – Restaurants** (one each, `Brands.placed` registry, text signage in brand colours, no logo artwork):
  - New "dining" block (1,1) south-west of the HQ: four drive-in pads, each facing its own road, with a dropped-kerb driveway placed clear of street lamps, parking bays (one accessible) and wheel stops, a paved apron and a brand pylon sign.
    - Al Baik (البيك, north, King Abdullah Rd): white pavilion with red bands, separate families/individuals entrances, queue rails.
    - Herfy (هرفي, east): red mansard roof over white walls, drive-thru lane with menu board.
    - Kudu (كودو, south): orange box with vertical fins, dark base, terrace with parasols, drive-thru.
    - Maestro Pizza (مايسترو بيتزا, west): black facade, red neon line, striped awning, delivery scooters.
  - Shawayat Al Khaleej (شواية الخليج): grill unit in the shop strip at block (3,1). Charcoal fascia, rotisserie display case with chickens over glowing coals, blade sign. No Shawarmer anywhere.
  - Autotest: exactly one of each brand, no Shawarmer, walking into Al Baik's glass front is blocked (161 checks).
- **Iteration 3 – Performance (measured) + graphics quality setting**:
  - Baseline at 1600×900, uncapped (vsync off): driving by day ~300 fps, at night ~315 fps, HQ lobby ~224 fps. Every view is GPU-bound: the lobby takes 4.1 ms on the GPU and 0.6 ms on the CPU.
  - Breakdown: the HQ itself accounts for 1.67M of the lobby's 2M primitives (one merged interior mesh ~334k incl. depth/shadow passes). The 23 characters (63–95k tris each, 8 LODs) add ~0.3 ms. 4x MSAA is the single biggest cost: 0.7 ms lobby, 0.6 ms street. SSAO ~0.2 ms. Soft-shadow quality, splits and LOD threshold are within noise (±0.3 ms).
  - New setting in the pause menu: graphics quality High / Medium / Low (Arabic + English), saved in settings.cfg. High is unchanged. Medium uses 2x MSAA, medium soft shadows and LOD threshold 1.5. Low uses no MSAA (FXAA only), no SSAO, 2 shadow splits over 120 m, LOD threshold 2.5 and 3D at 77 % with FSR (HUD stays sharp).
  - GPU time per preset (High → Medium → Low): lobby 4.13 → 3.51 → 2.04 ms (221 → 256 → 368 fps); street 1.93 → 1.52 → 0.85 ms.
  - Bug fix: the volume and mouse-sensitivity sliders in the pause menu were invisible (the track had no height and there was no grabber). They now have a track, a green fill and a round grabber.
  - Autotest: presets apply and persist (164 checks).

## Next priorities
1. Animation polish: measure foot sliding (planted-foot drift per stride vs. speed), turn-in-place, vehicle suspension.
2. HQ geometry: the merged interior mesh is heavy; check segment counts of round props (planters, chairs, columns).
3. Restaurant interiors (counter, menu boards, seating) visible through the glass; NPC customers queueing at Al Baik.

## Known issues
- In one of four full runs the truck drive checks failed once, probably random traffic on the test road (not reproduced since).
- Shaded areas take a strong blue tint from sky ambient (city-wide lighting choice).

## Latest commit
- a9f8111 (iteration 3, graphics quality + perf)
