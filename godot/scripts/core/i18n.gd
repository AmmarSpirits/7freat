extends Node
## Language layer. Arabic is the default (RTL); English is available from the title screen and the pause menu.
## t(text, params) looks up the English source text and returns Arabic when the game is in Arabic,
## then fills {placeholders}. Unknown text passes through unchanged.

signal language_changed

var lang := "ar"
var AR: Dictionary = {}

const SETTINGS := "user://settings.cfg"

## Strings that are new in the Godot edition, or changed for the Al Rimal setting.
const EXTRA := {
	# city & places
	"Al Rimal": "الرمال",
	"Northern Ring Rd": "الطريق الدائري الشمالي", "Southern Ring Rd": "الطريق الدائري الجنوبي",
	"Western Ring Rd": "الطريق الدائري الغربي", "Eastern Ring Rd": "الطريق الدائري الشرقي",
	"King Abdullah Rd": "طريق الملك عبدالله", "Al-Urubah Rd": "طريق العروبة", "Al-Tahlia St": "شارع التحلية", "Makkah Rd": "طريق مكة المكرمة",
	"Al-Takhassusi St": "شارع التخصصي", "Olaya St": "شارع العليا", "King Fahd Rd": "طريق الملك فهد", "Abu Bakr Al-Siddiq Rd": "طريق أبي بكر الصديق",
	"Al-Olaya": "العليا", "Al-Malqa": "الملقا", "Al-Yasmin": "الياسمين", "Al-Nakheel": "النخيل", "Al-Rawdah": "الروضة",
	"Al-Sulaimaniyah": "السليمانية", "Al-Murabba": "المربع", "Al-Wurud": "الورود",
	"District": "حي", "Outskirts": "أطراف المدينة",
	"Al-Ward Tower Site (abandoned)": "موقع برج الورد (مهجور)", "Old Al-Waha Works (abandoned)": "أعمال الواحة القديمة (مهجورة)",
	"Maintenance depot": "مستودع الصيانة",
	"Municipal civil engineer in Al Rimal. Fix the roads. Fill the holes. Don't dig after Maghrib.": "مهندس مدني في أمانة الرمال. أصلِح الطرق. اردم الحفر. ولا تحفر بعد المغرب.",
	"Best with headphones. Progress is saved automatically.": "التجربة أفضل مع سماعات الرأس. يُحفظ تقدّمك تلقائياً.",
	"Evening, Unit 07. Welcome to Al Rimal Municipality, Engineer. Your truck is in the depot bay — citizens never sleep, so check your tablet (Tab).": "مساء الخير يا الوحدة 07. أهلاً بك في أمانة الرمال يا مهندس. شاحنتك في ساحة المستودع — المواطنون لا ينامون، فتفقّد جهازك اللوحي (Tab).",
	"City map · Al Rimal": "خريطة مدينة الرمال",
	"Loading Al Rimal…": "جارٍ تحميل الرمال…",
	"Quit to desktop": "الخروج إلى سطح المكتب",
	"Mouse sensitivity": "حساسية الفأرة",
	"Window size": "حجم النافذة",
	"You blacked out on the job. A colleague drove you back to the depot.": "فقدت الوعي أثناء العمل وأعادك زميل إلى المستودع.",
	"Something dragged you across the excavation floor. The crew found you on the sidewalk at dawn prayers, clutching your flashlight.": "شيءٌ ما جرّك على أرضية الحفرية. وجدك الطاقم على الرصيف وقت صلاة الفجر قابضاً على كشافك.",
	"The cable won. You woke up in the ambulance with very interesting hair.": "انتصر الكابل. استيقظت في سيارة الإسعاف بتسريحة شعر مثيرة للاهتمام.",
	"Exhaustion": "إرهاق", "Attacked underground": "هجوم تحت الأرض", "Electric shock": "صعقة كهربائية",
	"Medical cost": "التكاليف الطبية", "You woke up at": "استيقظت في",
	"Returned to the queue · reputation −5": "أُعيد إلى قائمة الانتظار · السمعة −5",
	"Inspection": "الفحص",
	"Par time": "الوقت المعياري",
	"Clean job. No incidents.": "عمل نظيف، بلا حوادث.",
	"{a} of {b}": "{a} من {b}",
	"Tool belt": "حزام العدة",
	"Stow": "إعادة للشاحنة",
	"Put on belt": "على الحزام",
	"Belt full: stow a tool first.": "الحزام ممتلئ: أعد أداة أولاً.",
	"Keys 1–{b} switch tools on the belt.": "المفاتيح 1–{b} للتبديل بين أدوات الحزام.",
	"Carrying": "في يدك",
	"Truck bed": "صندوق الشاحنة",
	"Laying out the streets…": "تخطيط الشوارع…",
	"Raising the buildings…": "تشييد المباني…",
	"Planting palms and street lights…": "غرس النخيل وأعمدة الإنارة…",
	"Opening the highways…": "فتح الطرق السريعة…",
	"Starting traffic…": "تشغيل حركة المرور…",
	"Calling in the crew…": "استدعاء الطاقم…",
	"Distance": "المسافة", "Truck storage": "مخزن الشاحنة", "Max payment": "أقصى مستحقات", "{n} XP": "{n} نقطة خبرة", "Steps": "الخطوات", "Unlocks": "المهام حسب المستوى", "Tools & materials": "العدة والمواد",
	"Route": "المسار", "Places": "الأماكن", "All places": "كل الأماكن", "Restock, tools and upgrades": "تزوّد وعدة وتطويرات",
	"No reports right now": "لا توجد بلاغات حالياً", "New citizen reports arrive every minute or so.": "تصل بلاغات المواطنين الجديدة كل دقيقة تقريباً.",
	"Accept a report from the Reports tab.": "اقبل بلاغاً من تبويب البلاغات.",
	"Go to reports ({n})": "إلى البلاغات ({n})", "Open the city map": "افتح خريطة المدينة",
	"Click a report marker to read it, or click any road to set a GPS waypoint.": "انقر على علامة بلاغ لقراءته، أو انقر على أي طريق لتحديد نقطة وجهة.",
	"L1 road collapse & strange noises": "المستوى 1 · انهيار الطرق والأصوات الغريبة", "L2 water pipes & electrical": "المستوى 2 · أنابيب المياه والكهرباء",
	"L3 unstable excavations": "المستوى 3 · الحفريات غير المستقرة", "L4 the night-watchman case": "المستوى 4 · قضية الحارس الليلي",
	"Fullscreen": "ملء الشاشة",
	"Display": "وضع العرض", "Windowed": "نافذة", "Borderless": "ملء الشاشة بلا إطار",
	"Graphics quality": "جودة الرسوميات", "High": "عالية", "Medium": "متوسطة", "Low": "منخفضة",
	"Exit the truck": "الخروج من الشاحنة",
	"Press E": "اضغط E",
	"Hold E": "اضغط مطوّلاً على E",
	"Clean": "نظيف",
	"Day": "اليوم",
	"Upgrades": "التحسينات",
	"Mouse wheel": "عجلة الفأرة",
	"Zoom camera": "تقريب / إبعاد الكاميرا",
	"Click to capture the mouse": "انقر لالتقاط مؤشر الفأرة",
	"Resident": "مواطن",
	"Dispatch": "غرفة العمليات",
	"Throw flare": "رمي شعلة",
	"First aid": "إسعاف",
	"Flashlight on/off": "تشغيل / إطفاء الكشاف",
	"Look (mouse)": "النظر (الفأرة)",
	"Look": "النظر",
	"Use tool (hold)": "استخدام الأداة (مطوّلاً)",
	"Interact": "تفاعل",
	"Tablet": "الجهاز اللوحي",
	"Map": "الخريطة",
	"Pause": "إيقاف مؤقت",
	"Holster tool": "إعادة الأداة",
	"Lights": "المصابيح",
	"Beacon": "الإنارة التحذيرية",
	"Horn": "المنبه",
	"Handbrake": "فرامل اليد",
	"Get out": "النزول",
	"Accelerate / brake": "التسارع / الفرملة",
	"Steer": "التوجيه",
	"Walk": "المشي",
	"Jump": "القفز",
	"Run": "الركض",
	"Switch tool": "تبديل الأداة",
	"AL RIMAL METRO · NOW OPEN": "مترو الرمال · الآن في الخدمة",
	"REPORT ROAD DAMAGE · DIAL 940": "بلّغ عن تلف الطرق · اتصل 940",
	# headquarters
	"Good morning, Engineer, and welcome to Al Rimal Municipality. Your first assignment is on your office computer. Walk over to the desk and press E.": "صباح الخير يا مهندس، وأهلاً بك في أمانة الرمال. مهمتك الأولى على حاسوب مكتبك. توجّه إلى المكتب واضغط E.",
	"Morning, Unit 07. You're at headquarters. Your truck is in bay 07 in the car park — check your tablet (Tab) for reports.": "صباح الخير يا الوحدة 07. أنت في مقر الأمانة. شاحنتك في الموقف 07 — تفقّد جهازك اللوحي (Tab) للبلاغات.",
	"There it is: a road collapse on King Abdullah Rd, right outside the building. Read the report, accept it, then head out to your truck in bay 07.": "ها هو: انهيار في طريق الملك عبدالله أمام المبنى مباشرة. اقرأ البلاغ واقبله، ثم اخرج إلى شاحنتك في الموقف 07.",
	"Good, you're rolling. Leave through the vehicle gate on the west side — the barrier lifts as you approach. Follow the GPS to the site.": "ممتاز، انطلقت. اخرج من بوابة المركبات في الجهة الغربية — يرتفع الحاجز عند اقترابك. اتبع الملاحة إلى الموقع.",
	"Office computer — today's assignments": "حاسوب المكتب — مهام اليوم",
	"Ride the lift": "استخدم المصعد",
	"Talk to {n}": "تحدّث مع {n}",
	"Your office computer": "حاسوب مكتبك",
	"Your truck · bay 07": "شاحنتك · الموقف 07",
	"First day at the Municipality": "اليوم الأول في الأمانة",
	"Go to your office computer (first floor, Engineer's office) and press {k}.": "توجّه إلى حاسوب مكتبك (الدور الأول، مكتب المهندس) واضغط {k}.",
	"Municipality HQ": "مقر الأمانة",
	"Receptionist": "موظف الاستقبال",
	"Security officer": "رجل الأمن",
	"Customer service clerk": "موظف خدمة المراجعين",
	"Service coordinator": "منسّقة الخدمات",
	"Records officer": "موظف السجلات",
	"Services manager": "مدير إدارة الخدمات",
	"Visitor": "مراجع",
	"Archive clerk": "موظف الأرشيف",
	"Planning engineer": "مهندس التخطيط",
	"GIS analyst": "محلّل نظم المعلومات الجغرافية",
	"Projects officer": "موظفة المشاريع",
	"Director": "المدير العام",
	"Site supervisor": "مشرف الموقع",
	"IT technician": "فني تقنية المعلومات",
	"Gate guard": "حارس البوابة",
	"Field crew": "الفريق الميداني",
	"Driver": "السائق",
	"Good morning, Engineer! Your first assignment is waiting on your office computer upstairs.": "صباح الخير يا مهندس! مهمتك الأولى بانتظارك على حاسوب مكتبك في الدور العلوي.",
	"The lift is behind me, or take the stairs on the left.": "المصعد خلفي، أو استخدم الدرج على اليسار.",
	"Citizens have been calling 940 all night about King Abdullah Road.": "المواطنون يتصلون على 940 طوال الليل بخصوص طريق الملك عبدالله.",
	"Morning. Badge looks good — go ahead.": "صباح الخير. البطاقة سليمة — تفضّل.",
	"Your truck is parked out front, bay 07. Keys are in it.": "شاحنتك متوقفة في الأمام، الموقف 07. المفاتيح فيها.",
	"Stay out of the old excavation lots after Maghrib. Trust me.": "ابتعد عن مواقع الحفر القديمة بعد المغرب. صدّقني.",
	"Three more complaints about potholes this morning. Busy day.": "ثلاث شكاوى أخرى عن الحفر هذا الصباح. يوم مزدحم.",
	"Remember to submit your work order from the tablet when you finish.": "لا تنسَ رفع أمر العمل من الجهاز اللوحي عند الانتهاء.",
	"I log every citizen report before it goes to dispatch.": "أسجّل كل بلاغ من المواطنين قبل إحالته إلى غرفة العمليات.",
	"The depot sells gravel, asphalt and pipe. Restock before you leave.": "المستودع يبيع الحصى والأسفلت والأنابيب. تزوّد قبل أن تخرج.",
	"Old maps say there were wells under the city. Nobody knows where all of them are.": "الخرائط القديمة تقول إن تحت المدينة آباراً. لا أحد يعرف أماكنها كلها.",
	"Engineer! Good. King Abdullah Road can't wait — get your truck and go.": "أهلاً يا مهندس! طريق الملك عبدالله لا يحتمل الانتظار — خذ شاحنتك وانطلق.",
	"Grade S on every job and I'll put you up for promotion.": "تقييم S في كل مهمة وسأرشّحك للترقية.",
	"I am waiting to complain about the hole on my street. Third time this month!": "أنتظر لأشتكي من الحفرة في شارعنا. للمرة الثالثة هذا الشهر!",
	"Is this where I report a water leak?": "هل هنا أبلّغ عن تسرّب مياه؟",
	"The street lights on our road have been off for a week.": "إنارة شارعنا مطفأة منذ أسبوع.",
	"We'll send a technician today, insha'Allah.": "سنرسل فنياً اليوم إن شاء الله.",
	"Stairs are good exercise. The lift is for the director.": "الدرج رياضة مفيدة. المصعد للمدير.",
	"We're redesigning the drainage on Olaya Street. Don't dig there without asking us.": "نعيد تصميم تصريف شارع العليا. لا تحفر هناك دون الرجوع إلينا.",
	"Every report you close updates the city map. Good data, good decisions.": "كل بلاغ تغلقه يحدّث خريطة المدينة. بيانات جيدة، قرارات جيدة.",
	"The Al-Ward Tower site has been abandoned for years. Strange noises at night, they say.": "موقع برج الورد مهجور منذ سنوات. يقولون إن أصواتاً غريبة تُسمع فيه ليلاً.",
	"Welcome to the team, Engineer. Al Rimal is counting on you.": "أهلاً بك في الفريق يا مهندس. الرمال تعتمد عليك.",
	"Shoring first, then digging. Always.": "التدعيم أولاً، ثم الحفر. دائماً.",
	"Tea? It's fresh.": "شاي؟ طازج.",
	"If your tablet freezes, turn it off and on again.": "إذا علّق جهازك اللوحي، أطفئه وشغّله من جديد.",
	"Have you seen the new drainage plans?": "هل رأيت مخططات التصريف الجديدة؟",
	"Drive safe, Engineer. The barrier opens when you come close.": "قُد بأمان يا مهندس. الحاجز يُفتح عند اقترابك.",
	"We loaded cones and barriers in your truck this morning.": "حمّلنا الأقماع والحواجز في شاحنتك هذا الصباح.",
	"Watch the gate barrier — it's slow.": "انتبه لحاجز البوابة — إنه بطيء.",
	# combat update: AK-47, Abu Mawasir, the speed-bump boss
	"AK-47 rifle": "بندقية كلاشنكوف AK-47",
	"Assault rifle · 7.62×39 · LMB fire · RMB aim · R reload · V fire mode": "بندقية هجومية · 7.62×39 · زر الفأرة الأيسر للإطلاق · الأيمن للتصويب · R لإعادة التعبئة · V لنمط الإطلاق",
	"AUTO": "آلي", "SEMI": "طلقة",
	"Reloading…": "إعادة تعبئة…",
	"EMPTY — R to reload": "فارغ — R لإعادة التعبئة",
	"Low — R to reload": "ذخيرة قليلة — R لإعادة التعبئة",
	"Fire mode: semi-automatic": "نمط الإطلاق: طلقة واحدة",
	"Fire mode: automatic": "نمط الإطلاق: آلي",
	"Abu Mawasir": "أبو مواسير",
	"{n} destroyed — bounty +{m}, +{x} XP": "تم تدمير {n} — مكافأة +{m}، +{x} خبرة",
	"The pipes are moving — {n} is climbing out of the excavation!": "المواسير تتحرك — {n} يخرج من الحفرة!",
	"{n} sank back into the pipes. It will be back when you return.": "عاد {n} إلى المواسير. سيظهر مجدداً عند عودتك.",
	"Abu Mawasir is loose — destroy it": "أبو مواسير طليق — دمّره",
	"7 equips the AK-47 (RMB aim, LMB fire, R reload). Its gauge eyes are the weak spot. Red markings on the ground = incoming attack.": "اضغط 7 للكلاشنكوف (الأيمن للتصويب، الأيسر للإطلاق، R لإعادة التعبئة). عيناه — عدّادا الضغط — نقطة ضعفه. العلامات الحمراء على الأرض = هجوم قادم.",
	"Unit 07, the pressure readings on that main just went insane. Something is moving IN the pipes. There's a rifle in your truck kit — key 7. Be careful.": "الوحدة 07، قراءات الضغط في الخط الرئيسي جنّت. هناك شيء يتحرك داخل المواسير. في عدّة الشاحنة بندقية — المفتاح 7. انتبه.",
	"The Neighbourhood Speed Bump": "مطب الحارة",
	"Flatten the living speed bump that has taken over the Old Al-Waha yard": "سوِّ المطب الحي الذي استولى على ساحة أعمال الواحة القديمة",
	"Enter the Old Al-Waha yard on foot": "ادخل ساحة الواحة القديمة سيراً على الأقدام",
	"Park outside the east gate and walk in. Equip the AK-47 with 7.": "أوقف الشاحنة خارج البوابة الشرقية وادخل مشياً. جهّز الكلاشنكوف بالمفتاح 7.",
	"Defeat مطب الحارة": "اهزم مطب الحارة",
	"Shoot the glowing core when its back plates open (after a slam or a car crash). Red ground = incoming hit.": "أطلق على اللبّ المتوهج حين تنفتح ألواحه الخلفية (بعد ضربة أرضية أو اصطدام سيارة). الأرض الحمراء = ضربة قادمة.",
	"It has wrecked four thousand suspensions. Tonight it wants yours.": "حطّم أربعة آلاف نظام تعليق. الليلة يريد نظامك.",
	"Phase {n} of 3": "المرحلة {n} من 3",
	"Its core is exposed — shoot the glowing core!": "لبّه مكشوف — أطلق على اللبّ المتوهج!",
	"Shockwave — JUMP over it (Space)!": "موجة صدمة — اقفز فوقها (Space)!",
	"ROLLING WAVE — get into the green gap!": "الموجة المتدحرجة — ادخل الفجوة الخضراء!",
	"{n} defeated! Bounty +{m}, +{x} XP": "هُزم {n}! مكافأة +{m}، +{x} خبرة",
	"Level up! You are now level {n}.": "ترقية! أنت الآن في المستوى {n}.",
	"Bounty {m} · +{x} XP": "مكافأة {m} · +{x} خبرة",
	"Quit": "خروج",
	"Municipal engineering in Al Rimal. Fix the city. Don't dig after Maghrib.": "هندسة بلدية في الرمال. أصلح المدينة. ولا تحفر بعد المغرب.",
	"Best with headphones. Progress saves automatically.": "الأفضل مع سماعات الرأس. يُحفظ تقدمك تلقائيًا.",
	"New career started.": "بدأت مسيرة جديدة.",
}

func _ready() -> void:
	var f := FileAccess.open("res://data/i18n_ar_web.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			AR = d
	for k in EXTRA:
		AR[k] = EXTRA[k]
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		lang = str(cfg.get_value("ui", "lang", "ar"))
	if lang != "en":
		lang = "ar"

func t(s, p: Dictionary = {}) -> String:
	var src := str(s)
	var out: String = AR.get(src, src) if lang == "ar" else src
	for k in p:
		out = out.replace("{" + str(k) + "}", str(p[k]))
	return out

func is_rtl() -> bool:
	return lang == "ar"

func set_lang(l: String) -> void:
	lang = "en" if l == "en" else "ar"
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("ui", "lang", lang)
	cfg.save(SETTINGS)
	language_changed.emit()

## "King Fahd Rd, between Olaya St & Makkah Rd" / "Al-Olaya District" → localized
func place(s: String) -> String:
	if lang != "ar":
		return s
	if s.contains(", between "):
		var a := s.split(", between ")
		var b := a[1].split(" & ")
		return "%s، بين %s و%s" % [t(a[0]), t(b[0]), t(b[1])]
	if s.ends_with(" District"):
		return "حي " + t(s.trim_suffix(" District"))
	return t(s)

## Arabic-Indic digits are not used: Saudi road signs and apps use Western digits alongside Arabic text.
func num(n) -> String:
	return str(n)
