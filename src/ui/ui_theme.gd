class_name UiTheme
extends RefCounted

const COL_BG: Color = Color("#0D1117")
const COL_PANEL: Color = Color("#171D26")
const COL_PANEL_ALT: Color = Color("#212936")
const COL_BORDER: Color = Color("#8C6B43")
const COL_BORDER_DIM: Color = Color("#46423A")
const COL_TEXT: Color = Color("#EFE7D6")
const COL_MUTED: Color = Color("#A89F8F")

const COL_KINETIC: Color = Color("#68B5E8")
const COL_THERMAL: Color = Color("#FF7A3D")
const COL_GRAVITY: Color = Color("#A78BFA")
const COL_UNIVERSAL: Color = Color("#D6CFC2")
const COL_FORM: Color = Color("#C2B8A3")

const COL_DANGER: Color = Color("#E5484D")
const COL_TARGET: Color = Color("#34D399")
const COL_CRITICAL: Color = Color("#F59E0B")
const COL_OVERDRIVE: Color = Color("#D93829")
const COL_GOLD: Color = Color("#F2A83B")
const COL_FOCUS: Color = Color("#F2A83B")


# Bundled OFL Chinese fonts (Noto Sans SC). Never depend on host /System/Library/Fonts paths:
# macOS 15 moved PingFang out of /System/Library/Fonts, and SystemFont then fed FreeType an empty path.
const FONT_REGULAR_PATH: String = "res://assets/fonts/NotoSansSC-Regular.otf"
const FONT_BOLD_PATH: String = "res://assets/fonts/NotoSansSC-Bold.otf"
const SYSTEM_FALLBACK_NAMES: Array[String] = ["PingFang SC", "Hiragino Sans GB", "Heiti SC", "STHeiti", "Arial Unicode MS"]

static var _font_regular: Font = null
static var _font_bold: Font = null
static var _system_fallbacks: Array[Font] = []
static var _system_fallbacks_ready: bool = false


## Regular UI font: bundled Noto Sans SC, then validated system fonts, then the engine fallback.
static func get_ui_font() -> Font:
	if _font_regular == null:
		_font_regular = _load_bundled_font(FONT_REGULAR_PATH)
	return _font_regular


static func get_ui_font_bold() -> Font:
	if _font_bold == null:
		_font_bold = _load_bundled_font(FONT_BOLD_PATH)
		if _font_bold == null:
			_font_bold = get_ui_font()
	return _font_bold


static func _load_bundled_font(path: String) -> Font:
	var f: Font = null
	if ResourceLoader.exists(path):
		f = ResourceLoader.load(path) as Font
	if f != null:
		if f is FontFile:
			(f as FontFile).allow_system_fallback = false
		return f
	var fbs: Array[Font] = _get_system_fallbacks()
	push_warning("UiTheme: bundled font missing: %s" % path)
	if not fbs.is_empty():
		return fbs[0]
	return ThemeDB.fallback_font


## Only system fonts whose resolved file really exists are used (never an empty / missing path).
static func _get_system_fallbacks() -> Array[Font]:
	if _system_fallbacks_ready:
		return _system_fallbacks
	_system_fallbacks_ready = true
	if DisplayServer.get_name() == "headless":
		return _system_fallbacks
	for fam: String in SYSTEM_FALLBACK_NAMES:
		var p: String = OS.get_system_font_path(fam)
		if p == "" or not FileAccess.file_exists(p):
			continue
		var ff: FontFile = FontFile.new()
		if ff.load_dynamic_font(p) == OK:
			ff.allow_system_fallback = false
			_system_fallbacks.append(ff)
			break
	return _system_fallbacks


static func build_theme() -> Theme:
	var th: Theme = Theme.new()
	th.default_font = get_ui_font()
	th.default_font_size = 14
	th.set_font("font", "Button", get_ui_font_bold())

	th.set_color("font_color", "Label", COL_TEXT)
	th.set_color("font_color", "Button", COL_TEXT)
	th.set_color("font_hover_color", "Button", Color("#FFF8EB"))
	th.set_color("font_pressed_color", "Button", Color("#FFF8EB"))
	th.set_color("font_focus_color", "Button", Color("#FFF8EB"))
	th.set_color("font_disabled_color", "Button", Color("#6B665D"))

	th.set_stylebox("panel", "PanelContainer", make_forge_panel(0.90, COL_BORDER, 8))
	th.set_stylebox("normal", "Button", make_brass_button(Color("#1D232E"), Color("#6C5639"), 7))
	th.set_stylebox("hover", "Button", make_brass_button(Color("#2F261B"), COL_GOLD, 7))
	th.set_stylebox("pressed", "Button", make_brass_button(Color("#443018"), COL_GOLD, 7))
	th.set_stylebox("focus", "Button", make_brass_button(Color("#2D251C"), COL_GOLD, 7))
	th.set_stylebox("disabled", "Button", make_box(Color("#11151D"), Color("#343330"), 1, 7, 10, 5))

	var pb_bg: StyleBoxFlat = make_box(Color("#090C11"), Color("#4B4236"), 1, 4, 0, 0)
	var pb_fill: StyleBoxFlat = make_box(Color("#2EA075"), Color("#2EA075"), 0, 4, 0, 0)
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fill)
	th.set_color("font_color", "ProgressBar", COL_TEXT)
	return th


static func make_box(
	bg: Color,
	border: Color,
	border_w: int = 2,
	radius: int = 8,
	pad_h: int = 8,
	pad_v: int = 6
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


static func make_forge_panel(
	alpha: float = 0.88,
	border_col: Color = COL_BORDER,
	radius: int = 8,
	pad_h: int = 10,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_box(Color(0.08, 0.10, 0.14, alpha), border_col, 1, radius, pad_h, pad_v)
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


static func make_brass_button(
	bg: Color,
	border: Color,
	radius: int = 7,
	pad_h: int = 10,
	pad_v: int = 5
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_box(bg, border, 1, radius, pad_h, pad_v)
	sb.border_width_bottom = 2
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0.0, 1.0)
	return sb


static func make_pill_badge(bg: Color, border: Color, pad_h: int = 7, pad_v: int = 2) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_box(bg, border, 1, 10, pad_h, pad_v)
	return sb


static func make_tooltip_box(border_col: Color = COL_BORDER) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_box(Color(0.06, 0.08, 0.11, 0.96), border_col, 2, 8, 10, 8)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0.0, 4.0)
	return sb


static func format_card_compact_desc(cdef: Dictionary) -> String:
	var raw: String = str(cdef.get("desc", "")).strip_edges()
	var prefixes: Array[String] = [
		"通用·消耗：", "状态·消耗：", "通用：", "热能：", "动能：", "重力：",
	]
	for p: String in prefixes:
		if raw.begins_with(p):
			raw = raw.substr(p.length())
			break
	# Remove verbose example parentheses on compact card face
	var ex_idx: int = raw.find("（例：")
	if ex_idx >= 0:
		var end_idx: int = raw.find("）", ex_idx)
		if end_idx >= 0:
			raw = raw.left(ex_idx) + raw.substr(end_idx + 1)
	raw = raw.replace("；按主元素附加效果。", "；按主元素附加。")
	raw = raw.replace("按主元素附加击退/点燃铺火/削盾铺井。", "按元素击退/点燃/铺井")
	raw = raw.replace("额外点燃 1 回合。", "额外点燃1T。")
	raw = raw.replace("（遇氧或叠火直接触发反应/升阶）", "(遇氧爆燃/叠火升熔岩)")
	raw = raw.replace("（无盾目标 +50%）", "(无盾+50%)")
	raw = raw.replace("（目标在井内则翻倍）", "(井内翻倍)")
	raw = raw.replace("（单场限 1 次）", "(限1次)")
	return raw.strip_edges()


static func extract_keywords(cdef: Dictionary, mutations: Array[String], gd: GameData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	var desc: String = str(cdef.get("desc", ""))
	var ops_txt: String = JSON.stringify(cdef.get("ops", []))
	var check_blob: String = desc + " " + ops_txt

	var add_kw: Callable = func(key: String, title: String, col: Color, body: String) -> void:
		if not seen.has(key):
			seen[key] = true
			out.append({ "title": title, "color": col, "desc": body })

	if check_blob.contains("overload") or check_blob.contains("过载"):
		add_kw.call("overload", "过载 / 临界 / 狂暴", COL_CRITICAL, "60% 临界增伤(+35%/反应+50%)；满 100% 触发失控狂暴：伤×2、全牌-1费，但碎盾且受伤×2。")
	if check_blob.contains("burn") or check_blob.contains("点燃"):
		add_kw.call("burn", "点燃", COL_THERMAL, "敌方回合初受到持续灼烧；可被「爆燃」引爆或被位移拖出火势助推。")
	if check_blob.contains("fire") or check_blob.contains("火格") or check_blob.contains("铺火"):
		add_kw.call("fire", "火格 / 熔岩 / 爆燃", COL_THERMAL, "叠火升熔岩(800真伤)；遇氧气立刻触发爆燃(1000真伤+溅射500)。")
	if check_blob.contains("oxygen") or check_blob.contains("氧气"):
		add_kw.call("oxygen", "压缩氧气", Color("#38BDF8"), "无直接伤害，遇火格或点燃即爆燃消耗氧气。")
	if check_blob.contains("gravity_well") or check_blob.contains("重力井"):
		add_kw.call("well", "重力井 / 奇点井", COL_GRAVITY, "踏入急停并压伤、禁位移、受重力伤×150%；叠井升奇点井。")
	if check_blob.contains("accel_rail") or check_blob.contains("加速轨"):
		add_kw.call("rail", "加速轨 / 超导轨", COL_KINETIC, "被推拉踏上额外滑行 +1 格；叠放升超导轨(+2 格并附加 300 伤)。")
	if check_blob.contains("emp_field") or check_blob.contains("干扰场"):
		add_kw.call("emp_field", "干扰场", Color("#7C6EF8"), "站立其上回合初 EP -1（至少留 1 EP）且受击易伤 +20%；敌我双向生效。")
	if check_blob.contains("move_to_tile") or check_blob.contains("前压"):
		add_kw.call("move_to_tile", "自由换位 / 前压", COL_TARGET, "2D 任意空位换位；若移动后距最近敌人更近，本回合下张攻击牌获得额外增伤。")
	if check_blob.contains("weaken") or check_blob.contains("虚弱"):
		add_kw.call("weaken", "虚弱", Color("#FCD34D"), "目标造成的攻击伤害降低 30%。")
	if check_blob.contains("rewrite_weather") or check_blob.contains("星象"):
		add_kw.call("weather", "星象超频", COL_GOLD, "改写为当前相同星象时，触发 2 回合超频强化形态。")
	if bool(cdef.get("exhaust", false)):
		add_kw.call("exhaust", "消耗", COL_DANGER, "打出后移出本场战斗循环，进入消耗堆。")
	if check_blob.contains("summon") or check_blob.contains("召唤"):
		add_kw.call("summon", "轨道召唤 (上限2)", COL_GOLD, "悬浮于我方轨道，每回合初自动触发效果；超出上限替换最早单位。")

	if gd != null:
		for mid: String in mutations:
			var mdef: Dictionary = gd.get_mutation(mid)
			add_kw.call("mut_" + mid, "变异·%s" % str(mdef.get("name", mid)), Color("#FDE68A"), str(mdef.get("desc", "")))
	return out


static func element_color(elem: String) -> Color:
	if elem == "kinetic":
		return COL_KINETIC
	if elem == "thermal":
		return COL_THERMAL
	if elem == "gravity":
		return COL_GRAVITY
	if elem == "form":
		return COL_FORM
	return COL_UNIVERSAL


static func element_cn(elem: String) -> String:
	if elem == "kinetic":
		return "动能"
	if elem == "thermal":
		return "热能"
	if elem == "gravity":
		return "重力"
	if elem == "form":
		return "形态"
	return "通用"


static func category_cn(cat: String) -> String:
	match cat:
		"attack":
			return "攻击"
		"defense":
			return "防御"
		"buff":
			return "增幅"
		"special":
			return "特殊"
		"summon":
			return "召唤"
		"status":
			return "状态"
		_:
			return cat


static func range_cn(rng: String) -> String:
	match rng:
		"close":
			return "近距1-2"
		"mid":
			return "中距1-4"
		"global":
			return "全图"
		_:
			return rng


static func tile_badge_text(te: Dictionary) -> String:
	var kind: String = str(te.get("kind", ""))
	if kind == "":
		return ""
	var turns: int = int(te.get("turns", 0))
	var tier: int = int(te.get("tier", 1))
	if bool(te.get("molten_cage", false)):
		var bonus: int = int(te.get("cage_bonus_dmg", 0))
		return "熔核囚笼 %dT (+%d)" % [turns, bonus]
	match kind:
		"fire":
			return "火格 %dT" % turns
		"lava":
			return "熔岩 %dT" % turns
		"oxygen":
			return "高压氧 %dT" % turns if tier >= 2 else "氧气 %dT" % turns
		"gravity_well":
			return "重力井 %dT" % turns
		"singularity_well":
			return "奇点井 %dT" % turns
		"accel_rail":
			return "超导轨 %dT" % turns if tier >= 2 else "加速轨 %dT" % turns
		"emp_field":
			return "干扰 %dT" % turns
		_:
			return "%s %dT" % [kind, turns]


static func tile_badge_color(te: Dictionary) -> Color:
	var kind: String = str(te.get("kind", ""))
	if bool(te.get("molten_cage", false)):
		return Color("#F97316")
	match kind:
		"fire", "lava":
			return COL_THERMAL
		"oxygen":
			return Color("#38BDF8")
		"gravity_well", "singularity_well":
			return COL_GRAVITY
		"accel_rail":
			return COL_KINETIC
		"emp_field":
			return Color("#7C6EF8")
		_:
			return COL_MUTED


static func phase_bonus_cn(bonus_id: String) -> String:
	match bonus_id:
		"momentum":
			return "冲量(位移+1/撞伤×2)"
		"flare":
			return "燃跃(下击铺火)"
		"collapse_shift":
			return "塌缩(下击无视盾)"
		_:
			return "无"


static func status_cn(status_key: String, info: Dictionary = {}) -> String:
	var val: int = int(info.get("value", 0))
	var turns: int = int(info.get("turns", 0))
	var t_suf: String = (" %dT" % turns) if turns > 0 else ""
	match status_key:
		"emp_vuln":
			var pct: int = val if val > 0 else 20
			return "干扰易伤+%d%%%s" % [pct, t_suf]
		"burn_mult_turn":
			var bpct: int = val if val > 0 else 50
			return "灼烧增幅+%d%%%s" % [bpct, t_suf]
		"next_thermal_extra_turn":
			var ex: int = val if val > 0 else 1
			return "热能延燃+%dT%s" % [ex, t_suf]
		"anchor_self":
			return "稳态锚定%s" % t_suf
		"burn":
			return ("点燃%d%s" % [val, t_suf]) if val > 0 else ("点燃%s" % t_suf)
		"weaken":
			return "虚弱-30%%%s" % t_suf
		"collapse":
			return ("坍缩×%d" % maxi(1, val)) + t_suf
		"dodge":
			return "闪避%d" % maxi(1, val)
		"overload":
			return "过载"
		"overdrive":
			return "失控狂暴"
		_:
			return "状态增益%s" % t_suf


static func status_icon_id(status_key: String) -> String:
	match status_key:
		"emp_vuln", "emp", "emp_field":
			return "stat_emp"
		"burn", "burn_mult_turn", "next_thermal_extra_turn":
			return "stat_burn"
		"anchor_self", "resist":
			return "stat_resist"
		"weaken", "weak":
			return "stat_weak"
		"dodge":
			return "stat_dodge"
		"overload", "overdrive":
			return "stat_overload"
		"collapse":
			return "tile_gravity_well"
		"shield":
			return "stat_shield"
		"ep":
			return "stat_ep"
		"hp":
			return "stat_hp"
	return "stat_resist"


static func summon_cn(summon_id: String) -> String:
	match summon_id:
		"ember_furnace":
			return "余烬炉"
		"sentry_drone":
			return "哨兵机"
		"gravity_beacon":
			return "重力信标"
		_:
			return summon_id


static func weather_badge_color(wid: String) -> Color:
	if wid.begins_with("hyper_") or wid == "solar_storm" or wid == "tempest" or wid == "event_horizon" or wid == "absolute_zero" or wid == "prism_aurora":
		return COL_GOLD
	match wid:
		"heatwave", "rich_oxygen":
			return COL_THERMAL
		"gale":
			return COL_KINETIC
		"heavy_gravity":
			return COL_GRAVITY
		"cold_snap":
			return Color("#60A5FA")
		"aurora":
			return Color("#F472B6")
		_:
			return COL_MUTED


static func weather_short_tag(wdef: Dictionary) -> String:
	var mults: Dictionary = wdef.get("element_mult_pct", {}) as Dictionary
	var k: int = int(roundf(float(mults.get("kinetic", 100))))
	var t: int = int(roundf(float(mults.get("thermal", 100))))
	var g: int = int(roundf(float(mults.get("gravity", 100))))
	var wid: String = str(wdef.get("id", ""))
	if wid == "calm" or wid == "hyper_calm":
		return "抽+%d" % int(roundf(float(wdef.get("bonus_draw", 1))))
	if wid == "cold_snap" or wid == "absolute_zero":
		return "散热/EP-1"
	if wid == "aurora" or wid == "prism_aurora":
		return "0费切态"
	var parts: Array[String] = []
	if t >= 150:
		parts.append("热×%.1f" % (float(t) / 100.0))
	if k >= 150:
		parts.append("动×%.1f" % (float(k) / 100.0))
	if g >= 150:
		parts.append("重×%.1f" % (float(g) / 100.0))
	return " ".join(parts) if not parts.is_empty() else "常规"
