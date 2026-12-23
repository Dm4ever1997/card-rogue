extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_load_all_seven_files_and_cross_refs",
		"test_forbidden_old_draft_terms",
		"test_mainline_dialogue_spoiler_boundary",
		"test_optional_encounters_and_calm_weather_pool",
		"test_reject_bad_cross_refs",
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


func _collect_strings(v: Variant, out: Array[String]) -> void:
	var t: int = typeof(v)
	if t == TYPE_STRING:
		out.append(str(v))
	elif t == TYPE_ARRAY:
		for item: Variant in (v as Array):
			_collect_strings(item, out)
	elif t == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		for k_var: Variant in d.keys():
			_collect_strings(d[k_var], out)


func test_load_all_seven_files_and_cross_refs() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	assert_true(bool(core_res.get("ok", false)), "core DataLoader.load_all ok")
	var gd: GameData = core_res.get("data") as GameData
	assert_true(gd != null, "GameData non-null")
	if gd == null:
		return true

	var res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	var errs: Array = res.get("errors", []) as Array
	assert_true(bool(res.get("ok", false)), "PrologueData.load_all ok (errors=%s)" % str(errs))
	assert_eq(errs.size(), 0, "PrologueData zero validation errors")
	var pd: PrologueData = res.get("data") as PrologueData
	assert_true(pd != null, "PrologueData non-null")
	if pd == null:
		return true

	assert_eq(str(pd.config.get("default_hero_name", "")), "江渡", "default hero name is 江渡")
	assert_eq(str(pd.config.get("default_guide_name", "")), "苏未晞", "default guide name is 苏未晞")
	assert_eq(str(pd.config.get("start_area", "")), "p1_pipe", "start area p1_pipe")
	assert_eq(str(pd.config.get("start_core", "")), "furnace", "start core furnace")
	assert_eq((pd.config.get("start_deck", []) as Array).size(), 11, "start deck has 11 cards")
	assert_eq(pd.shop_order.size(), 4, "4 fixed shop items")

	assert_eq(pd.area_order.size(), 6, "6 prologue areas P1-P6")
	for aid: String in ["p1_pipe", "p2_homes", "p3_bridge", "p4_market", "p5_dock", "p6_launch"]:
		assert_true(pd.areas.has(aid), "area exists: %s" % aid)

	assert_eq(pd.event_anchor_order.size(), 4, "4 event anchors B1/C1/D1/E1")
	for an_id: String in ["B1", "C1", "D1", "E1"]:
		var an: Dictionary = pd.get_event_anchor(an_id)
		assert_eq((an.get("variants", []) as Array).size(), 2, "anchor %s has 2 variants" % an_id)

	assert_eq(pd.clue_order.size(), 12, "12 clues C01-C12")
	assert_eq(pd.get_required_clue_ids().size(), 8, "8 required clues")
	assert_eq(pd.get_optional_clue_ids().size(), 4, "4 optional clues")
	var rec_ids: Array[String] = pd.get_recoverable_clue_ids()
	rec_ids.sort()
	var exp_rec: Array[String] = ["C05", "C09", "C11", "C12"]
	assert_eq(rec_ids, exp_rec, "recoverable optional clues are C05/C09/C11/C12")

	assert_eq(pd.synth_order.size(), 4, "4 synth recipes S01-S04")
	var s01: Dictionary = pd.get_synth("S01")
	assert_eq(bool(s01.get("tutorial", false)), true, "S01 is tutorial synth")
	assert_eq(s01.get("requires", []), ["C01", "C03", "C04"], "S01 requires C01+C03+C04")

	assert_eq(pd.battle_order.size(), 6, "6 battles B01-B04 + O01-O02")
	for bid: String in ["B01", "B02", "B03", "B04", "O01", "O02"]:
		var bdef: Dictionary = pd.get_battle(bid)
		assert_true(not bdef.is_empty(), "battle exists: %s" % bid)
		assert_true(gd.has_encounter(str(bdef.get("encounter_id", ""))), "battle %s encounter exists in GameData" % bid)
	return true


func test_forbidden_old_draft_terms() -> bool:
	var loaded: Dictionary = PrologueData.load_bundle("res://data/prologue")
	assert_true(bool(loaded.get("ok", false)), "bundle loads for forbidden term scan")
	var bundle: Dictionary = loaded.get("bundle", {}) as Dictionary
	var all_strings: Array[String] = []
	_collect_strings(bundle, all_strings)
	assert_true(all_strings.size() > 50, "scanned prologue text entries")

	var forbidden: Array[String] = [
		"先遣队",
		"第一批",
		"哈尔登",
		"沃斯",
		"名单受害者",
		"外星人",
		"外星文明",
		"圈养",
	]
	for term: String in forbidden:
		var hit: String = ""
		for s: String in all_strings:
			if s.contains(term):
				hit = s
				break
		assert_eq(hit, "", "forbidden old-draft/spoiler term absent: %s" % term)
	return true


func test_mainline_dialogue_spoiler_boundary() -> bool:
	var res: Dictionary = PrologueData.load_all("res://data/prologue")
	var pd: PrologueData = res.get("data") as PrologueData
	assert_true(pd != null, "PrologueData loaded for spoiler boundary check")
	if pd == null:
		return true

	var restricted_mainline: Array[String] = ["牧者", "外方", "保留地"]
	for did: String in pd.dialogue_order:
		var dlg: Dictionary = pd.get_dialogue(did)
		if str(dlg.get("category", "")) != "main":
			continue
		for n_raw: Variant in (dlg.get("nodes", []) as Array):
			var txt: String = str((n_raw as Dictionary).get("text", ""))
			for word: String in restricted_mainline:
				assert_true(not txt.contains(word), "mainline dialogue %s does not leak '%s'" % [did, word])
	return true


func test_optional_encounters_and_calm_weather_pool() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	assert_true(gd != null, "GameData loaded")
	if gd == null:
		return true
	assert_eq(gd.encounters.size(), 10, "standard encounters count unchanged (10)")
	assert_eq(gd.prologue_encounters.size(), 2, "2 prologue optional encounters loaded")
	assert_true(gd.has_encounter("p_o01_cargo"), "p_o01_cargo accessible")
	assert_true(gd.has_encounter("p_o02_patrol"), "p_o02_patrol accessible")
	assert_true(gd.zone_pools.has("prologue_calm"), "prologue_calm weather pool exists")
	var calm_pool: Dictionary = gd.zone_pools["prologue_calm"] as Dictionary
	assert_eq(calm_pool.size(), 1, "prologue_calm has only 1 weather entry")
	assert_true(calm_pool.has("calm"), "prologue_calm contains calm")
	return true


func test_reject_bad_cross_refs() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	var loaded: Dictionary = PrologueData.load_bundle("res://data/prologue")
	var bad_bundle: Dictionary = (loaded.get("bundle", {}) as Dictionary).duplicate(true)

	# 1. Unknown card in start_deck
	var cfg: Dictionary = bad_bundle["config"] as Dictionary
	var sdeck: Array = cfg["start_deck"] as Array
	(sdeck[0] as Dictionary)["card_id"] = "nonexistent_card_xyz"
	# 2. Unknown encounter in battles
	var battles_arr: Array = (bad_bundle["battles"] as Dictionary)["battles"] as Array
	(battles_arr[0] as Dictionary)["encounter_id"] = "nonexistent_encounter_xyz"
	# 3. Unknown clue in synth
	var synth_arr: Array = (bad_bundle["synth"] as Dictionary)["recipes"] as Array
	((synth_arr[0] as Dictionary)["requires"] as Array)[0] = "C99"
	# 4. Unknown exit target in areas
	var areas_arr: Array = (bad_bundle["areas"] as Dictionary)["areas"] as Array
	(((areas_arr[0] as Dictionary)["exits"] as Array)[0] as Dictionary)["target_area"] = "p99_void"

	var errs: Array[String] = PrologueData.validate_bundle(bad_bundle, gd)
	assert_has_error_containing(errs, "nonexistent_card_xyz", "reject unknown start_deck card")
	assert_has_error_containing(errs, "nonexistent_encounter_xyz", "reject unknown encounter_id")
	assert_has_error_containing(errs, "C99", "reject unknown synth clue_id")
	assert_has_error_containing(errs, "p99_void", "reject unknown area exit")
	return true
