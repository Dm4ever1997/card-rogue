extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_clue_add_dedup_and_progress",
		"test_seven_recovery_only_optional_clues",
		"test_synth_s01_to_s04_valid_and_invalid",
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


func _make_state() -> PrologueStateManager:
	var st: PrologueStateManager = PrologueStateManager.new()
	st.ensure_data_loaded()
	st.new_game(39801)
	return st


func test_clue_add_dedup_and_progress() -> bool:
	var st: PrologueStateManager = _make_state()
	assert_eq(st.add_clue("C01"), true, "add C01")
	assert_eq(st.add_clue("C01"), false, "duplicate C01 ignored")
	assert_eq(st.add_clue("C99"), false, "unknown clue C99 rejected")
	assert_eq(st.clues_found.size(), 1, "1 clue found")

	for cid: String in ["C02", "C03", "C04", "C06", "C07", "C08", "C10"]:
		assert_eq(st.add_clue(cid), true, "add required clue %s" % cid)
	var prog1: Dictionary = st.get_clue_progress()
	assert_eq(int(prog1.get("required_found", 0)), 8, "8/8 required found")
	assert_eq(int(prog1.get("required_total", 0)), 8, "required total 8")
	assert_eq(int(prog1.get("optional_found", 0)), 0, "0/4 optional found")
	assert_eq(int(prog1.get("optional_total", 0)), 4, "optional total 4")

	for opt_id: String in ["C05", "C09", "C11", "C12"]:
		assert_eq(st.add_clue(opt_id), true, "add optional clue %s" % opt_id)
	var prog2: Dictionary = st.get_clue_progress()
	assert_eq(int(prog2.get("total_found", 0)), 12, "all 12 clues found")
	assert_eq(int(prog2.get("optional_found", 0)), 4, "4/4 optional found")

	st.free()
	return true


func test_seven_recovery_only_optional_clues() -> bool:
	var st: PrologueStateManager = _make_state()
	# Player owns C01 (required) and C05 (optional), missing all other required + C09/C11/C12
	st.add_clue("C01")
	st.add_clue("C05")
	var missing_before: Array[String] = st.get_missing_recoverable_clues()
	missing_before.sort()
	var exp_missing: Array[String] = ["C09", "C11", "C12"]
	assert_eq(missing_before, exp_missing, "missing recoverable is only C09/C11/C12 (never required clues)")

	var recovered: Array[String] = st.recover_missing_optional_clues()
	recovered.sort()
	assert_eq(recovered, exp_missing, "7 recovers exactly C09/C11/C12")
	assert_true(st.seven_recovery_used, "seven_recovery_used flag set")
	assert_eq(st.clues_recovered.size(), 3, "3 clues recorded in clues_recovered")

	# Verify required clues were NOT added by 7's recovery
	for req_missing: String in ["C02", "C03", "C04", "C06", "C07", "C08", "C10"]:
		assert_eq(st.has_clue(req_missing), false, "7 recovery never grants required clue %s" % req_missing)

	# Second recovery call returns empty
	var recovered2: Array[String] = st.recover_missing_optional_clues()
	assert_eq(recovered2.size(), 0, "second recovery returns empty when all optional owned")

	st.free()
	return true


func test_synth_s01_to_s04_valid_and_invalid() -> bool:
	var st: PrologueStateManager = _make_state()
	# Missing clues cannot synthesize S01
	st.add_clue("C01")
	st.add_clue("C03")
	assert_eq(st.can_synth("S01"), false, "cannot synth S01 without C04")
	var fail_unowned: Dictionary = st.attempt_synth(["C01", "C03", "C04"])
	assert_eq(bool(fail_unowned.get("ok", true)), false, "reject synth with unowned clue")
	assert_eq(str(fail_unowned.get("reason", "")), "clue_not_owned", "reason clue_not_owned")

	# Add C04 -> S01 succeeds regardless of input order, sets clue_tutorial_done
	st.add_clue("C04")
	assert_eq(st.can_synth("S01"), true, "can_synth S01 true once C01/C03/C04 owned")
	var dup_in: Dictionary = st.attempt_synth(["C01", "C01", "C03"])
	assert_eq(bool(dup_in.get("ok", true)), false, "reject duplicate clue in input")

	var s01_res: Dictionary = st.attempt_synth(["C04", "C01", "C03"])
	assert_true(bool(s01_res.get("ok", false)), "S01 synth succeeds out-of-order")
	assert_eq(str(s01_res.get("synth_id", "")), "S01", "matched S01")
	assert_eq(bool(s01_res.get("already_done", true)), false, "first S01 not already_done")
	assert_true(st.is_flag_true("clue_tutorial_done"), "S01 marks clue_tutorial_done")
	assert_true(st.synth_done.has("S01"), "S01 stored in synth_done")
	assert_eq(str(s01_res.get("question", "")), "为什么是 417？", "S01 unlocks expected question")

	# Repeating S01 returns already_done and does not duplicate entry
	var s01_again: Dictionary = st.attempt_synth(["C01", "C03", "C04"])
	assert_true(bool(s01_again.get("ok", false)), "repeat S01 ok")
	assert_true(bool(s01_again.get("already_done", false)), "repeat S01 reports already_done")
	assert_eq(st.synth_done.size(), 1, "synth_done not duplicated")

	# Unlock all remaining clues and test wrong combo + S02, S03, S04
	for cid: String in ["C02", "C05", "C06", "C07", "C08", "C09", "C10", "C11", "C12"]:
		st.add_clue(cid)

	var wrong_combo: Dictionary = st.attempt_synth(["C01", "C02", "C06"])
	assert_eq(bool(wrong_combo.get("ok", true)), false, "wrong 3-clue combo fails")
	assert_eq(str(wrong_combo.get("reason", "")), "no_matching_recipe", "reason no_matching_recipe")

	var s02: Dictionary = st.attempt_synth(["C06", "C11", "C12"])
	assert_true(bool(s02.get("ok", false)) and str(s02.get("synth_id", "")) == "S02", "S02 synth succeeds")
	var s03: Dictionary = st.attempt_synth(["C07", "C08", "C10"])
	assert_true(bool(s03.get("ok", false)) and str(s03.get("synth_id", "")) == "S03", "S03 synth succeeds")
	var s04: Dictionary = st.attempt_synth(["C02", "C05", "C09"])
	assert_true(bool(s04.get("ok", false)) and str(s04.get("synth_id", "")) == "S04", "S04 synth succeeds")
	assert_eq(st.synth_done.size(), 4, "all 4 synth recipes completed")
	# Clues remain intact after synth
	assert_eq(st.clues_found.size(), 12, "synth never deletes owned clues")

	st.free()
	return true
