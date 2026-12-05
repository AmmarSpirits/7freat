# HAFRIYAT – Development Log

Persistent log for the hourly development loop. Read this first at the start of every iteration.
Godot project: `godot/` (Godot 4.7.2). Branch: `godot-port-hq`. Remote: `origin`.

## How to test
- Full regression: `Godot_v4.7.2-stable_linux.x86_64 --headless --path godot --fixed-fps 60 -- --autotest` (must report 0 failed).
- GPU screenshots (Windows binary): `-- --autotest --envshots --shots=DIR` (HQ + grounds), add `--brands` for the Aramco/restaurant tour (day + night). `--perf` measures uncapped fps and GPU time per graphics preset; `--perf --perfdiag` adds a per-feature GPU cost breakdown (MSAA, SSAO, glow, shadows, LOD) and a primitive count per world node.
- Gait: `-- --autotest --gait` prints planted-foot slide per speed (`--nolock` to compare without foot locking, `--gaitcal` re-measures clip strides for `HumanRig.GAIT`); `--gaitshots --shots=DIR` takes a GPU filmstrip of stroll / walk / run (side view) and turning on the spot. Screenshots are saved at the window's real size (2560×1369 on this machine); crop by proportion.
- Geometry budget: `-- --autotest --hqonly --meshprof` prints the triangles each MeshBatch receives, attributed to the calling script line (top 25 per batch).
- `--truckshots --shots=DIR`: GPU filmstrip of the suspension (side view of a hard stop, front view of a left turn).
- `--streetshots --shots=DIR`: GPU street-level views of the landscaping (residential, shops, dining) by day and night.
- `--streetshots --dtonly --shots=DIR`: GPU aerial, top-down and lane views of the Herfy and Kudu drive-thrus (day and night). `--dttrace` logs each drive-thru car's state during the restaurant test.
- `--streetshots --vergeonly --shots=DIR`: GPU views of the ring-road verge (north, east, NE corner, approach-road gap).
- `--looks --shots=DIR`: the fixed visual comparison set (5 city views × morning / noon / golden hour / night, plus lobby, open office and engineer's office). Use it before and after every visual change.
- `--truckmodel --shots=DIR`: GPU turntable of the player's truck (front/rear 3/4, side, front, rear, wheel, cab, top; night with lights).
- `--noqueue` starts without the Al Baik customers (perf A/B).
- Always close a running HAFRIYAT.exe before measuring performance (it shares the GPU and roughly halves the numbers).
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
- **Iteration 4 – Foot sliding fixed (measured)**:
  - Cause: gait clips played at a fixed rate whatever the ground speed (walk 1.0 s cycle at 3.3 m/s, run 0.66 s at 6.4 m/s; NPCs scaled the whole tree by speed / 1.4) and walk/run cycles of different lengths blended out of phase.
  - Gait rework (`human_rig.gd`): stroll (NPC pace, 1.3 m/s, the old walk keys), a new longer-stride walk (3.3 m/s) and run, all one phase-locked cycle (BlendSpace1D sync). A TimeScale node sets the playback rate to ground speed ÷ measured stride (`HumanRig.GAIT`, calibrated by `--gaitcal`). Office NPCs now pass their real speed.
  - Foot locking (`HumanRig.FootLock`, a SkeletonModifier3D): a foot in stance is pinned horizontally where it landed; analytic two-bone IK re-solves thigh and shin (animated knee direction and foot rotation kept), then releases smoothly at lift-off. Off when idle, in actions, airborne or after a teleport.
  - Planted-foot slide, before (4f23d68) → after: 1.2 m/s 0.61 → 0.06, walk 3.3 m/s 1.53 → 0.07, 4.8 m/s 2.77 → 0.11, run 6.4 m/s 1.81 → 0.23 m/s. Step rate: walk 3.3 steps/s, run 4.3, stroll 1.7.
  - GPU filmstrips confirm planted boots hold the same pixel column over consecutive frames, with natural heel roll and no knee artefacts. Perf A/B: lock on/off identical within noise (lobby 220 vs 221 fps).
  - Autotest: slide limits at four speeds (168 checks).
- **Iteration 5 – Turning on the spot and starting/stopping step instead of swivelling**:
  - `HumanRig.FootLock` idle mode (below 0.3 m/s): each foot stays planted with its position *and heading*. When the body has turned more than 0.45 rad or moved more than 13 cm away from it, it takes a 0.26 s arcing step (7 cm lift) to where the animation wants it; one foot at a time, the worse-placed foot first. A lock more than 0.6 m off re-plants without a step (vehicles, scripted placement). Applies to the player and every NPC (NPCs never passed turning to the animation, so their feet swivelled before).
  - The turn clip no longer moves the legs (upper-body sway only), so it can't fight the steps.
  - Measured (before → after): turning at 1.5 rad/s, grounded-foot twist 1.50 → 0.08 rad/s, slide 0.17 → 0.01 m/s. At 4 rad/s, twist 4.02 → 0.22 rad/s, slide 0.45 → 0.02 m/s (7 real steps over 1.3 turns). Stopping from a walk, slide 0.14 → 0.05 m/s.
  - GPU turn filmstrip: hips rotate over planted feet, then a foot lifts and re-plants under the new heading. The full GPU autotest screenshots (tools, missions, HQ crowds) show normal grounded poses.
  - Autotest: turn and stop checks (171 checks).
- **Iteration 6 – HQ geometry budget (measured)**:
  - New triangle profiler (`MeshBatch.profile`, `--meshprof`). The HQ interior batch took 152k triangles, 116k of them from furniture rounded boxes (`Furniture.rbox`, a 16×8 sphere per box, even for 1 cm desk-edge radii), spread over chairs (≈55k), desks, monitors, sofas and plants.
  - `rbox` tessellation now scales with the edge radius (8 segments up to 2 cm, 12 up to 5 cm, 16 above); faces stay flat, only edge rounding changes. Plant leaves use 8 segments instead of 10.
  - Result: HQ interior 152k → 98k triangles (−35%); lobby primitives incl. depth/shadow passes 2.00M → 1.70M (−14%). GPU time unchanged on this machine (4.14 → 4.13 ms; this GPU isn't vertex-bound), and start-up time unchanged within noise. Before/after GPU screenshots of the open office, an engineer's desk and the lounge are visually identical.
  - Exterior (40k) left as is: car bodies use large radii that need the segments.
- **Iteration 7 – Restaurant interiors, Al Baik queue, animation LOD**:
  - Al Baik, Herfy, Kudu and Maestro now have a real dining room behind the glass (`Brands._body` + `_interior`). Back section kept solid (kitchen); a 3.6–4 m room with side walls, a solid band above the glazing, floor, wall panels, a ceiling with light strips, an order counter with tills and a steel kitchen pass, three glowing menu boards in brand colours (Arabic + English headings, faux menu lines, a picture block), and tables with chairs. Each brand has its own palette (Al Baik white/red, Herfy cream/red/yellow, Kudu wood/orange, Maestro charcoal/red).
  - Clear shop glass (`Brands.shop_glass()`). The city's `M.glass` is opaque tower glass that lights up at night, which hid the rooms. Glass doors with handles replace the opaque door panels.
  - One shadowless night light per dining room (registered in `Brands.lights`).
  - Al Baik customers (`Brands.CustomerQueue`, 6 people) on a continuous loop with no teleporting: they wait between the queue rails (moved next to the door), go in to the counter, come out and walk round the forecourt to rejoin the line. Paused beyond 90 m.
  - Animation LOD (`HumanRig`): beyond 20 m from the camera a character animates every 2nd frame, beyond 45 m every 4th (time accumulated). Foot locking is off whenever the rate is reduced. Gait tests switch the LOD off (`HumanRig.anim_lod`).
  - Perf (uncapped, game closed): the queue first cost driving 300 → 257 fps; with animation LOD, driving is 305 fps by day and 312–319 at night, the lobby 222, so the feature is net-free.
  - GPU screenshots through the glass, day and night, for all four. Autotest: queue present and moving (173 checks).
  - Flaky truck checks fixed: traffic spawns at random places each run, and a car on the test road bumped the truck (the trace showed v 12.4 → −2.9 m/s at z −144, failing 2 of 3 exe runs). The drive tests now move nearby traffic to the far side of the city first (`clear_traffic`); 4/4 exe runs pass.
- **Iteration 8 – Truck suspension**:
  - Before, the body's pitch and roll were damped toward fixed offsets: a 0.7° squat under any throttle, a 1.1° dive under any braking and about 1° of roll. There was no spring, no overshoot and no heave.
  - `Truck._suspension`: spring-damper per axis, visual only (handling unchanged). Pitch at 1.5 Hz, roll 1.3 Hz, heave 1.8 Hz, ζ 0.45. The terrain sets the rest attitude, *measured* longitudinal acceleration pitches the body (squat / nose-dive, clamped to −2° / +2.6° targets), lateral acceleration rolls it outwards (±2.3° target), and the root's vertical acceleration (kerbs, ramps) kicks the heave spring (±8 cm). `place()` resets the springs.
  - Measured peaks (autotest): squat −0.028 rad (1.6°), roll in a full-lock left turn at 50 km/h 0.048 rad (2.75°), nose dive in a hard stop from 50 km/h 0.055 rad (3.2°), kerb bounce 1.5 cm. Fully settled 1.5 s after stopping.
  - The braking check was measuring a bump: the full-lock turn scrubbed off almost all the speed first (braking began at 1.1 m/s). The dive is now measured on a dedicated straight stop.
  - GPU filmstrip: side view shows the nose dipping and recovering; front view shows the body leaning outwards over the wheels. Autotest: 5 suspension checks (178 checks).
- **Iteration 9 – Street trees**:
  - `World._street_trees`: tree grates (cast-iron square with a frame, flush with the paving) along every raised block's sidewalk. Trees alternate with the street lamps, 7 m and 14 m either side of each one. Commercial, shop, dining and fuel blocks get date palms; residential blocks get a new round-crowned shade tree (`shade_tree`, neem/conocarpus look). Each tree has a collision cylinder.
  - Keep-outs (`World.tree_keepout`): every excavation site plus 2 m, every site's valve and cabinet, and every `Brands.driveway` (Aramco and the restaurant entrances) plus a car's width either side. HQ, depot, construction and the open lots get no street trees.
  - 386 trees. Autotest check: "Streets are lined with trees" (> 250). 179 checks in all.
  - Perf (GPU exe, 1600×900, uncapped), before → after: driving by day 294 → 301 fps (primitives 448k → 1.02M including shadow passes), night 311 → 320 fps, lobby 222 → 220 fps, High-preset street GPU 1.85 → 1.90 ms. No measurable frame-rate cost.
- **Iteration 10 – Running foot slip**:
  - Cause: in walking mode the stance lock's weight eased in at rate 30, which gave only 39 % weight on the first frame and 78 % on the third. A running stance lasts about 0.12 s (7 frames at 60 fps), so the first half of every stance still slid.
  - Fix (`FootLock`): at touchdown the lock target is the foot's own current position, so the weight now jumps straight to 1 (seamless). Release still eases out.
  - Measured planted-foot slide, before → after: 1.2 m/s 0.06 → 0.04; 3.3 m/s 0.07 → 0.01; 4.8 m/s 0.11 → 0.01; 6.4 m/s 0.23 → 0.06 m/s. The per-frame trace shows the foot exactly still (0.00 m/s) for the whole stance and a smooth release.
  - The remaining 1–1.6 m/s "peak" is the touchdown frame: the foot is still landing, like a heel strike. It isn't a slide.
  - Autotest limit tightened from 0.20 / 0.35 to 0.12 m/s at every speed. The GPU run filmstrip shows no pop at lift-off.
- **Iteration 11 – Drive-thru cars at Herfy and Kudu**:
  - `Brands.DriveThru`: cars arrive on the near lane of the road, turn in at the driveway, cross the lot through a marked entry column on the far side, go round the back of the building, stop at the menu board (4 s) and the window (5 s), then leave through a marked exit column and the driveway, turning right onto the road. The path is a smoothed polyline. Cars keep a 6 m gap and brake to stop exactly at each stop (v² = 2ad). Each keeps 3 waiting cars, at most 6 in total. Cars only spawn and despawn out of the camera's view. Cars on the road legs are obstacles for city traffic. Paused beyond 160 m. `--noqueue` disables it.
  - Layout: Herfy's and Kudu's solid back (kitchen) section is 2.5 m shorter (z0 −22.5 → −20; the dining room is unchanged) so a one-way lane fits behind. The menu board now stands at the back corner where the lane turns in, and the window moved forward on the side wall so the stops are about 6.6–7.6 m apart. Lot bays on the entry and exit columns lose their wheel stops and get direction arrows.
  - Bugs fixed while building it:
    - A car that starts at the window jumped back to the menu stop. Each car's first stop now depends on where it starts.
    - The queue drained because cars that had already left still counted towards the limit. Only waiting cars count now.
  - Autotest (182 checks): lanes exist with cars; cars stop at the menu board and window and are served (3 served in 20 s); no car sample ever inside a building footprint.
  - Perf (GPU exe): driving 290 fps by day and 304 at night (301 / 320 last iteration, within about 5 % run-to-run noise); lobby 221.
- **Iteration 12 – Ring-road verge planting**:
  - The ring road's centre is only a 0.5 m concrete barrier, so the planting went on the outer side. `World._ring_verge` adds a kerbed 5 m desert-gravel strip just off the asphalt on all four ring roads: date palms every 17.5 m alternating with clumps of sage and olive shrubs, palm clusters at the four outer corners, and a gap where the northern approach road leaves the city. 91 palms with collision.
  - Perf lesson: first built into the city-wide "Medians" batch, the verge became one 1.4 km mesh per material that is never culled and goes into every shadow cascade. Driving primitives went 1.02M → 1.46M, lobby 1.78M → 2.21M. It's now 70 m chunks (`Verge_x_z` batches) that cull individually: 1.06M driving, 1.82M lobby. **Rule: never put city-spanning geometry in a single MeshBatch.**
  - Perf (GPU exe, same session, before → after): driving by day 219 → 209 fps, night 229 → 236, lobby 215 → 217, High-preset lobby GPU 4.10 → 4.09 ms. Within noise. The whole machine measured slower this session than earlier today (219 vs 290 fps for the same commit), so only compare numbers taken in the same session.
  - The gravel was tuned twice on GPU shots: red (#a5674a / #7a4330) washed out to pink in the desert haze, so it's now a neutral grey-brown (#5f5140).
  - Autotest: "Ring roads have a planted outer verge" (> 60 palms). 183 checks.
- **Visual upgrade, stage 1 – lighting and grade** (user brief: "AAA-level visual quality without sacrificing performance"):
  - Problems from the baseline `--looks` set:
    - Noon sky nearly white (horizon #e9e2cf).
    - Ambient ×1.6 against a 1.45 sun, so shaded and lit surfaces were almost equal (flat, pastel look).
    - Distant buildings dissolved into white haze.
    - Interiors flat and over-bright.
  - Changes:
    - Daytime sky keys: bluer zenith and a less white horizon. Sun energy 1.45 → 2.15 at noon (morning and afternoon 1.7). Ambient multiplier 1.6 → 1.05.
    - Fog density 0.0018 → 0.0012, with aerial perspective 0.25 → 0.6 so distance takes on sky colour instead of white.
    - SSAO tuned (intensity 2, power 1.5). Contrast 1.07, saturation 1.1.
    - SSIL (screen-space bounce light) on the High preset only.
    - Tonemap white 6 → 10 to keep sunlit pale stone from clipping.
    - HQ: lobby floor albedo from paper-white #efe9de to limestone #dcd4c5; interior lights at 78 %; probe ambient 0.55 → 0.38.
  - Measured, A/B in the same session against the previous commit:
    - Lobby GPU time on High: 4.18 → 4.55 ms (SSIL ≈ 0.4 ms). Medium and Low unchanged.
    - Contact-hardening sun shadows (`light_angular_distance` 0.6) were tried and rejected: about 1 ms GPU on *every* preset for a subtle effect.
    - Driving fps unchanged within noise.
    - Lobby clipped pixels 1.9 % → 7 % (only real sun patches). An intermediate version without the white-point fix clipped 26 %.
  - Noted for later stages:
    - The palms (flat blade fronds) read as low-poly.
    - The receptionist's face shows a wide red mouth.
- **Visual upgrade, stage 2 – palms and street trees**:
  - Problem: palms had 10 flat box "blade" fronds on a stack of cylinders, and shade trees were five green balls. Together they were the most low-poly-looking things in the city (about 600 palms and 200 trees).
  - `Palm` (scripts/environment/palm.gd):
    - Fronds: one shared 32-triangle frond mesh (arching, V-folded strip), with a procedural alpha-cut leaflet texture (alpha-to-coverage under MSAA, double-sided, leaflet-shaped shadows). Two tiers: 9 drooping and 6 rising.
    - Crown: 3 dry hanging fronds, a boot of old frond bases, date clusters on half the palms.
    - Trunk: one tapered trunk with a procedural leaf-scar bark texture.
  - `ShadeTree` (scripts/environment/shade_tree.gd): a tapered trunk forking into three limbs. The crown is one of three shared meshes of 26 crossed leaf-cluster cards (procedural texture of about 150 leaves), with normals pointing out from the crown centre so it shades as a volume.
  - Perf, A/B against stage 1 (two runs each):
    - Driving 270 → 263 fps. Street GPU on High 2.25 → 2.34 ms. Lobby unchanged.
    - Triangles while driving went *down* 1.07M → 0.98M (the old fronds were boxes). Draw calls +120 (two new materials per city chunk).
- **Vehicle overhaul, part 1 – the player's municipal truck** (user brief: professional vehicle overhaul):
  - Problem: the truck was about 40 plain boxes (square wheel openings, a coin-shaped wheel, flat lights), each its own draw call.
  - `TruckModel` (scripts/vehicle/truck_model.gd):
    - Bodywork: cab and hood, and both bed sides, are extruded side profiles with chamfered edges and curved wheel-arch cut-outs (`TruckModel.extrude` / `arch`). Separate tinted-glass greenhouse with painted roof and A/B/C pillars.
    - Body details: door seams, handles, body-colour mirrors, black arch flares, lower cladding, side steps, mud flaps, wipers, antenna.
    - Front: grille with chrome bars and a green emblem, plastic bumper, skid plate, headlight housings with chrome reflectors, DRL strips, fog lights.
    - Rear: tailgate with handle, red/yellow reflective chevrons, steel step bumper with tow ball.
    - Bed and equipment: bedliner, rails and stake pockets; an aluminium cross-bed toolbox; headache rack; roof LED light bar on feet.
    - Interior: dash, steering wheel, console, front seats with headrests, rear bench.
    - Wheels: rounded tyres (tread cylinder plus torus shoulders), dark barrel, 6-spoke alloy, chrome hub, lug nuts, brake drum.
    - Batching: everything static is merged per material by MeshBatch (body, lights and light bar), and each wheel is one batch.
  - Livery: green band and yellow retro-reflective stripe; "أمانة منطقة الرياض / RIYADH REGION MUNICIPALITY" on the doors (Reem Kufi); "صيانة الطرق والحفريات / ROAD MAINTENANCE · 940" on the bed; unit number on the rail.
  - Plates: front and rear Saudi-format plates (٧٠٠٧ ط س ر over 7007 R S T). Glyphs are rendered at 68 px and scaled down so they stay sharp.
  - Lights:
    - Tail cluster: red tail/brake over amber indicator over white reverse; third brake light; front indicators and side repeaters.
    - New behaviour: reverse lights while reversing; indicators blink on the steering side below 30 km/h, with a soft click; hazards while parked at a work site.
  - Fixed during GPU inspection:
    - The A-pillars were rotated the wrong way and stuck out over the hood.
    - The rim dish matched the spokes, so they disappeared.
    - The glass was so transparent the cab looked open.
    - The plate rows overlapped and were blurry.
  - Perf (A/B, two runs each): driving 264 → 259 fps (noise), draw calls −35, triangles +70k including shadow passes. Handling, collision and cargo positions unchanged (all 183 checks pass).

## Next priorities
1. Vehicle overhaul part 2: traffic and parked cars (sedan, SUV, pickup, van, taxi, delivery) built with the same extrusion approach; Saudi plates; brake lights; wheel spin.
2. Traffic behaviour: smooth acceleration and braking, stopping at red lights, gentle turns.
3. Seated driver visible in the cab; door animation on enter and exit.

## Known issues
- Shaded areas take a strong blue tint from sky ambient (city-wide lighting choice).

## Latest commit
- ea04f15 (iteration 12, ring-road verge)
