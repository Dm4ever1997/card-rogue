class_name PrologueData
extends RefCounted

const REQUIRED_FILES: Array[String] = [
	"config",
	"areas",
	"dialogues",
	"events",
	"clues",
	"synth",
	"battles",
]

const VALID_CLUE_CATEGORIES: Array[String] = [
	"father",
	"fan",
	"city",
	"tech",
]

const VALID_OBJECTIVE_TYPES: Array[String] = [
	"defeat_all",
	"survive_turns",
]

var config: Dictionary = {}
var areas: Dictionary[String, Dictionary] = {}
var area_order: Array[String] = []
var dialogues: Dictionary[String, Dictionary] = {}
var dialogue_order: Array[String] = []
var event_anchors: Dictionary[String, Dictionary] = {}
var event_anchor_order: Array[String] = []
var clues: Dictionary[String, Dictionary] = {}
var clue_order: Array[String] = []
var clue_categories: Dictionary[String, Dictionary] = {}
var synth_recipes: Dictionary[String, Dictionary] = {}
var synth_order: Array[String] = []
var battles: Dictionary[String, Dictionary] = {}
var battle_order: Array[String] = []
var shop_items: Dictionary[String, Dictionary] = {}
var shop_order: Array[String] = []


static func load_bundle(base_dir: String = "res://data/prologue") -> Dictionary:
	var bundle: Dictionary = {}
	var errors: Array[String] = []
	for key: String in REQUIRED_FILES:
		var path: String = base_dir.path_join(key + ".json")
		if not FileAccess.file_exists(path):
			errors.append("Missing prologue data file: %s" % path)
			continue
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			errors.append("Failed to parse prologue JSON dictionary: %s" % path)
			continue
		bundle[key] = parsed as Dictionary
	return {
		"ok": errors.is_empty(),
		"bundle": bundle,
		"errors": errors,
	}


static func load_all(base_dir: String = "res://data/prologue", gd: GameData = null) -> Dictionary:
	var loaded: Dictionary = load_bundle(base_dir)
	var errors: Array[String] = []
	for e_var: Variant in (loaded.get("errors", []) as Array):
		errors.append(str(e_var))
	if not errors.is_empty():
		return { "ok": false, "data": null, "errors": errors }

	var game_data: GameData = gd
	if game_data == null:
		var core_res: Dictionary = DataLoader.load_all("res://data")
		if not bool(core_res.get("ok", false)):
			for ce_var: Variant in (core_res.get("errors", []) as Array):
				errors.append("CoreData: %s" % str(ce_var))
			return { "ok": false, "data": null, "errors": errors }
		game_data = core_res.get("data") as GameData

	var bundle: Dictionary = loaded["bundle"] as Dictionary
	var val_errors: Array[String] = validate_bundle(bundle, game_data)
	if not val_errors.is_empty():
		return { "ok": false, "data": null, "errors": val_errors }

	var pdata: PrologueData = build_prologue_data(bundle)
	return { "ok": true, "data": pdata, "errors": [] as Array[String] }


static func validate_bundle(bundle: Dictionary, gd: GameData) -> Array[String]:
	var errors: Array[String] = []
	for key: String in REQUIRED_FILES:
		if not bundle.has(key) or typeof(bundle[key]) != TYPE_DICTIONARY:
			errors.append("Prologue bundle missing dictionary section: %s" % key)
	if not errors.is_empty():
		return errors
	if gd == null:
		errors.append("Prologue validation requires non-null GameData")
		return errors

	var cfg: Dictionary = bundle["config"] as Dictionary
	var areas_doc: Dictionary = bundle["areas"] as Dictionary
	var dialogues_doc: Dictionary = bundle["dialogues"] as Dictionary
	var events_doc: Dictionary = bundle["events"] as Dictionary
	var clues_doc: Dictionary = bundle["clues"] as Dictionary
	var synth_doc: Dictionary = bundle["synth"] as Dictionary
	var battles_doc: Dictionary = bundle["battles"] as Dictionary

	# 1. Collect IDs first for cross-validation
	var area_ids: Dictionary[String, bool] = {}
	var area_list: Array = _get_array(areas_doc, "areas")
	if area_list.is_empty():
		errors.append("areas.areas must be non-empty")
	_collect_unique_ids(area_list, "areas", area_ids, errors)

	var dialogue_ids: Dictionary[String, bool] = {}
	var dialogue_list: Array = _get_array(dialogues_doc, "dialogues")
	if dialogue_list.is_empty():
		errors.append("dialogues.dialogues must be non-empty")
	_collect_unique_ids(dialogue_list, "dialogues", dialogue_ids, errors)

	var clue_ids: Dictionary[String, bool] = {}
	var clue_list: Array = _get_array(clues_doc, "clues")
	if clue_list.is_empty():
		errors.append("clues.clues must be non-empty")
	_collect_unique_ids(clue_list, "clues", clue_ids, errors)

	var synth_ids: Dictionary[String, bool] = {}
	var synth_list: Array = _get_array(synth_doc, "recipes")
	if synth_list.is_empty():
		errors.append("synth.recipes must be non-empty")
	_collect_unique_ids(synth_list, "synth.recipes", synth_ids, errors)

	var battle_ids: Dictionary[String, bool] = {}
	var battle_list: Array = _get_array(battles_doc, "battles")
	if battle_list.is_empty():
		errors.append("battles.battles must be non-empty")
	_collect_unique_ids(battle_list, "battles", battle_ids, errors)

	var anchor_ids: Dictionary[String, bool] = {}
	var anchor_list: Array = _get_array(events_doc, "anchors")
	if anchor_list.is_empty():
		errors.append("events.anchors must be non-empty")
	_collect_unique_ids(anchor_list, "events.anchors", anchor_ids, errors)

	# 2. Validate config.json against core battle data
	var start_area: String = str(cfg.get("start_area", ""))
	if not area_ids.has(start_area):
		errors.append("config.start_area unknown area: %s" % start_area)
	var start_core: String = str(cfg.get("start_core", ""))
	if not gd.starter_cores.has(start_core):
		errors.append("config.start_core unknown core: %s" % start_core)
	var cfg_wp: String = str(cfg.get("weather_pool_override", ""))
	if cfg_wp != "" and not gd.zone_pools.has(cfg_wp):
		errors.append("config.weather_pool_override unknown pool: %s" % cfg_wp)

	var start_deck: Array = _get_array(cfg, "start_deck")
	if start_deck.size() != 11:
		errors.append("config.start_deck expected 11 cards, got %d" % start_deck.size())
	for di: int in range(start_deck.size()):
		var entry_raw: Variant = start_deck[di]
		if typeof(entry_raw) != TYPE_DICTIONARY:
			errors.append("config.start_deck[%d] must be a dictionary" % di)
			continue
		var entry: Dictionary = entry_raw as Dictionary
		var cid: String = str(entry.get("card_id", ""))
		if not gd.cards.has(cid):
			errors.append("config.start_deck[%d] unknown card_id: %s" % [di, cid])
		for mut_var: Variant in _get_array(entry, "mutations"):
			var mid: String = str(mut_var)
			if not gd.mutations.has(mid):
				errors.append("config.start_deck[%d] unknown mutation: %s" % [di, mid])

	for sm_var: Variant in _get_array(cfg, "start_modules"):
		var sm: String = str(sm_var)
		if not gd.modules.has(sm):
			errors.append("config.start_modules unknown module: %s" % sm)

	var upg_mod: String = str(cfg.get("p5_upgrade_module", ""))
	if upg_mod != "" and not gd.modules.has(upg_mod):
		errors.append("config.p5_upgrade_module unknown module: %s" % upg_mod)

	for sup_c_var: Variant in _get_array(cfg, "b04_pre_supply_cards"):
		var scid: String = str(sup_c_var)
		if not gd.cards.has(scid):
			errors.append("config.b04_pre_supply_cards unknown card_id: %s" % scid)

	for tc_var: Variant in _get_array(cfg, "p5_terminal_clues"):
		var tcid: String = str(tc_var)
		if not clue_ids.has(tcid):
			errors.append("config.p5_terminal_clues unknown clue_id: %s" % tcid)

	var shop_seen: Dictionary[String, bool] = {}
	for sh_raw: Variant in _get_array(cfg, "shop_items"):
		if typeof(sh_raw) != TYPE_DICTIONARY:
			errors.append("config.shop_items entry must be dictionary")
			continue
		var sh: Dictionary = sh_raw as Dictionary
		var scid: String = str(sh.get("card_id", ""))
		if not gd.cards.has(scid):
			errors.append("config.shop_items unknown card_id: %s" % scid)
		if shop_seen.has(scid):
			errors.append("config.shop_items duplicate card_id: %s" % scid)
		shop_seen[scid] = true
		var price: int = _to_int(sh.get("price", 0))
		if price <= 0:
			errors.append("config.shop_items[%s] price must be > 0" % scid)

	var cfg_seeds: Dictionary = _get_dict(cfg, "battle_seeds")
	for b_id: String in battle_ids.keys():
		if not cfg_seeds.has(b_id):
			errors.append("config.battle_seeds missing battle: %s" % b_id)

	# 3. Validate areas.json
	for a_raw: Variant in area_list:
		if typeof(a_raw) != TYPE_DICTIONARY:
			continue
		var area: Dictionary = a_raw as Dictionary
		var aid: String = str(area.get("id", ""))
		var sz: Array = _get_array(area, "size")
		if sz.size() != 2 or _to_int(sz[0]) != 1920 or _to_int(sz[1]) != 1080:
			errors.append("area %s size must be [1920, 1080]" % aid)
		var spawns: Dictionary = _get_dict(area, "spawns")
		var def_sp: String = str(area.get("default_spawn", ""))
		if not spawns.has(def_sp):
			errors.append("area %s default_spawn '%s' missing from spawns" % [aid, def_sp])
		for nxt_var: Variant in _get_array(area, "next"):
			var nxt: String = str(nxt_var)
			if not area_ids.has(nxt):
				errors.append("area %s next unknown area: %s" % [aid, nxt])
		for crf_var: Variant in _get_array(area, "can_return_from"):
			var crf: String = str(crf_var)
			if not area_ids.has(crf):
				errors.append("area %s can_return_from unknown area: %s" % [aid, crf])
		for ex_raw: Variant in _get_array(area, "exits"):
			if typeof(ex_raw) != TYPE_DICTIONARY:
				continue
			var ex: Dictionary = ex_raw as Dictionary
			var tgt: String = str(ex.get("target_area", ""))
			if not area_ids.has(tgt):
				errors.append("area %s exit unknown target_area: %s" % [aid, tgt])
		for hs_raw: Variant in _get_array(area, "hotspots"):
			if typeof(hs_raw) != TYPE_DICTIONARY:
				continue
			var hs: Dictionary = hs_raw as Dictionary
			var hsid: String = str(hs.get("id", ""))
			var dlg: String = str(hs.get("dialogue_id", ""))
			if dlg != "" and not dialogue_ids.has(dlg):
				errors.append("area %s hotspot %s unknown dialogue_id: %s" % [aid, hsid, dlg])
			var post_dlg: String = str(hs.get("post_battle_dialogue_id", ""))
			if post_dlg != "" and not dialogue_ids.has(post_dlg):
				errors.append("area %s hotspot %s unknown post_battle_dialogue_id: %s" % [aid, hsid, post_dlg])
			var opt_dlg: String = str(hs.get("optional_listen_dialogue_id", ""))
			if opt_dlg != "" and not dialogue_ids.has(opt_dlg):
				errors.append("area %s hotspot %s unknown optional_listen_dialogue_id: %s" % [aid, hsid, opt_dlg])
			var bid: String = str(hs.get("battle_id", ""))
			if bid != "" and not battle_ids.has(bid):
				errors.append("area %s hotspot %s unknown battle_id: %s" % [aid, hsid, bid])
			var hcid: String = str(hs.get("clue_id", ""))
			if hcid != "" and not clue_ids.has(hcid):
				errors.append("area %s hotspot %s unknown clue_id: %s" % [aid, hsid, hcid])
			var ohcid: String = str(hs.get("optional_clue_id", ""))
			if ohcid != "" and not clue_ids.has(ohcid):
				errors.append("area %s hotspot %s unknown optional_clue_id: %s" % [aid, hsid, ohcid])
			for gc_var: Variant in _get_array(hs, "give_clues"):
				var gcid: String = str(gc_var)
				if not clue_ids.has(gcid):
					errors.append("area %s hotspot %s unknown give_clue: %s" % [aid, hsid, gcid])
			var an_id: String = str(hs.get("anchor_id", ""))
			if an_id != "" and not anchor_ids.has(an_id):
				errors.append("area %s hotspot %s unknown anchor_id: %s" % [aid, hsid, an_id])
			var tr_to: String = str(hs.get("transition_to", ""))
			if tr_to != "" and not area_ids.has(tr_to):
				errors.append("area %s hotspot %s unknown transition_to: %s" % [aid, hsid, tr_to])
			var rmod: String = str(hs.get("reward_module", ""))
			if rmod != "" and not gd.modules.has(rmod):
				errors.append("area %s hotspot %s unknown reward_module: %s" % [aid, hsid, rmod])

	# 4. Validate dialogues.json
	for d_raw: Variant in dialogue_list:
		if typeof(d_raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = d_raw as Dictionary
		var did: String = str(d.get("id", ""))
		var d_area: String = str(d.get("area", ""))
		if d_area != "" and not area_ids.has(d_area):
			errors.append("dialogue %s unknown area: %s" % [did, d_area])
		var nodes: Array = _get_array(d, "nodes")
		if nodes.is_empty():
			errors.append("dialogue %s must have at least 1 node" % did)
		for ni: int in range(nodes.size()):
			var n_raw: Variant = nodes[ni]
			if typeof(n_raw) != TYPE_DICTIONARY:
				errors.append("dialogue %s node[%d] must be dictionary" % [did, ni])
				continue
			var n: Dictionary = n_raw as Dictionary
			if str(n.get("text", "")).strip_edges() == "":
				errors.append("dialogue %s node[%d] empty text" % [did, ni])
			for gc_var: Variant in _get_array(n, "give_clues"):
				var gcid: String = str(gc_var)
				if not clue_ids.has(gcid):
					errors.append("dialogue %s node[%d] unknown clue: %s" % [did, ni, gcid])
			var tb: String = str(n.get("trigger_battle", ""))
			if tb != "" and not battle_ids.has(tb):
				errors.append("dialogue %s node[%d] unknown trigger_battle: %s" % [did, ni, tb])

	# 5. Validate events.json
	for an_raw: Variant in anchor_list:
		if typeof(an_raw) != TYPE_DICTIONARY:
			continue
		var an: Dictionary = an_raw as Dictionary
		var an_id: String = str(an.get("id", ""))
		var an_area: String = str(an.get("area", ""))
		if not area_ids.has(an_area):
			errors.append("event anchor %s unknown area: %s" % [an_id, an_area])
		var variants: Array = _get_array(an, "variants")
		if variants.size() < 2:
			errors.append("event anchor %s must define at least 2 variants, got %d" % [an_id, variants.size()])
		var var_ids: Dictionary[String, bool] = {}
		_collect_unique_ids(variants, "events.anchors.%s.variants" % an_id, var_ids, errors)
		for v_raw: Variant in variants:
			if typeof(v_raw) != TYPE_DICTIONARY:
				continue
			var v: Dictionary = v_raw as Dictionary
			var vid: String = str(v.get("id", ""))
			var vdlg: String = str(v.get("dialog_id", ""))
			if not dialogue_ids.has(vdlg):
				errors.append("event variant %s unknown dialog_id: %s" % [vid, vdlg])
			for eff_raw: Variant in _get_array(v, "effects"):
				_validate_event_effect(eff_raw, "event variant %s" % vid, clue_ids, errors)
			for ch_raw: Variant in _get_array(v, "choices"):
				if typeof(ch_raw) != TYPE_DICTIONARY:
					continue
				var ch: Dictionary = ch_raw as Dictionary
				for ceff_raw: Variant in _get_array(ch, "effects"):
					_validate_event_effect(ceff_raw, "event variant %s choice" % vid, clue_ids, errors)

	# 6. Validate clues.json
	var req_count: int = 0
	var opt_count: int = 0
	for c_raw: Variant in clue_list:
		if typeof(c_raw) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = c_raw as Dictionary
		var cid: String = str(c.get("id", ""))
		var cat: String = str(c.get("category", ""))
		if not VALID_CLUE_CATEGORIES.has(cat):
			errors.append("clue %s invalid category: %s" % [cid, cat])
		var sa: String = str(c.get("source_area", ""))
		if not area_ids.has(sa):
			errors.append("clue %s unknown source_area: %s" % [cid, sa])
		if str(c.get("text", "")).strip_edges() == "":
			errors.append("clue %s empty text" % cid)
		if bool(c.get("required", false)):
			req_count += 1
		else:
			opt_count += 1
	if req_count != 8 or opt_count != 4:
		errors.append("clues expected 8 required + 4 optional, got %d required + %d optional" % [req_count, opt_count])

	# 7. Validate synth.json
	var tut_count: int = 0
	for s_raw: Variant in synth_list:
		if typeof(s_raw) != TYPE_DICTIONARY:
			continue
		var s: Dictionary = s_raw as Dictionary
		var sid: String = str(s.get("id", ""))
		var reqs: Array = _get_array(s, "requires")
		if reqs.size() < 2:
			errors.append("synth %s requires at least 2 clues" % sid)
		for rc_var: Variant in reqs:
			var rcid: String = str(rc_var)
			if not clue_ids.has(rcid):
				errors.append("synth %s requires unknown clue_id: %s" % [sid, rcid])
		if str(s.get("result_text", "")).strip_edges() == "":
			errors.append("synth %s empty result_text" % sid)
		if bool(s.get("tutorial", false)):
			tut_count += 1
	if tut_count != 1:
		errors.append("synth expected exactly 1 tutorial recipe (S01), got %d" % tut_count)

	# 8. Validate battles.json
	for b_raw: Variant in battle_list:
		if typeof(b_raw) != TYPE_DICTIONARY:
			continue
		var b: Dictionary = b_raw as Dictionary
		var bid: String = str(b.get("id", ""))
		var b_area: String = str(b.get("area", ""))
		if not area_ids.has(b_area):
			errors.append("battle %s unknown area: %s" % [bid, b_area])
		var enc_id: String = str(b.get("encounter_id", ""))
		if not gd.has_encounter(enc_id):
			errors.append("battle %s unknown encounter_id: %s" % [bid, enc_id])
		var core_id: String = str(b.get("core_id", ""))
		if not gd.starter_cores.has(core_id):
			errors.append("battle %s unknown core_id: %s" % [bid, core_id])
		var bopts: Dictionary = _get_dict(b, "battle_opts")
		var bwp: String = str(bopts.get("weather_pool_override", ""))
		if bwp != "" and not gd.zone_pools.has(bwp):
			errors.append("battle %s unknown weather_pool_override: %s" % [bid, bwp])
		var obj: Dictionary = _get_dict(bopts, "objective")
		if not obj.is_empty():
			var otype: String = str(obj.get("type", ""))
			if not VALID_OBJECTIVE_TYPES.has(otype):
				errors.append("battle %s invalid objective.type: %s" % [bid, otype])
			if otype == "survive_turns" and _to_int(obj.get("turns", 0)) < 1:
				errors.append("battle %s survive_turns objective must have turns >= 1" % bid)
		for rc_var: Variant in _get_array(b, "reward_cards"):
			var rcid: String = str(rc_var)
			if not gd.cards.has(rcid):
				errors.append("battle %s unknown reward_card: %s" % [bid, rcid])
		for rm_var: Variant in _get_array(b, "reward_modules"):
			var rmid: String = str(rm_var)
			if not gd.modules.has(rmid):
				errors.append("battle %s unknown reward_module: %s" % [bid, rmid])
		for rcl_var: Variant in _get_array(b, "reward_clues"):
			var rclid: String = str(rcl_var)
			if not clue_ids.has(rclid):
				errors.append("battle %s unknown reward_clue: %s" % [bid, rclid])

	return errors


static func build_prologue_data(bundle: Dictionary) -> PrologueData:
	var pd: PrologueData = PrologueData.new()
	pd.config = (bundle["config"] as Dictionary).duplicate(true)

	for sh_raw: Variant in _get_array(pd.config, "shop_items"):
		var sh: Dictionary = (sh_raw as Dictionary).duplicate(true)
		var scid: String = str(sh["card_id"])
		pd.shop_items[scid] = sh
		pd.shop_order.append(scid)

	var areas_doc: Dictionary = bundle["areas"] as Dictionary
	for a_raw: Variant in _get_array(areas_doc, "areas"):
		var a: Dictionary = (a_raw as Dictionary).duplicate(true)
		var aid: String = str(a["id"])
		pd.areas[aid] = a
		pd.area_order.append(aid)

	var dialogues_doc: Dictionary = bundle["dialogues"] as Dictionary
	for d_raw: Variant in _get_array(dialogues_doc, "dialogues"):
		var d: Dictionary = (d_raw as Dictionary).duplicate(true)
		var did: String = str(d["id"])
		pd.dialogues[did] = d
		pd.dialogue_order.append(did)

	var events_doc: Dictionary = bundle["events"] as Dictionary
	for an_raw: Variant in _get_array(events_doc, "anchors"):
		var an: Dictionary = (an_raw as Dictionary).duplicate(true)
		var an_id: String = str(an["id"])
		pd.event_anchors[an_id] = an
		pd.event_anchor_order.append(an_id)

	var clues_doc: Dictionary = bundle["clues"] as Dictionary
	var cats_raw: Dictionary = _get_dict(clues_doc, "categories")
	for ck_var: Variant in cats_raw.keys():
		var ck: String = str(ck_var)
		if typeof(cats_raw[ck_var]) == TYPE_DICTIONARY:
			pd.clue_categories[ck] = (cats_raw[ck_var] as Dictionary).duplicate(true)
	for c_raw: Variant in _get_array(clues_doc, "clues"):
		var c: Dictionary = (c_raw as Dictionary).duplicate(true)
		var cid: String = str(c["id"])
		pd.clues[cid] = c
		pd.clue_order.append(cid)

	var synth_doc: Dictionary = bundle["synth"] as Dictionary
	for s_raw: Variant in _get_array(synth_doc, "recipes"):
		var s: Dictionary = (s_raw as Dictionary).duplicate(true)
		var sid: String = str(s["id"])
		pd.synth_recipes[sid] = s
		pd.synth_order.append(sid)

	var battles_doc: Dictionary = bundle["battles"] as Dictionary
	for b_raw: Variant in _get_array(battles_doc, "battles"):
		var b: Dictionary = (b_raw as Dictionary).duplicate(true)
		var bid: String = str(b["id"])
		pd.battles[bid] = b
		pd.battle_order.append(bid)

	return pd


func get_area(area_id: String) -> Dictionary:
	return areas.get(area_id, {})


func get_dialogue(dialogue_id: String) -> Dictionary:
	return dialogues.get(dialogue_id, {})


func get_event_anchor(anchor_id: String) -> Dictionary:
	return event_anchors.get(anchor_id, {})


func get_event_variant(anchor_id: String, variant_id: String) -> Dictionary:
	var an: Dictionary = get_event_anchor(anchor_id)
	for v_raw: Variant in _get_array(an, "variants"):
		if typeof(v_raw) == TYPE_DICTIONARY:
			var v: Dictionary = v_raw as Dictionary
			if str(v.get("id", "")) == variant_id:
				return v
	return {}


func get_clue(clue_id: String) -> Dictionary:
	return clues.get(clue_id, {})


func get_required_clue_ids() -> Array[String]:
	var out: Array[String] = []
	for cid: String in clue_order:
		var c: Dictionary = clues[cid]
		if bool(c.get("required", false)):
			out.append(cid)
	return out


func get_optional_clue_ids() -> Array[String]:
	var out: Array[String] = []
	for cid: String in clue_order:
		var c: Dictionary = clues[cid]
		if not bool(c.get("required", false)):
			out.append(cid)
	return out


func get_recoverable_clue_ids() -> Array[String]:
	var out: Array[String] = []
	for cid: String in clue_order:
		var c: Dictionary = clues[cid]
		if not bool(c.get("required", false)) and bool(c.get("recoverable_by_seven", false)):
			out.append(cid)
	return out


func get_synth(synth_id: String) -> Dictionary:
	return synth_recipes.get(synth_id, {})


func get_battle(battle_id: String) -> Dictionary:
	return battles.get(battle_id, {})


func get_shop_item(card_id: String) -> Dictionary:
	return shop_items.get(card_id, {})


static func _validate_event_effect(eff_raw: Variant, label: String, clue_ids: Dictionary[String, bool], errors: Array[String]) -> void:
	if typeof(eff_raw) != TYPE_DICTIONARY:
		errors.append("%s effect must be dictionary" % label)
		return
	var eff: Dictionary = eff_raw as Dictionary
	var etype: String = str(eff.get("type", ""))
	if etype == "clue_if_missing":
		var cid: String = str(eff.get("id", ""))
		if not clue_ids.has(cid):
			errors.append("%s clue_if_missing unknown clue_id: %s" % [label, cid])
		if eff.has("else"):
			_validate_event_effect(eff.get("else"), label + ".else", clue_ids, errors)
	elif etype == "shards":
		if _to_int(eff.get("value", 0)) < 0:
			errors.append("%s shards effect value must be >= 0" % label)
	elif etype == "supply":
		var sk: String = str(eff.get("kind", ""))
		if not ["oxygen", "fuel", "biomaterial"].has(sk):
			errors.append("%s supply effect invalid kind: %s" % [label, sk])
	elif etype == "flag":
		if str(eff.get("name", "")) == "":
			errors.append("%s flag effect missing name" % label)
	else:
		errors.append("%s unsupported effect type: %s" % [label, etype])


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
