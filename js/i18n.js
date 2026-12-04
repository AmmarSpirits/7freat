// HAFRIYAT — language layer. Arabic is the default; English stays available from Settings and the title screen.
// G.t(text, params): looks up the English source text, returns the Arabic when the game is in Arabic,
// and fills {placeholders}. Text not in the table passes through unchanged, so already-translated text is safe.
(function () {
  const G = window.G;
  let saved = null; try { saved = localStorage.getItem('hafriyat_lang'); } catch (e) {}
  G.lang = saved === 'en' ? 'en' : 'ar';

  const AR = {
    // ---------- static page ----------
    'Health': 'الصحة', 'Stamina': 'الطاقة', 'km/h': 'كم/س', 'release in the green': 'حرّر في المنطقة الخضراء',
    "Municipal civil engineer, Al-Rimal City. Fix the roads. Fill the holes. Don't dig after Maghrib.": 'مهندس مدني في أمانة مدينة الرمال. أصلِح الطرق. اردم الحفر. ولا تحفر بعد المغرب.',
    'Loading the city…': 'جارٍ تحميل المدينة…', 'Controls': 'التحكم',
    'Best with headphones. Progress saves in this browser.': 'التجربة أفضل مع سماعات الرأس. يُحفظ تقدّمك في هذا المتصفح.',
    'Continue career · Level {n} · {m}': 'متابعة المسيرة · المستوى {n} · {m}', 'Start a new career': 'بدء مسيرة جديدة', 'Start your first shift': 'ابدأ نوبتك الأولى',
    'WebGL is not available in this browser — HAFRIYAT needs a GPU-accelerated browser.': 'تقنية WebGL غير متاحة في هذا المتصفح — تحتاج «حفريات» إلى متصفح يدعم تسريع الرسوميات.',
    // controls
    'Mouse': 'الفأرة', 'Left mouse': 'زر الفأرة الأيسر', 'Space': 'المسافة',
    'Walk / drive': 'المشي / القيادة', 'Run': 'الركض', 'Look (click the game to capture; or hold right mouse)': 'النظر (انقر على اللعبة لالتقاط المؤشر، أو اضغط مطوّلاً بالزر الأيمن)',
    'Interact: truck door, tailgate storage, ladder, depot, hand tasks': 'تفاعل: باب الشاحنة، المخزن الخلفي، السلّم، المستودع، المهام اليدوية',
    'Use the equipped tool (hold)': 'استخدام الأداة المجهّزة (اضغط مطوّلاً)', 'Switch tool / holster': 'تبديل الأداة / إعادتها للحزام',
    'Flashlight on/off': 'تشغيل / إطفاء الكشاف', 'Throw a road flare': 'رمي شعلة طريق', 'First-aid kit (on foot) · Horn (driving)': 'حقيبة الإسعافات (سيراً) · المنبه (أثناء القيادة)',
    'Dispatch tablet: reports, work order, submit': 'الجهاز اللوحي: البلاغات، أمر العمل، التسليم', 'City map & navigation': 'خريطة المدينة والملاحة',
    'Headlights / beacon (driving)': 'المصابيح الأمامية / الإنارة التحذيرية (أثناء القيادة)', 'Jump / handbrake': 'القفز / فرامل اليد', 'Pause & help': 'الإيقاف المؤقت والمساعدة',

    // ---------- tools, materials, upgrades ----------
    'Shovel': 'مجرفة', 'Remove dirt, mud and debris. Spread gravel. Also a decent whack.': 'لإزالة التراب والطين والأنقاض وفرد الحصى. وتصلح للضرب عند الحاجة.',
    'Pickaxe': 'معول', 'Break hard ground, old concrete and cracked asphalt (slowly).': 'لتكسير الأرض الصلبة والخرسانة القديمة والأسفلت المتشقق (ببطء).',
    'Flashlight': 'كشاف يدوي', 'Light up dark excavations. Things that live down there hate it.': 'يضيء الحفريات المظلمة. وما يعيش هناك في الأسفل يكره الضوء.',
    'Measuring Tape': 'شريط قياس', 'Measure excavation dimensions, probe soil, verify levels.': 'لقياس أبعاد الحفرية وسبر التربة والتحقق من المناسيب.',
    'Cones & Barriers': 'أقماع وحواجز', 'Place a safety perimeter before work begins.': 'لإقامة محيط أمان قبل بدء العمل.',
    'Plate Compactor': 'دكّاكة هزّازة', 'Compact backfill layers so the road does not sink again.': 'لدكّ طبقات الردم حتى لا يهبط الطريق مجدداً.',
    'Asphalt Rake': 'مسحاة أسفلت', 'Spread and level hot asphalt for the final surface.': 'لفرد الأسفلت الساخن وتسويته للطبقة النهائية.',
    'Jackhammer': 'كسّارة هوائية', 'Breaks asphalt and concrete fast. Very loud. Things will hear it.': 'تكسّر الأسفلت والخرسانة بسرعة. صاخبة جداً… وهناك من سيسمعها.',
    'Pipe Wrench': 'مفتاح أنابيب', 'Operate valves and tighten pipe couplings. Watch the torque.': 'لتشغيل المحابس وشدّ وصلات الأنابيب. انتبه لعزم الشد.',
    'Water Pump': 'مضخة مياه', 'Drain flooded excavations.': 'لشفط المياه من الحفريات المغمورة.',
    'Insulated Gloves': 'قفازات عازلة', 'Class 0 dielectric gloves. Required for any work near live cables.': 'قفازات عازلة من الفئة 0. إلزامية لأي عمل قرب الكابلات المكهربة.',
    'Welding Kit': 'عدة لحام', 'Weld steel bracing and shoring frames.': 'للحام دعامات الحديد وإطارات التدعيم.',
    'Gravel Bag': 'كيس حصى', 'Base course backfill.': 'ردم لطبقة الأساس.',
    'Asphalt Mix': 'خلطة أسفلت', 'Hot-mix for road surfacing.': 'خلطة ساخنة لرصف الطرق.',
    'Concrete Bag': 'كيس خرسانة', 'Pour to seal, reinforce and set footings.': 'تُصبّ للسدّ والتدعيم وصبّ القواعد.',
    'Pipe Section': 'قطعة أنبوب', 'DN150 PVC replacement section with couplings.': 'قطعة بديلة من PVC بقطر DN150 مع الوصلات.',
    'Cable Repair Kit': 'طقم إصلاح كابلات', 'Resin splice kit + protective sleeve.': 'طقم وصل بالراتنج مع جلبة حماية.',
    'Timber Supports': 'دعامات خشبية', 'Temporary shoring struts.': 'دعامات تدعيم مؤقتة.',
    'Road Flare': 'شعلة طريق', 'Throw with G. Burns bright red for 25s. Very unpopular underground.': 'ارمِها بزر G. تشتعل بأحمر ساطع لمدة 25 ثانية. غير محبوبة إطلاقاً تحت الأرض.',
    'First-Aid Kit': 'حقيبة إسعافات أولية', 'Press H to restore 50 health.': 'اضغط H لاستعادة 50 نقطة صحة.',
    'Engine Tune': 'ضبط المحرك', '+12% acceleration and top speed per level.': '‎+12%‎ في التسارع والسرعة القصوى لكل مستوى.',
    'Truck Storage Racks': 'رفوف تخزين الشاحنة', 'Truck material capacity 30 → 45 → 60.': 'سعة مواد الشاحنة 30 ← 45 ← 60.',
    'Tool Belt': 'حزام العدة', 'Carry 4 → 5 → 6 tools at once.': 'احمل 4 ← 5 ← 6 أدوات في وقت واحد.',
    'Load Carrier Vest': 'سترة حمل', 'Carry 6 → 9 → 12 material units on foot.': 'احمل 6 ← 9 ← 12 وحدة مواد سيراً على الأقدام.',
    'LED Light Bar': 'شريط إضاءة LED', 'Brighter headlights and a roof work-floodlight.': 'مصابيح أمامية أقوى وكشاف عمل على السقف.',
    'Reinforced Bumper': 'صدام مقوّى', 'Collisions no longer count as vehicle damage under 40 km/h.': 'لا تُحتسب الاصطدامات أضراراً للمركبة تحت 40 كم/س.',

    // ---------- dispatch / priorities ----------
    'Low': 'منخفضة', 'Medium': 'متوسطة', 'High': 'عالية', 'Critical': 'حرجة', '{p} priority': 'أولوية {p}',
    'New report {no}: {title} — {pri} priority': 'بلاغ جديد {no}: {title} — أولوية {pri}',
    'Finish or abandon your current work order first.': 'أنهِ أمر العمل الحالي أو تخلَّ عنه أولاً.',
    'Unit 07, work order {no} is yours: {title} on {street}. Route is on your map.': 'الوحدة 07، أمر العمل {no} مُسند إليك: {title} في {street}. المسار على خريطتك.',
    'Work order returned to the queue. Reputation −5.': 'أُعيد أمر العمل إلى قائمة الانتظار. السمعة −5.',
    'Dispatch': 'غرفة العمليات', 'Resident': 'مواطن', 'CH 7': 'القناة 7',

    // ---------- mission: road collapse ----------
    'Road Collapse': 'انهيار طريق', 'Repair the collapsed road and restore a level surface': 'إصلاح الطريق المنهار وإعادة سطحه مستوياً',
    'A large hole has appeared in the middle of a residential street.': 'ظهرت حفرة كبيرة في منتصف شارع سكني.',
    'The road surface has caved in overnight. A delivery scooter is reportedly "partially underground".': 'انهار سطح الطريق خلال الليل، ويُقال إن دراجة توصيل أصبحت «تحت الأرض جزئياً».',
    'Sinkhole reported in the right lane. Caller says it was "the size of a samosa yesterday, now the size of a majlis".': 'بلاغ عن هبوط أرضي في المسار الأيمن. يقول المتصل إنه كان «بحجم سمبوسة أمس، والآن بحجم مجلس».',
    'Estimated depth: 2–3 m': 'العمق التقديري: 2–3 م', 'Probable cause: washout from an old storm drain': 'السبب المحتمل: انجراف التربة من تصريف أمطار قديم',
    'Traffic: lane closure required': 'الحركة المرورية: يلزم إغلاق مسار', 'Soil: sandy fill over caliche': 'التربة: ردم رملي فوق طبقة كلسية',
    'Finally! My cousin almost parked his Land Cruiser in there.': 'أخيراً! ولد عمي كان بيوقف اللاندكروزر حقه داخلها.',
    'It just went "whoomp" at Fajr. The whole street woke up.': 'سمعنا «ووووب» وقت الفجر، والحارة كلها صحت.',
    'Is this the municipality? You look like the municipality.': 'أنتم البلدية؟ شكلكم البلدية.',
    'Set up a safety perimeter around the work zone': 'إقامة محيط أمان حول منطقة العمل',
    'Equip Cones & Barriers and hold Left Mouse at each marker.': 'جهّز الأقماع والحواجز واضغط مطوّلاً بزر الفأرة الأيسر عند كل علامة.',
    'Place barrier': 'وضع حاجز', 'Place cone': 'وضع قمع',
    'Backfill with gravel base course ({n} bags)': 'الردم بطبقة أساس من الحصى (عدد الأكياس: {n})',
    'Shovel equipped, carry gravel bags from the truck. Hold Left Mouse in the pit.': 'جهّز المجرفة واحمل أكياس الحصى من الشاحنة، ثم اضغط مطوّلاً بزر الفأرة الأيسر داخل الحفرة.',
    'Spread gravel': 'فرد الحصى',
    'Compact the backfill with the plate compactor': 'دكّ الردم بالدكّاكة الهزّازة',
    'Plate Compactor equipped. Hold Left Mouse; you can walk while compacting.': 'جهّز الدكّاكة الهزّازة واضغط مطوّلاً بزر الفأرة الأيسر؛ يمكنك المشي أثناء الدك.',
    'Compact layer': 'دكّ الطبقة',
    'Lay hot asphalt and rake it level': 'فرد الأسفلت الساخن وتسويته', 'Asphalt Rake equipped, carry 1 bag of asphalt mix.': 'جهّز مسحاة الأسفلت واحمل كيساً واحداً من خلطة الأسفلت.',
    'Rake asphalt': 'تسوية الأسفلت',
    'Measure the collapse (length, width, depth)': 'قياس الانهيار (الطول، العرض، العمق)', 'Equip the Measuring Tape and measure at both marked corners.': 'جهّز شريط القياس وقِس عند الزاويتين المحددتين.',
    'Measure': 'قياس',
    'Measured {a} m × {b} m × {c} m deep ≈ {v} m³ → {n} gravel bags needed.': 'نتيجة القياس: {a} م × {b} م بعمق {c} م ≈ {v} م³ ← المطلوب {n} من أكياس الحصى.',
    'Climb down and inspect the cavity with the flashlight': 'النزول وفحص التجويف بالكشاف', 'Use the ladder (E). Equip the Flashlight and hold Left Mouse at the cavity.': 'استخدم السلّم (E). جهّز الكشاف واضغط مطوّلاً بزر الفأرة الأيسر عند التجويف.',
    'Inspect cavity': 'فحص التجويف',
    'Finding: soil washed out by a leaking storm drain joint. The base must be rebuilt.': 'النتيجة: انجرفت التربة بسبب تسرّب من وصلة تصريف أمطار. يجب إعادة بناء الأساس.',
    'Clear the debris out of the excavation': 'إزالة الأنقاض من الحفرية', 'Shovel equipped. Hold Left Mouse at each pile.': 'جهّز المجرفة واضغط مطوّلاً بزر الفأرة الأيسر عند كل كومة.',
    'Dig out debris': 'إزالة الأنقاض',
    'Break up the loose concrete slab': 'تكسير البلاطة الخرسانية المفككة', 'Pickaxe works. A jackhammer is much faster (and louder).': 'المعول يفي بالغرض، والكسّارة الهوائية أسرع بكثير (وأعلى صوتاً).',
    'Break slab': 'تكسير البلاطة',
    'Seal the cavity behind the wall': 'سدّ التجويف خلف الجدار', 'Carry a gravel bag, Shovel equipped: pack the void.': 'احمل كيس حصى وجهّز المجرفة لحشو الفراغ.',
    'Pack the void': 'حشو الفراغ',
    'Verify the repaired surface is level': 'التحقق من استواء السطح بعد الإصلاح', 'Measuring Tape at the patch.': 'شريط القياس عند موضع الرقعة.', 'Check level': 'فحص الاستواء',

    // ---------- mission: water pipe ----------
    'Broken Water Pipe': 'كسر في أنبوب مياه', 'Stop the leak, replace the broken pipe section and reinstate the road': 'إيقاف التسرّب واستبدال الجزء المكسور من الأنبوب وإعادة الطريق كما كان',
    'A water pipe has ruptured beneath the road, causing flooding.': 'انفجر أنبوب مياه تحت الطريق وتسبّب في غمر الشارع.',
    'Water is bubbling up through the asphalt. A resident is washing his car in it, which is not the point.': 'المياه تفور من خلال الأسفلت، وأحد السكان يغسل سيارته فيها… وليس هذا المقصود.',
    'Street flooding from an underground leak. Pressure dropped in three buildings.': 'غرق الشارع بسبب تسرّب تحت الأرض، وانخفض الضغط في ثلاث عمارات.',
    'Main: DN150 PVC, 1998': 'الخط الرئيسي: PVC بقطر DN150، عام 1998', 'Isolation valve: on the nearest sidewalk': 'محبس العزل: على أقرب رصيف',
    'Expected: flooded excavation, pump needed': 'المتوقع: حفرية مغمورة بالمياه، تلزم مضخة', 'Tools: wrench, pump, jackhammer or pickaxe': 'العدة: مفتاح أنابيب، مضخة، كسّارة هوائية أو معول',
    "The water bill is going to be someone's problem. Not mine, right?": 'فاتورة الموية بتصير مشكلة أحد… مو أنا، صح؟',
    'It sounds like a waterfall under my majlis.': 'كأن فيه شلال تحت مجلسي.', 'I put a bucket. The bucket gave up.': 'حطيت سطل… والسطل استسلم.',
    'Re-open the valve and pressure-test the repair': 'إعادة فتح المحبس واختبار ضغط الإصلاح', 'Back to the valve box with the Pipe Wrench.': 'عُد إلى غرفة المحبس بمفتاح الأنابيب.',
    'Open valve': 'فتح المحبس', 'Close valve': 'إغلاق المحبس',
    'Pressure test FAILED — coupling {n} is weeping. Shut the valve and re-tighten it.': 'فشل اختبار الضغط — الوصلة {n} ترشح. أغلق المحبس وأعد شدّها.',
    'Shut the valve again': 'إغلاق المحبس مرة أخرى', 'Re-tighten the leaking coupling': 'إعادة شدّ الوصلة المسرّبة',
    'Release the torque meter inside the green band.': 'حرّر مؤشر العزم داخل المنطقة الخضراء.', 'Re-tighten': 'إعادة الشد',
    'Pressure holding at 4.2 bar. No leaks.': 'الضغط ثابت عند 4.2 بار. لا تسريبات.', 'Pressure holding at 4.2 bar. No leaks. Nice work.': 'الضغط ثابت عند 4.2 بار. لا تسريبات. عمل ممتاز.',
    'Locate the source of the leak': 'تحديد مصدر التسرّب', 'Walk to the bubbling crack and hold E to inspect.': 'اذهب إلى الشق الذي تفور منه المياه واضغط مطوّلاً على E للفحص.',
    'Inspect leak': 'فحص التسرّب',
    'Water is coming up under pressure: a burst main, not a drain. Isolate it first.': 'المياه تندفع تحت ضغط: الخط الرئيسي منفجر وليس تصريفاً. اعزله أولاً.',
    'Shut off the water main at the valve box': 'إغلاق خط المياه الرئيسي من غرفة المحبس', 'Equip the Pipe Wrench and hold Left Mouse at the valve.': 'جهّز مفتاح الأنابيب واضغط مطوّلاً بزر الفأرة الأيسر عند المحبس.',
    'Supply isolated. Flow stopped.': 'تم عزل الإمداد وتوقّف التدفق.',
    'Break open the asphalt over the leak': 'تكسير الأسفلت فوق موضع التسرّب', 'Jackhammer (fast) or Pickaxe (slow).': 'الكسّارة الهوائية (سريعة) أو المعول (بطيء).', 'Break asphalt': 'تكسير الأسفلت',
    'Pump the water out of the excavation': 'شفط المياه من الحفرية', 'Equip the Water Pump and hold Left Mouse at the edge.': 'جهّز مضخة المياه واضغط مطوّلاً بزر الفأرة الأيسر عند الحافة.', 'Pump water': 'شفط المياه',
    'Climb down and dig the mud away from the pipe': 'النزول وإزالة الطين من حول الأنبوب', 'Shovel. Watch your back down there.': 'المجرفة. وانتبه لظهرك هناك في الأسفل.', 'Dig mud': 'إزالة الطين',
    'Unbolt the damaged pipe section': 'فكّ الجزء التالف من الأنبوب', 'Pipe Wrench. Release the torque meter inside the green band.': 'مفتاح الأنابيب. حرّر مؤشر العزم داخل المنطقة الخضراء.', 'Unbolt coupling': 'فكّ الوصلة',
    'Install the new pipe section': 'تركيب قطعة الأنبوب الجديدة', 'Carry a Pipe Section from the truck and hold E at the gap.': 'احمل قطعة أنبوب من الشاحنة واضغط مطوّلاً على E عند الفجوة.', 'Fit new section': 'تركيب القطعة الجديدة',
    'Tighten the new couplings — watch the torque!': 'شدّ الوصلات الجديدة — انتبه لعزم الشد!', 'Hold to build torque, release in the green band. Too much cracks the fitting.': 'اضغط مطوّلاً لرفع العزم وحرّر في المنطقة الخضراء. الزيادة تكسر الوصلة.',
    'Tighten coupling': 'شدّ الوصلة',

    // ---------- mission: exposed cable ----------
    'Exposed Electrical Cable': 'كابل كهربائي مكشوف', 'Make the live cable safe, splice it and restore power': 'تأمين الكابل المكهرب ووصله وإعادة التيار',
    'A dangerous electrical cable has been exposed inside an excavation.': 'انكشف كابل كهربائي خطِر داخل حفرية.',
    "A contractor left a trench open. There's a cable in it. It's sparking. Children keep \"checking on it\".": 'ترك مقاول خندقاً مفتوحاً وفيه كابل يُطلق الشرر، والأطفال «يتفقّدونه» باستمرار.',
    'Live 11kV feeder exposed after unauthorized digging. Sparks visible at night.': 'انكشف مغذٍّ مكهرب بجهد 11 ك.ف بعد حفر غير مرخّص، والشرر يُرى ليلاً.',
    'Hazard: LIVE cable — keep your distance': 'خطر: كابل مكهرب — حافظ على مسافة آمنة', 'Isolation: distribution cabinet on the sidewalk': 'العزل: من كبينة التوزيع على الرصيف',
    'PPE: Class 0 insulated gloves required': 'معدات الوقاية: قفازات عازلة من الفئة 0 إلزامية', 'Backfill: sand bed + warning tape': 'الردم: فرشة رملية + شريط تحذير',
    'My phone charges faster when I stand here. Is that bad?': 'جوالي يشحن أسرع لما أوقف هنا. هذا شي سيئ؟',
    'The cat walked past and now the cat is very awake.': 'القطوة مرّت من هنا، والحين صاحية زيادة عن اللزوم.',
    'Please be careful, habibi. It goes "tzzt".': 'انتبه الله يحفظك يا حبيبي. يسوّي «تززززت».',
    'Establish a safety perimeter with barriers': 'إقامة محيط أمان بالحواجز',
    'Identify the hazard from a safe distance': 'تحديد الخطر من مسافة آمنة', 'Flashlight on the cable from the edge. Do NOT climb down yet.': 'سلّط الكشاف على الكابل من الحافة. لا تنزل بعد!', 'Assess hazard': 'تقييم الخطر',
    'Live LV feeder, outer sheath torn, conductor exposed. Isolate before touching.': 'مغذٍّ منخفض الجهد مكهرب، غلافه الخارجي ممزّق والموصل مكشوف. اعزله قبل لمسه.',
    'Isolate the supply at the distribution cabinet': 'عزل التيار من كبينة التوزيع', 'Equip Insulated Gloves and hold Left Mouse at the cabinet.': 'البس القفازات العازلة واضغط مطوّلاً بزر الفأرة الأيسر عند الكبينة.', 'Isolate supply': 'عزل التيار',
    'Supply isolated and locked out. Cable is dead.': 'تم عزل التيار وقفله. الكابل غير مكهرب الآن.',
    'Climb down and splice the damaged cable': 'النزول ووصل الكابل التالف', 'Insulated Gloves + a Cable Repair Kit.': 'قفازات عازلة + طقم إصلاح كابلات.', 'Splice & sleeve': 'الوصل والتغليف',
    'Lay a protective sand bed and warning tape (1 bag)': 'فرش طبقة رمل واقية وشريط تحذير (كيس واحد)',
    'Restore power at the cabinet': 'إعادة التيار من الكبينة', 'Gloves on. Make sure nobody is in the trench.': 'البس القفازات وتأكد من خلوّ الخندق من الأشخاص.', 'Re-energize': 'إعادة التغذية',
    'Feeder re-energized. Splice holding.': 'عادت التغذية إلى المغذّي، والوصلة صامدة.',

    // ---------- mission: unstable excavation ----------
    'Unstable Excavation': 'حفرية غير مستقرة', 'Stabilise the excavation walls and pour a new footing': 'تثبيت جدران الحفرية وصبّ قاعدة جديدة',
    'A construction site has been abandoned, leaving an unstable excavation.': 'تُرك موقع إنشاء مهجوراً، مخلّفاً حفرية غير مستقرة.',
    'Developer went bankrupt mid-dig. The hole is now slowly eating the sidewalk.': 'أفلس المطوّر في منتصف الحفر، والحفرة الآن تبتلع الرصيف ببطء.',
    'Neighbours report the excavation walls "breathing". Probably soil movement. Probably.': 'يقول الجيران إن جدران الحفرية «تتنفّس». غالباً حركة تربة… غالباً.',
    'Depth: ~3.5 m, unsupported walls': 'العمق: نحو 3.5 م، جدران بلا تدعيم', 'Hazard: wall collapse while unsupported': 'خطر: انهيار الجدران قبل تدعيمها',
    'Materials: timber shoring, concrete': 'المواد: دعامات خشبية، خرسانة', 'Tools: welding kit for steel walers': 'العدة: عدة لحام للعوارض الحديدية',
    'Fence off the excavation with barriers': 'تسوير الحفرية بالحواجز',
    'Climb down and inspect the damaged walls': 'النزول وفحص الجدران المتضررة', 'Flashlight at each crack. Be quick — the walls are not supported.': 'الكشاف عند كل شق. أسرِع — الجدران غير مدعّمة.', 'Inspect crack': 'فحص الشق',
    'Probe the soil to identify the unstable layer': 'سبر التربة لتحديد الطبقة غير المستقرة', 'Measuring Tape (soil probe) at both markers.': 'شريط القياس (مسبار التربة) عند العلامتين.', 'Probe soil': 'سبر التربة',
    'Loose sandy fill (1.5 m) over soft clay. Shoring required before anything else.': 'ردم رملي مفكك (1.5 م) فوق طين ليّن. التدعيم مطلوب قبل أي شيء آخر.',
    'Clear the collapsed soil': 'إزالة التربة المنهارة', 'Shovel.': 'المجرفة.', 'Clear soil': 'إزالة التربة',
    'Install temporary timber shoring (4 supports)': 'تركيب تدعيم خشبي مؤقت (4 دعامات)', 'Carry Timber Supports; hold E at each wall marker.': 'احمل الدعامات الخشبية واضغط مطوّلاً على E عند كل علامة على الجدار.', 'Install shoring': 'تركيب الدعامة',
    'Walls shored. Collapse risk controlled.': 'تم تدعيم الجدران. خطر الانهيار تحت السيطرة.',
    'Weld steel walers across the shoring': 'لحام عوارض حديدية عبر الدعامات', 'Welding Kit. Hold Left Mouse at each joint.': 'عدة اللحام. اضغط مطوّلاً بزر الفأرة الأيسر عند كل وصلة.', 'Weld waler': 'لحام العارضة',
    'Pour the concrete footing (3 bags)': 'صبّ القاعدة الخرسانية (3 أكياس)', 'Carry concrete. Hold E to pour, release in the green band.': 'احمل الخرسانة. اضغط مطوّلاً على E للصب وحرّر في المنطقة الخضراء.', 'Pour concrete': 'صبّ الخرسانة',
    'Final stability check': 'الفحص النهائي للثبات', 'Measuring Tape at the edge.': 'شريط القياس عند الحافة.', 'Check movement': 'فحص الحركة',

    // ---------- mission: strange noises ----------
    'Strange Noises Beneath the Road': 'أصوات غريبة تحت الطريق', 'Find the source of the noises and seal whatever is down there': 'العثور على مصدر الأصوات وسدّ ما يوجد في الأسفل',
    'Residents report strange noises coming from beneath a road.': 'أبلغ السكان عن أصوات غريبة تصدر من تحت الطريق.',
    'Knocking from under the asphalt, every night after Maghrib. Caller insists the road "knocked back".': 'طَرْق من تحت الأسفلت كل ليلة بعد المغرب، ويصرّ المتصل على أن الطريق «ردّ الطَّرق».',
    'Multiple reports of scratching under the street. A cat refuses to cross it.': 'بلاغات متعددة عن خربشة تحت الشارع، وقطة ترفض عبوره.',
    'Possible cause: void / old service tunnel': 'السبب المحتمل: فراغ / نفق خدمات قديم', 'Caller note: "It knocks back."': 'ملاحظة المتصل: «إنه يردّ الطَّرق.»',
    'Previous crew report: [missing]': 'تقرير الطاقم السابق: [مفقود]', 'Recommended: flashlight, flares': 'يوصى بـ: كشاف، شعلات',
    'Every night it knocks three times. I knock back. Now it knocks FOUR times.': 'كل ليلة يطق ثلاث مرات. أطق عليه… والحين صار يطق أربع!',
    "My grandmother says don't dig after Maghrib. I am just saying what she says.": 'جدتي تقول لا تحفرون بعد المغرب. أنا بس أنقل كلامها.',
    'Yesterday a man from the water company came. Then his truck left. Without him.': 'أمس جاء رجّال من شركة المياه. بعدين راحت سيارته… بدونه.',
    'Listen at the crack': 'الإنصات عند الشق', 'Hold E at the crack.': 'اضغط مطوّلاً على E عند الشق.', 'Listen': 'إنصات',
    '...something knocked back.': '...شيءٌ ما ردّ الطَّرق.',
    'Break open the road surface': 'كسر سطح الطريق', 'Jackhammer or Pickaxe. Loud tools travel far underground.': 'الكسّارة الهوائية أو المعول. صوت العدة العالي ينتقل بعيداً تحت الأرض.',
    'Climb down and inspect the tunnel': 'النزول وفحص النفق', 'Flashlight. The note on the wall is worth reading (E).': 'الكشاف. الورقة على الجدار تستحق القراءة (E).', 'Inspect tunnel': 'فحص النفق',
    'Unit 07, your signal is... breaking... what is that sound?': 'الوحدة 07، إشارتك... تتقطّع... ما هذا الصوت؟',
    'Drive the creature back into its tunnel': 'طرد المخلوق إلى نفقه', 'It hates light: keep the Flashlight on it. Throw a flare with G. Get out of the pit if you must.': 'يكره الضوء: أبقِ الكشاف مسلّطاً عليه. ارمِ شعلة بزر G، واخرج من الحفرة إن اضطررت.',
    'Seal the tunnel with concrete (2 bags) — before it comes back': 'سدّ النفق بالخرسانة (كيسان) — قبل أن يعود', 'Carry concrete. Hold E at the tunnel; release in the green band.': 'احمل الخرسانة. اضغط مطوّلاً على E عند النفق وحرّر في المنطقة الخضراء.',
    "Unit 07, you're back. We lost you for a minute. Everything... fine down there?": 'الوحدة 07، عدت إلينا. فقدناك لدقيقة. هل كل شيء... على ما يرام هناك؟',

    // ---------- mission: missing watchman ----------
    'Missing Night Watchman': 'اختفاء الحارس الليلي', 'Find the missing watchman and seal both tunnels': 'العثور على الحارس المفقود وسدّ النفقين',
    'A night watchman at an abandoned excavation stopped answering his radio. Police asked for an engineer "who knows holes".': 'توقف حارس ليلي في حفرية مهجورة عن الرد على اللاسلكي، وطلبت الشرطة مهندساً «يفهم في الحُفر».',
    "Deep noises from an abandoned construction pit. The watchman's cabin door is open. His tea is still warm.": 'أصوات عميقة من حفرة إنشاءات مهجورة. باب غرفة الحارس مفتوح، وشايه ما زال دافئاً.',
    'PRIORITY: life safety': 'الأولوية: سلامة الأرواح', 'Two old service tunnels intersect this pit': 'نفقا خدمات قديمان يتقاطعان في هذه الحفرة',
    'Previous crew: refused to go back': 'الطاقم السابق: رفض العودة', 'Bring: concrete (4), flares, first-aid': 'أحضر: خرسانة (4)، شعلات، إسعافات أولية',
    "Find the watchman's last position": 'تحديد آخر موقع للحارس', 'Climb down. Hold E at the helmet.': 'انزل، واضغط مطوّلاً على E عند الخوذة.', 'Examine helmet': 'فحص الخوذة',
    "Watchman Saeed's helmet. Scratches on it. His radio is still on — only static.": 'خوذة الحارس سعيد، وعليها خدوش. جهازه اللاسلكي ما زال يعمل — تشويش فقط.',
    'Inspect both tunnels': 'فحص النفقين', 'Flashlight at each tunnel mouth.': 'الكشاف عند فتحة كل نفق.',
    'Unit 07... the seismograph at the depot just moved. Get out of there.': 'الوحدة 07... جهاز رصد الزلازل في المستودع تحرّك للتو. اخرج من هناك.',
    'Drive the Matriarch back into her tunnel': 'طرد الأم الكبرى إلى نفقها', 'Flashlight + flares (G). She is much tougher. Heal with H.': 'الكشاف + الشعلات (G). إنها أقوى بكثير. عالج نفسك بزر H.',
    'Seal the first tunnel (2 bags) — quickly': 'سدّ النفق الأول (كيسان) — بسرعة', 'Hold E at the tunnel, release in the green band.': 'اضغط مطوّلاً على E عند النفق وحرّر في المنطقة الخضراء.',
    "She's moving through the other tunnel!": 'إنها تتحرك عبر النفق الآخر!',
    'Drive her back again': 'طردها مرة أخرى', 'Light. Flares. Keep moving.': 'الضوء. الشعلات. لا تتوقف عن الحركة.',
    'Seal the second tunnel (2 bags)': 'سدّ النفق الثاني (كيسان)', 'Hold E at the tunnel.': 'اضغط مطوّلاً على E عند النفق.',
    "Seismograph is flat. Police found Saeed asleep in his cousin's car. He says he \"heard singing\". Come home, Unit 07.": 'جهاز الرصد هدأ تماماً. وجدت الشرطة سعيد نائماً في سيارة ولد عمه، ويقول إنه «سمع غناءً». عُد إلى المستودع يا الوحدة 07.',

    // ---------- interaction engine, events ----------
    'Fell into the excavation': 'السقوط في الحفرية', 'Electric shock — worked near a live cable': 'صعقة كهربائية — العمل قرب كابل مكهرب',
    'Vehicle collision at {v} km/h': 'اصطدام المركبة بسرعة {v} كم/س', 'Drove the truck into the excavation': 'قيادة الشاحنة إلى داخل الحفرية', 'Over-torqued a fitting': 'شدّ زائد على إحدى الوصلات',
    'THE MATRIARCH': 'الأم الكبرى', 'Something is coming out of the tunnel.': 'شيءٌ ما يخرج من النفق.',
    'She retreats into the dark... for now.': 'تتراجع إلى الظلام... حتى الآن.', 'It crawled back into the tunnel. Seal it — now!': 'زحف عائداً إلى النفق. اسدده — الآن!',
    'or': 'أو', 'LMB': 'زر الفأرة الأيسر',
    'Equip {t} ({k})': 'جهّز {t} ({k})', 'Get the {t} from the truck': 'أحضر {t} من الشاحنة', 'Requires {t} — buy it at the depot': 'يتطلب {t} — اشترِه من المستودع',
    'Need 1× {m} — take it from the truck (rear, E)': 'تحتاج 1× {m} — خذه من الشاحنة (الخلف، E)',
    'Hold {k} to build flow, release in the green band': 'اضغط مطوّلاً على {k} لزيادة التدفق، وحرّر في المنطقة الخضراء',
    'Hold {k} to build torque, release in the green band': 'اضغط مطوّلاً على {k} لرفع العزم، وحرّر في المنطقة الخضراء',
    'Hold {k}': 'اضغط مطوّلاً على {k}',
    'Perfect!': 'ممتاز!', 'Acceptable.': 'مقبول.', 'Too little — keep pouring.': 'قليل جداً — واصل الصبّ.', 'Too loose — try again.': 'غير مشدود كفاية — حاول مجدداً.',
    'Spilled! A whole bag wasted.': 'انسكب! ضاع كيس كامل.', 'Over-torqued! The fitting cracked — redo it.': 'شدّ زائد! تشقّقت الوصلة — أعد العمل.',
    'Good work, Unit 07. Submit the work order from your tablet when ready (Tab).': 'عمل جيد يا الوحدة 07. سلّم أمر العمل من جهازك اللوحي عندما تكون جاهزاً (Tab).',
    'All repair steps complete — submit the work order (Tab).': 'اكتملت جميع خطوات الإصلاح — سلّم أمر العمل (Tab).', 'Next: {s}': 'التالي: {s}',
    'On site, Unit 07. Park safe, beacon on, and unload what you need.': 'وصلت الموقع يا الوحدة 07. أوقف الشاحنة بأمان، شغّل الإنارة التحذيرية، ونزّل ما تحتاجه.',
    "You're at the location. Remember: cones before anything else.": 'أنت في الموقع. تذكّر: الأقماع قبل أي شيء.',
    'Arrived. Take what you need from the back of the truck.': 'وصلت. خذ ما تحتاجه من خلفية الشاحنة.',
    'ELECTRIC SHOCK! Isolate the supply before touching the cable.': 'صعقة كهربائية! اعزل التيار قبل لمس الكابل.',
    'The wall is shifting! Move away from the edges!': 'الجدار يتحرك! ابتعد عن الحواف!',

    // ---------- main loop / player ----------
    'Evening, Unit 07. Welcome to Al-Rimal Municipality, Engineer. Your truck is in the depot bay — citizens never sleep, so check your tablet (Tab).': 'مساء الخير يا الوحدة 07، وأهلاً بك في أمانة مدينة الرمال يا مهندس. شاحنتك في ساحة المستودع — المواطنون لا ينامون، فراجع جهازك اللوحي (Tab).',
    'Tools ride on your belt (1–6). Materials stay in the truck: walk to the tailgate and press E to load up.': 'العدة على حزامك (1–6). المواد تبقى في الشاحنة: اذهب إلى بابها الخلفي واضغط E للتحميل.',
    'Unit 07... did you just park IN the excavation? Tow truck fee is coming out of your pay. SAR 250.': 'الوحدة 07... هل أوقفت الشاحنة داخل الحفرية فعلاً؟ رسوم السطحة ستُخصم من راتبك: 250 ر.س.',
    'The tow driver says this is a first. It is not a compliment. SAR 250 deducted.': 'سائق السطحة يقول إنها أول مرة يرى هذا، وليس ذلك مديحاً. خُصم 250 ر.س.',
    'Something dragged you across the excavation floor. The crew found you on the sidewalk at dawn prayers, clutching your flashlight. The work order was returned to the queue. Medical leave: SAR 300.': 'شيءٌ ما جرّك على أرضية الحفرية. وجدك الطاقم على الرصيف وقت صلاة الفجر قابضاً على كشافك. أُعيد أمر العمل إلى قائمة الانتظار. الإجازة المرضية: 300 ر.س.',
    'The cable won. You woke up in the ambulance with very interesting hair. The work order was returned to the queue. Medical cost: SAR 300.': 'انتصر الكابل. استيقظت في سيارة الإسعاف بتسريحة شعر مثيرة للاهتمام. أُعيد أمر العمل إلى قائمة الانتظار. التكاليف الطبية: 300 ر.س.',
    'You blacked out on the job. A colleague drove you back to the depot. The work order was returned to the queue. Medical cost: SAR 300.': 'فقدت الوعي أثناء العمل وأعادك زميل إلى المستودع. أُعيد أمر العمل إلى قائمة الانتظار. التكاليف الطبية: 300 ر.س.',
    'Your flashlight is in the truck.': 'كشافك في الشاحنة.', 'No flares carried — take some from the truck.': 'لا تحمل شعلات — خذ بعضها من الشاحنة.',
    'First aid applied (+50).': 'تم تطبيق الإسعافات الأولية (+50).', 'No first-aid kit carried.': 'لا تحمل حقيبة إسعافات أولية.',
    'Stop the truck before getting out.': 'أوقف الشاحنة قبل النزول.',
    'Get in the truck': 'اركب الشاحنة', 'Truck storage — tools & materials': 'مخزن الشاحنة — العدة والمواد', 'Depot services — buy, upgrade, rest': 'خدمات المستودع — شراء، تطوير، استراحة',
    'Climb out (ladder)': 'الصعود للخارج (السلّم)', 'Climb down into the excavation': 'النزول إلى الحفرية', 'Read the note': 'قراءة الورقة', 'Press E': 'اضغط E',
    'A municipal memo from 1987, nailed to the wall: "DO NOT DIG AFTER MAGHRIB." Someone added in pen: "it knocks back". The rest of the page is clawed away.': 'مذكرة بلدية من عام 1987 مثبّتة على الجدار: «لا تحفروا بعد المغرب.» وأضاف أحدهم بالقلم: «إنه يردّ الطَّرق». أما بقية الصفحة فممزّقة بمخالب.',
    'You fell into the excavation. Use the ladder!': 'سقطت في الحفرية. استخدم السلّم!',

    // ---------- HUD ----------
    'Here': 'هنا', '{n} km': '{n} كم', '{n} m': '{n} م',
    'Current mission': 'المهمة الحالية', 'No active work order': 'لا يوجد أمر عمل نشط',
    '{n} reports waiting.': '{n} بلاغات بانتظارك.', '{n} report waiting.': 'بلاغ واحد بانتظارك.', 'Press {k} to open dispatch.': 'اضغط {k} لفتح البلاغات.',
    'Waiting for citizen reports… Drive around, restock at the depot.': 'بانتظار بلاغات المواطنين… تجوّل في المدينة أو تزوّد من المستودع.',
    'Reach the report location': 'الوصول إلى موقع البلاغ', 'Submit the work order (Tab)': 'تسليم أمر العمل (Tab)',
    'No injuries on site': 'بدون إصابات في الموقع', 'No vehicle damage': 'بدون أضرار للمركبة', 'Finish within {t}': 'الإنجاز خلال {t}',
    'Repair complete': 'اكتمل الإصلاح', 'On site': 'أنت في الموقع', 'Distance to site': 'المسافة إلى الموقع', 'Main objective': 'الهدف الرئيسي',
    '{a} of {b} tasks complete': 'أُنجزت {a} من {b} مهام', '+{n} completed': '+{n} مكتملة', '+{n} more': '+{n} متبقية',
    'Repair complete — press Tab to submit the work order': 'اكتمل الإصلاح — اضغط Tab لتسليم أمر العمل', 'Secondary objectives': 'أهداف ثانوية (اختيارية)',
    'By hand': 'يدوياً', 'Empty slot': 'خانة فارغة', 'Hands free — press 1–{n} to equip a tool': 'يداك فارغتان — اضغط 1–{n} لتجهيز أداة',
    'Hands free — materials are in the truck': 'يداك فارغتان — المواد في الشاحنة',
    'Engineer Lv {n}': 'مهندس · المستوى {n}', 'Rep {n}': 'السمعة {n}',
    'lights': 'الأنوار', 'beacon': 'الإنارة التحذيرية', 'horn': 'المنبه', 'exit': 'نزول',
    'dispatch': 'البلاغات', 'map': 'الخريطة', 'help': 'المساعدة', 'light': 'الإضاءة', 'flare': 'شعلة', 'first aid': 'إسعاف',
    'Waypoint reached.': 'وصلت إلى نقطة الوجهة.', 'Report site': 'موقع البلاغ', 'Waypoint': 'نقطة الوجهة', 'D': 'م', 'Close': 'إغلاق',

    // ---------- panels ----------
    'Reports ({n})': 'البلاغات ({n})', 'Work order': 'أمر العمل', 'Career': 'المسيرة المهنية',
    'No reports right now. New citizen reports arrive every minute or so.': 'لا توجد بلاغات حالياً. تصل بلاغات جديدة من المواطنين كل دقيقة تقريباً.',
    'Select a report to read it.': 'اختر بلاغاً لقراءته.', 'No active work order. Accept a report from the Reports tab.': 'لا يوجد أمر عمل نشط. اقبل بلاغاً من تبويب البلاغات.',
    'All repair steps complete.': 'اكتملت جميع خطوات الإصلاح.', 'Submit to close the work order and receive payment.': 'سلّم لإغلاق أمر العمل واستلام المستحقات.',
    'Current step hint:': 'تلميح الخطوة الحالية:', 'Submit work order': 'تسليم أمر العمل', 'Show on map': 'عرض على الخريطة',
    'Click again to abandon (−5 rep)': 'انقر مجدداً للتخلي (−5 سمعة)', 'Abandon': 'التخلي عن المهمة',
    'Rank': 'الرتبة', 'Municipal Engineer, level {n}': 'مهندس بلدي، المستوى {n}', 'Experience': 'الخبرة', '{xp} XP · {need} to level {n}': '{xp} نقطة خبرة · بقي {need} للمستوى {n}',
    'Balance': 'الرصيد', 'Reputation': 'السمعة', 'Work orders closed': 'أوامر العمل المنجزة',
    'Unlocks: L1 road collapse & strange noises · L2 water pipes & electrical · L3 unstable excavations · L4 the night-watchman case.': 'المهام حسب المستوى: م1 انهيار الطرق والأصوات الغريبة · م2 أنابيب المياه والكهرباء · م3 الحفريات غير المستقرة · م4 قضية الحارس الليلي.',
    'History': 'السجل', 'Order': 'الأمر', 'Type': 'النوع', 'Grade': 'التقدير', 'Paid': 'المدفوع', 'No closed work orders yet.': 'لا توجد أوامر عمل منجزة بعد.',
    'not owned': 'غير مملوكة', 'have {n}': 'لديك {n}', 'Report no.': 'رقم البلاغ', 'Location': 'الموقع', 'Reported': 'وقت البلاغ', 'Payment': 'المستحقات', 'up to {v}': 'حتى {v}',
    '{n} XP base': '{n} نقطة خبرة أساسية', 'Objective': 'الهدف', 'Note': 'ملاحظة', 'Previous crew report missing': 'تقرير الطاقم السابق مفقود',
    'Available information': 'المعلومات المتاحة', 'Tools': 'العدة', 'Materials': 'المواد', 'Finish current order first': 'أنهِ الأمر الحالي أولاً', 'Accept work order': 'قبول أمر العمل',
    'Active job': 'المهمة النشطة', 'Reports (by priority)': 'البلاغات (حسب الأولوية)', 'Depot (restock, upgrades)': 'المستودع (تزوّد، تطويرات)', 'You': 'أنت', 'Truck': 'الشاحنة',
    '<b>Click a report marker</b> to read it, or <b>click any road</b> to set a GPS waypoint.': '<b>انقر على علامة بلاغ</b> لقراءته، أو <b>انقر على أي طريق</b> لتحديد نقطة وجهة.',
    'Route to depot': 'مسار إلى المستودع', 'Clear waypoint': 'مسح نقطة الوجهة', 'Waypoint set: {n}': 'تم تحديد نقطة الوجهة: {n}',
    'On belt — click to stow': 'على الحزام — انقر لإرجاعها', 'Take 1': 'خذ 1', 'Return': 'إرجاع',
    'Load kit for current job': 'تحميل عدة المهمة الحالية', 'Return all materials': 'إرجاع كل المواد',
    'Tool belt <b>{a}/{b}</b>. Keys 1–{b} switch tools.': 'حزام العدة <b>{a}/{b}</b>. المفاتيح 1–{b} لتبديل الأدوات.', 'In the truck': 'في الشاحنة',
    'Every owned tool is on your belt.': 'كل أدواتك على حزامك.', 'Carrying <b>{a}/{b}</b> · truck holds <b>{c}/{d}</b>': 'تحمل <b>{a}/{b}</b> · في الشاحنة <b>{c}/{d}</b>',
    'Material': 'المادة', 'Carried': 'محمولة',
    'Kit loaded, but short on: {list}': 'تم تحميل العدة، لكن ينقصك: {list}', ', ': '، ', '(hands full — make another trip)': '(يداك ممتلئتان — قم برحلة أخرى)', '(restock at the depot)': '(تزوّد من المستودع)',
    'Kit loaded for the next steps.': 'تم تحميل العدة للخطوات التالية.',
    'Truck & gear upgrades': 'تطويرات الشاحنة والمعدات', 'Crew room': 'استراحة الطاقم',
    'Truck storage <b>{a}/{b}</b> · Balance <b>{m}</b>': 'مخزن الشاحنة <b>{a}/{b}</b> · الرصيد <b>{m}</b>',
    'Price': 'السعر', 'In truck': 'في الشاحنة', 'Owned': 'مملوكة', 'Unlocks at level {n}': 'تُفتح في المستوى {n}',
    'Upgrade': 'التطوير', 'Level': 'المستوى', 'Cost': 'التكلفة', 'Maxed': 'الحد الأقصى', 'Buy': 'شراء',
    'Tea, dates and a working air conditioner. Rest to restore full health and stamina. The crew also re-parks your truck in the bay.': 'شاي وتمر ومكيّف يعمل. استرح لاستعادة صحتك وطاقتك بالكامل، وسيعيد الطاقم إيقاف شاحنتك في الساحة.',
    'Rest (free)': 'استراحة (مجاناً)', 'Your progress is saved automatically after every work order and purchase.': 'يُحفظ تقدّمك تلقائياً بعد كل أمر عمل وكل عملية شراء.',
    'Quality': 'الجودة', 'Time': 'الوقت', 'Safety': 'السلامة', 'No damage': 'بلا أضرار',
    '+{xp} XP · +{rep} reputation': '+{xp} نقطة خبرة · +{rep} سمعة', 'Promoted to level {n}! New report types and tools unlocked.': 'تمت ترقيتك إلى المستوى {n}! فُتحت أنواع بلاغات وأدوات جديدة.',
    'Time on job': 'مدة العمل', '{m}m {s}s (par {p}m)': '{m} د {s} ث (المعيار {p} د)', 'Materials used': 'المواد المستخدمة', '{a} units (ideal {b})': '{a} وحدات (المثالي {b})',
    'Overall': 'الإجمالي', 'Inspector notes': 'ملاحظات المفتش', 'Inspector notes: clean job. No incidents.': 'ملاحظات المفتش: عمل نظيف، بلا حوادث.', 'Back to work': 'العودة إلى العمل',
    'Settings': 'الإعدادات', 'Language': 'اللغة', 'Volume': 'مستوى الصوت',
    'Tip: missing a tool? Walk to the back of the truck and press E. Missing a material? The depot (green D on the map) sells everything.': 'نصيحة: تنقصك أداة؟ اذهب إلى خلفية الشاحنة واضغط E. تنقصك مادة؟ المستودع (حرف «م» الأخضر على الخريطة) يبيع كل شيء.',
    'Resume': 'استئناف', 'Click again: erase career': 'انقر مجدداً: حذف المسيرة', 'Continue': 'متابعة',
    'Route set to the depot.': 'تم تحديد المسار إلى المستودع.', '{t} purchased and stored in the truck.': 'تم شراء «{t}» وتخزينها في الشاحنة.', '{u} installed.': 'تم تركيب «{u}».',
    'Rested. Health restored.': 'استرحت واستعدت صحتك.',

    // ---------- places ----------
    'Maintenance depot': 'مستودع الصيانة', 'Outskirts': 'الضواحي',
    'Al-Ward Tower Site (abandoned)': 'موقع برج الورد (مهجور)', 'Old Al-Waha Works (abandoned)': 'أعمال الواحة القديمة (مهجورة)',
  };
  const DIST = { 'Al-Nakheel': 'النخيل', 'Al-Yasmin': 'الياسمين', 'Al-Rawdah': 'الروضة', 'Al-Murjan': 'المرجان', 'Al-Manar': 'المنار', 'Al-Sahel': 'الساحل', 'Al-Waha': 'الواحة', 'Al-Qamar': 'القمر' };
  G.AR = AR;

  G.t = (s, p) => {
    if (s == null) return '';
    s = String(s);
    let r = G.lang === 'ar' && AR[s] !== undefined ? AR[s] : s;
    if (p) r = r.replace(/\{(\w+)\}/g, (m, k) => (p[k] !== undefined ? p[k] : m));
    return r;
  };
  // street names come from the city itself (world.js keeps both languages)
  G.streetName = (k, horiz) => { const W = G.World; return G.lang === 'ar' ? (horiz ? W.HA : W.VA)[k] : (horiz ? W.H : W.V)[k]; };
  function street(en) {
    const W = G.World; if (!W || !W.H) return en;
    let i = W.H.indexOf(en); if (i >= 0) return W.HA[i];
    i = W.V.indexOf(en); if (i >= 0) return W.VA[i];
    return G.t(en);
  }
  // place descriptions are stored in English ("X St, between Y & Z"); render them in the current language
  G.place = (s) => {
    if (!s || G.lang !== 'ar') return s || '';
    const b = s.match(/^(.*), between (.*) & (.*)$/); if (b) return `${street(b[1])}، بين ${street(b[2])} و${street(b[3])}`;
    const d = s.match(/^(.*) District$/); if (d) return 'حي ' + (DIST[d[1]] || d[1]);
    return street(s);
  };

  // controls table (title screen + pause)
  G.CONTROLS = [['WASD', 'Walk / drive'], ['Shift', 'Run'], ['Mouse', 'Look (click the game to capture; or hold right mouse)'], ['E', 'Interact: truck door, tailgate storage, ladder, depot, hand tasks'],
    ['Left mouse', 'Use the equipped tool (hold)'], ['1–6 / Q', 'Switch tool / holster'], ['F', 'Flashlight on/off'], ['G', 'Throw a road flare'], ['H', 'First-aid kit (on foot) · Horn (driving)'],
    ['Tab', 'Dispatch tablet: reports, work order, submit'], ['M', 'City map & navigation'], ['L / B', 'Headlights / beacon (driving)'], ['Space', 'Jump / handbrake'], ['Esc', 'Pause & help']];
  G.controlsHtml = () => G.CONTROLS.map(([k, v]) => `<span><kbd>${G.U.esc(G.t(k))}</kbd></span><span>${G.U.esc(G.t(v))}</span>`).join('');

  G.applyStatic = () => {
    const h = document.documentElement;
    h.lang = G.lang; h.dir = G.lang === 'ar' ? 'rtl' : 'ltr';
    document.querySelectorAll('[data-t]').forEach((el) => { el.textContent = G.t(el.dataset.t); });
    const cg = document.getElementById('ctrlGrid'); if (cg) cg.innerHTML = G.controlsHtml();
    document.querySelectorAll('#langTitle button').forEach((b) => b.classList.toggle('on', b.dataset.lang === G.lang));
  };
  G.setLang = (l) => {
    if (l !== 'ar' && l !== 'en') return;
    G.lang = l;
    try { localStorage.setItem('hafriyat_lang', l); } catch (e) {}
    G.applyStatic();
    if (G.Game && G.Game.titleText) G.Game.titleText();
    if (G.UI && G.UI.relang) G.UI.relang();
  };
  document.querySelectorAll('#langTitle button').forEach((b) => b.addEventListener('click', () => G.setLang(b.dataset.lang)));
  G.applyStatic();
})();
