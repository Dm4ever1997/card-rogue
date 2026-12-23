extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_state_slot.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_initial_state_and_11_card_deck",
		"test_atomic_save_load_and_backup_fallback",
		"test_corrupt_primary_and_future_version_handling",
		"test_shop_idempotency_and_shard_guard",
		"test_reward_idempotency_and_puzzles",
		"test_area_transition_rules_and_reset",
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


func _make_state() -> PrologueStateManager:
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_save_path_for_test(TEST_SAVE_PATH)
	st.ensure_data_loaded()
	return st


func test_initial_state_and_11_card_deck() -> bool:
	var st: PrologueStateManager = _make_state()
	st.new_game(398001)
	assert_eq(st.started, true, "started true")
	assert_eq(st.hero_name, "江渡", "default hero name")
	assert_eq(st.guide_name, "苏未晞", "default guide name")
	assert_eq(st.current_area, "p1_pipe", "initial area p1_pipe")
	assert_eq(st.core_id, "furnace", "initial core furnace")
	assert_eq(st.deck_entries.size(), 11, "initial deck has 11 cards")
	assert_eq(st.modules.size(), 0, "initial modules empty")
	assert_eq(st.shards, 0, "initial shards 0")
	assert_eq(st.event_anchors.size(), 4, "all 4 event anchors pre-rolled deterministically")

	# Empty name falls back to default
	assert_eq(st.set_hero_name("   "), "江渡", "blank hero name falls back to 江渡")
	assert_eq(st.set_guide_name(""), "苏未晞", "blank guide name falls back to 苏未晞")
	assert_eq(st.set_hero_name("测试者"), "测试者", "custom hero name applied")
	assert_eq(st.format_text("你好{hero}与{guide}"), "你好测试者与苏未晞", "format_text substitutes hero and guide")

	st.free()
	return true


func test_atomic_save_load_and_backup_fallback() -> bool:
	_cleanup_test_files()
	var st1: PrologueStateManager = _make_state()
	st1.new_game(777123)
	st1.set_hero_name("林七")
	st1.set_guide_name("未晞")
	st1.add_shards(50)
	st1.add_supply("oxygen", 2)
	st1.add_clue("C01")
	st1.enter_area("p4_market", "start", Vector2(420.0, 680.0))
	var saved_anchors: Dictionary = st1.event_anchors.duplicate(true)

	assert_eq(st1.save_game(), OK, "first atomic save OK")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "primary save exists")
	assert_true(not FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"), "tmp file renamed away")

	# Second save rotates first save into .bak
	st1.add_shards(30) # now 80
	st1.add_clue("C03")
	assert_eq(st1.save_game(), OK, "second atomic save OK")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH + ".bak"), "backup .bak exists after second save")

	var st2: PrologueStateManager = _make_state()
	assert_true(st2.load_game(), "load_game succeeds on primary")
	assert_eq(st2.hero_name, "林七", "hero_name round-tripped")
	assert_eq(st2.guide_name, "未晞", "guide_name round-tripped")
	assert_eq(st2.shards, 80, "shards round-tripped as int 80")
	assert_eq(int(st2.supplies.get("oxygen", 0)), 2, "oxygen supply round-tripped")
	assert_eq(st2.current_area, "p4_market", "current_area round-tripped")
	assert_eq(st2.player_pos, Vector2(420.0, 680.0), "player_pos round-tripped")
	assert_true(st2.has_clue("C01") and st2.has_clue("C03"), "clues round-tripped")
	assert_eq(st2.event_anchors, saved_anchors, "event_anchors preserved identically across save/load")

	# Corrupt primary file -> falls back cleanly to .bak (which had shards == 50)
	var f: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string("{ \"version\": 1, \"broken_json")
	f.close()
	var st3: PrologueStateManager = _make_state()
	assert_true(st3.load_game(), "corrupt primary falls back to .bak")
	assert_eq(st3.shards, 50, "loaded shards from .bak (50)")
	assert_eq(st3.event_anchors, saved_anchors, "event_anchors preserved from .bak")

	st1.free()
	st2.free()
	st3.free()
	return true


func test_corrupt_primary_and_future_version_handling() -> bool:
	_cleanup_test_files()
	# Write corrupt primary with NO backup
	var f: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string("not valid json {{{")
	f.close()
	var st: PrologueStateManager = _make_state()
	assert_eq(st.load_game(), false, "corrupt save without .bak safely returns false")

	# Write future version save -> safely refused
	var f2: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f2.store_string("{\"version\": 99, \"hero_name\": \"未来人\"}")
	f2.close()
	assert_eq(st.load_game(), false, "newer version save safely refused")
	assert_eq(st.hero_name, "江渡", "state untouched after refused load")

	st.free()
	return true


func test_shop_idempotency_and_shard_guard() -> bool:
	var st: PrologueStateManager = _make_state()
	st.new_game(101)
	var start_count: int = st.deck_entries.size()

	# Insufficient shards rejected
	var fail_low: Dictionary = st.buy_shop_card("vent_cannon")
	assert_eq(bool(fail_low.get("ok", true)), false, "reject purchase without shards")
	assert_eq(str(fail_low.get("reason", "")), "not_enough_shards", "reason not_enough_shards")
	assert_eq(st.shards, 0, "shards never go negative")
	assert_eq(st.deck_entries.size(), start_count, "deck unchanged on failed buy")

	# Negative spend guard
	assert_eq(st.spend_shards(-10), false, "negative spend rejected")

	# Buy vent_cannon (30 shards)
	st.add_shards(100)
	var ok_buy: Dictionary = st.buy_shop_card("vent_cannon")
	assert_true(bool(ok_buy.get("ok", false)), "buy vent_cannon succeeds")
	assert_eq(st.shards, 70, "shards deducted 100 -> 70")
	assert_eq(st.deck_entries.size(), start_count + 1, "deck grew by 1")

	# Duplicate buy blocked
	var dup_buy: Dictionary = st.buy_shop_card("vent_cannon")
	assert_eq(bool(dup_buy.get("ok", true)), false, "duplicate shop buy blocked")
	assert_eq(str(dup_buy.get("reason", "")), "already_bought", "reason already_bought")
	assert_eq(st.shards, 70, "shards unchanged on duplicate buy")
	assert_eq(st.deck_entries.size(), start_count + 1, "deck unchanged on duplicate buy")

	# Invalid shop card blocked
	var bad_buy: Dictionary = st.buy_shop_card("pulse")
	assert_eq(bool(bad_buy.get("ok", true)), false, "non-shop card blocked")

	st.free()
	return true


func test_reward_idempotency_and_puzzles() -> bool:
	var st: PrologueStateManager = _make_state()
	st.new_game(202)
	var r1: Dictionary = st.claim_reward_once("TEST_KEY", { "cards": ["battering_ram"], "shards": 25 })
	assert_true(bool(r1.get("claimed", false)), "first claim succeeds")
	assert_eq(st.shards, 25, "first claim grants 25 shards")
	assert_eq(st.deck_entries.size(), 12, "first claim adds 1 card")

	var r2: Dictionary = st.claim_reward_once("TEST_KEY", { "cards": ["battering_ram"], "shards": 25 })
	assert_eq(bool(r2.get("claimed", true)), false, "second claim is idempotent no-op")
	assert_eq(st.shards, 25, "shards not doubled")
	assert_eq(st.deck_entries.size(), 12, "cards not duplicated")

	# P4 wiring puzzle
	var w_bad: Dictionary = st.solve_p4_wiring({ "lighting": "blue", "power": "yellow", "access": "red" })
	assert_eq(bool(w_bad.get("ok", true)), false, "wrong wiring rejected")
	assert_eq(st.is_flag_true("p4_lift_powered"), false, "lift stays unpowered")

	var w_ok: Dictionary = st.solve_p4_wiring({ "lighting": "red", "power": "yellow", "access": "blue" })
	assert_true(bool(w_ok.get("ok", false)), "correct wiring solved")
	assert_true(st.is_flag_true("p4_lift_powered"), "lift powered flag set")
	assert_eq(st.shards, 45, "wiring grants 20 shards once")
	var w_again: Dictionary = st.solve_p4_wiring({ "lighting": "red", "power": "yellow", "access": "blue" })
	assert_true(bool(w_again.get("already_solved", false)), "repeat wiring marks already_solved")
	assert_eq(st.shards, 45, "repeat wiring does not double shards")

	# P5 terminal password 417
	var t_bad: Dictionary = st.solve_p5_terminal("312")
	assert_eq(bool(t_bad.get("ok", true)), false, "wrong password rejected")
	var t_ok: Dictionary = st.solve_p5_terminal("417")
	assert_true(bool(t_ok.get("ok", false)), "password 417 accepted")
	assert_true(st.is_flag_true("p5_terminal_unlocked"), "p5_terminal_unlocked set")
	assert_true(st.has_clue("C08") and st.has_clue("C10"), "terminal grants C08 and C10")

	st.free()
	return true


func test_area_transition_rules_and_reset() -> bool:
	var st: PrologueStateManager = _make_state()
	st.new_game(303)
	# P1 <-> P2 gated by p1_box_opened (bidirectional)
	assert_eq(st.can_transition("p1_pipe", "p2_homes"), false, "P1->P2 blocked before box opened")
	st.set_flag("p1_box_opened", true)
	assert_eq(st.can_transition("p1_pipe", "p2_homes"), true, "P1->P2 open after box opened")
	assert_eq(st.can_transition("p2_homes", "p1_pipe"), true, "P2->P1 bidirectional return open after box opened")

	# P4 <-> P5 bidirectional ONLY after p4_lift_powered
	assert_eq(st.can_transition("p4_market", "p5_dock"), false, "P4->P5 blocked before lift powered")
	assert_eq(st.can_transition("p5_dock", "p4_market"), false, "P5->P4 blocked before lift powered")
	st.set_flag("p4_lift_powered", true)
	assert_eq(st.can_transition("p4_market", "p5_dock"), true, "P4->P5 open after lift powered")
	assert_eq(st.can_transition("p5_dock", "p4_market"), true, "P5->P4 return open after lift powered")

	# P5 <-> P6 bidirectional before B04 won, sealed for takeoff after p6_boss_won
	st.set_flag("p5_battle3_won", true)
	assert_eq(st.can_transition("p5_dock", "p6_launch"), true, "P5->P6 open after B03 won")
	assert_eq(st.can_transition("p6_launch", "p5_dock"), true, "P6->P5 return open before B04 won")
	st.set_flag("p6_boss_won", true)
	assert_eq(st.can_transition("p6_launch", "p5_dock"), false, "P6->P5 sealed after B04 takeoff")

	# new_game cleanly resets everything
	st.new_game(404)
	assert_eq(st.current_area, "p1_pipe", "reset restores p1_pipe")
	assert_eq(st.flags.is_empty(), true, "reset clears flags")
	assert_eq(st.shards, 0, "reset clears shards")
	assert_eq(st.deck_entries.size(), 11, "reset restores 11-card deck")

	st.free()
	return true
