extends Node
## Global game state: the career save (money, XP, tools, stock...), input map, clock, and references
## to the live systems so they can talk to each other (Game.player, Game.truck, Game.world, ...).

signal state_changed

const SAVE_PATH := "user://career.json"
const SAVE_VERSION := 1

var S: Dictionary = {}
var started := false
var time := 0.0           # seconds since launch (animation clock)
var real_time := 0.0      # seconds of active play (mission timers)
var ui_open := false
var autotest := false

# live systems (assigned by main.gd)
var main: Node = null
var world: Node3D = null
var player: CharacterBody3D = null
var truck: CharacterBody3D = null
var cam: Node3D = null
var missions: Node = null
var creatures: Node = null
var hud: CanvasLayer = null
var fx: Node3D = null
var markers: Node3D = null
var sky: Node = null
var weapon: Node3D = null   # Weapon (AK-47)
var boss: Node3D = null     # SpeedBumpBoss while the arena mission runs
var combat_hud: Control = null
var cinematic = null       # the Cinematic playing (input and HUD are suspended), else null

func _ready() -> void:
	S = default_state()
	_setup_input()
	autotest = "--autotest" in OS.get_cmdline_user_args()
	MeshBatch.profile = "--meshprof" in OS.get_cmdline_user_args()

func default_state() -> Dictionary:
	return {
		"v": SAVE_VERSION,
		"money": 2000, "xp": 0, "level": 1, "rep": 0,
		"owned": {"shovel": 1, "pickaxe": 1, "flashlight": 1, "tape": 1, "cones": 1, "compactor": 1, "rake": 1},
		"belt": ["shovel", "tape", "cones", "flashlight"],
		"upg": {"engine": 0, "storage": 0, "belt": 0, "pack": 0, "lights": 0, "bumper": 0},
		"stock": {"gravel": 8, "asphalt": 3, "concrete": 3, "pipe": 0, "cable": 0, "timber": 0, "flare": 2, "medkit": 2},
		"carry": {"gravel": 0, "asphalt": 0, "concrete": 0, "pipe": 0, "cable": 0, "timber": 0, "flare": 0, "medkit": 0},
		"seq": 0, "done": 0,
		"clock": 7 * 60 + 30,
		"intro": 0,
		"history": [],
		"ak": {"owned": 1, "mag": 30, "mode": "auto"},
		"story": {"done": [], "seen": []},
	}

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save() -> void:
	if autotest:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(S, "\t"))

func load_save() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	return apply_save(JSON.parse_string(f.get_as_text()))

## a parsed save (JSON) → the live state, filling in anything an older save lacks and normalising types
func apply_save(d) -> bool:
	if not (d is Dictionary) or int(d.get("v", 0)) != SAVE_VERSION:
		return false
	var def := default_state()
	for k in def:
		if not d.has(k):
			d[k] = def[k]
	for k in ["upg", "stock", "carry", "ak"]:
		for j in def[k]:
			if not d[k].has(j):
				d[k][j] = def[k][j]
	# JSON numbers come back as floats: normalise the integer fields
	for k in ["money", "xp", "level", "rep", "seq", "done"]:
		d[k] = int(d[k])
	for k in ["upg", "stock", "carry", "owned"]:
		for j in d[k]:
			d[k][j] = int(d[k][j])
	for j in ["owned", "mag"]:
		d.ak[j] = int(d.ak[j])
	d.ak.erase("reserve")     # older saves: the rifle's reserve is unlimited now
	for j in ["done", "seen"]:
		if not (d.story.get(j) is Array):
			d.story[j] = []
	S = d
	return true

func erase_save() -> void:
	# the autotest starts new careers in memory only: it never touches the player's save (it doesn't save either)
	if has_save() and not autotest:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	S = default_state()

func xp_for(lvl: int) -> int:
	return 300 * (lvl - 1) * lvl / 2

func add_xp(n: int) -> bool:
	S.xp += n
	var up := false
	while S.xp >= xp_for(S.level + 1):
		S.level += 1
		up = true
	return up

func changed() -> void:
	state_changed.emit()

## ammo counts change many times a second while firing: the HUD polls them instead of a full refresh
func changed_ammo() -> void:
	pass

func _process(dt: float) -> void:
	time += dt

# ------------------------------------------------------------------ input
func _key(action: String, keys: Array, mouse_buttons: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in mouse_buttons:
		var m := InputEventMouseButton.new()
		m.button_index = b
		InputMap.action_add_event(action, m)

func _setup_input() -> void:
	# physical keycodes: WASD stays in place on Arabic keyboard layouts too
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("run", [KEY_SHIFT])
	_key("jump", [KEY_SPACE])
	_key("interact", [KEY_E])
	_key("use_tool", [], [MOUSE_BUTTON_LEFT])
	_key("look_hold", [], [MOUSE_BUTTON_RIGHT])
	_key("aim", [], [MOUSE_BUTTON_RIGHT])
	_key("reload", [KEY_R])
	_key("fire_mode", [KEY_V])
	_key("weapon", [KEY_7])
	for i in 6:
		_key("tool_%d" % (i + 1), [KEY_1 + i])
	_key("holster", [KEY_Q])
	_key("flashlight", [KEY_F])
	_key("flare", [KEY_G])
	_key("medkit", [KEY_H])
	_key("tablet", [KEY_TAB])
	_key("map", [KEY_M])
	_key("pause", [KEY_ESCAPE, KEY_P])
	_key("lights", [KEY_L])
	_key("beacon", [KEY_B])
	_key("zoom_in", [], [MOUSE_BUTTON_WHEEL_UP])
	_key("zoom_out", [], [MOUSE_BUTTON_WHEEL_DOWN])
