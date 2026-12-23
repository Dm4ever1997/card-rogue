class_name PrologueStateManager
extends Node

signal state_reset
signal area_changed(area_id: String, spawn_id: String)
signal flag_changed(flag_name: String, value: Variant)
signal deck_changed
signal shards_changed(new_total: int)
signal supplies_changed(supplies: Dictionary)
signal clue_added(clue_id: String, recovered: bool)
signal synth_completed(synth_id: String)
signal event_resolved(anchor_id: String, variant_id: String)
signal battle_recorded(battle_id: String, outcome: String)
signal save_completed(ok: bool, path: String)
signal busy_changed(is_busy: bool)

const DEFAULT_SAVE_PATH: String = "user://prologue_save.json"
const SAVE_VERSION: int = 1
const DEFAULT_VARIATION_SEED: int = 398202612

var save_path: String = DEFAULT_SAVE_PATH
var data: PrologueData = null
var busy: bool = false

var started: bool = false
var prologue_complete: bool = false
var hero_name: String = "江渡"
var guide_name: String = "苏未晞"
var current_area: String = "p1_pipe"
var spawn_id: String = "start"
var player_pos: Vector2 = Vector2.ZERO

var core_id: String = "furnace"
var modules: Array[String] = []
var deck_entries: Array[Dictionary] = []
var shards: int = 0
var supplies: Dictionary = { "oxygen": 0, "fuel": 0, "biomaterial": 0 }

var clues_found: Array[String] = []
var clues_recovered: Array[String] = []
var synth_done: Array[String] = []
var battles_won: Dictionary = {}
var rewards_claimed: Dictionary = {}
var shop_bought: Array[String] = []
var event_anchors: Dictionary = {}
var event_done: Array[String] = []
var puzzles_solved: Dictionary = {}
var seven_recovery_used: bool = false

var flags: Dictionary = {}
var seen_hints: Array[String] = []
var pending_battle: String = ""
var variation_seed: int = DEFAULT_VARIATION_SEED
var playtime_seconds: float = 0.0


func _ready() -> void:
	ensure_data_loaded()


func ensure_data_loaded(gd: GameData = null) -> bool:
	if data != null:
		return true
	var res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	if not bool(res.get("ok", false)):
		push_error("PrologueData load failed: %s" % str(res.get("errors", [])))
		return false
	data = res.get("data") as PrologueData
	var cfg_save: String = str(data.config.get("save_path", DEFAULT_SAVE_PATH))
	if save_path == DEFAULT_SAVE_PATH and cfg_save != "":
		save_path = cfg_save
	return true


func set_prologue_data(pdata: PrologueData) -> void:
	data = pdata


func set_save_path_for_test(custom_path: String) -> void:
	save_path = custom_path


func set_busy(is_busy: bool) -> void:
	if busy == is_busy:
		return
	busy = is_busy
	busy_changed.emit(busy)


func new_game(seed_override: int = 0) -> void:
	ensure_data_loaded()
	var cfg: Dictionary = data.config if data != null else {}
	started = true
	prologue_complete = false
	hero_name = str(cfg.get("default_hero_name", "江渡"))
	guide_name = str(cfg.get("default_guide_name", "苏未晞"))
	current_area = str(cfg.get("start_area", "p1_pipe"))
	spawn_id = str(cfg.get("start_spawn", "start"))
	player_pos = _resolve_spawn_pos(current_area, spawn_id)

	core_id = str(cfg.get("start_core", "furnace"))
	modules = []
	for m_var: Variant in (cfg.get("start_modules", []) as Array):
		modules.append(str(m_var))

	deck_entries = []
	for d_raw: Variant in (cfg.get("start_deck", []) as Array):
		if typeof(d_raw) == TYPE_DICTIONARY:
			var d: Dictionary = d_raw as Dictionary
			var muts: Array[String] = []
			for mv: Variant in (d.get("mutations", []) as Array):
				muts.append(str(mv))
			deck_entries.append({
				"card_id": str(d.get("card_id", "")),
				"mutations": muts,
			})

	shards = int(roundf(float(cfg.get("start_shards", 0))))
	supplies = { "oxygen": 0, "fuel": 0, "biomaterial": 0 }
	clues_found = []
	clues_recovered = []
	synth_done = []
	battles_won = {}
	rewards_claimed = {}
	shop_bought = []
	event_anchors = {}
	event_done = []
	puzzles_solved = {}
	seven_recovery_used = false
	flags = {}
	seen_hints = []
	pending_battle = ""
	playtime_seconds = 0.0
	busy = false

	variation_seed = seed_override if seed_override > 0 else DEFAULT_VARIATION_SEED
	_roll_all_event_anchors_deterministic()
	state_reset.emit()


func _roll_all_event_anchors_deterministic() -> void:
	if data == null:
		return
	var rng: BattleRng = BattleRng.new()
	rng.init_seed(variation_seed)
	for anchor_id: String in data.event_anchor_order:
		var an: Dictionary = data.get_event_anchor(anchor_id)
		var variant_id: String = _pick_weighted_variant(an, rng)
		event_anchors[anchor_id] = {
			"variant": variant_id,
			"resolved": false,
			"rewarded": false,
			"choice_id": "",
		}


func _pick_weighted_variant(anchor_def: Dictionary, rng: BattleRng) -> String:
	var variants: Array = anchor_def.get("variants", []) as Array
	if variants.is_empty():
		return ""
	var weights: Dictionary = {}
	for v_raw: Variant in variants:
		if typeof(v_raw) == TYPE_DICTIONARY:
			var v: Dictionary = v_raw as Dictionary
			var vid: String = str(v.get("id", ""))
			var w: int = maxi(1, int(roundf(float(v.get("weight", 1)))))
			weights[vid] = w
	var picked: String = rng.pick_weighted(weights)
	if picked != "":
		return picked
	return str((variants[0] as Dictionary).get("id", ""))


func _resolve_spawn_pos(area_id: String, sp_id: String) -> Vector2:
	if data == null:
		return Vector2.ZERO
	var area_def: Dictionary = data.get_area(area_id)
	var spawns: Dictionary = area_def.get("spawns", {}) as Dictionary
	var coords: Variant = spawns.get(sp_id, spawns.get(str(area_def.get("default_spawn", "start")), [0, 0]))
	if typeof(coords) == TYPE_ARRAY and (coords as Array).size() >= 2:
		var arr: Array = coords as Array
		return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ZERO


func set_hero_name(raw_name: String) -> String:
	var cleaned: String = raw_name.strip_edges()
	var fallback: String = str(data.config.get("default_hero_name", "江渡")) if data != null else "江渡"
	hero_name = cleaned if cleaned != "" else fallback
	set_flag("hero_named", true)
	return hero_name


func set_guide_name(raw_name: String) -> String:
	var cleaned: String = raw_name.strip_edges()
	var fallback: String = str(data.config.get("default_guide_name", "苏未晞")) if data != null else "苏未晞"
	guide_name = cleaned if cleaned != "" else fallback
	set_flag("guide_named", true)
	return guide_name


func format_text(raw: String) -> String:
	return raw.replace("{hero}", hero_name).replace("{guide}", guide_name)


func set_flag(flag_name: String, value: Variant) -> void:
	flags[flag_name] = value
	if flag_name == "prologue_complete" and bool(value):
		prologue_complete = true
	flag_changed.emit(flag_name, value)


func get_flag(flag_name: String, default_val: Variant = null) -> Variant:
	return flags.get(flag_name, default_val)


func is_flag_true(flag_name: String) -> bool:
	return bool(flags.get(flag_name, false))


func can_transition(from_area: String, to_area: String) -> bool:
	ensure_data_loaded()
	if data == null or not data.areas.has(from_area) or not data.areas.has(to_area):
		return false
	var area_def: Dictionary = data.get_area(from_area)
	for ex_raw: Variant in (area_def.get("exits", []) as Array):
		if typeof(ex_raw) != TYPE_DICTIONARY:
			continue
		var ex: Dictionary = ex_raw as Dictionary
		if str(ex.get("target_area", "")) != to_area:
			continue
		var blocked_flag: String = str(ex.get("blocked_by_flag", ""))
		if blocked_flag != "" and is_flag_true(blocked_flag):
			return false
		var req_flag: String = str(ex.get("requires_flag", ""))
		if req_flag == "" or is_flag_true(req_flag):
			return true
	return false


func get_transition_lock_reason(from_area: String, to_area: String) -> String:
	ensure_data_loaded()
	if data == null or not data.areas.has(from_area):
		return "通道尚未解锁。"
	var area_def: Dictionary = data.get_area(from_area)
	for ex_raw: Variant in (area_def.get("exits", []) as Array):
		if typeof(ex_raw) != TYPE_DICTIONARY:
			continue
		var ex: Dictionary = ex_raw as Dictionary
		if str(ex.get("target_area", "")) != to_area:
			continue
		var hint: String = str(ex.get("unlock_hint", ""))
		if hint != "":
			return hint
	return "通道尚未解锁，请先完成本区主线目标。"


func enter_area(area_id: String, sp_id: String = "", pos_override: Vector2 = Vector2(-1.0, -1.0)) -> bool:
	ensure_data_loaded()
	if data != null and not data.areas.has(area_id):
		return false
	var chosen_spawn: String = sp_id
	if chosen_spawn == "" and data != null:
		chosen_spawn = str(data.get_area(area_id).get("default_spawn", "start"))
	if chosen_spawn == "":
		chosen_spawn = "start"
	current_area = area_id
	spawn_id = chosen_spawn
	if pos_override.x >= 0.0 and pos_override.y >= 0.0:
		player_pos = pos_override
	else:
		player_pos = _resolve_spawn_pos(area_id, chosen_spawn)
	area_changed.emit(current_area, spawn_id)
	return true


func add_card(card_id: String, mutations: Array[String] = []) -> bool:
	if card_id == "":
		return false
	var mut_copy: Array[String] = []
	for m: String in mutations:
		mut_copy.append(m)
	deck_entries.append({
		"card_id": card_id,
		"mutations": mut_copy,
	})
	deck_changed.emit()
	return true


func get_deck_copy() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in deck_entries:
		var muts: Array[String] = []
		for mv: Variant in (entry.get("mutations", []) as Array):
			muts.append(str(mv))
		out.append({
			"card_id": str(entry.get("card_id", "")),
			"mutations": muts,
		})
	return out


func add_module(module_id: String) -> bool:
	if module_id == "" or modules.has(module_id):
		return false
	modules.append(module_id)
	deck_changed.emit()
	return true


func add_shards(delta: int) -> void:
	if delta <= 0:
		return
	shards += delta
	shards_changed.emit(shards)


func spend_shards(cost: int) -> bool:
	if cost < 0 or shards < cost:
		return false
	shards -= cost
	shards_changed.emit(shards)
	return true


func add_supply(kind: String, delta: int) -> bool:
	if delta <= 0 or not supplies.has(kind):
		return false
	supplies[kind] = int(supplies.get(kind, 0)) + delta
	supplies_changed.emit(supplies.duplicate(true))
	return true


func has_required_supplies() -> bool:
	ensure_data_loaded()
	var req: Dictionary = data.config.get("required_supplies", { "oxygen": 2, "fuel": 4, "biomaterial": 1 }) as Dictionary if data != null else { "oxygen": 2, "fuel": 4, "biomaterial": 1 }
	for k_var: Variant in req.keys():
		var k: String = str(k_var)
		var need: int = int(roundf(float(req[k_var])))
		if int(supplies.get(k, 0)) < need:
			return false
	return true


func is_reward_claimed(reward_key: String) -> bool:
	return bool(rewards_claimed.get(reward_key, false))


func claim_reward_once(reward_key: String, payload: Dictionary) -> Dictionary:
	if reward_key == "":
		return { "ok": false, "claimed": false, "reason": "empty_reward_key" }
	if is_reward_claimed(reward_key):
		return { "ok": true, "claimed": false, "reason": "already_claimed" }

	rewards_claimed[reward_key] = true
	var added_cards: Array[String] = []
	for cid_var: Variant in (payload.get("cards", []) as Array):
		var cid: String = str(cid_var)
		if add_card(cid):
			added_cards.append(cid)

	var added_modules: Array[String] = []
	for mid_var: Variant in (payload.get("modules", []) as Array):
		var mid: String = str(mid_var)
		if add_module(mid):
			added_modules.append(mid)

	var added_shards: int = int(roundf(float(payload.get("shards", 0))))
	if added_shards > 0:
		add_shards(added_shards)

	var added_supplies: Dictionary = {}
	var sup_raw: Variant = payload.get("supplies", {})
	if typeof(sup_raw) == TYPE_DICTIONARY:
		var sup_dict: Dictionary = sup_raw as Dictionary
		for sk_var: Variant in sup_dict.keys():
			var sk: String = str(sk_var)
			var sv: int = int(roundf(float(sup_dict[sk_var])))
			if sv > 0 and add_supply(sk, sv):
				added_supplies[sk] = sv

	var added_clues: Array[String] = []
	for cl_var: Variant in (payload.get("clues", []) as Array):
		var clid: String = str(cl_var)
		if add_clue(clid, false):
			added_clues.append(clid)

	return {
		"ok": true,
		"claimed": true,
		"cards": added_cards,
		"modules": added_modules,
		"shards": added_shards,
		"supplies": added_supplies,
		"clues": added_clues,
	}


func claim_b04_pre_supply() -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "claimed": false, "reason": "no_data" }
	var key: String = str(data.config.get("b04_pre_supply_reward_key", "P6_PRE_SUPPLY"))
	var cards: Array = data.config.get("b04_pre_supply_cards", []) as Array
	var res: Dictionary = claim_reward_once(key, { "cards": cards })
	if bool(res.get("claimed", false)):
		set_flag("p6_pre_supply_claimed", true)
	return res


func claim_p5_upgrade() -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "claimed": false, "reason": "no_data" }
	var key: String = str(data.config.get("p5_upgrade_reward_key", "P5_UPGRADE"))
	var mod_id: String = str(data.config.get("p5_upgrade_module", "entropy_expander"))
	var res: Dictionary = claim_reward_once(key, { "modules": [mod_id] })
	if bool(res.get("claimed", false)):
		set_flag("p5_upgrade_installed", true)
	return res


func buy_shop_card(card_id: String) -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "reason": "no_data" }
	var item: Dictionary = data.get_shop_item(card_id)
	if item.is_empty():
		return { "ok": false, "reason": "invalid_shop_item" }
	if shop_bought.has(card_id):
		return { "ok": false, "reason": "already_bought" }
	var price: int = int(roundf(float(item.get("price", 0))))
	if shards < price:
		return { "ok": false, "reason": "not_enough_shards" }
	if not spend_shards(price):
		return { "ok": false, "reason": "not_enough_shards" }
	shop_bought.append(card_id)
	add_card(card_id)
	return {
		"ok": true,
		"card_id": card_id,
		"price": price,
		"shards_left": shards,
	}


func has_clue(clue_id: String) -> bool:
	return clues_found.has(clue_id)


func add_clue(clue_id: String, recovered: bool = false) -> bool:
	ensure_data_loaded()
	if data != null and not data.clues.has(clue_id):
		return false
	if clues_found.has(clue_id):
		return false
	clues_found.append(clue_id)
	if recovered and not clues_recovered.has(clue_id):
		clues_recovered.append(clue_id)
	clue_added.emit(clue_id, recovered)
	return true


func get_missing_recoverable_clues() -> Array[String]:
	ensure_data_loaded()
	var missing: Array[String] = []
	if data == null:
		return missing
	for cid: String in data.get_recoverable_clue_ids():
		if not clues_found.has(cid):
			missing.append(cid)
	return missing


func recover_missing_optional_clues() -> Array[String]:
	var missing: Array[String] = get_missing_recoverable_clues()
	var recovered_now: Array[String] = []
	for cid: String in missing:
		if add_clue(cid, true):
			recovered_now.append(cid)
	if not recovered_now.is_empty():
		seven_recovery_used = true
		set_flag("seven_recovery_done", true)
	return recovered_now


func get_clue_progress() -> Dictionary:
	ensure_data_loaded()
	var req_total: int = 0
	var req_got: int = 0
	var opt_total: int = 0
	var opt_got: int = 0
	if data != null:
		for cid: String in data.get_required_clue_ids():
			req_total += 1
			if clues_found.has(cid):
				req_got += 1
		for cid2: String in data.get_optional_clue_ids():
			opt_total += 1
			if clues_found.has(cid2):
				opt_got += 1
	return {
		"required_found": req_got,
		"required_total": req_total,
		"optional_found": opt_got,
		"optional_total": opt_total,
		"total_found": clues_found.size(),
		"total": req_total + opt_total,
	}


func can_synth(synth_id: String) -> bool:
	ensure_data_loaded()
	if data == null:
		return false
	var recipe: Dictionary = data.get_synth(synth_id)
	if recipe.is_empty():
		return false
	for req_var: Variant in (recipe.get("requires", []) as Array):
		if not clues_found.has(str(req_var)):
			return false
	return true


func attempt_synth(clue_ids: Array[String]) -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "reason": "no_data" }
	var normalized: Array[String] = []
	for cid: String in clue_ids:
		if not clues_found.has(cid):
			return { "ok": false, "reason": "clue_not_owned", "missing_clue": cid }
		if not normalized.has(cid):
			normalized.append(cid)
	normalized.sort()
	if normalized.size() != clue_ids.size():
		return { "ok": false, "reason": "duplicate_clue_input" }

	for sid: String in data.synth_order:
		var recipe: Dictionary = data.get_synth(sid)
		var req_sorted: Array[String] = []
		for r_var: Variant in (recipe.get("requires", []) as Array):
			req_sorted.append(str(r_var))
		req_sorted.sort()
		if req_sorted == normalized:
			var already: bool = synth_done.has(sid)
			if not already:
				synth_done.append(sid)
				if bool(recipe.get("tutorial", false)):
					set_flag("clue_tutorial_done", true)
				set_flag("synth_" + sid.to_lower(), true)
				synth_completed.emit(sid)
			return {
				"ok": true,
				"synth_id": sid,
				"already_done": already,
				"result_text": str(recipe.get("result_text", "")),
				"question": str(recipe.get("question", "")),
				"reason": "already_done" if already else "",
			}
	return {
		"ok": false,
		"synth_id": "",
		"already_done": false,
		"result_text": "",
		"question": "",
		"reason": "no_matching_recipe",
	}


func get_or_roll_event_variant(anchor_id: String) -> String:
	ensure_data_loaded()
	if data == null or not data.event_anchors.has(anchor_id):
		return ""
	if event_anchors.has(anchor_id):
		var cur: Dictionary = event_anchors[anchor_id] as Dictionary
		var existing: String = str(cur.get("variant", ""))
		if existing != "":
			return existing
	var rng: BattleRng = BattleRng.new()
	var idx: int = data.event_anchor_order.find(anchor_id)
	rng.init_seed(variation_seed + (idx + 1) * 7919)
	var picked: String = _pick_weighted_variant(data.get_event_anchor(anchor_id), rng)
	event_anchors[anchor_id] = {
		"variant": picked,
		"resolved": false,
		"rewarded": false,
		"choice_id": "",
	}
	return picked


func is_event_resolved(anchor_id: String) -> bool:
	if not event_anchors.has(anchor_id):
		return false
	return bool((event_anchors[anchor_id] as Dictionary).get("resolved", false))


func trigger_event_anchor(anchor_id: String, choice_id: String = "") -> Dictionary:
	ensure_data_loaded()
	if data == null or not data.event_anchors.has(anchor_id):
		return { "ok": false, "reason": "unknown_anchor" }
	var variant_id: String = get_or_roll_event_variant(anchor_id)
	var st_entry: Dictionary = event_anchors[anchor_id] as Dictionary
	if bool(st_entry.get("resolved", false)):
		return {
			"ok": false,
			"reason": "already_resolved",
			"anchor_id": anchor_id,
			"variant_id": variant_id,
		}
	var vdef: Dictionary = data.get_event_variant(anchor_id, variant_id)
	if vdef.is_empty():
		return { "ok": false, "reason": "unknown_variant" }

	var effects: Array = vdef.get("effects", []) as Array
	var used_choice: String = choice_id
	var choices: Array = vdef.get("choices", []) as Array
	if choice_id != "" and not choices.is_empty():
		for ch_raw: Variant in choices:
			if typeof(ch_raw) == TYPE_DICTIONARY:
				var ch: Dictionary = ch_raw as Dictionary
				if str(ch.get("id", "")) == choice_id:
					effects = ch.get("effects", effects) as Array
					break
	elif used_choice == "" and not choices.is_empty() and typeof(choices[0]) == TYPE_DICTIONARY:
		used_choice = str((choices[0] as Dictionary).get("id", ""))

	var applied: Array[Dictionary] = []
	if not bool(st_entry.get("rewarded", false)):
		for eff_raw: Variant in effects:
			if typeof(eff_raw) == TYPE_DICTIONARY:
				applied.append(_apply_event_effect(eff_raw as Dictionary))
		st_entry["rewarded"] = true

	st_entry["resolved"] = true
	st_entry["choice_id"] = used_choice
	event_anchors[anchor_id] = st_entry
	if not event_done.has(anchor_id):
		event_done.append(anchor_id)
	set_flag("event_%s_resolved" % anchor_id, true)
	event_resolved.emit(anchor_id, variant_id)
	return {
		"ok": true,
		"anchor_id": anchor_id,
		"variant_id": variant_id,
		"dialog_id": str(vdef.get("dialog_id", "")),
		"choice_id": used_choice,
		"applied_effects": applied,
	}


func _apply_event_effect(eff: Dictionary) -> Dictionary:
	var etype: String = str(eff.get("type", ""))
	if etype == "clue_if_missing":
		var cid: String = str(eff.get("id", ""))
		if not has_clue(cid) and add_clue(cid, false):
			return { "type": "clue", "id": cid }
		var fallback: Variant = eff.get("else", null)
		if typeof(fallback) == TYPE_DICTIONARY:
			return _apply_event_effect(fallback as Dictionary)
		return { "type": "noop" }
	if etype == "shards":
		var amt: int = int(roundf(float(eff.get("value", 0))))
		add_shards(amt)
		return { "type": "shards", "value": amt }
	if etype == "supply":
		var kind: String = str(eff.get("kind", ""))
		var amt2: int = int(roundf(float(eff.get("value", 0))))
		add_supply(kind, amt2)
		return { "type": "supply", "kind": kind, "value": amt2 }
	if etype == "flag":
		var fname: String = str(eff.get("name", ""))
		var fval: Variant = eff.get("value", true)
		set_flag(fname, fval)
		return { "type": "flag", "name": fname, "value": fval }
	return { "type": "noop" }


func solve_p4_wiring(connections: Dictionary) -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "reason": "no_data" }
	var sol: Dictionary = data.config.get("p4_wiring_solution", { "lighting": "red", "power": "yellow", "access": "blue" }) as Dictionary
	for port_var: Variant in sol.keys():
		var port: String = str(port_var)
		var expected_wire: String = str(sol[port_var])
		if str(connections.get(port, "")) != expected_wire:
			return { "ok": false, "solved": false, "reason": "wrong_wiring" }
	var already: bool = bool(puzzles_solved.get("p4_wiring", false))
	puzzles_solved["p4_wiring"] = true
	set_flag("p4_lift_powered", true)
	var rkey: String = str(data.config.get("p4_wiring_reward_key", "P4_WIRING"))
	var rshards: int = int(roundf(float(data.config.get("p4_wiring_reward_shards", 20))))
	var reward_res: Dictionary = claim_reward_once(rkey, { "shards": rshards })
	return {
		"ok": true,
		"solved": true,
		"already_solved": already,
		"reward": reward_res,
	}


func solve_p5_terminal(password: String) -> Dictionary:
	ensure_data_loaded()
	if data == null:
		return { "ok": false, "reason": "no_data" }
	var expected: String = str(data.config.get("p5_terminal_password", "417"))
	if password.strip_edges() != expected:
		return { "ok": false, "solved": false, "reason": "wrong_password" }
	var already: bool = bool(puzzles_solved.get("p5_terminal", false))
	puzzles_solved["p5_terminal"] = true
	set_flag("p5_terminal_unlocked", true)
	var rkey: String = str(data.config.get("p5_terminal_reward_key", "P5_TERMINAL"))
	var tclues: Array = data.config.get("p5_terminal_clues", ["C08", "C10"]) as Array
	var reward_res: Dictionary = claim_reward_once(rkey, { "clues": tclues })
	return {
		"ok": true,
		"solved": true,
		"already_solved": already,
		"reward": reward_res,
	}


func is_battle_won(battle_id: String) -> bool:
	return bool(battles_won.get(battle_id, false))


func record_battle_result(battle_id: String, outcome: String) -> Dictionary:
	ensure_data_loaded()
	if data == null or not data.battles.has(battle_id):
		return { "ok": false, "reason": "unknown_battle" }
	var bdef: Dictionary = data.get_battle(battle_id)
	pending_battle = ""
	if outcome != "victory":
		battle_recorded.emit(battle_id, outcome)
		return {
			"ok": true,
			"battle_id": battle_id,
			"outcome": outcome,
			"reward": { "ok": true, "claimed": false, "reason": "defeat" },
		}

	battles_won[battle_id] = true
	var win_flag: String = str(bdef.get("win_flag", ""))
	if win_flag != "":
		set_flag(win_flag, true)
	var rkey: String = str(bdef.get("reward_key", battle_id))
	var reward_res: Dictionary = claim_reward_once(rkey, {
		"cards": bdef.get("reward_cards", []) as Array,
		"modules": bdef.get("reward_modules", []) as Array,
		"clues": bdef.get("reward_clues", []) as Array,
		"shards": int(roundf(float(bdef.get("reward_shards", 0)))),
		"supplies": bdef.get("reward_supplies", {}) as Dictionary,
	})
	battle_recorded.emit(battle_id, "victory")
	return {
		"ok": true,
		"battle_id": battle_id,
		"outcome": "victory",
		"reward": reward_res,
	}


func has_seen_hint(hint_id: String) -> bool:
	return seen_hints.has(hint_id)


func mark_hint_seen(hint_id: String) -> void:
	if hint_id != "" and not seen_hints.has(hint_id):
		seen_hints.append(hint_id)


func to_save_dict() -> Dictionary:
	var deck_out: Array = []
	for entry: Dictionary in deck_entries:
		var muts: Array = []
		for mv: Variant in (entry.get("mutations", []) as Array):
			muts.append(str(mv))
		deck_out.append({
			"card_id": str(entry.get("card_id", "")),
			"mutations": muts,
		})
	return {
		"version": SAVE_VERSION,
		"started": started,
		"prologue_complete": prologue_complete,
		"hero_name": hero_name,
		"guide_name": guide_name,
		"current_area": current_area,
		"spawn_id": spawn_id,
		"player_pos": [player_pos.x, player_pos.y],
		"core_id": core_id,
		"modules": modules.duplicate(),
		"deck_entries": deck_out,
		"shards": shards,
		"supplies": {
			"oxygen": int(supplies.get("oxygen", 0)),
			"fuel": int(supplies.get("fuel", 0)),
			"biomaterial": int(supplies.get("biomaterial", 0)),
		},
		"clues_found": clues_found.duplicate(),
		"clues_recovered": clues_recovered.duplicate(),
		"synth_done": synth_done.duplicate(),
		"battles_won": battles_won.duplicate(true),
		"rewards_claimed": rewards_claimed.duplicate(true),
		"shop_bought": shop_bought.duplicate(),
		"event_anchors": event_anchors.duplicate(true),
		"event_done": event_done.duplicate(),
		"puzzles_solved": puzzles_solved.duplicate(true),
		"seven_recovery_used": seven_recovery_used,
		"flags": flags.duplicate(true),
		"seen_hints": seen_hints.duplicate(),
		"pending_battle": pending_battle,
		"variation_seed": variation_seed,
		"playtime_seconds": playtime_seconds,
	}


func apply_save_dict(raw: Dictionary) -> bool:
	ensure_data_loaded()
	if not raw.has("version"):
		return false
	var ver: int = int(roundf(float(raw.get("version", 0))))
	if ver <= 0 or ver > SAVE_VERSION:
		return false
	var cfg: Dictionary = data.config if data != null else {}

	started = bool(raw.get("started", true))
	prologue_complete = bool(raw.get("prologue_complete", false))
	hero_name = str(raw.get("hero_name", cfg.get("default_hero_name", "江渡")))
	guide_name = str(raw.get("guide_name", cfg.get("default_guide_name", "苏未晞")))
	current_area = str(raw.get("current_area", cfg.get("start_area", "p1_pipe")))
	if data != null and not data.areas.has(current_area):
		current_area = str(cfg.get("start_area", "p1_pipe"))
	spawn_id = str(raw.get("spawn_id", "start"))
	var pos_raw: Variant = raw.get("player_pos", null)
	if typeof(pos_raw) == TYPE_ARRAY and (pos_raw as Array).size() >= 2:
		var parr: Array = pos_raw as Array
		var loaded_pos: Vector2 = Vector2(float(parr[0]), float(parr[1]))
		if loaded_pos.x > 0.0 and loaded_pos.y > 0.0 and loaded_pos.x < 1920.0 and loaded_pos.y < 1080.0:
			player_pos = loaded_pos
		else:
			player_pos = _resolve_spawn_pos(current_area, spawn_id)
	else:
		player_pos = _resolve_spawn_pos(current_area, spawn_id)

	core_id = str(raw.get("core_id", cfg.get("start_core", "furnace")))
	modules = _to_string_array(raw.get("modules", []))

	deck_entries = []
	var deck_raw: Variant = raw.get("deck_entries", raw.get("deck", []))
	if typeof(deck_raw) == TYPE_ARRAY:
		for d_item: Variant in (deck_raw as Array):
			if typeof(d_item) == TYPE_DICTIONARY:
				var dd: Dictionary = d_item as Dictionary
				deck_entries.append({
					"card_id": str(dd.get("card_id", "")),
					"mutations": _to_string_array(dd.get("mutations", [])),
				})
	if deck_entries.is_empty() and data != null:
		for sd_raw: Variant in (cfg.get("start_deck", []) as Array):
			if typeof(sd_raw) == TYPE_DICTIONARY:
				var sdd: Dictionary = sd_raw as Dictionary
				deck_entries.append({
					"card_id": str(sdd.get("card_id", "")),
					"mutations": _to_string_array(sdd.get("mutations", [])),
				})

	shards = maxi(0, int(roundf(float(raw.get("shards", 0)))))
	var sup_in: Dictionary = raw.get("supplies", {}) as Dictionary if typeof(raw.get("supplies", {})) == TYPE_DICTIONARY else {}
	supplies = {
		"oxygen": maxi(0, int(roundf(float(sup_in.get("oxygen", 0))))),
		"fuel": maxi(0, int(roundf(float(sup_in.get("fuel", 0))))),
		"biomaterial": maxi(0, int(roundf(float(sup_in.get("biomaterial", 0))))),
	}

	clues_found = _to_string_array(raw.get("clues_found", raw.get("clues", [])))
	clues_recovered = _to_string_array(raw.get("clues_recovered", []))
	synth_done = _to_string_array(raw.get("synth_done", []))
	battles_won = _to_bool_dict(raw.get("battles_won", {}))
	rewards_claimed = _to_bool_dict(raw.get("rewards_claimed", {}))
	shop_bought = _to_string_array(raw.get("shop_bought", raw.get("shop_purchased", [])))
	event_done = _to_string_array(raw.get("event_done", []))
	puzzles_solved = _to_bool_dict(raw.get("puzzles_solved", {}))
	seven_recovery_used = bool(raw.get("seven_recovery_used", false))
	flags = (raw.get("flags", {}) as Dictionary).duplicate(true) if typeof(raw.get("flags", {})) == TYPE_DICTIONARY else {}
	seen_hints = _to_string_array(raw.get("seen_hints", []))
	pending_battle = str(raw.get("pending_battle", ""))
	variation_seed = int(roundf(float(raw.get("variation_seed", DEFAULT_VARIATION_SEED))))
	if variation_seed <= 0:
		variation_seed = DEFAULT_VARIATION_SEED
	playtime_seconds = float(raw.get("playtime_seconds", 0.0))

	event_anchors = {}
	var ea_raw: Variant = raw.get("event_anchors", {})
	if typeof(ea_raw) == TYPE_DICTIONARY:
		var ea_dict: Dictionary = ea_raw as Dictionary
		for ak_var: Variant in ea_dict.keys():
			var ak: String = str(ak_var)
			if typeof(ea_dict[ak_var]) == TYPE_DICTIONARY:
				var ev_st: Dictionary = ea_dict[ak_var] as Dictionary
				event_anchors[ak] = {
					"variant": str(ev_st.get("variant", "")),
					"resolved": bool(ev_st.get("resolved", false)),
					"rewarded": bool(ev_st.get("rewarded", false)),
					"choice_id": str(ev_st.get("choice_id", "")),
				}
	# Ensure any missing anchor gets a deterministic variant without re-rolling saved ones
	if data != null:
		for anchor_id: String in data.event_anchor_order:
			get_or_roll_event_variant(anchor_id)
	return true


func save_game() -> Error:
	var tmp_path: String = save_path + ".tmp"
	var bak_path: String = save_path + ".bak"
	var abs_save: String = ProjectSettings.globalize_path(save_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_bak: String = ProjectSettings.globalize_path(bak_path)
	var parent_dir: String = abs_save.get_base_dir()
	if parent_dir != "":
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		var err: Error = FileAccess.get_open_error()
		save_completed.emit(false, save_path)
		return err
	var json_str: String = JSON.stringify(to_save_dict(), "  ")
	if not f.store_string(json_str):
		f.close()
		save_completed.emit(false, save_path)
		return ERR_FILE_CANT_WRITE
	f.flush()
	f.close()

	if FileAccess.file_exists(save_path):
		var bak_err: Error = DirAccess.rename_absolute(abs_save, abs_bak)
		if bak_err != OK:
			push_warning("PrologueState backup rename returned %d" % int(bak_err))
	var ren_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	save_completed.emit(ren_err == OK, save_path)
	return ren_err


func load_game() -> bool:
	var candidates: Array[String] = [save_path, save_path + ".bak"]
	for cand: String in candidates:
		if not FileAccess.file_exists(cand):
			continue
		var txt: String = FileAccess.get_file_as_string(cand)
		var parser: JSON = JSON.new()
		if parser.parse(txt) != OK:
			continue
		var parsed: Variant = parser.data
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		if apply_save_dict(parsed as Dictionary):
			return true
	return false


func has_save() -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak")


func delete_save() -> void:
	for p: String in [save_path, save_path + ".bak", save_path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


static func _to_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) == TYPE_ARRAY:
		for item: Variant in (raw as Array):
			out.append(str(item))
	return out


static func _to_bool_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		for k_var: Variant in d.keys():
			out[str(k_var)] = bool(d[k_var])
	return out
