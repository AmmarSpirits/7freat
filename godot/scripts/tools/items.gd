extends Node
## Tools, materials, shop & upgrades catalog (data-driven: add entries to extend).
## anim = which engineer animation plays while using it; noise = how loud it is to things underground.

const TOOLS := {
	"shovel":     {"name": "Shovel", "desc": "Remove dirt, mud and debris. Spread gravel. Also a decent whack.", "price": 0, "level": 1, "anim": "dig", "noise": 0.35, "sound": "shovel", "melee": 1.0},
	"pickaxe":    {"name": "Pickaxe", "desc": "Break hard ground, old concrete and cracked asphalt (slowly).", "price": 0, "level": 1, "anim": "swing", "noise": 0.5, "sound": "pick", "melee": 1.6},
	"flashlight": {"name": "Flashlight", "desc": "Light up dark excavations. Things that live down there hate it.", "price": 0, "level": 1, "anim": "aim", "noise": 0.0, "sound": "click"},
	"tape":       {"name": "Measuring Tape", "desc": "Measure excavation dimensions, probe soil, verify levels.", "price": 0, "level": 1, "anim": "measure", "noise": 0.02, "sound": "tape"},
	"cones":      {"name": "Cones & Barriers", "desc": "Place a safety perimeter before work begins.", "price": 0, "level": 1, "anim": "place", "noise": 0.02, "sound": "cone"},
	"compactor":  {"name": "Plate Compactor", "desc": "Compact backfill layers so the road does not sink again.", "price": 0, "level": 1, "anim": "push", "noise": 0.8, "sound": "", "loop": "compactor"},
	"rake":       {"name": "Asphalt Rake", "desc": "Spread and level hot asphalt for the final surface.", "price": 0, "level": 1, "anim": "rake", "noise": 0.2, "sound": "rake"},
	"jackhammer": {"name": "Jackhammer", "desc": "Breaks asphalt and concrete fast. Very loud. Things will hear it.", "price": 900, "level": 1, "anim": "jack", "noise": 1.0, "sound": "", "loop": "jack"},
	"wrench":     {"name": "Pipe Wrench", "desc": "Operate valves and tighten pipe couplings. Watch the torque.", "price": 350, "level": 2, "anim": "twist", "noise": 0.15, "sound": "ratchet", "melee": 1.2},
	"pump":       {"name": "Water Pump", "desc": "Drain flooded excavations.", "price": 700, "level": 2, "anim": "place", "noise": 0.6, "sound": "", "loop": "pump"},
	"gloves":     {"name": "Insulated Gloves", "desc": "Class 0 dielectric gloves. Required for any work near live cables.", "price": 450, "level": 2, "anim": "hands", "noise": 0.02, "sound": "click"},
	"welder":     {"name": "Welding Kit", "desc": "Weld steel bracing and shoring frames.", "price": 1300, "level": 3, "anim": "weld", "noise": 0.4, "sound": "", "loop": "weld"},
}

const MATS := {
	"gravel":   {"name": "Gravel Bag", "price": 35, "color": Color("#9a968e"), "desc": "Base course backfill."},
	"asphalt":  {"name": "Asphalt Mix", "price": 60, "color": Color("#2b2c30"), "desc": "Hot-mix for road surfacing."},
	"concrete": {"name": "Concrete Bag", "price": 45, "color": Color("#c9c6bf"), "desc": "Pour to seal, reinforce and set footings."},
	"pipe":     {"name": "Pipe Section", "price": 120, "color": Color("#2a6fb5"), "desc": "DN150 PVC replacement section with couplings."},
	"cable":    {"name": "Cable Repair Kit", "price": 140, "color": Color("#e05a1a"), "desc": "Resin splice kit + protective sleeve."},
	"timber":   {"name": "Timber Supports", "price": 70, "color": Color("#a87a4a"), "desc": "Temporary shoring struts."},
	"flare":    {"name": "Road Flare", "price": 50, "color": Color("#ff3b2f"), "desc": "Throw with G. Burns bright red for 25s. Very unpopular underground."},
	"medkit":   {"name": "First-Aid Kit", "price": 80, "color": Color("#e8e8e8"), "desc": "Press H to restore 50 health."},
}

const UPGRADES := {
	"engine":  {"name": "Engine Tune", "max": 3, "cost": [600, 1200, 2000], "desc": "+12% acceleration and top speed per level."},
	"storage": {"name": "Truck Storage Racks", "max": 2, "cost": [700, 1500], "desc": "Truck material capacity 30 → 45 → 60."},
	"belt":    {"name": "Tool Belt", "max": 2, "cost": [500, 1100], "desc": "Carry 4 → 5 → 6 tools at once."},
	"pack":    {"name": "Load Carrier Vest", "max": 2, "cost": [400, 900], "desc": "Carry 6 → 9 → 12 material units on foot."},
	"lights":  {"name": "LED Light Bar", "max": 1, "cost": [550], "desc": "Brighter headlights and a roof work-floodlight."},
	"bumper":  {"name": "Reinforced Bumper", "max": 1, "cost": [800], "desc": "Collisions no longer count as vehicle damage under 40 km/h."},
}

var _icons := {}

func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var p := "res://assets/icons/%s.svg" % id
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]

func tool_name(id: String) -> String:
	if id == "ak47":
		return I18n.t("AK-47 rifle")
	return I18n.t(TOOLS[id].name) if TOOLS.has(id) else id

func mat_name(id: String) -> String:
	return I18n.t(MATS[id].name) if MATS.has(id) else id

func truck_cap() -> int:
	return 30 + 15 * int(Game.S.upg.storage)

func belt_cap() -> int:
	return 4 + int(Game.S.upg.belt)

func pack_cap() -> int:
	return 6 + 3 * int(Game.S.upg.pack)

func count(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n
