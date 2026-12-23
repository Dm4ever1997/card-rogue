extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_load_all_and_counts",
		"test_starter_cores_integrity",
		"test_heal_cards_must_exhaust",
		"test_reject_non_exhaust_heal",
		"test_reject_unknown_op",
		"test_reject_overlapping_enemy_tiles",
		"test_reject_missing_form_by_element",
		"test_reject_non_scaled_damage",
	]
	for t: String in tests:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func assert_true(cond: bool, label: String) -> void:
	assert_eq(cond, true, label)


func assert_has_error_containing(errors: Array[String], needle: String, label: String) -> void:
	var found: bool = false
	for err: String in errors:
		if err.contains(needle):
			found = true
			break
	if found:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected error containing '%s', got %s" % [label, needle, str(errors)])


func _fresh_bundle() -> Dictionary:
	var res: Dictionary = DataLoader.load_bundle("res://data")
	var b: Dictionary = res.get("bundle", {}) as Dictionary
	return b.duplicate(true)


func test_load_all_and_counts() -> bool:
	var res: Dictionary = DataLoader.load_all("res://data")
	var ok: bool = res.get("ok", false) as bool
	var errors: Array = res.get("errors", []) as Array
	assert_true(ok, "load_all ok")
	assert_eq(errors.size(), 0, "load_all zero errors (%s)" % str(errors))
	var gd: GameData = res.get("data") as GameData
	assert_true(gd != null, "GameData non-null")
	if gd == null:
		return true
	assert_eq(gd.elements.size(), 3, "3 elements")
	assert_eq(gd.weathers.size(), 7, "7 base weathers")
	assert_eq(gd.overclocks.size(), 7, "7 overclock weathers")
	assert_eq(gd.tiles.size(), 7, "7 tiles (including emp_field)")
	assert_eq(gd.obstacles.size(), 2, "2 obstacles")
	assert_eq(gd.reactions.size(), 4, "4 reactions")
	assert_eq(gd.cards.size(), 47, "47 cards (including tactical_dash & forward_lunge)")
	assert_eq(gd.mutations.size(), 10, "10 mutations")
	assert_eq(gd.modules.size(), 16, "16 modules")
	assert_eq(gd.starter_cores.size(), 4, "4 starter cores")
	assert_eq(gd.enemies.size(), 10, "10 enemies")
	assert_eq(gd.encounters.size(), 10, "10 encounters")
	return true


func test_starter_cores_integrity() -> bool:
	var res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = res.get("data") as GameData
	assert_true(gd != null, "GameData loads for starter core check")
	if gd == null:
		return true
	for core_id: String in ["furnace", "catapult", "singularity", "phase_prism"]:
		var core: Dictionary = gd.get_starter_core(core_id)
		assert_true(not core.is_empty(), "core exists: %s" % core_id)
		var deck: Array = core.get("starter_deck", []) as Array
		assert_eq(deck.size(), 10, "core %s deck size 10" % core_id)
		var disp: int = 0
		for cid_var: Variant in deck:
			var cid: String = str(cid_var)
			var card: Dictionary = gd.get_card(cid)
			assert_true(not card.is_empty(), "core %s card %s exists" % [core_id, cid])
			assert_true(card.get("uncollectible", false) != true, "core %s card %s collectible" % [core_id, cid])
			var has_disp: bool = false
			for op_raw: Variant in (card.get("ops", []) as Array):
				var op_n: String = str((op_raw as Dictionary).get("op", ""))
				if op_n == "move_self" or op_n == "move_to_tile" or op_n == "push" or op_n == "pull" or op_n == "pull_to_center":
					has_disp = true
			if not has_disp:
				var by_e: Dictionary = card.get("by_element", {}) as Dictionary
				for ek: Variant in by_e.keys():
					var branch: Dictionary = by_e[ek] as Dictionary
					for bop_raw: Variant in (branch.get("ops", []) as Array):
						var bop_n: String = str((bop_raw as Dictionary).get("op", ""))
						if bop_n == "move_self" or bop_n == "move_to_tile" or bop_n == "push" or bop_n == "pull" or bop_n == "pull_to_center":
							has_disp = true
			if has_disp:
				disp += 1
		assert_true(disp >= 3, "core %s displacement cards >= 3 (got %d)" % [core_id, disp])
	return true


func test_heal_cards_must_exhaust() -> bool:
	var res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = res.get("data") as GameData
	assert_true(gd != null, "GameData loads for heal check")
	if gd == null:
		return true
	var heal_cards_found: int = 0
	for cid: String in gd.card_order:
		var card: Dictionary = gd.get_card(cid)
		for op_raw: Variant in (card.get("ops", []) as Array):
			if str((op_raw as Dictionary).get("op", "")) == "heal":
				heal_cards_found += 1
				assert_true(card.get("exhaust", false) == true, "heal card %s exhaust=true" % cid)
	assert_true(heal_cards_found >= 1, "at least 1 heal card exists")
	return true


func test_reject_non_exhaust_heal() -> bool:
	var bundle: Dictionary = _fresh_bundle()
	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	var cards_arr: Array = cards_doc["cards"] as Array
	for c_raw: Variant in cards_arr:
		var c: Dictionary = c_raw as Dictionary
		if str(c.get("id", "")) == "field_patch":
			c["exhaust"] = false
			break
	var errors: Array[String] = DataLoader.validate_bundle(bundle)
	assert_has_error_containing(errors, "must set exhaust=true", "catch non-exhaust heal")
	return true


func test_reject_unknown_op() -> bool:
	var bundle: Dictionary = _fresh_bundle()
	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	var cards_arr: Array = cards_doc["cards"] as Array
	var first_card: Dictionary = cards_arr[0] as Dictionary
	var ops: Array = first_card["ops"] as Array
	ops.append({ "op": "bogus_op_xyz", "value": 100 })
	var errors: Array[String] = DataLoader.validate_bundle(bundle)
	assert_has_error_containing(errors, "unknown op: bogus_op_xyz", "catch unknown op")
	return true


func test_reject_overlapping_enemy_tiles() -> bool:
	var bundle: Dictionary = _fresh_bundle()
	var enc_doc: Dictionary = bundle["encounters"] as Dictionary
	var enc_arr: Array = enc_doc["encounters"] as Array
	for e_raw: Variant in enc_arr:
		var e: Dictionary = e_raw as Dictionary
		if str(e.get("id", "")) == "z1_boss_sweeper":
			var enemies_arr: Array = e["enemies"] as Array
			# boss_sweeper occupies tile 9 and 10 (same row); move mortar from 15 to 10 to overlap
			(enemies_arr[1] as Dictionary)["tile"] = 10
			break
	var errors: Array[String] = DataLoader.validate_bundle(bundle)
	assert_has_error_containing(errors, "overlap", "catch overlapping enemy tiles")
	# 2-tile boss must not wrap across rows: origin at column 5 (tile 11) would spill into tile 12
	var bundle_wrap: Dictionary = _fresh_bundle()
	var enc_arr_w: Array = (bundle_wrap["encounters"] as Dictionary)["encounters"] as Array
	for e_raw_w: Variant in enc_arr_w:
		var ew: Dictionary = e_raw_w as Dictionary
		if str(ew.get("id", "")) == "z1_boss_sweeper":
			((ew["enemies"] as Array)[0] as Dictionary)["tile"] = 11
			break
	var errors_w: Array[String] = DataLoader.validate_bundle(bundle_wrap)
	assert_has_error_containing(errors_w, "crosses the row edge", "catch 2-tile boss crossing the row edge")
	# grid_size must equal grid_width * grid_height
	var bundle_gs: Dictionary = _fresh_bundle()
	(bundle_gs["tiles"] as Dictionary)["grid_size"] = 6
	var errors_gs: Array[String] = DataLoader.validate_bundle(bundle_gs)
	assert_has_error_containing(errors_gs, "grid_width * grid_height", "catch grid_size mismatch")
	# pull_to_center params are validated
	var bundle_pc: Dictionary = _fresh_bundle()
	var cards_pc: Array = (bundle_pc["cards"] as Dictionary)["cards"] as Array
	((cards_pc[0] as Dictionary)["ops"] as Array).append({ "op": "pull_to_center", "center": "nowhere", "radius": 1, "steps": 1 })
	var errors_pc: Array[String] = DataLoader.validate_bundle(bundle_pc)
	assert_has_error_containing(errors_pc, "pull_to_center.center", "catch invalid pull_to_center center")
	# move_to_tile & enemy pursuit / place_tile_target validation
	var bundle_mv: Dictionary = _fresh_bundle()
	var cards_mv: Array = (bundle_mv["cards"] as Dictionary)["cards"] as Array
	((cards_mv[0] as Dictionary)["ops"] as Array).append({ "op": "move_to_tile", "max_steps": 0 })
	var errors_mv: Array[String] = DataLoader.validate_bundle(bundle_mv)
	assert_has_error_containing(errors_mv, "move_to_tile.max_steps", "catch invalid move_to_tile.max_steps")
	var bundle_en: Dictionary = _fresh_bundle()
	var enemies_en: Array = (bundle_en["enemies"] as Dictionary)["enemies"] as Array
	(enemies_en[0] as Dictionary)["pursuit_shield"] = 123
	(((enemies_en[0] as Dictionary)["actions"] as Array)[0] as Dictionary)["place_tile_target"] = "invalid_tgt"
	var errors_en: Array[String] = DataLoader.validate_bundle(bundle_en)
	assert_has_error_containing(errors_en, "pursuit_shield", "catch non-scaled pursuit_shield")
	assert_has_error_containing(errors_en, "place_tile_target", "catch invalid place_tile_target")
	return true


func test_reject_missing_form_by_element() -> bool:
	var bundle: Dictionary = _fresh_bundle()
	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	var cards_arr: Array = cards_doc["cards"] as Array
	for c_raw: Variant in cards_arr:
		var c: Dictionary = c_raw as Dictionary
		if str(c.get("id", "")) == "pulse":
			var by_e: Dictionary = c["by_element"] as Dictionary
			by_e.erase("gravity")
			break
	var errors: Array[String] = DataLoader.validate_bundle(bundle)
	assert_has_error_containing(errors, "missing by_element entry: gravity", "catch missing form by_element")
	return true


func test_reject_non_scaled_damage() -> bool:
	var bundle: Dictionary = _fresh_bundle()
	var cards_doc: Dictionary = bundle["cards"] as Dictionary
	var cards_arr: Array = cards_doc["cards"] as Array
	for c_raw: Variant in cards_arr:
		var c: Dictionary = c_raw as Dictionary
		if str(c.get("id", "")) == "hard_shell":
			var ops: Array = c["ops"] as Array
			(ops[0] as Dictionary)["value"] = 123
			break
	var errors: Array[String] = DataLoader.validate_bundle(bundle)
	assert_has_error_containing(errors, "multiple of 50", "catch non-scaled integer")
	return true
