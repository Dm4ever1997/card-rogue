extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _run_all()
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _run_all() -> void:
	await process_frame
	var sync_tests: Array[String] = [
		"test_all_six_battle_requests_and_fixed_seed_repro",
		"test_defeat_retry_preserves_deck_and_rewards",
		"test_deck_progression_11_to_21_and_25",
	]
	for t: String in sync_tests:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	if await test_ui_bridge_external_result_and_survive_hud() != true:
		failed += 1
		push_error("FAIL test_ui_bridge_external_result_and_survive_hud: did not finish")


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func assert_true(cond: bool, label: String) -> void:
	assert_eq(cond, true, label)


func _setup_env() -> Dictionary:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	var pres: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	var pd: PrologueData = pres.get("data") as PrologueData
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_prologue_data(pd)
	st.new_game(39800)
	var bridge: PrologueBattleBridge = PrologueBattleBridge.new()
	return { "gd": gd, "pd": pd, "st": st, "bridge": bridge }


func test_all_six_battle_requests_and_fixed_seed_repro() -> bool:
	var env: Dictionary = _setup_env()
	var gd: GameData = env["gd"] as GameData
	var pd: PrologueData = env["pd"] as PrologueData
	var st: PrologueStateManager = env["st"] as PrologueStateManager
	var bridge: PrologueBattleBridge = env["bridge"] as PrologueBattleBridge

	var expected_seeds: Dictionary = {
		"B01": 39801,
		"B02": 39802,
		"B03": 39803,
		"B04": 39804,
		"O01": 39811,
		"O02": 39812,
	}
	for bid_var: Variant in expected_seeds.keys():
		var bid: String = str(bid_var)
		var req: Dictionary = bridge.build_battle_request(bid, st, pd)
		assert_true(not req.is_empty(), "request built for %s" % bid)
		assert_eq(int(req.get("seed", 0)), int(expected_seeds[bid_var]), "%s uses fixed seed" % bid)
		var meta: Dictionary = req.get("meta_info", {}) as Dictionary
		assert_eq(bool(meta.get("external_result", false)), true, "%s enables external_result" % bid)
		assert_eq(bool(meta.get("run_mode", true)), false, "%s keeps run_mode false" % bid)

		# Fixed seed deterministic reproducibility
		var eng1: BattleEngine = bridge.create_headless_engine(bid, st, pd, gd)
		var eng2: BattleEngine = bridge.create_headless_engine(bid, st, pd, gd)
		assert_true(eng1 != null and eng2 != null, "%s headless engines created" % bid)
		assert_eq(eng1.state.current_weather_id, "calm", "%s starts with prologue_calm -> calm" % bid)
		assert_eq(eng1.state.compute_state_hash(), eng2.state.compute_state_hash(), "%s fixed seed hash matches" % bid)
		assert_eq(eng1.state.total_cards_created, st.deck_entries.size(), "%s engine deck matches state deck" % bid)

	# Verify B04 has survive_turns=8
	var b04_eng: BattleEngine = bridge.create_headless_engine("B04", st, pd, gd)
	assert_eq(b04_eng.state.goal_type, "survive_turns", "B04 goal_type is survive_turns")
	assert_eq(b04_eng.state.goal_turns, 8, "B04 goal_turns is 8")

	# Verify O01 and O02 scaling applied
	var o01_eng: BattleEngine = bridge.create_headless_engine("O01", st, pd, gd)
	assert_eq(o01_eng.state.enemies.size(), 1, "O01 has 1 steam_walker")
	assert_eq(int((o01_eng.state.enemies[0] as Dictionary).get("max_hp", 0)), 3100, "O01 steam_walker HP scaled 50% (6200->3100)")
	var o02_eng: BattleEngine = bridge.create_headless_engine("O02", st, pd, gd)
	assert_eq(o02_eng.state.enemies.size(), 1, "O02 has 1 rail_enforcer")
	assert_eq(int((o02_eng.state.enemies[0] as Dictionary).get("max_hp", 0)), 4200, "O02 rail_enforcer HP scaled 60% (7000->4200)")

	bridge.free()
	st.free()
	return true


func test_defeat_retry_preserves_deck_and_rewards() -> bool:
	var env: Dictionary = _setup_env()
	var gd: GameData = env["gd"] as GameData
	var pd: PrologueData = env["pd"] as PrologueData
	var st: PrologueStateManager = env["st"] as PrologueStateManager
	var bridge: PrologueBattleBridge = env["bridge"] as PrologueBattleBridge

	st.add_clue("C01")
	st.add_clue("C02")
	st.add_clue("C03")
	var deck_before: int = st.deck_entries.size()

	var eng_loss: BattleEngine = bridge.create_headless_engine("B01", st, pd, gd)
	var loss_res: Dictionary = bridge.finalize_battle_result("B01", "defeat", eng_loss.state, st)
	assert_eq(str(loss_res.get("outcome", "")), "defeat", "defeat recorded")
	assert_eq(st.is_battle_won("B01"), false, "B01 not marked won on defeat")
	assert_eq(st.is_reward_claimed("B01"), false, "B01 reward not claimed on defeat")
	assert_eq(st.deck_entries.size(), deck_before, "deck untouched on defeat")
	assert_eq(st.has_clue("C04"), false, "C04 not granted on defeat")
	assert_true(st.has_clue("C01") and st.has_clue("C02") and st.has_clue("C03"), "existing clues preserved on defeat")

	# Retry B01 and win -> grants 3 cards + C04 once
	var eng_win: BattleEngine = bridge.create_headless_engine("B01", st, pd, gd)
	assert_eq(eng_win.state.compute_state_hash(), eng_loss.state.compute_state_hash(), "retry uses exact same fixed seed state")
	var win_res: Dictionary = bridge.finalize_battle_result("B01", "victory", eng_win.state, st)
	assert_true(bool((win_res.get("reward", {}) as Dictionary).get("claimed", false)), "B01 reward claimed on victory")
	assert_true(st.is_battle_won("B01"), "B01 marked won")
	assert_true(st.is_flag_true("p2_battle1_won"), "p2_battle1_won flag set")
	assert_true(st.has_clue("C04"), "C04 granted on B01 victory")
	assert_eq(st.deck_entries.size(), 14, "11 + 3 = 14 cards after B01")

	# Re-finalizing B01 victory does NOT duplicate rewards
	var dup_win: Dictionary = bridge.finalize_battle_result("B01", "victory", eng_win.state, st)
	assert_eq(bool((dup_win.get("reward", {}) as Dictionary).get("claimed", true)), false, "repeat B01 victory idempotent")
	assert_eq(st.deck_entries.size(), 14, "deck stays 14 on duplicate B01 victory")

	bridge.free()
	st.free()
	return true


func test_deck_progression_11_to_21_and_25() -> bool:
	var env: Dictionary = _setup_env()
	var gd: GameData = env["gd"] as GameData
	var pd: PrologueData = env["pd"] as PrologueData
	var st: PrologueStateManager = env["st"] as PrologueStateManager
	var bridge: PrologueBattleBridge = env["bridge"] as PrologueBattleBridge

	# Path without buying shop cards: 11 -> B01(+3)=14 -> B02(+1)=15 -> B03(+2)=17 -> P6 pre-supply(+4)=21
	assert_eq(st.deck_entries.size(), 11, "start 11 cards")
	bridge.finalize_battle_result("B01", "victory", bridge.create_headless_engine("B01", st, pd, gd).state, st)
	assert_eq(st.deck_entries.size(), 14, "after B01: 14 cards")
	bridge.finalize_battle_result("B02", "victory", bridge.create_headless_engine("B02", st, pd, gd).state, st)
	assert_eq(st.deck_entries.size(), 15, "after B02: 15 cards")
	bridge.finalize_battle_result("B03", "victory", bridge.create_headless_engine("B03", st, pd, gd).state, st)
	assert_eq(st.deck_entries.size(), 17, "after B03: 17 cards")
	st.claim_p5_upgrade()
	assert_true(st.modules.has("entropy_expander"), "P5 upgrade installs entropy_expander")
	var b04_before_supply: BattleEngine = bridge.create_headless_engine("B04", st, pd, gd)
	assert_eq(b04_before_supply.state.ep_max, 5, "entropy_expander raises ep_max to 5 in B04")
	st.claim_b04_pre_supply()
	assert_eq(st.deck_entries.size(), 21, "after P6 pre-supply without shop: 21 cards")
	# Duplicate pre-supply claim is idempotent
	st.claim_b04_pre_supply()
	assert_eq(st.deck_entries.size(), 21, "pre-supply idempotent at 21 cards")

	# Optional battles O01 (+60 shards, +1 oxygen) & O02 (+80 shards, +1 fuel) = 140 shards -> buy all 4 shop cards (30+30+40+40=140)
	bridge.finalize_battle_result("O01", "victory", bridge.create_headless_engine("O01", st, pd, gd).state, st)
	assert_eq(st.shards, 60, "O01 grants 60 shards")
	assert_eq(int(st.supplies.get("oxygen", 0)), 1, "O01 grants 1 oxygen")
	bridge.finalize_battle_result("O02", "victory", bridge.create_headless_engine("O02", st, pd, gd).state, st)
	assert_eq(st.shards, 140, "O01+O02 grants 140 shards total")
	assert_eq(int(st.supplies.get("fuel", 0)), 1, "O02 grants 1 fuel")

	for scid: String in pd.shop_order:
		var buy_r: Dictionary = st.buy_shop_card(scid)
		assert_true(bool(buy_r.get("ok", false)), "buy shop card %s ok" % scid)
	assert_eq(st.shards, 0, "140 shards spent exactly on all 4 shop cards")
	assert_eq(st.deck_entries.size(), 25, "full deck with all 4 shop cards = 25 cards")

	bridge.free()
	st.free()
	return true


func test_ui_bridge_external_result_and_survive_hud() -> bool:
	var env: Dictionary = _setup_env()
	var gd: GameData = env["gd"] as GameData
	var pd: PrologueData = env["pd"] as PrologueData
	var st: PrologueStateManager = env["st"] as PrologueStateManager
	var bridge: PrologueBattleBridge = env["bridge"] as PrologueBattleBridge
	root.add_child(bridge)

	var finished_events: Array[Dictionary] = []
	bridge.battle_finished.connect(func(bid: String, outcome: String, final_st: BattleState) -> void:
		finished_events.append({ "battle_id": bid, "outcome": outcome, "turn": final_st.turn })
	)

	await bridge.start_battle("B04", st, pd, gd)
	await process_frame
	var screen: BattleScreen = bridge.get_active_screen()
	assert_true(screen != null, "BattleScreen instantiated by bridge")
	if screen == null:
		bridge.queue_free()
		st.free()
		return true

	assert_eq(screen.external_result, true, "BattleScreen.external_result == true")
	assert_eq(screen._setup_overlay.visible, false, "setup overlay hidden in bridge mode")
	assert_eq(screen._result_overlay.visible, false, "result overlay hidden before battle end")
	assert_true(screen._meta_lbl.text.contains("1 / 8"), "HUD shows survive progress 1 / 8 (got '%s')" % screen._meta_lbl.text)
	assert_eq(screen._turn_lbl.text, "回合 1/8", "turn label shows 回合 1/8")

	# Survive 8 turns via BattleScreen end_turn (give high HP so player survives)
	screen.engine.state.player_max_hp = 50000
	screen.engine.state.player_hp = 50000
	for _i: int in range(8):
		screen.handle_confirm_end_turn()

	assert_eq(finished_events.size(), 1, "bridge emitted battle_finished once")
	if finished_events.size() == 1:
		assert_eq(str(finished_events[0]["battle_id"]), "B04", "finished battle_id is B04")
		assert_eq(str(finished_events[0]["outcome"]), "victory", "finished outcome is victory")
	assert_eq(screen._result_overlay.visible, false, "built-in result overlay stays HIDDEN when external_result == true")
	assert_true(st.is_battle_won("B04"), "PrologueState recorded B04 victory")
	assert_true(st.is_flag_true("p6_boss_won"), "p6_boss_won flag set by bridge")

	bridge.close_battle()
	bridge.queue_free()
	st.free()
	await process_frame
	await process_frame
	return true
