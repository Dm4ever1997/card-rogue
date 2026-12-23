class_name DataLoader
extends RefCounted

const REQUIRED_FILES: Array[String] = [
	"elements",
	"weathers",
	"tiles",
	"cards",
	"mutations",
	"modules",
	"starter_cores",
	"enemies",
	"encounters",
	"events",
	"ascensions",
]

const VALID_CARD_CATEGORIES: Array[String] = [
	"attack",
	"defense",
	"buff",
	"special",
	"summon",
	"status",
]

const VALID_CARD_SCOPES: Array[String] = [
	"universal",
	"form",
	"element",
]

const SCALED_VALUE_OPS: Array[String] = [
	"damage",
	"shield",
	"self_damage",
	"add_overload",
]


static func load_bundle(base_dir: String = "res://data") -> Dictionary:
	var bundle: Dictionary = {}
	var errors: Array[String] = []
	for key: String in REQUIRED_FILES:
		var path: String = base_dir.path_join(key + ".json")
		if not FileAccess.file_exists(path):
			errors.append("Missing data file: %s" % path)
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			errors.append("Failed to parse JSON dictionary: %s" % path)
			continue
		bundle[key] = parsed as Dictionary
	return {
		"ok": errors.is_empty(),
		"bundle": bundle,
		"errors": errors,
	}


static func load_all(base_dir: String = "res://data") -> Dictionary:
	var loaded: Dictionary = load_bundle(base_dir)
	var errors: Array[String] = []
	var load_errors: Array = loaded.get("errors", [])
	for e: Variant in load_errors:
		errors.append(str(e))
	if not errors.is_empty():
		return { "ok": false, "data": null, "errors": errors }

	var bundle: Dictionary = loaded["bundle"] as Dictionary
	var val_errors: Array[String] = validate_bundle(bundle)
	if not val_errors.is_empty():
		return { "ok": false, "data": null, "errors": val_errors }

	var data: GameData = build_game_data(bundle)
	return { "ok": true, "data": data, "errors": [] as Array[String] }


static func validate_bundle(bundle: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for key: String in REQUIRED_FILES:
		if not bundle.has(key) or typeof(bundle[key]) != TYPE_DICTIONARY:
			errors.append("Bundle missing dictionary section: %s" % key)
	if not errors.is_empty():
		return errors

	var elements_doc: Dictionary = bundle["elements"] as Dictionary
	var weathers_doc: Dictionary = bundle["weathers"] as Dictionary
	var tiles_doc: Dictionary = bundle["tiles"] as Dictionary
	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	var mutations_doc: Dictionary = bundle["mutations"] as Dictionary
	var modules_doc: Dictionary = bundle["modules"] as Dictionary
	var cores_doc: Dictionary = bundle["starter_cores"] as Dictionary
	var enemies_doc: Dictionary = bundle["enemies"] as Dictionary
	var encounters_doc: Dictionary = bundle["encounters"] as Dictionary

	# 1. Elements
	var elem_ids: Dictionary[String, bool] = {}
	var elem_list: Array = _get_array(elements_doc, "elements")
	if elem_list.is_empty():
		errors.append("elements.elements must be non-empty")
	_collect_unique_ids(elem_list, "elements", elem_ids, errors)
	if not _is_whole_int(elements_doc.get("shift_ep_cost")) or _to_int(elements_doc.get("shift_ep_cost")) < 0:
		errors.append("elements.shift_ep_cost must be a non-negative integer")
	for mult_key: String in ["weak_mult_pct", "resist_mult_pct"]:
		if not _is_whole_int(elements_doc.get(mult_key)) or _to_int(elements_doc.get(mult_key)) <= 0:
			errors.append("elements.%s must be a positive integer" % mult_key)

	# 2. Weathers & overclocks & zone pools
	var weather_ids: Dictionary[String, bool] = {}
	var overclock_ids: Dictionary[String, bool] = {}
	var weather_list: Array = _get_array(weathers_doc, "weathers")
	var overclock_list: Array = _get_array(weathers_doc, "overclocks")
	_collect_unique_ids(weather_list, "weathers", weather_ids, errors)
	_collect_unique_ids(overclock_list, "overclocks", overclock_ids, errors)

	for w_raw: Variant in weather_list:
		if typeof(w_raw) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = w_raw as Dictionary
		var wid: String = str(w.get("id", ""))
		var oc_id: String = str(w.get("overclock_id", ""))
		if oc_id != "" and not overclock_ids.has(oc_id):
			errors.append("weather %s references unknown overclock_id: %s" % [wid, oc_id])
		for sk: String in ["end_turn_hazard_dmg", "end_turn_overload", "overload_per_play"]:
			if w.has(sk) and not _is_scaled_50(w.get(sk)):
				errors.append("weather %s field %s must be integer multiple of 50" % [wid, sk])

	for oc_raw: Variant in overclock_list:
		if typeof(oc_raw) != TYPE_DICTIONARY:
			continue
		var oc: Dictionary = oc_raw as Dictionary
		var ocid: String = str(oc.get("id", ""))
		var base_id: String = str(oc.get("base_id", ""))
		if not weather_ids.has(base_id):
			errors.append("overclock %s references unknown base_id: %s" % [ocid, base_id])

	var zone_pools: Dictionary = _get_dict(weathers_doc, "zone_pools")
	if zone_pools.is_empty():
		errors.append("weathers.zone_pools must be non-empty")
	for pool_name_var: Variant in zone_pools.keys():
		var pool_name: String = str(pool_name_var)
		var pool: Variant = zone_pools[pool_name_var]
		if typeof(pool) != TYPE_DICTIONARY:
			errors.append("zone_pools.%s must be a dictionary" % pool_name)
			continue
		var pool_dict: Dictionary = pool as Dictionary
		for w_key_var: Variant in pool_dict.keys():
			var w_key: String = str(w_key_var)
			if not weather_ids.has(w_key):
				errors.append("zone_pools.%s references unknown weather: %s" % [pool_name, w_key])
			var weight: Variant = pool_dict[w_key_var]
			if not _is_whole_int(weight) or _to_int(weight) <= 0:
				errors.append("zone_pools.%s.%s weight must be positive integer" % [pool_name, w_key])

	# 3. Tiles, obstacles, reactions
	var grid_size: int = _to_int(tiles_doc.get("grid_size", 0))
	if not _is_whole_int(tiles_doc.get("grid_size")) or grid_size <= 0:
		errors.append("tiles.grid_size must be a positive integer")
	var grid_width: int = _to_int(tiles_doc.get("grid_width", grid_size))
	var grid_height: int = _to_int(tiles_doc.get("grid_height", 1))
	if tiles_doc.has("grid_width") and (not _is_whole_int(tiles_doc.get("grid_width")) or grid_width <= 0):
		errors.append("tiles.grid_width must be a positive integer")
	if tiles_doc.has("grid_height") and (not _is_whole_int(tiles_doc.get("grid_height")) or grid_height <= 0):
		errors.append("tiles.grid_height must be a positive integer")
	if grid_width <= 0:
		grid_width = 1
	if grid_height <= 0:
		grid_height = 1
	if grid_size != grid_width * grid_height:
		errors.append("tiles.grid_size (%d) must equal grid_width * grid_height (%d x %d)" % [grid_size, grid_width, grid_height])
	if not _is_scaled_50(tiles_doc.get("collision_base_dmg")):
		errors.append("tiles.collision_base_dmg must be integer multiple of 50")

	var tile_ids: Dictionary[String, bool] = {}
	var tile_list: Array = _get_array(tiles_doc, "tiles")
	_collect_unique_ids(tile_list, "tiles", tile_ids, errors)
	for t_raw: Variant in tile_list:
		if typeof(t_raw) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = t_raw as Dictionary
		var tid: String = str(t.get("id", ""))
		var upg: String = str(t.get("same_upgrade_to", ""))
		if upg != "" and not tile_ids.has(upg):
			errors.append("tile %s same_upgrade_to unknown tile: %s" % [tid, upg])
		for tk: String in ["dot_dmg", "entry_dmg", "hyper_bonus_dmg"]:
			if t.has(tk) and not _is_scaled_50(t.get(tk)):
				errors.append("tile %s field %s must be integer multiple of 50" % [tid, tk])

	var obstacle_ids: Dictionary[String, bool] = {}
	var obstacle_list: Array = _get_array(tiles_doc, "obstacles")
	_collect_unique_ids(obstacle_list, "obstacles", obstacle_ids, errors)
	for o_raw: Variant in obstacle_list:
		if typeof(o_raw) != TYPE_DICTIONARY:
			continue
		var o: Dictionary = o_raw as Dictionary
		var oid: String = str(o.get("id", ""))
		for ok_key: String in ["hp", "collision_dmg", "explode_on_break_dmg"]:
			if o.has(ok_key) and not _is_scaled_50(o.get(ok_key)):
				errors.append("obstacle %s field %s must be integer multiple of 50" % [oid, ok_key])
		var etile: String = str(o.get("explode_tile", ""))
		if etile != "" and not tile_ids.has(etile):
			errors.append("obstacle %s explode_tile unknown tile: %s" % [oid, etile])

	var reaction_ids: Dictionary[String, bool] = {}
	var reaction_list: Array = _get_array(tiles_doc, "reactions")
	_collect_unique_ids(reaction_list, "reactions", reaction_ids, errors)
	for r_raw: Variant in reaction_list:
		if typeof(r_raw) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = r_raw as Dictionary
		var rid: String = str(r.get("id", ""))
		var inputs: Array = _get_array(r, "inputs")
		for inp: Variant in inputs:
			if not tile_ids.has(str(inp)):
				errors.append("reaction %s input unknown tile: %s" % [rid, str(inp)])
		var trail: String = str(r.get("trail_tile", ""))
		if trail != "" and not tile_ids.has(trail):
			errors.append("reaction %s trail_tile unknown tile: %s" % [rid, trail])
		for rk: String in ["dmg", "splash_dmg", "escalate_dmg_per_turn"]:
			if r.has(rk) and not _is_scaled_50(r.get(rk)):
				errors.append("reaction %s field %s must be integer multiple of 50" % [rid, rk])

	# 4. Cards
	var official_ops_map: Dictionary[String, bool] = {}
	var official_ops_raw: Array = _get_array(cards_doc, "official_ops")
	if official_ops_raw.is_empty():
		errors.append("cards.official_ops must be non-empty")
	for op_var: Variant in official_ops_raw:
		official_ops_map[str(op_var)] = true

	var card_map: Dictionary[String, Dictionary] = {}
	var card_ids: Dictionary[String, bool] = {}
	var card_list: Array = _get_array(cards_doc, "cards")
	_collect_unique_ids(card_list, "cards", card_ids, errors)

	for c_raw: Variant in card_list:
		if typeof(c_raw) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = c_raw as Dictionary
		var cid: String = str(c.get("id", ""))
		card_map[cid] = c

		var category: String = str(c.get("category", ""))
		if not VALID_CARD_CATEGORIES.has(category):
			errors.append("card %s has invalid category: %s" % [cid, category])

		var scope: String = str(c.get("scope", ""))
		if not VALID_CARD_SCOPES.has(scope):
			errors.append("card %s has invalid scope: %s" % [cid, scope])

		var elem: String = str(c.get("element", ""))
		if scope == "element":
			if not elem_ids.has(elem):
				errors.append("element card %s has invalid element: %s" % [cid, elem])
		elif elem != "":
			errors.append("non-element card %s should have empty element, got: %s" % [cid, elem])

		if not _is_whole_int(c.get("cost")) or _to_int(c.get("cost")) < 0:
			errors.append("card %s cost must be non-negative integer" % cid)

		var has_heal: bool = false
		var ops_ctx: Dictionary = {
			"official_ops": official_ops_map,
			"tile_ids": tile_ids,
			"obstacle_ids": obstacle_ids,
			"weather_ids": weather_ids,
			"elem_ids": elem_ids,
		}
		if _validate_ops_list(_get_array(c, "ops"), "card %s ops" % cid, ops_ctx, errors):
			has_heal = true
		if c.has("critical_ops"):
			if _validate_ops_list(_get_array(c, "critical_ops"), "card %s critical_ops" % cid, ops_ctx, errors):
				has_heal = true
		if c.has("end_turn_in_hand_ops"):
			if _validate_ops_list(_get_array(c, "end_turn_in_hand_ops"), "card %s end_turn_in_hand_ops" % cid, ops_ctx, errors):
				has_heal = true

		if scope == "form":
			var by_elem: Dictionary = _get_dict(c, "by_element")
			for req_elem: String in elem_ids.keys():
				if not by_elem.has(req_elem) or typeof(by_elem[req_elem]) != TYPE_DICTIONARY:
					errors.append("form card %s missing by_element entry: %s" % [cid, req_elem])
					continue
				var branch: Dictionary = by_elem[req_elem] as Dictionary
				if _validate_ops_list(_get_array(branch, "ops"), "card %s by_element.%s" % [cid, req_elem], ops_ctx, errors):
					has_heal = true

		if has_heal and c.get("exhaust", false) != true:
			errors.append("card %s contains heal op and must set exhaust=true" % cid)

	# 5. Mutations
	var mutation_ids: Dictionary[String, bool] = {}
	var mutation_list: Array = _get_array(mutations_doc, "mutations")
	_collect_unique_ids(mutation_list, "mutations", mutation_ids, errors)
	for m_raw: Variant in mutation_list:
		if typeof(m_raw) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_raw as Dictionary
		var mid: String = str(m.get("id", ""))
		var eff: Dictionary = _get_dict(m, "effect")
		var tid: String = str(eff.get("tile_id", ""))
		if tid != "" and not tile_ids.has(tid):
			errors.append("mutation %s effect.tile_id unknown tile: %s" % [mid, tid])

	# 6. Modules
	var module_ids: Dictionary[String, bool] = {}
	var module_list: Array = _get_array(modules_doc, "modules")
	_collect_unique_ids(module_list, "modules", module_ids, errors)
	for mod_raw: Variant in module_list:
		if typeof(mod_raw) != TYPE_DICTIONARY:
			continue
		var mod: Dictionary = mod_raw as Dictionary
		var mod_id: String = str(mod.get("id", ""))
		var aff: String = str(mod.get("affinity", ""))
		if aff != "universal" and not elem_ids.has(aff):
			errors.append("module %s has invalid affinity: %s" % [mod_id, aff])

	# 7. Starter cores
	var core_ids: Dictionary[String, bool] = {}
	var core_list: Array = _get_array(cores_doc, "cores")
	_collect_unique_ids(core_list, "starter_cores", core_ids, errors)
	for core_raw: Variant in core_list:
		if typeof(core_raw) != TYPE_DICTIONARY:
			continue
		var core: Dictionary = core_raw as Dictionary
		var core_id: String = str(core.get("id", ""))
		var def_elem: String = str(core.get("default_element", ""))
		if not elem_ids.has(def_elem):
			errors.append("starter_core %s has invalid default_element: %s" % [core_id, def_elem])
		var deck: Array = _get_array(core, "starter_deck")
		if deck.size() != 10:
			errors.append("starter_core %s starter_deck must have exactly 10 cards, got %d" % [core_id, deck.size()])
		var disp_count: int = 0
		for cid_var: Variant in deck:
			var cid: String = str(cid_var)
			if not card_map.has(cid):
				errors.append("starter_core %s starter_deck references unknown card: %s" % [core_id, cid])
				continue
			var card_ref: Dictionary = card_map[cid]
			if card_ref.get("uncollectible", false) == true:
				errors.append("starter_core %s starter_deck includes uncollectible card: %s" % [core_id, cid])
			if _card_has_displacement(card_ref):
				disp_count += 1
		if disp_count < 3:
			errors.append("starter_core %s must include at least 3 displacement cards, got %d" % [core_id, disp_count])

	# 8. Enemies
	var enemy_map: Dictionary[String, Dictionary] = {}
	var enemy_ids: Dictionary[String, bool] = {}
	var enemy_list: Array = _get_array(enemies_doc, "enemies")
	_collect_unique_ids(enemy_list, "enemies", enemy_ids, errors)
	for e_raw: Variant in enemy_list:
		if typeof(e_raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = e_raw as Dictionary
		var eid: String = str(e.get("id", ""))
		enemy_map[eid] = e
		if not _is_scaled_50(e.get("hp")) or _to_int(e.get("hp")) <= 0:
			errors.append("enemy %s hp must be positive integer multiple of 50" % eid)
		if not _is_scaled_50(e.get("shield")) or _to_int(e.get("shield")) < 0:
			errors.append("enemy %s shield must be non-negative integer multiple of 50" % eid)
		if not _is_whole_int(e.get("size_tiles")) or _to_int(e.get("size_tiles")) < 1:
			errors.append("enemy %s size_tiles must be >= 1" % eid)
		if e.has("pursuit_steps") and (not _is_whole_int(e.get("pursuit_steps")) or _to_int(e.get("pursuit_steps")) < 0):
			errors.append("enemy %s pursuit_steps must be non-negative integer" % eid)
		if e.has("pursuit_shield") and (not _is_scaled_50(e.get("pursuit_shield")) or _to_int(e.get("pursuit_shield")) < 0):
			errors.append("enemy %s pursuit_shield must be non-negative integer multiple of 50" % eid)
		for wr_key: String in ["weak", "resist"]:
			var wr: String = str(e.get(wr_key, ""))
			if wr != "" and not elem_ids.has(wr):
				errors.append("enemy %s %s unknown element: %s" % [eid, wr_key, wr])
		var actions: Array = _get_array(e, "actions")
		if actions.is_empty():
			errors.append("enemy %s actions must be non-empty" % eid)
		for act_raw: Variant in actions:
			if typeof(act_raw) != TYPE_DICTIONARY:
				continue
			var act: Dictionary = act_raw as Dictionary
			if not _is_whole_int(act.get("turn")) or _to_int(act.get("turn")) < 1:
				errors.append("enemy %s action missing valid turn >= 1" % eid)
			for ak: String in ["damage", "self_shield", "add_player_overload"]:
				if act.has(ak) and not _is_scaled_50(act.get(ak)):
					errors.append("enemy %s action field %s must be integer multiple of 50" % [eid, ak])
			var rw: String = str(act.get("rewrite_weather", ""))
			if rw != "" and not weather_ids.has(rw):
				errors.append("enemy %s action rewrite_weather unknown weather: %s" % [eid, rw])
			var pt: String = str(act.get("place_tile", ""))
			if pt != "" and not tile_ids.has(pt):
				errors.append("enemy %s action place_tile unknown tile: %s" % [eid, pt])
			var ptt: String = str(act.get("place_tile_target", ""))
			if ptt != "" and not ["self", "target", "player"].has(ptt):
				errors.append("enemy %s action place_tile_target invalid: %s" % [eid, ptt])
			if act.has("place_tile_turns") and (not _is_whole_int(act.get("place_tile_turns")) or _to_int(act.get("place_tile_turns")) < 1):
				errors.append("enemy %s action place_tile_turns must be integer >= 1" % eid)
			if act.has("pursuit_steps") and (not _is_whole_int(act.get("pursuit_steps")) or _to_int(act.get("pursuit_steps")) < 0):
				errors.append("enemy %s action pursuit_steps must be non-negative integer" % eid)
			if act.has("pursuit_shield") and (not _is_scaled_50(act.get("pursuit_shield")) or _to_int(act.get("pursuit_shield")) < 0):
				errors.append("enemy %s action pursuit_shield must be non-negative integer multiple of 50" % eid)
			var rp: String = str(act.get("range_pattern", "self"))
			if not GridSystem.INTENT_PATTERNS.has(rp):
				errors.append("enemy %s action unknown range_pattern: %s" % [eid, rp])

	# 9. Encounters & Run Config
	var run_cfg: Dictionary = _get_dict(encounters_doc, "run_config")
	if run_cfg.is_empty():
		errors.append("encounters.run_config must be non-empty")
	else:
		var zones: Array = _get_array(run_cfg, "zones")
		for z_raw: Variant in zones:
			if typeof(z_raw) != TYPE_DICTIONARY:
				continue
			var z: Dictionary = z_raw as Dictionary
			var znum: int = _to_int(z.get("zone", 0))
			if z.has("weather_pool"):
				var wp: String = str(z.get("weather_pool", ""))
				if not zone_pools.has(wp):
					errors.append("run_config zone %d unknown weather_pool: %s" % [znum, wp])
			if z.has("branch_weather_pools"):
				for bp_var: Variant in _get_array(z, "branch_weather_pools"):
					var bp: String = str(bp_var)
					if not zone_pools.has(bp):
						errors.append("run_config zone %d unknown branch weather_pool: %s" % [znum, bp])
			for boss_var: Variant in _get_array(z, "boss_candidates"):
				var boss_id: String = str(boss_var)
				if not enemy_map.has(boss_id):
					errors.append("run_config zone %d unknown boss_candidate: %s" % [znum, boss_id])

	var enc_ids: Dictionary[String, bool] = {}
	var enc_list: Array = _get_array(encounters_doc, "encounters")
	if enc_list.is_empty():
		errors.append("encounters.encounters must be non-empty")
	_collect_unique_ids(enc_list, "encounters", enc_ids, errors)
	_validate_encounter_entries(enc_list, zone_pools, enemy_map, obstacle_ids, grid_width, grid_size, errors)

	var prologue_enc_list: Array = _get_array(encounters_doc, "prologue_encounters")
	if not prologue_enc_list.is_empty():
		_collect_unique_ids(prologue_enc_list, "prologue_encounters", enc_ids, errors)
		_validate_encounter_entries(prologue_enc_list, zone_pools, enemy_map, obstacle_ids, grid_width, grid_size, errors)

	return errors


static func _validate_encounter_entries(
	enc_list: Array,
	zone_pools: Dictionary,
	enemy_map: Dictionary[String, Dictionary],
	obstacle_ids: Dictionary[String, bool],
	grid_width: int,
	grid_size: int,
	errors: Array[String]
) -> void:
	for enc_raw: Variant in enc_list:
		if typeof(enc_raw) != TYPE_DICTIONARY:
			continue
		var enc: Dictionary = enc_raw as Dictionary
		var enc_id: String = str(enc.get("id", ""))
		var wp: String = str(enc.get("weather_pool", ""))
		if not zone_pools.has(wp):
			errors.append("encounter %s unknown weather_pool: %s" % [enc_id, wp])

		if enc.has("objective"):
			var obj_raw: Variant = enc.get("objective")
			if typeof(obj_raw) != TYPE_DICTIONARY:
				errors.append("encounter %s objective must be a dictionary" % enc_id)
			else:
				var obj_dict: Dictionary = obj_raw as Dictionary
				var obj_type: String = str(obj_dict.get("type", ""))
				if obj_type != "defeat_all" and obj_type != "survive_turns":
					errors.append("encounter %s invalid objective.type: %s" % [enc_id, obj_type])
				if obj_type == "survive_turns":
					if not _is_whole_int(obj_dict.get("turns")) or _to_int(obj_dict.get("turns")) < 1:
						errors.append("encounter %s survive_turns objective requires integer turns >= 1" % enc_id)

		var occupied: Dictionary[int, String] = {}
		var ptile: int = _to_int(enc.get("player_tile", -1))
		if not _is_whole_int(enc.get("player_tile")) or ptile < 0 or ptile >= grid_size:
			errors.append("encounter %s player_tile out of bounds: %s" % [enc_id, str(enc.get("player_tile"))])
		else:
			occupied[ptile] = "player"

		for ent_raw: Variant in _get_array(enc, "enemies"):
			if typeof(ent_raw) != TYPE_DICTIONARY:
				continue
			var ent: Dictionary = ent_raw as Dictionary
			var eid: String = str(ent.get("enemy_id", ""))
			if not enemy_map.has(eid):
				errors.append("encounter %s unknown enemy_id: %s" % [enc_id, eid])
				continue
			var etile: int = _to_int(ent.get("tile", -1))
			var sz: int = _to_int(enemy_map[eid].get("size_tiles", 1))
			if not _is_whole_int(ent.get("tile")):
				errors.append("encounter %s enemy %s invalid tile" % [enc_id, eid])
				continue
			# Multi-tile enemies occupy adjacent columns of ONE row and must not wrap to the next row.
			if etile >= 0 and etile < grid_size and posmod(etile, grid_width) + sz > grid_width:
				errors.append("encounter %s enemy %s footprint at tile %d (size %d) crosses the row edge" % [enc_id, eid, etile, sz])
				continue
			for offset: int in range(sz):
				var t_idx: int = etile + offset
				if t_idx < 0 or t_idx >= grid_size:
					errors.append("encounter %s enemy %s tile %d out of bounds 0..%d" % [enc_id, eid, t_idx, grid_size - 1])
				elif occupied.has(t_idx):
					errors.append("encounter %s tile %d overlap between %s and %s" % [enc_id, t_idx, occupied[t_idx], eid])
				else:
					occupied[t_idx] = eid

		for obs_raw: Variant in _get_array(enc, "obstacles"):
			if typeof(obs_raw) != TYPE_DICTIONARY:
				continue
			var obs: Dictionary = obs_raw as Dictionary
			var oid: String = str(obs.get("obstacle_id", ""))
			if not obstacle_ids.has(oid):
				errors.append("encounter %s unknown obstacle_id: %s" % [enc_id, oid])
				continue
			var otile: int = _to_int(obs.get("tile", -1))
			if not _is_whole_int(obs.get("tile")) or otile < 0 or otile >= grid_size:
				errors.append("encounter %s obstacle %s tile %d out of bounds" % [enc_id, oid, otile])
			elif occupied.has(otile):
				errors.append("encounter %s tile %d overlap between %s and obstacle %s" % [enc_id, otile, occupied[otile], oid])
			else:
				occupied[otile] = oid


static func build_game_data(bundle: Dictionary) -> GameData:
	var gd: GameData = GameData.new()

	var elements_doc: Dictionary = bundle["elements"] as Dictionary
	gd.elements_config = elements_doc.duplicate(true)
	for e_raw: Variant in _get_array(elements_doc, "elements"):
		var e: Dictionary = (e_raw as Dictionary).duplicate(true)
		var eid: String = str(e["id"])
		gd.elements[eid] = e
		gd.element_order.append(eid)

	var weathers_doc: Dictionary = bundle["weathers"] as Dictionary
	gd.weather_config = weathers_doc.duplicate(true)
	for w_raw: Variant in _get_array(weathers_doc, "weathers"):
		var w: Dictionary = (w_raw as Dictionary).duplicate(true)
		gd.weathers[str(w["id"])] = w
	for oc_raw: Variant in _get_array(weathers_doc, "overclocks"):
		var oc: Dictionary = (oc_raw as Dictionary).duplicate(true)
		gd.overclocks[str(oc["id"])] = oc
	var zp_raw: Dictionary = _get_dict(weathers_doc, "zone_pools")
	for zp_key: Variant in zp_raw.keys():
		var pool: Dictionary = zp_raw[zp_key] as Dictionary
		gd.zone_pools[str(zp_key)] = pool.duplicate(true)

	var tiles_doc: Dictionary = bundle["tiles"] as Dictionary
	gd.tile_config = tiles_doc.duplicate(true)
	for t_raw: Variant in _get_array(tiles_doc, "tiles"):
		var t: Dictionary = (t_raw as Dictionary).duplicate(true)
		gd.tiles[str(t["id"])] = t
	for o_raw: Variant in _get_array(tiles_doc, "obstacles"):
		var o: Dictionary = (o_raw as Dictionary).duplicate(true)
		gd.obstacles[str(o["id"])] = o
	for r_raw: Variant in _get_array(tiles_doc, "reactions"):
		var r: Dictionary = (r_raw as Dictionary).duplicate(true)
		gd.reactions[str(r["id"])] = r

	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	for op_var: Variant in _get_array(cards_doc, "official_ops"):
		gd.official_ops.append(str(op_var))
	for c_raw: Variant in _get_array(cards_doc, "cards"):
		var c: Dictionary = (c_raw as Dictionary).duplicate(true)
		var cid: String = str(c["id"])
		gd.cards[cid] = c
		gd.card_order.append(cid)

	var mutations_doc: Dictionary = bundle["mutations"] as Dictionary
	for m_raw: Variant in _get_array(mutations_doc, "mutations"):
		var m: Dictionary = (m_raw as Dictionary).duplicate(true)
		gd.mutations[str(m["id"])] = m

	var modules_doc: Dictionary = bundle["modules"] as Dictionary
	for mod_raw: Variant in _get_array(modules_doc, "modules"):
		var mod: Dictionary = (mod_raw as Dictionary).duplicate(true)
		gd.modules[str(mod["id"])] = mod

	var cores_doc: Dictionary = bundle["starter_cores"] as Dictionary
	for core_raw: Variant in _get_array(cores_doc, "cores"):
		var core: Dictionary = (core_raw as Dictionary).duplicate(true)
		gd.starter_cores[str(core["id"])] = core

	var enemies_doc: Dictionary = bundle["enemies"] as Dictionary
	for en_raw: Variant in _get_array(enemies_doc, "enemies"):
		var en: Dictionary = (en_raw as Dictionary).duplicate(true)
		gd.enemies[str(en["id"])] = en

	var encounters_doc: Dictionary = bundle["encounters"] as Dictionary
	gd.run_config = _get_dict(encounters_doc, "run_config").duplicate(true)
	for enc_raw: Variant in _get_array(encounters_doc, "encounters"):
		var enc: Dictionary = (enc_raw as Dictionary).duplicate(true)
		gd.encounters[str(enc["id"])] = enc
	for penc_raw: Variant in _get_array(encounters_doc, "prologue_encounters"):
		var penc: Dictionary = (penc_raw as Dictionary).duplicate(true)
		gd.prologue_encounters[str(penc["id"])] = penc

	if bundle.has("events") and typeof(bundle["events"]) == TYPE_DICTIONARY:
		var ev_doc: Dictionary = bundle["events"] as Dictionary
		for ev_raw: Variant in _get_array(ev_doc, "events"):
			var ev: Dictionary = (ev_raw as Dictionary).duplicate(true)
			var evid: String = str(ev["id"])
			gd.events[evid] = ev
			gd.event_order.append(evid)

	if bundle.has("ascensions") and typeof(bundle["ascensions"]) == TYPE_DICTIONARY:
		var asc_doc: Dictionary = bundle["ascensions"] as Dictionary
		for a_raw: Variant in _get_array(asc_doc, "levels"):
			gd.ascensions.append((a_raw as Dictionary).duplicate(true))

	return gd


static func _validate_ops_list(ops: Array, label: String, ctx: Dictionary, errors: Array[String]) -> bool:
	var has_heal: bool = false
	var official_ops: Dictionary = ctx["official_ops"] as Dictionary
	var tile_ids: Dictionary = ctx["tile_ids"] as Dictionary
	var obstacle_ids: Dictionary = ctx["obstacle_ids"] as Dictionary
	var weather_ids: Dictionary = ctx["weather_ids"] as Dictionary
	var elem_ids: Dictionary = ctx["elem_ids"] as Dictionary

	for i: int in range(ops.size()):
		var op_raw: Variant = ops[i]
		if typeof(op_raw) != TYPE_DICTIONARY:
			errors.append("%s[%d] must be a dictionary" % [label, i])
			continue
		var op_dict: Dictionary = op_raw as Dictionary
		var op_name: String = str(op_dict.get("op", ""))
		if not official_ops.has(op_name):
			errors.append("%s[%d] unknown op: %s" % [label, i, op_name])
			continue
		if op_name == "heal":
			has_heal = true
			if op_dict.has("value") and not _is_scaled_50(op_dict.get("value")):
				errors.append("%s[%d] heal.value must be integer multiple of 50" % [label, i])
		if SCALED_VALUE_OPS.has(op_name):
			if not _is_scaled_50(op_dict.get("value")):
				errors.append("%s[%d] %s.value must be integer multiple of 50" % [label, i, op_name])
		if op_name == "strip_shield":
			var sv: Variant = op_dict.get("value")
			if not _is_whole_int(sv) or (_to_int(sv) != -1 and not _is_scaled_50(sv)):
				errors.append("%s[%d] strip_shield.value must be -1 or integer multiple of 50" % [label, i])
		if op_name == "place_tile":
			var tid: String = str(op_dict.get("tile_id", ""))
			if not tile_ids.has(tid):
				errors.append("%s[%d] place_tile unknown tile_id: %s" % [label, i, tid])
		if op_name == "spawn_obstacle":
			var oid: String = str(op_dict.get("obstacle_id", ""))
			if not obstacle_ids.has(oid):
				errors.append("%s[%d] spawn_obstacle unknown obstacle_id: %s" % [label, i, oid])
		if op_name == "rewrite_weather":
			var wid: String = str(op_dict.get("weather_id", ""))
			if not weather_ids.has(wid):
				errors.append("%s[%d] rewrite_weather unknown weather_id: %s" % [label, i, wid])
		if op_name == "shift_element":
			var el: String = str(op_dict.get("element", ""))
			if el != "next" and not elem_ids.has(el):
				errors.append("%s[%d] shift_element unknown element: %s" % [label, i, el])
		if op_name == "move_self" or op_name == "push" or op_name == "pull":
			var dn: String = str(op_dict.get("direction", ""))
			if dn != "" and not ["left", "right", "up", "down"].has(dn):
				errors.append("%s[%d] %s.direction must be left/right/up/down: %s" % [label, i, op_name, dn])
		if op_name == "move_to_tile":
			if not _is_whole_int(op_dict.get("max_steps", 1)) or _to_int(op_dict.get("max_steps", 1)) < 1:
				errors.append("%s[%d] move_to_tile.max_steps must be integer >= 1" % [label, i])
			if op_dict.has("forward_bonus_dmg_pct") and (not _is_whole_int(op_dict.get("forward_bonus_dmg_pct")) or _to_int(op_dict.get("forward_bonus_dmg_pct")) < 0):
				errors.append("%s[%d] move_to_tile.forward_bonus_dmg_pct must be non-negative integer" % [label, i])
		if op_name == "pull_to_center":
			var cm: String = str(op_dict.get("center", "target_tile"))
			if not ["target_tile", "player", "enemy_tile"].has(cm):
				errors.append("%s[%d] pull_to_center.center must be target_tile/player/enemy_tile: %s" % [label, i, cm])
			if not _is_whole_int(op_dict.get("radius", 1)) or _to_int(op_dict.get("radius", 1)) < 1:
				errors.append("%s[%d] pull_to_center.radius must be integer >= 1" % [label, i])
			if not _is_whole_int(op_dict.get("steps", 1)) or _to_int(op_dict.get("steps", 1)) < 1:
				errors.append("%s[%d] pull_to_center.steps must be integer >= 1" % [label, i])
			var tm: String = str(op_dict.get("target", "all_enemies"))
			if tm != "all_enemies" and tm != "enemy":
				errors.append("%s[%d] pull_to_center.target must be all_enemies or enemy: %s" % [label, i, tm])
	return has_heal


static func _card_has_displacement(card: Dictionary) -> bool:
	for op_raw: Variant in _get_array(card, "ops"):
		if typeof(op_raw) == TYPE_DICTIONARY:
			var op_name: String = str((op_raw as Dictionary).get("op", ""))
			if op_name == "move_self" or op_name == "move_to_tile" or op_name == "push" or op_name == "pull" or op_name == "pull_to_center":
				return true
	var by_elem: Dictionary = _get_dict(card, "by_element")
	for e_key: Variant in by_elem.keys():
		var branch: Variant = by_elem[e_key]
		if typeof(branch) == TYPE_DICTIONARY:
			for bop_raw: Variant in _get_array(branch as Dictionary, "ops"):
				if typeof(bop_raw) == TYPE_DICTIONARY:
					var bop_name: String = str((bop_raw as Dictionary).get("op", ""))
					if bop_name == "move_self" or bop_name == "move_to_tile" or bop_name == "push" or bop_name == "pull" or bop_name == "pull_to_center":
						return true
	return false


static func _collect_unique_ids(items: Array, table_name: String, out_ids: Dictionary[String, bool], errors: Array[String]) -> void:
	for i: int in range(items.size()):
		var item_raw: Variant = items[i]
		if typeof(item_raw) != TYPE_DICTIONARY:
			errors.append("%s[%d] must be a dictionary" % [table_name, i])
			continue
		var item: Dictionary = item_raw as Dictionary
		var item_id: String = str(item.get("id", ""))
		if item_id == "":
			errors.append("%s[%d] missing id" % [table_name, i])
		elif out_ids.has(item_id):
			errors.append("%s has duplicate id: %s" % [table_name, item_id])
		else:
			out_ids[item_id] = true


static func _is_whole_int(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return is_equal_approx(f, roundf(f))
	return false


static func _is_scaled_50(v: Variant) -> bool:
	if not _is_whole_int(v):
		return false
	return _to_int(v) % 50 == 0


static func _to_int(v: Variant) -> int:
	if typeof(v) == TYPE_INT:
		return v as int
	if typeof(v) == TYPE_FLOAT:
		return int(roundf(float(v)))
	return 0


static func _get_array(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, [])
	if typeof(v) == TYPE_ARRAY:
		return v as Array
	return []


static func _get_dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	if typeof(v) == TYPE_DICTIONARY:
		return v as Dictionary
	return {}
