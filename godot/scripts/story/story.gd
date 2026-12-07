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
##   m3  البلاغ الأخير  the final report (مطب الحارة wrecks the city; the engineer gets the call in his
##                     truck) → the real boss fight at the Old Al-Waha yard → at 0 HP the bump lies dead
##                     ("slain") and Cinematic Three plays once, automatically: the school bus, the catch,
##                     the reveal → the ending screen. The story ends there: nothing comes after it.

const MISSIONS := [
	{"id": "m1", "title": "The First Report", "desc": "Your first night shift for Al Rimal Municipality: a road has caved in and the city is asleep.", "cine": "intro", "needs": ""},
	{"id": "m2", "title": "An Unusual Report", "desc": "An emergency at an excavation: a frightened mother, a toddler, and something in the pipes.", "cine": "emergency", "needs": "m1"},
	{"id": "m3", "title": "The Final Report", "desc": "The Neighbourhood Speed Bump is tearing Al Rimal apart. Operations needs you now. This is the last report.", "cine": "final_report", "needs": "m2", "ending": "finale"},
]
const CINES := {
	"intro": {"title": "Night Shift", "script": "res://scripts/story/cine_intro.gd"},
	"emergency": {"title": "An Unusual Report", "script": "res://scripts/story/cine_emergency.gd"},
	"final_report": {"title": "The Final Report", "script": "res://scripts/story/cine_final_report.gd"},
	"finale": {"title": "The Ending", "script": "res://scripts/story/cine_finale.gd"},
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
	"Unit 07, good work tonight on Al-Waha Rd. Next one's yours: the road has caved in on Al-Sanabel Rd. Get there, make it safe, and fix it.": "أحسنت الليلة يا الوحدة 07 في طريق الواحة. البلاغ التالي لك: انهار الطريق في طريق السنابل. توجّه إلى هناك، أمّن الموقع، وأصلحه.",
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
	"He's safe. Stay here.": "هو بأمان. خلّك هنا.",
	"Hey! Shawayat Al Khaleej! Wait!": "يا شواية الخليج! انتظر!",
	"EMERGENCY": "طارئ",
	"Al Rimal Municipality · Operations": "أمانة منطقة الرمال · غرفة العمليات",
	# Mission 3 and the ending
	"The Final Report": "البلاغ الأخير",
	"The Neighbourhood Speed Bump is tearing Al Rimal apart. Operations needs you now. This is the last report.": "مطب الحارة يعيث فساداً في الرمال. غرفة العمليات تحتاجك الآن. هذا هو البلاغ الأخير.",
	"The Ending": "النهاية",
	"Emergency report: Matab Al-Harah is causing chaos and destroying vehicles in the city. We need you to intervene immediately.": "بلاغ طارئ: مطب الحارة يتسبب في فوضى ويدمر المركبات في المدينة. نحتاج تدخلك فوراً.",
	"Al Rimal · 1:47 AM": "الرمال · ١:٤٧ فجراً",
	"Location set: Old Al-Waha Works yard": "تم تحديد الموقع: ساحة الواحة القديمة",
	"Navigate": "ابدأ الملاحة",
	"Operations": "غرفة العمليات",
	"now": "الآن",
	"Bus driver": "سائق الحافلة",
	"Road's closed… we'll cut through the old yard, kids!": "الطريق مسكّر… بنختصر من الساحة القديمة يا عيال!",
	"STOP! The bump!": "وقّف! المطب!",
	"Unit 07, the yard is yours. Flatten that thing before it reaches the schools.": "الوحدة 07، الساحة لك. اسحق الشيء هذا قبل ما يوصل للمدارس.",
	"Watch the ending": "شاهد النهاية",
	"Matab Al-Harah…!": "مطب الحارة…!",
	"Unit 07 en route.": "الوحدة 07 في الطريق.",
	"The main story is complete": "اكتملت القصة الرئيسية",
	"Thank you for playing the story of Hafriyat.": "شكراً لأنك لعبت قصة حفريات.",
	"The engineer of Unit 07 saved the city — and twelve schoolchildren.": "مهندس الوحدة 07 أنقذ المدينة — واثني عشر طالباً.",
	"Return to main menu": "العودة إلى القائمة الرئيسية",
	"Keep playing": "واصل اللعب",
	"Replay any story mission from the Story tab.": "أعد أي مهمة من القصة من تبويب «القصة».",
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
	if key == "finale":
		# the ending is played over the defeated bump: a stand-in, lying dead in the yard as the fight left it
		finale_bump = _dead_bump()
		finale_count += 1
	await play_cine(key, func(_s): _restore(snap))
	if key == "finale":
		show_ending()
	_busy = false

func _snapshot() -> Dictionary:
	var P: Player = Game.player
	var T: Truck = Game.truck
	return {"clock": Game.S.clock, "tp": T.global_position, "ty": T.yaw, "pp": P.global_position, "py": P.yaw,
		"in": P.in_vehicle, "tool": P.tool, "lights": T.lights, "beacon": T.beacon, "mag": int(Game.S.ak.mag)}

func _restore(s: Dictionary) -> void:
	clear_props()
	if finale_bump != null and is_instance_valid(finale_bump) and finale_bump != Game.boss:
		finale_bump.cleanup()
	finale_bump = null
	Game.player.visible = true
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
	if id == "m3":
		return      # the ending screen says it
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
const M1_STOP_Z := -82.5    # where the intro truck stops on Al-Waha Rd, short of site S3

## Mission 1 gameplay: the night intro ends at the patched site on Al-Waha Rd, the engineer by his
## truck; dispatch hands him the first assignment, a road collapse on Al-Sanabel Rd (site S1).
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
	# Mission 1 is the collapse on Al-Sanabel Rd (S1): a dispatch report waiting there gives way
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
	Game.hud.radio("Dispatch", "Unit 07, good work tonight on Al-Waha Rd. Next one's yours: the road has caved in on Al-Sanabel Rd. Get there, make it safe, and fix it.")
	Game.save()


# ---------------------------------------------------------------- Mission 3: the final report, the ending
const M3_START := Vector3(-108.5, 0.0, -12.0)     # the truck at the kerb, Al-Manarah side of the west blocks
var finale_bump: SpeedBumpBoss = null
var finale_played := false        # Cinematic Three plays once per defeat (the guard against a double start)
var finale_count := 0             # how many times it has started this session (the autotest reads it)
var finale_stats := {}            # what the finale measured as it played (route, tuning, catch, reveal)
var finale_engineer: StoryActor = null
var finale_end := {}              # where the engineer ended up (the player is put back there)
var ending_layer: Control = null

## Mission 3 gameplay: the call is in, the route is set; the engineer drives to the Old Al-Waha yard and
## fights مطب الحارة there for real (the speed-bump work order, flagged as the story finale).
func begin_m3(_skipped: bool) -> void:
	var W = Game.world
	var T: Truck = Game.truck
	var P: Player = Game.player
	clear_props()
	Sfx.loop("cine", "", false)
	Sfx.music("", 0.0)
	unseat_player()
	P.auto_move = null
	P.cine_action = ""
	P.set_tool("")
	finale_played = false
	var hr := fmod(float(Game.S.clock), 24 * 60) / 60.0
	if hr > 4.0 and hr < 21.0:
		Game.S.clock = 1 * 60 + 55.0      # the small hours, like the call
	W.traffic.clear_around(M3_START)
	T.place(M3_START, 0.0)
	T.v = 0.0
	T.auto = null
	T.lights = true
	T.beacon = true
	seat_player()
	P.controls = true
	T.controls = true
	Game.cam.yaw = T.yaw + PI
	Game.cam.pitch = 0.3
	var M = Game.missions
	for pr in M.pending.duplicate():
		if pr.type == "speedbump" or pr.site.id == "L2":
			M.pending.erase(pr)
	var r = M.make_report("speedbump")
	if r == null:
		return
	r.story = "m3"
	r.is_new = false
	M.accept(r)
	flag_final(M.active.bump)
	Game.hud.clear_toasts()
	Game.hud.radio("Dispatch", "Unit 07, the yard is yours. Flatten that thing before it reaches the schools.")
	Game.save()

## Mission 3's boss: at 0 HP it lies dead (not shattered) and Cinematic Three follows
func flag_final(b: SpeedBumpBoss) -> void:
	if b == null or not is_instance_valid(b):
		return
	b.story_final = true
	b.on_slain = _on_slain
	finale_played = false

## the boss reached 0 HP and lies dead: Cinematic Three, exactly once
func _on_slain(b: SpeedBumpBoss) -> void:
	if finale_played or Game.cinematic != null:
		return
	finale_played = true
	finale_count += 1
	finale_bump = b
	_busy = true
	if Game.hud:
		Game.hud.close()
	Input.action_release("use_tool")
	Input.action_release("aim")
	await play_cine("finale", func(_s): _after_finale(b))
	_busy = false

func _after_finale(b: SpeedBumpBoss) -> void:
	var P: Player = Game.player
	P.visible = true
	P.controls = false
	if is_instance_valid(b):
		b.finale_done = true
	# the work order closes itself (its last step is "defeated and the finale seen"), then it is filed
	var M = Game.missions
	var k := 0
	while M.active != null and not M.active.complete and k < 30:
		await get_tree().process_frame
		k += 1
	if M.active != null and M.active.complete:
		M.submit()
	finale_bump = null
	show_ending()

## a defeated bump for watching the ending again: built in the yard, lying dead (no fight, no reward)
func _dead_bump() -> SpeedBumpBoss:
	var b := SpeedBumpBoss.create(Game.main, {})
	b.story_final = true
	b.slain_fired = true
	b.finale_done = true
	b.state = "slain"
	b.st_t = 30.0
	b.sink = 0.0
	b.size_k = SpeedBumpBoss.BASE * SpeedBumpBoss.SLAIN_SIZE
	b.yaw = PI / 2
	b.pos = SpeedBumpBoss.C + Vector3(-2.0, 0, 1.5)
	b._atk_data = {"slumped": true}
	b.body.visible = true
	var tk := _BossTicker.new()
	tk.b = b
	b.add_child(tk)
	return b

class _BossTicker:
	extends Node
	var b: SpeedBumpBoss
	func _process(dt: float) -> void:
		if is_instance_valid(b) and Game.boss != b:
			b.update(dt)

# ---------------------------------------------------------------- the ending screen
func show_ending() -> void:
	if ending_layer != null and is_instance_valid(ending_layer):
		ending_layer.queue_free()
	ending_layer = EndingScreen.build(self)
	Game.hud.root.add_child(ending_layer)
	Game.hud.hud_layer.visible = false
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.music("story_end", 0.5)

func _close_ending() -> void:
	if ending_layer != null and is_instance_valid(ending_layer):
		ending_layer.queue_free()
	ending_layer = null
	Game.ui_open = false
	Sfx.music("", 0.0)

## "Return to main menu"
func ending_to_menu() -> void:
	_close_ending()
	_end_staging()
	Game.save()
	Game.main.return_to_title()

## "Keep playing": back to the open career, on foot by the truck at the yard's gate
func ending_keep_playing() -> void:
	_close_ending()
	_end_staging()
	Game.hud.hud_layer.visible = true
	if not Game.autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _end_staging() -> void:
	clear_props()
	var P: Player = Game.player
	P.visible = true
	P.controls = true
	P.cine_action = ""
	if P.in_vehicle:
		unseat_player()
	if not finale_end.is_empty():
		# back on his feet where the story left him, in front of the bus
		var at: Vector3 = finale_end.pos
		P.place_at(Vector3(at.x, Game.world.ground_height(at.x, at.z) + 0.05, at.z), float(finale_end.yaw))
		Game.cam.yaw = P.yaw + PI
		finale_end = {}
