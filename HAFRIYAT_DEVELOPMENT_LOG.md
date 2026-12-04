# HAFRIYAT – Development Log

Persistent log for the hourly development loop. Read this first at the start of every iteration.
Godot project: `godot/` (Godot 4.7.2). Branch: `godot-port-hq`. Remote: `origin`.

## How to test
- Full regression: `Godot_v4.7.2-stable_linux.x86_64 --headless --path godot --fixed-fps 60 -- --autotest` (must report 0 failed).
- GPU screenshots (Windows binary): `-- --autotest --envshots --shots=DIR` (HQ + grounds), add `--brands` for the Aramco/restaurant tour (day + night), `--perf` for frame rate.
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

## Next priorities
1. Restaurants, one each, distinct storefronts, text signage in brand colours:
   - Al Baik
   - Herfy
   - Kudu
   - Maestro Pizza
   - Shawayat Al Khaleej (شواية الخليج), NOT Shawarmer

   Candidate sites:
   - shop strips at blocks (3,1) (70,-70) and (1,3) (-70,70): replace generic units with custom storefronts;
   - free-standing drive-thru pads on residential blocks next to main roads.
2. Performance: the HQ lobby draws ~2M primitives (characters); consider tighter LOD distances.
3. Animation polish (foot sliding, turn-in-place), vehicle suspension.

## Known issues
- In one of four full runs the truck drive checks failed once, probably random traffic on the test road (not reproduced since).
- Shaded areas take a strong blue tint from sky ambient (city-wide lighting choice).

## Latest commit
- (see git log; updated at the end of each iteration)
