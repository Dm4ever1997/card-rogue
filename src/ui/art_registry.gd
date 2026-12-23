class_name ArtRegistry
extends RefCounted

const FRAME_SOCKETS: Dictionary = {
	"attack": {
		"cavity": Rect2(0.115, 0.078, 0.770, 0.405),
		"cost": Rect2(0.045, 0.032, 0.215, 0.145),
		"name": Rect2(0.160, 0.478, 0.680, 0.082),
		"desc": Rect2(0.105, 0.592, 0.790, 0.335),
	},
	"defense": {
		"cavity": Rect2(0.138, 0.125, 0.724, 0.395),
		"cost": Rect2(0.035, 0.040, 0.220, 0.145),
		"name": Rect2(0.150, 0.525, 0.700, 0.085),
		"desc": Rect2(0.110, 0.640, 0.780, 0.258),
	},
	"special": {
		"cavity": Rect2(0.105, 0.098, 0.790, 0.395),
		"cost": Rect2(0.035, 0.025, 0.220, 0.145),
		"name": Rect2(0.150, 0.512, 0.700, 0.072),
		"desc": Rect2(0.110, 0.610, 0.780, 0.295),
	},
	"rare": {
		"cavity": Rect2(0.095, 0.120, 0.810, 0.415),
		"cost": Rect2(0.035, 0.032, 0.215, 0.140),
		"name": Rect2(0.170, 0.538, 0.660, 0.072),
		"desc": Rect2(0.105, 0.635, 0.790, 0.275),
	},
	"status": {
		"cavity": Rect2(0.115, 0.078, 0.770, 0.455),
		"cost": Rect2(0.042, 0.024, 0.215, 0.140),
		"name": Rect2(0.130, 0.542, 0.740, 0.078),
		"desc": Rect2(0.105, 0.642, 0.790, 0.270),
	},
}

const CARD_ART_ALIASES: Dictionary = {
	"tactical_dash": "phase_blink",
	"forward_lunge": "rocket_punch",
}

static var _tex_cache: Dictionary[String, Texture2D] = {}
static var _frame_layout_loaded: bool = false
static var _frame_cavities: Dictionary[String, Rect2] = {}
static var _unit_layout_loaded: bool = false
static var _unit_layout: Dictionary = {}
static var _avatar_cache: Dictionary[String, Texture2D] = {}


## Square portrait crop (head / upper body) of a unit cut-out, used by the top unit info bar.
static func get_unit_avatar(kind: String, def_id: String) -> Texture2D:
	var key: String = "%s:%s" % [kind, def_id]
	if _avatar_cache.has(key):
		return _avatar_cache[key]
	var base: Texture2D = get_unit_texture(kind, def_id)
	if base == null:
		return null
	var sz: Vector2 = base.get_size()
	if sz.x <= 0.0 or sz.y <= 0.0:
		return base
	var side: float = minf(sz.x, sz.y) * (0.46 if sz.y >= sz.x else 0.64)
	var at: AtlasTexture = AtlasTexture.new()
	at.atlas = base
	at.region = Rect2((sz.x - side) * 0.5, sz.y * 0.02, side, side)
	_avatar_cache[key] = at
	return at


static func _load_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null and FileAccess.file_exists(res_path):
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[res_path] = tex
	return tex


static func _ensure_frame_layout_loaded() -> void:
	if _frame_layout_loaded:
		return
	_frame_layout_loaded = true
	var json_path: String = "res://assets/art/ui/frame_layout.json"
	if not FileAccess.file_exists(json_path):
		return
	var f: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		return
	var raw_txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw_txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var dict: Dictionary = parsed as Dictionary
	var bleed: float = 0.015
	for key_var: Variant in dict.keys():
		var ft: String = str(key_var)
		var entry: Variant = dict[key_var]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var entry_dict: Dictionary = entry as Dictionary
		var cn_var: Variant = entry_dict.get("cavity_norm", {})
		if typeof(cn_var) != TYPE_DICTIONARY:
			continue
		var cn: Dictionary = cn_var as Dictionary
		var lx: float = clampf(float(cn.get("left", 0.12)) - bleed, 0.0, 1.0)
		var ty: float = clampf(float(cn.get("top", 0.10)) - bleed, 0.0, 1.0)
		var rx: float = clampf(float(cn.get("left", 0.12)) + float(cn.get("width", 0.75)) + bleed, 0.0, 1.0)
		var by: float = clampf(float(cn.get("top", 0.10)) + float(cn.get("height", 0.38)) + bleed, 0.0, 1.0)
		_frame_cavities[ft] = Rect2(lx, ty, maxf(0.1, rx - lx), maxf(0.1, by - ty))


static func get_backdrop_for_encounter(gd: GameData, encounter_id: String, backdrop_override: String = "") -> Texture2D:
	if backdrop_override != "":
		var ov_path: String = backdrop_override if backdrop_override.begins_with("res://") else ("res://assets/prologue/battle_bg/%s.png" % backdrop_override)
		var ov_tex: Texture2D = _load_tex(ov_path)
		if ov_tex != null:
			return ov_tex
	var edef: Dictionary = gd.get_encounter(encounter_id) if gd != null else {}
	var zone: int = int(roundf(float(edef.get("zone", 1))))
	var pool: String = str(edef.get("weather_pool", ""))
	if zone == 1:
		return _load_tex("res://assets/art/backgrounds/bg_zone1_dock_2d.png")
	if zone == 2 and pool == "zone_2_thermal":
		return _load_tex("res://assets/art/backgrounds/bg_zone2_smelter_2d.png")
	if zone == 2:
		return _load_tex("res://assets/art/backgrounds/bg_zone2_gale_shaft_2d.png")
	return _load_tex("res://assets/art/backgrounds/bg_zone3_arbiter_2d.png")


static func get_unit_texture(kind: String, def_id: String) -> Texture2D:
	if kind == "player":
		return _load_tex("res://assets/art/units/unit_player_417.png")
	if kind == "obstacle":
		return _load_tex("res://assets/art/units/obstacle_%s.png" % def_id)
	if kind == "summon":
		return _load_tex("res://assets/art/units/summon_%s.png" % def_id)
	return _load_tex("res://assets/art/units/%s.png" % def_id)


static func get_unit_meta(kind: String, def_id: String) -> Dictionary:
	if not _unit_layout_loaded:
		_unit_layout_loaded = true
		var path: String = "res://assets/art/units/unit_layout.json"
		if FileAccess.file_exists(path):
			var f: FileAccess = FileAccess.open(path, FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if typeof(parsed) == TYPE_DICTIONARY:
					_unit_layout = parsed as Dictionary
	var key: String = def_id
	if kind == "player":
		key = "unit_player_417"
	elif kind == "obstacle":
		key = "obstacle_%s" % def_id
	elif kind == "summon":
		key = "summon_%s" % def_id
	if _unit_layout.has(key) and typeof(_unit_layout[key]) == TYPE_DICTIONARY:
		return _unit_layout[key] as Dictionary
	return { "aspect": 0.78, "foot_row_norm": 0.985 }


static func get_hud_texture(hud_name: String) -> Texture2D:
	return _load_tex("res://assets/art/ui/%s_cutout.png" % hud_name)


static func get_card_frame_texture(frame_type: String) -> Texture2D:
	var ft: String = frame_type if FRAME_SOCKETS.has(frame_type) else "attack"
	return _load_tex("res://assets/art/ui/card_frame_%s_cutout.png" % ft)


static func get_icon_texture(icon_id: String) -> Texture2D:
	if icon_id == "":
		return null
	return _load_tex("res://assets/icons/%s.png" % icon_id)


static func get_element_icon(elem: String) -> Texture2D:
	match elem:
		"kinetic":
			return get_icon_texture("elem_kinetic")
		"thermal":
			return get_icon_texture("elem_thermal")
		"gravity":
			return get_icon_texture("elem_gravity")
	return null


static func get_intent_icon(kind: String) -> Texture2D:
	match kind:
		"attack", "attack_ff":
			return get_icon_texture("intent_attack")
		"defend", "shield":
			return get_icon_texture("intent_defend")
		"pursuit":
			return get_icon_texture("intent_pursuit")
		"hazard":
			return get_icon_texture("intent_hazard")
		"special", "skill":
			return get_icon_texture("intent_special")
	return get_icon_texture("intent_special")


static func get_status_icon(status_key: String) -> Texture2D:
	match status_key:
		"hp":
			return get_icon_texture("stat_hp")
		"shield":
			return get_icon_texture("stat_shield")
		"ep":
			return get_icon_texture("stat_ep")
		"overload", "overdrive":
			return get_icon_texture("stat_overload")
		"burn", "burn_mult_turn", "next_thermal_extra_turn", "fire", "lava":
			return get_icon_texture("stat_burn")
		"emp", "emp_vuln", "emp_field":
			return get_icon_texture("stat_emp")
		"dodge":
			return get_icon_texture("stat_dodge")
		"weak", "weaken":
			return get_icon_texture("stat_weak")
		"resist", "anchor_self":
			return get_icon_texture("stat_resist")
		"gravity_well", "singularity_well", "collapse":
			return get_icon_texture("tile_gravity_well")
		"oxygen":
			return get_icon_texture("tile_oxygen")
	return null


static func get_frame_sockets(frame_type: String) -> Dictionary:
	_ensure_frame_layout_loaded()
	var ft: String = frame_type if FRAME_SOCKETS.has(frame_type) else "attack"
	var base: Dictionary = FRAME_SOCKETS[ft] as Dictionary
	var cavity_rect: Rect2 = base["cavity"] as Rect2
	if _frame_cavities.has(ft):
		cavity_rect = _frame_cavities[ft]
	return {
		"cavity": cavity_rect,
		"cost": base["cost"] as Rect2,
		"name": base["name"] as Rect2,
		"desc": base["desc"] as Rect2,
	}


static func get_card_texture(card_id: String) -> Texture2D:
	var png_tex: Texture2D = _load_tex("res://assets/art/cards/%s.png" % card_id)
	if png_tex != null:
		return png_tex
	var jpg_tex: Texture2D = _load_tex("res://assets/art/cards/%s.jpg" % card_id)
	if jpg_tex != null:
		return jpg_tex
	if CARD_ART_ALIASES.has(card_id):
		var alias_id: String = str(CARD_ART_ALIASES[card_id])
		var apng: Texture2D = _load_tex("res://assets/art/cards/%s.png" % alias_id)
		if apng != null:
			return apng
		return _load_tex("res://assets/art/cards/%s.jpg" % alias_id)
	return null


static func get_frame_type_for_card(cdef: Dictionary) -> String:
	var cat: String = str(cdef.get("category", "attack"))
	var rar: String = str(cdef.get("rarity", "common"))
	if cat == "status" or rar == "status":
		return "status"
	if rar == "rare" or cat == "summon":
		return "rare"
	if cat == "defense":
		return "defense"
	if cat == "special" or cat == "buff":
		return "special"
	return "attack"


static func clear_cache() -> void:
	_tex_cache.clear()
	_avatar_cache.clear()
	_frame_cavities.clear()
	_frame_layout_loaded = false
	_unit_layout.clear()
	_unit_layout_loaded = false
