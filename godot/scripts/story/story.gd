class_name Story
extends Node
## Story Mode: the connected campaign that runs alongside the open career.
##
## Each story mission is a data entry (MISSIONS) with its cinematic (CINES) and a `begin_<id>` that sets
## up its gameplay. Every mission can be started at any time; `needs` only gives the story order (what
## dispatch points you to next). Progress lives in the save
## (Game.S.story: "done" missions, "seen" cinematics) and is shown on the Story tab of the tablet.
##
##   m1  بداية البلاغ   Cinematic One (night intro)  → a night road-collapse work order (the real mission
##                                                   systems); closing it completes m1
##   m2  بلاغ غير عادي  Cinematic Two (the child emergency, one continuous sequence) → the delivery-van chase
##
## Cinematic Three (the final boss) is reserved: it slots in as another entry, {"id": "m3", "needs": "m2",
## "cine": "final", ...}, a CINES entry and a begin_m3. Nothing else here changes. It is deliberately
## not implemented or stubbed.

const MISSIONS := [
	{"id": "m1", "title": "The First Report", "desc": "Your first night shift for Al Rimal Municipality: a road has caved in and the city is asleep.", "cine": "intro", "needs": ""},
	{"id": "m2", "title": "An Unusual Report", "desc": "An emergency at an excavation: a frightened mother, a toddler, and something in the pipes.", "cine": "emergency", "needs": "m1"},
]
const CINES := {
	"intro": {"title": "Night Shift", "script": "res://scripts/story/cine_intro.gd"},
	"emergency": {"title": "An Unusual Report", "script": "res://scripts/story/cine_emergency.gd"},
}

## Arabic for the story's own text (merged into the language table at start-up)
const AR := {
	"Story": "القصة",
	"Story Mode": "وضع القصة",
	"The First Report": "بداية البلاغ",
	"An Unusual Report": "بلاغ غير عادي",
	"Your first night shift for Al Rimal Municipality: a road has caved in and the city is asleep.": "أول مناوبة ليلية لك في أمانة الرمال: طريق انهار والمدينة نائمة.",
	"An emergency at an excavation: a frightened mother, a toddler, and something in the pipes.": "بلاغ طارئ عند موقع حفريات: أمّ مذعورة، وطفل صغير، وشيء ما في الأنابيب.",
	"Night Shift": "المناوبة الليلية",
	"Mission {n}": "المهمة {n}",
	"Completed": "مكتملة",
	"Available": "متاحة",
	"Coming soon": "قريباً",
	"Start": "ابدأ",
	"Play again": "العب مجدداً",
	"Watch the cinematic": "شاهد المشهد السينمائي",
	"Being built — arrives in the next update.": "قيد الإنشاء — تصل في التحديث القادم.",
	"Starting a story mission abandons your current work order.": "بدء مهمة من القصة يُلغي أمر العمل الحالي.",
	"Finish your current work order to watch.": "أنهِ أمر العمل الحالي لتشاهد.",
	"Enter — skip": "Enter — تخطي",
	"Unit 07, good work tonight on King Fahd Rd. Next one's yours: the road has caved in on King Abdullah Rd. Get there, make it safe, and fix it.": "أحسنت الليلة يا الوحدة 07 في طريق الملك فهد. البلاغ التالي لك: انهار الطريق في طريق الملك عبدالله. توجّه إلى هناك، أمّن الموقع، وأصلحه.",
	"Story · Mission 1 complete": "القصة · اكتملت المهمة 1",
	"Next in the story: Mission 2, An Unusual Report (Tab → Story).": "التالي في القصة: المهمة 2، بلاغ غير عادي (Tab ← القصة).",
	"Story mission": "مهمة القصة",
	"Your story so far": "قصتك حتى الآن",
	"Gameplay arrives in the next update. You can already watch the cinematic.": "اللعب يصل في التحديث القادم. يمكنك مشاهدة المشهد السينمائي الآن.",
	"Emergency report: a child in danger inside an excavation site.": "بلاغ طارئ: طفل في خطر داخل موقع حفريات.",
	"Mother": "الأم",
	"Engineer": "المهندس",
	"My son! That thing took my son!": "ولدي! الشيء هذا أخذ ولدي!",
	"Please… save him!": "تكفى… أنقذه!",
	"Easy… easy…": "بشويش… بشويش…",
	"…Nassrawi now?": "…صرت نصراوي؟",
	"He's safe. Stay here.": "هو بأمان. خلّك هنا.",
	"Hey! Shawayat Al Khaleej! Wait!": "يا شواية الخليج! انتظر!",
	"EMERGENCY": "طارئ",
	"Al Rimal Municipality · Operations": "أمانة منطقة الرمال · غرفة العمليات",
}

var _busy := false

func _ready() -> void:
	for k in AR:
		I18n.AR[k] = AR[k]

# ---------------------------------------------------------------- progress
func state() -> Dictionary:
	if not Game.S.has("story") or not (Game.S.story is Dictionary):
		Game.S.story = {"done": [], "seen": []}
	for k in ["done", "seen"]:
		if not Game.S.story.has(k):
			Game.S.story[k] = []
	return Game.S.story

func mission(id: String) -> Dictionary:
	for m in MISSIONS:
		if m.id == id:
			return m
	return {}

## "done" or "open": every story mission can be started at any time, in any order
func status(id: String) -> String:
	return "done" if id in state().done else "open"

## a mission whose gameplay exists in this build (Mission 2 lands in the next phase)
func playable(id: String) -> bool:
	return has_method("begin_" + id) and CINES.has(mission(id).get("cine", ""))

func seen(cine: String) -> bool:
	return cine in state().seen

func busy() -> bool:
	return _busy or Game.cinematic != null

# ---------------------------------------------------------------- flow
## Start story mission `id`: its cinematic plays the first time (or when asked), then its gameplay.
func start(id: String, with_cine := true) -> void:
	if busy() or not playable(id):
		return
	_busy = true
	var hud = Game.hud
	if hud:
		hud.close()
	var M = Game.missions
	if M.active:
		M.abandon()
	Game.S.intro = 2      # the story replaces the office-computer tutorial hand-off
	var m := mission(id)
	if with_cine:
		await play_cine(m.cine, Callable(self, "begin_" + id))
	else:
		call("begin_" + id, true)
	_busy = false

func play_cine(key: String, finish: Callable) -> void:
	var c := Cinematic.new()
	c.name = "Cinematic_" + key
	add_child(c)
	var script: GDScript = load(CINES[key].script)
	await c.play(func(cc): await script.run(cc), func(skipped: bool):
		if not key in state().seen:
			state().seen.append(key)
		finish.call(skipped))
	Game.save()

## Watch a cinematic again from the tablet. The world is put back the way it was afterwards.
func replay(key: String) -> void:
	if busy() or Game.missions.active:
		return
	_busy = true
	if Game.hud:
		Game.hud.close()
	var snap := _snapshot()
	await play_cine(key, func(_s): _restore(snap))
	_busy = false

func _snapshot() -> Dictionary:
	var P: Player = Game.player
	var T: Truck = Game.truck
	return {"clock": Game.S.clock, "tp": T.global_position, "ty": T.yaw, "pp": P.global_position, "py": P.yaw,
		"in": P.in_vehicle, "tool": P.tool, "lights": T.lights, "beacon": T.beacon, "mag": int(Game.S.ak.mag)}

func _restore(s: Dictionary) -> void:
	clear_props()
	Sfx.loop("cine", "", false)
	Sfx.music("", 0.0)
	for site in Game.world.sites:
		if site.open and site.id == "S3":
			site.close(true)
	var T: Truck = Game.truck
	# the engineer first (out of the cab, where he was), then the truck: his collision must never come
	# back on inside the truck's body, or the truck is pushed up onto him
	if not s.in:
		unseat_player()
		Game.player.place_at(s.pp, s.py)
	Game.world.traffic.clear_around(s.tp)
	T.place(s.tp, s.ty)
	T.auto = null
	T.lights = s.lights
	T.beacon = s.beacon
	if s.in:
		seat_player()
	Game.player.set_tool(s.tool)
	Game.player.cine_action = ""
	Game.S.ak.mag = s.mag
	Game.S.clock = s.clock
	Game.cam.yaw = (T.yaw if s.in else s.py) + PI
	Game.cam.pitch = 0.3

## called by Missions.submit when a story work order is closed
func complete(id: String) -> void:
	var S := state()
	if not id in S.done:
		S.done.append(id)
	var next := ""
	for m in MISSIONS:
		if m.needs == id:
			next = m.id
	if Game.hud:
		Game.hud.toast(I18n.t("Story · Mission 1 complete") if id == "m1" else I18n.t("Story"), "ok", 4)
		if next == "m2":
			Game.hud.radio("Dispatch", "Next in the story: Mission 2, An Unusual Report (Tab → Story).")

# ---------------------------------------------------------------- staging helpers (cinematics)
func seat_player() -> void:
	var P: Player = Game.player
	var T: Truck = Game.truck
	P.set_tool("")
	P.in_vehicle = true
	T.occupied = true
	P.get_node("CollisionShape3D").disabled = true

func unseat_player() -> void:
	var P: Player = Game.player
	var T: Truck = Game.truck
	if P.in_vehicle:
		P.in_vehicle = false
		T.occupied = false
		P.get_node("CollisionShape3D").disabled = false
	P.visible = true

## put the truck on the lane a→b at `start`, driver seated, rolling at `speed`
func drive(a: Vector3, b: Vector3, start: Vector3, speed: float, stop = null) -> void:
	var T: Truck = Game.truck
	var d := (b - a)
	seat_player()
	Game.world.traffic.clear_along(start, stop if stop != null else start + d.normalized() * 120.0)
	T.place(start, atan2(d.x, d.z))
	T.v = speed
	T.auto = {"a": a, "b": b, "speed": speed, "stop": stop}

## the engineer's portable work lamp (a tripod and lamp head like the site's, with its spot light), up
## for a cinematic; cleared with clear_props()
var _props: Array = []
func work_lamp(at: Vector3, aim: Vector3) -> Node3D:
	var tri := Node3D.new()
	tri.position = Vector3(at.x, Game.world.ground_height(at.x, at.z), at.z)
	Game.world.add_child(tri)
	var legm := U.mat(Color("#333333"), 0.5, 0.6)
	for i in 3:
		var leg := U.mesh_node(U.cyl(0.025, 0.025, 2.3, 5), legm, Vector3(cos(i * 2.1) * 0.35, 1.05, sin(i * 2.1) * 0.35), tri)
		leg.rotation = Vector3(sin(i * 2.1) * 0.3, 0, -cos(i * 2.1) * 0.3)
	var head := U.mesh_node(U.box(0.45, 0.32, 0.16), U.emissive(Color("#fff6dd"), 4.0), Vector3(0, 2.2, 0), tri)
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("#fff2d8")
	lamp.light_energy = 2.4
	lamp.spot_range = 18
	lamp.spot_angle = 55
	lamp.spot_attenuation = 0.8
	lamp.shadow_enabled = true
	lamp.position = Vector3(0, 2.25, 0)
	tri.add_child(lamp)
	lamp.look_at(aim, Vector3.UP)
	head.look_at(aim, Vector3.UP)
	_props.append(tri)
	return tri

## anything a cinematic adds to the world (actors, the van, the monster, overlays): freed on clear_props()
func prop(n: Node) -> Node:
	_props.append(n)
	return n

## sites a cinematic opened: closed (patched) again on clear_props()
var _sites: Array = []
func open_site(s, depth: float, kind := "dirt") -> void:
	s.prepare()
	s.open_pit(depth, kind)
	if not s in _sites:
		_sites.append(s)

func clear_props() -> void:
	for n in _props:
		if is_instance_valid(n):
			n.queue_free()
	_props.clear()
	for s in _sites:
		if s.open:
			s.set_water(null)
			s.close(true)
	_sites.clear()
	var W = Game.weapon
	if W:
		W.cine_trigger = false
		W.cine_aim = null
		W.cine_targets.clear()
	Engine.time_scale = 1.0

func lane_x(k: int) -> float:
	return Game.world.R[k] - 3.5      # northbound (+z) lane of vertical road k

# ---------------------------------------------------------------- Mission 1
const M1_STOP_Z := -82.5    # where the intro truck stops on King Fahd Rd, short of site S3

## Mission 1 gameplay: the night intro ends at the patched site on King Fahd Rd, the engineer by his
## truck; dispatch hands him the first assignment, a road collapse on King Abdullah Rd (site S1).
func begin_m1(_skipped: bool) -> void:
	var W = Game.world
	var T: Truck = Game.truck
	var P: Player = Game.player
	# the night's first job, repaired in the montage (patched whether it was watched or skipped)
	W.site_by_id("S3").close(true)
	var stop := Vector3(lane_x(3), 0, M1_STOP_Z)
	if T.global_position.distance_to(stop) > 1.5 or P.in_vehicle:
		W.traffic.clear_around(stop)
		T.place(stop, 0.0)
	T.v = 0.0
	T.auto = null
	T.lights = true
	T.beacon = true
	unseat_player()
	P.auto_move = null
	P.cine_action = ""
	Sfx.loop("cine", "", false)
	Sfx.music("", 0.0)
	clear_props()
	# at the tailgate, facing up the truck: the follow camera frames him and the truck from behind
	var at := T.world_pt(0.9, -4.0)
	P.place_at(Vector3(at.x, W.ground_height(at.x, at.z) + 0.05, at.z), T.yaw)
	P.set_tool("")
	if float(Game.S.clock) < 21 * 60 + 30:
		Game.S.clock = 22 * 60 + 10.0
	Game.cam.yaw = P.yaw + PI
	Game.cam.pitch = 0.3
	Game.cam.recenter(0.3, null, 0.4)
	var M = Game.missions
	# Mission 1 is the collapse on King Abdullah Rd (S1): a dispatch report waiting there gives way
	for pr in M.pending.duplicate():
		if pr.site.id == "S1":
			M.pending.erase(pr)
	var r = M.make_report("collapse")
	if r == null:
		return
	r.story = "m1"
	r.is_new = false
	M.accept(r)
	Game.hud.clear_toasts()
	Game.hud.radio("Dispatch", "Unit 07, good work tonight on King Fahd Rd. Next one's yours: the road has caved in on King Abdullah Rd. Get there, make it safe, and fix it.")
	Game.save()
