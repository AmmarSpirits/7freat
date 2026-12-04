# HAFRIYAT (حفريات)

A 3D municipal-engineering simulator with a horror streak. You are a civil engineer for Al-Rimal Municipality, a fictional modern Saudi city. Citizens report holes, burst pipes and live cables. You drive the maintenance truck out, investigate, and repair each one step by step. Some excavations hide something that lives under the city.

## Running it

Open `index.html` in a desktop browser with WebGL (Chrome, Edge or Firefox). You don't need a build step or a server. Three.js r128 and the fonts load from public CDNs, so the first load needs an internet connection. Your progress is saved in the browser's localStorage.

## Controls

| Key | Action |
|---|---|
| WASD | Walk / drive |
| Shift | Run (uses stamina) |
| Mouse | Look (click the game to capture the mouse; or hold right mouse) |
| Left mouse (hold) | Use the equipped tool on a marked target; swing at creatures |
| E | Interact: truck door, tailgate storage, ladder, depot, hand tasks (hold) |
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
