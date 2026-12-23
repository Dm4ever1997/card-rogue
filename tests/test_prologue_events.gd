extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_events_slot.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_all_eight_variants_clues_and_fallback_shards",
		"test_no_repeat_trigger_and_save_determinism",
		"test_e1_resource_variants",
	]
	for t: String in tests:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	_cleanup_test_files()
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


func _cleanup_test_files() -> void:
	for p: String in [TEST_SAVE_PATH, TEST_SAVE_PATH + ".bak", TEST_SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _make_state_with_forced_variant(anchor_id: String, variant_id: String) -> PrologueStateManager:
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_save_path_for_test(TEST_SAVE_PATH)
	st.ensure_data_loaded()
	st.new_game(55501)
	st.event_anchors[anchor_id] = {
		"variant": variant_id,
		"resolved": false,
		"rewarded": false,
		"choice_id": "",
	}
	return st


func test_all_eight_variants_clues_and_fallback_shards() -> bool:
	# Test all 6 clue-bearing variants (B1-A/B, C1-A/B, D1-A/B):
	# both when clue is missing (grants clue) and when clue already owned (grants fallback shards).
	var cases: Array[Dictionary] = [
		{ "anchor": "B1", "variant": "ev_b1_child", "clue": "C05", "fallback_shards": 15 },
		{ "anchor": "B1", "variant": "ev_b1_radio", "clue": "C11", "fallback_shards": 15 },
		{ "anchor": "C1", "variant": "ev_c1_meteor", "clue": "C12", "fallback_shards": 15 },
		{ "anchor": "C1", "variant": "ev_c1_worker", "clue": "C09", "fallback_shards": 15 },
		{ "anchor": "D1", "variant": "ev_d1_broker", "clue": "C11", "fallback_shards": 20 },
		{ "anchor": "D1", "variant": "ev_d1_terminal", "clue": "C09", "fallback_shards": 20 },
	]
	for c: Dictionary in cases:
		var aid: String = str(c["anchor"])
		var vid: String = str(c["variant"])
		var cid: String = str(c["clue"])
		var fb: int = int(c["fallback_shards"])

		# Case 1: clue missing -> grants clue, 0 shards
		var st1: PrologueStateManager = _make_state_with_forced_variant(aid, vid)
		var res1: Dictionary = st1.trigger_event_anchor(aid)
		assert_true(bool(res1.get("ok", false)), "%s/%s trigger ok (missing clue)" % [aid, vid])
		assert_eq(str(res1.get("variant_id", "")), vid, "%s variant matches" % vid)
		assert_true(st1.has_clue(cid), "%s grants clue %s" % [vid, cid])
		assert_eq(st1.shards, 0, "%s grants 0 shards when clue was new" % vid)
		assert_true(st1.is_event_resolved(aid), "%s marked resolved" % aid)
		assert_true(st1.event_done.has(aid), "%s recorded in event_done" % aid)
		st1.free()

		# Case 2: clue already owned -> grants fallback shards, no duplicate clue
		var st2: PrologueStateManager = _make_state_with_forced_variant(aid, vid)
		st2.add_clue(cid)
		var clue_count_before: int = st2.clues_found.size()
		var res2: Dictionary = st2.trigger_event_anchor(aid)
		assert_true(bool(res2.get("ok", false)), "%s/%s trigger ok (owned clue)" % [aid, vid])
		assert_eq(st2.clues_found.size(), clue_count_before, "%s does not duplicate clue" % vid)
		assert_eq(st2.shards, fb, "%s grants fallback %d shards" % [vid, fb])
		st2.free()
	return true


func test_e1_resource_variants() -> bool:
	# E1-A: 空船日志 -> oxygen +1, shards +20, flag e1_empty_ship_logged
	var st_a: PrologueStateManager = _make_state_with_forced_variant("E1", "ev_e1_log")
	var res_a: Dictionary = st_a.trigger_event_anchor("E1", "salvage_oxygen")
	assert_true(bool(res_a.get("ok", false)), "E1-A trigger ok")
	assert_eq(int(st_a.supplies.get("oxygen", 0)), 1, "E1-A oxygen +1")
	assert_eq(st_a.shards, 20, "E1-A shards +20")
	assert_true(st_a.is_flag_true("e1_empty_ship_logged"), "E1-A sets flag")
	st_a.free()

	# E1-B: 打盹的船工 -> fuel +1, shards +20, flag e1_dockhand_met
	var st_b: PrologueStateManager = _make_state_with_forced_variant("E1", "ev_e1_dockhand")
	var res_b: Dictionary = st_b.trigger_event_anchor("E1", "take_fuel")
	assert_true(bool(res_b.get("ok", false)), "E1-B trigger ok")
	assert_eq(int(st_b.supplies.get("fuel", 0)), 1, "E1-B fuel +1")
	assert_eq(st_b.shards, 20, "E1-B shards +20")
	assert_true(st_b.is_flag_true("e1_dockhand_met"), "E1-B sets flag")
	st_b.free()
	return true


func test_no_repeat_trigger_and_save_determinism() -> bool:
	_cleanup_test_files()
	var st1: PrologueStateManager = PrologueStateManager.new()
	st1.set_save_path_for_test(TEST_SAVE_PATH)
	st1.ensure_data_loaded()
	st1.new_game(987654)

	# Same seed yields identical rolled variants across runs
	var st_same: PrologueStateManager = PrologueStateManager.new()
	st_same.ensure_data_loaded()
	st_same.new_game(987654)
	for aid: String in ["B1", "C1", "D1", "E1"]:
		assert_eq(st1.get_or_roll_event_variant(aid), st_same.get_or_roll_event_variant(aid), "deterministic variant for %s" % aid)
	st_same.free()

	# Save BEFORE triggering B1, reload, verify B1..E1 variants never re-roll
	var pre_variants: Dictionary = {}
	for aid2: String in ["B1", "C1", "D1", "E1"]:
		pre_variants[aid2] = st1.get_or_roll_event_variant(aid2)
	assert_eq(st1.save_game(), OK, "save before event trigger OK")

	var st2: PrologueStateManager = PrologueStateManager.new()
	st2.set_save_path_for_test(TEST_SAVE_PATH)
	st2.ensure_data_loaded()
	assert_true(st2.load_game(), "reload succeeds")
	for aid3: String in ["B1", "C1", "D1", "E1"]:
		assert_eq(st2.get_or_roll_event_variant(aid3), pre_variants[aid3], "variant for %s unchanged after reload" % aid3)

	# Trigger E1 once -> succeeds; trigger E1 again -> rejected & no double reward
	var first_e1: Dictionary = st2.trigger_event_anchor("E1")
	assert_true(bool(first_e1.get("ok", false)), "E1 first trigger ok")
	var shards_after_first: int = st2.shards
	var second_e1: Dictionary = st2.trigger_event_anchor("E1")
	assert_eq(bool(second_e1.get("ok", true)), false, "E1 repeat trigger rejected")
	assert_eq(str(second_e1.get("reason", "")), "already_resolved", "repeat reason already_resolved")
	assert_eq(st2.shards, shards_after_first, "no duplicate shards on repeat trigger")

	# Save after resolving E1, reload, still cannot re-trigger
	assert_eq(st2.save_game(), OK, "save after E1 resolved OK")
	var st3: PrologueStateManager = PrologueStateManager.new()
	st3.set_save_path_for_test(TEST_SAVE_PATH)
	st3.ensure_data_loaded()
	assert_true(st3.load_game(), "reload after resolve ok")
	assert_true(st3.is_event_resolved("E1"), "E1 remains resolved after reload")
	var third_e1: Dictionary = st3.trigger_event_anchor("E1")
	assert_eq(bool(third_e1.get("ok", true)), false, "E1 still blocked after reload")

	st1.free()
	st2.free()
	st3.free()
	return true
