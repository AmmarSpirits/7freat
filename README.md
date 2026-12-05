# HAFRIYAT (حفريات)

A 3D municipal-engineering simulator with a horror streak. You are a civil engineer for Al-Rimal Municipality, a fictional modern Saudi city. Citizens report holes, burst pipes and live cables. You drive the maintenance truck out, investigate, and repair each one step by step. Some excavations hide something that lives under the city.

## Running it

Open `index.html` in a desktop browser with WebGL (Chrome, Edge or Firefox). You don't need a build step or a server. Three.js r128 and the fonts load from public CDNs, so the first load needs an internet connection. Your progress is saved in the browser's localStorage.

The game is in Arabic by default, with a right-to-left layout. To switch to English, use the language buttons on the title screen or Esc → Settings. The choice is remembered.

## Godot 4 edition (`godot/`)

The game has also been rebuilt as a native Godot 4 project set in modern-day Al Rimal. It runs as a desktop app, with no browser needed. The web version above is unchanged.

- **Play:** run `godot/build/windows/HAFRIYAT.exe`, or use the `HAFRIYAT` shortcut on the Desktop. It is a single self-contained file (about 140 MB). Your career saves to `%APPDATA%\Godot\app_userdata\HAFRIYAT حفريات\career.json`.
- **Edit:** open `godot/project.godot` in Godot 4.7 (Project Manager → Import). Main scene: `scenes/main.tscn`.
- **Re-export:** `Godot_v4.7.2-stable_win64_console.exe --headless --path godot --export-release "Windows Desktop" build/windows/HAFRIYAT.exe`
- **Automated play-test:** `HAFRIYAT.exe --fixed-fps 60 -- --autotest [--quick] [--shots=C:\some\folder]`.
  - Drives the real game through simulated input: the HQ opening (office computer, corridors, lift, stairs, entrance doors, walk to the truck, gate), walking, running, jumping, collisions, ladders, the truck, every tool, all six work orders end to end (including the monster encounters), day and night, Arabic/RTL and every panel.
  - `--hqonly` runs just the headquarters sequence.
  - Prints `[PASS]`/`[FAIL]` lines and exits with the number of failures.
  - `-- --autotest --perf` measures the frame rate while driving.
  - `-- --autotest --envshots --shots=DIR` takes a free-camera screenshot tour of the HQ rooms, the plaza and the city's planted areas; `--charshots` takes in-game character pose shots.

### What's in it
- **Municipality headquarters (الأمانة):** every shift starts at your desk inside a two-storey government building next to the depot. All of it can be walked through.
  - Lobby: reception desk and receptionist, waiting lounge, information screens, direction signs.
  - Ground floor: customer-service office with the manager's glass office, security office, restrooms.
  - First floor: engineer's office (your computer, Al Rimal map, plans, equipment), meeting room, staff lounge, planning department, director's office.
  - Automatic sliding entrance doors and swing doors, a glass lift, and a grand staircase. All have collision.
  - About 20 staff and visitors who work at desks, talk, walk the corridors and stairs, and answer when you press E.
  - Outside: a car park with the maintenance truck in bay 07 and municipal pickups, palms, flags, a monument sign, bollards, and a guarded vehicle gate whose barrier lifts for you.
  - Opening sequence: use the office computer, read and accept the first report, walk out to the truck, and drive out of the gate.
- **Characters:** the engineer and 11 NPC variants (workers, security, office staff in thobe and shemagh, a woman in abaya and hijab, and city residents).
  - Smooth sculpted meshes with eyes, hands, footwear, clothing folds and accessories, built by `tools/sculpt_characters.py`.
  - Weight-skinned to the same 18-bone rig, with LODs, so every existing animation and tool works on all of them.
- **Engineer:** a skinned Skeleton3D character (18 bones, weighted joints) driven by an AnimationTree.
  - Locomotion blend space: idle, walk, run, with turn and airborne layers.
  - 13 work actions: dig, pickaxe swing, jackhammer, measure, place, compactor, rake, wrench, hands, weld, climb, talk, drive.
  - One-shots: enter/exit vehicle, interact, hurt, land.
  - Flashlight aim and head look use a SkeletonModifier3D.
- **Maintenance truck:** Al Rimal Municipality livery with Arabic text, arcade handling (weight transfer, handbrake slides), headlights, beacon, engine audio, and cargo visible in the bed. You enter and exit at the driver door; the tailgate opens storage.
- **Al Rimal district:**
  - Ring roads with gantries; King Fahd Rd, Olaya St, Al-Takhassusi St and more.
  - Najdi villas, glass towers, a sky-bridge landmark tower, a mosque, shops with Arabic signage, a park and a construction site.
  - Traffic with working traffic lights, and the Tuwaiq escarpment on the horizon.
- **Gameplay:** the same mission engine as the web game, with all six work-order types, dispatch reports, the timing meter, grading, money, XP, upgrades, the depot shop and save/load.
- **Creatures:** state-machine AI (dormant → emerge → patrol → detect → chase → attack → retreat → hide) that fears the flashlight and flares. You can also fight them in melee.
- **Day/night:** a custom sky shader with sun, moon and stars, plus fog, glowing windows, street lamps and "dread" darkening during the horror jobs.
- **Interface:**
  - Arabic interface with a mirrored right-to-left layout, using IBM Plex Sans Arabic; English is selectable.
  - Objective tracker, heading-up minimap with GPS route, city map with waypoints, tool belt, prompts and toasts.

### Godot project layout
```
godot/
  project.godot, export_presets.cfg
  scenes/main.tscn
  scripts/core/         game.gd (state, save, input), main.gd (loop, interactions), i18n.gd, util.gd
  scripts/player/       player.gd, human_rig.gd (skeleton, skin, clips, AnimationTree), camera_rig.gd
  scripts/vehicle/      truck.gd
  scripts/tools/        items.gd (catalog), tool_models.gd
  scripts/excavation/   site.gd (pits, ladder, water, lamp), site_props.gd, fx.gd, markers.gd
  scripts/missions/     missions.gd (engine, dispatch, grading), mission_types.gd (the 6 jobs)
  scripts/monsters/     creatures.gd (models, AI, flares)
  scripts/environment/  world.gd (city + collision), hq.gd (headquarters), furniture.gd, door.gd, elevator.gd,
                        traffic.gd, sky_cycle.gd, mesh_batch.gd
  scripts/npc/          office_npc.gd (staff routines and dialogue)
  assets/characters/    baked character meshes (*.res); src/ holds the sculpt output (not exported)
  scripts/ui/           hud.gd, panels.gd, map_view.gd, ui_kit.gd
  scripts/audio/        sfx.gd (pooled 3D audio, loops, ambience)
  scripts/dev/          autotest.gd
  assets/               fonts, audio (synthesised), textures (procedural), icons, shaders
  tools/                generators for audio/textures, the web-data extractor,
                        sculpt_characters.py + bake_characters.gd (character pipeline)
```

## Controls

| Key | Action |
|---|---|
| WASD | Walk / drive |
| Shift | Run (uses stamina) |
| Mouse | Look (click the game to capture the mouse; or hold right mouse) |
| Left mouse (hold) | Use the equipped tool on a marked target; swing at creatures |
| E | Interact: truck door, tailgate storage, ladder, depot, office computer, talk to people, lift, hand tasks (hold) |
| 1–6 / Q | Switch tool / holster |
| F | Flashlight on/off |
| G | Throw a road flare |
| H | First-aid kit (on foot) / horn (driving) |
| L / B | Headlights / beacon (driving) |
| Space | Jump / handbrake |
| Tab | Dispatch tablet: reports, active work order, submit, career |
| M | City map: click reports, or click a road to set a GPS waypoint |
| Esc | Pause, help and volume |

## Gameplay loop

1. A citizen report arrives on the dispatch tablet. Each report has a number, location, priority, time and site information.
2. Accept the report. A GPS route appears on the minimap, a direction arrow at the top of the screen, and a beam of light over the site.
3. Drive Unit 07 there. Don't drive into open excavations: the tow costs SAR 250 and counts against you.
4. At the tailgate, press E to move tools onto your belt and carry materials. The "Load kit" button does this for you.
5. Follow the work order step by step. Each step needs the right tool or material at a marked spot. Many steps also need you to climb into the pit by ladder.
6. Submit from the tablet. You're graded on quality, time, materials, safety and damage, and earn money, XP and reputation.
7. Restock, buy tools and upgrade at the Maintenance Depot (green **D** on the map).

## Mission types (unlock with level)

| Lv | Mission | What makes it different |
|---|---|---|
| 1 | Road Collapse | Measure → inspect the cavity → dig debris → break the slab → seal the void → backfill (bags calculated from your measurement) → compact → asphalt → verify |
| 1 | Strange Noises | A normal-looking job that opens onto a tunnel. The **Hafar** wakes up. Drive it back with light or flares, then seal the tunnel before it returns |
| 2 | Broken Water Pipe | Isolate the valve → break asphalt → pump the flood → dig mud → unbolt → fit the new section → torque mini-game → pressure test (a weak coupling leaks and adds steps) → reinstate. Pipe crawlers may appear |
| 2 | Exposed Cable | A barrier perimeter is required. Touching the live cable shocks you. Isolate at the cabinet with insulated gloves, splice, sand bed, re-energize |
| 3 | Unstable Excavation | Walls shed soil on you until timber shoring goes in. Weld walers, pour the footing with the timing mini-game |
| 4 | Missing Night Watchman | Boss: the **Matriarch** and crawlers across two tunnels. Repel her and seal each tunnel in turn |

About half the work is ordinary roadwork, which makes the underground jobs hit harder.

## Code layout

All files are plain scripts sharing one `G` namespace, loaded in order by `index.html`.

| File | Responsibility |
|---|---|
| `js/core.js` | Utilities, input, career save/load, XP curve |
| `js/i18n.js` | Language layer: `G.t()` Arabic/English table, place-name translation, RTL switching, controls list |
| `js/audio.js` | Fully procedural WebAudio: engine, tools, ambience, radio, creature sounds, 3D panning |
| `js/world.js` | City generation (roads with real holes for pits, villas, towers, mosque, depot, lamps, signs), collisions, day/night sky, traffic AI |
| `js/items.js` | **Data:** tools, materials, upgrades, tool models |
| `js/player.js` | Engineer model, third-person controller, procedural animations, health, flashlight |
| `js/vehicle.js` | Truck model and livery, driving physics, collisions, lights, cargo that mirrors stock |
| `js/sites.js` | Excavation pits (walls, floor that rises as you backfill, ladder, water), props, particles, markers |
| `js/creatures.js` | Creature models and state-machine AI (dormant → emerge → idle/patrol → detect → chase → attack → retreat → hide), flares |
| `js/missions.js` | **Data + engine:** mission types, dispatch, step/target interaction, timing mini-game, hazards, evaluation |
| `js/ui.js` | HUD, minimap, navigation, tablet, map, storage, depot, results |
| `js/main.js` | Renderer, camera, main loop, contextual interactions, knockouts and towing |

### Extending

- **New mission:** add an entry to `TYPES` in `js/missions.js`. It needs `setup(m)` to build the site and props, and `steps(m)` to return steps. Each step holds `targets` (`{x, z, pit, tool, mat, n, time, timing, label, onProgress, onDone}`) and an optional `check()`. Set `level` and `kind` (`road` or `lot`) to control when and where it appears.
- **New tool or material:** add it to `TOOLS` / `MATS` in `js/items.js`, with a model case in `I.model`.
- **New creature:** add a model function and a type branch in `js/creatures.js`. The AI state machine works for any type.
- **New site slot:** add a `mkRoadSite` / `mkLot` call in `World.build`. The roads and ground cut the hole automatically.
