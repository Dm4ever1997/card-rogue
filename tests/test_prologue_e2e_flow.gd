extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_e2e_save.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _run_e2e()
	_cleanup_save()
	ArtRegistry.clear_cache()
	PrologueTheme.clear_cache()
	UnitToken.clear_shared_mesh()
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


func _cleanup_save() -> void:
	for p: String in [TEST_SAVE_PATH, TEST_SAVE_PATH + ".bak", TEST_SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _drain_dialogue(main_node: PrologueMain, custom_name: String = "") -> void:
	for _step: int in range(30):
		if main_node.name_modal.visible:
			if custom_name != "":
				main_node.name_modal._input.text = custom_name
			main_node.name_modal.submit()
			await process_frame
		if not main_node.dialogue_box.is_dialogue_open():
			break
		# If choices visible at last node, click first choice button
		if main_node.dialogue_box._choices_box.visible and main_node.dialogue_box._choices_box.get_child_count() > 0:
			var btn: Button = main_node.dialogue_box._choices_box.get_child(0) as Button
			if btn != null:
				btn.pressed.emit()
		else:
			main_node.dialogue_box.advance_or_skip()
		await process_frame


func _run_e2e() -> void:
	await process_frame
	_cleanup_save()
	var autoload_ps: PrologueStateManager = root.get_node_or_null("PrologueState") as PrologueStateManager
	if autoload_ps != null:
		autoload_ps.set_save_path_for_test(TEST_SAVE_PATH)

	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	assert_true(packed != null, "prologue_main.tscn loads for E2E")
	if packed == null:
		return

	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)
	await process_frame

	# Start New Game -> enters P1
	main_node.start_new_game(3982026)
	await process_frame
	await _drain_dialogue(main_node)
	assert_eq(main_node.p_state.current_area, "p1_pipe", "E2E starts in P1")

	# ---------------- P1: Leaks 1..3 + Box 312 -> P2 ----------------
	# Leak 3 before 1 & 2 blocked
	main_node._handle_hotspot("P1-04", { "type": "leak", "leak_index": 3 })
	assert_eq(int(main_node.p_state.get_flag("p1_leaks", 0)), 0, "P1 leak 3 blocked before 1 & 2")

	main_node._handle_hotspot("P1-02", { "type": "leak", "leak_index": 1 })
	await _drain_dialogue(main_node)
	main_node._handle_hotspot("P1-03", { "type": "leak", "leak_index": 2 })
	await _drain_dialogue(main_node)
	main_node._handle_hotspot("P1-04", { "type": "leak", "leak_index": 3 })
	await _drain_dialogue(main_node)
	assert_eq(int(main_node.p_state.get_flag("p1_leaks", 0)), 3, "P1 all 3 leaks fixed")

	main_node._handle_hotspot("P1-05", { "type": "story_box" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_flag_true("p1_box_opened"), "P1 box_312 opened")
	assert_true(main_node.p_state.has_clue("C01") and main_node.p_state.has_clue("C02") and main_node.p_state.has_clue("C03"), "P1 granted C01..C03")
	assert_true(main_node.current_area.blackout_factor > 0.5, "P1 blackout triggered")

	main_node._handle_hotspot("P1-06", { "type": "exit", "target_area": "p2_homes", "target_spawn": "start" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p2_homes", "transitioned P1 -> P2")

	# ---------------- P2: B1 Event + Hero Name + B01 Defeat Retry + B01 Victory -> P3 ----------------
	main_node._handle_hotspot("P2-03", { "type": "event_anchor", "anchor_id": "B1" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_event_resolved("B1"), "P2 B1 event resolved")

	main_node._handle_hotspot("P2-04", { "type": "story_battle", "battle_id": "B01" })
	await _drain_dialogue(main_node, "江渡")
	await process_frame
	assert_eq(main_node.p_state.hero_name, "江渡", "417 named 江渡")
	assert_true(main_node.battle_bridge.get_active_screen() != null, "B01 battle launched")

	# Simulate B01 defeat -> Retry modal opens with zero progress lost
	var b01_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	b01_scr.engine.state.player_hp = 0
	b01_scr.engine._check_battle_end()
	b01_scr._check_result_modal()
	await process_frame
	assert_true(main_node.retry_modal.visible, "B01 defeat opens retry modal")
	assert_eq(main_node.p_state.is_battle_won("B01"), false, "B01 not marked won on defeat")

	# Retry B01 and win!
	main_node._on_retry_battle_requested("B01")
	await process_frame
	await process_frame
	var b01_retry: BattleScreen = main_node.battle_bridge.get_active_screen()
	assert_true(b01_retry != null, "B01 retry launched")
	for e: Dictionary in b01_retry.engine.state.enemies:
		e["hp"] = 0
		e["alive"] = false
	b01_retry.engine._check_battle_end()
	b01_retry._check_result_modal()
	await process_frame
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_battle_won("B01"), "B01 victory recorded")
	assert_true(main_node.p_state.has_clue("C04"), "B01 granted C04")
	assert_eq(main_node.p_state.deck_entries.size(), 14, "deck grew 11 -> 14 after B01")

	main_node._handle_hotspot("P2-05", { "type": "exit", "target_area": "p3_bridge", "target_spawn": "start" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p3_bridge", "transitioned P2 -> P3")

	# ---------------- P3: Bridge Crossing + 418 Name + C06 + S01 Clue Board Tutorial -> P4 ----------------
	main_node._handle_hotspot("P3-03", { "type": "bridge_cross" })
	await _drain_dialogue(main_node, "苏未晞")
	await process_frame
	await _drain_dialogue(main_node) # chains automatically into d_p3_sky_observation
	await process_frame
	assert_eq(main_node.p_state.guide_name, "苏未晞", "418 named 苏未晞")
	assert_true(main_node.p_state.is_flag_true("p3_bridge_crossed"), "P3 bridge crossed")
	assert_true(main_node.p_state.has_clue("C06"), "P3 granted C06")
	assert_true(main_node.clue_board.visible and main_node.clue_board.is_tutorial_mode(), "P3 opened S01 tutorial Clue Board")

	main_node.clue_board.place_clue_in_next_slot("C01")
	main_node.clue_board.place_clue_in_next_slot("C03")
	main_node.clue_board.place_clue_in_next_slot("C04")
	var s01_res: Dictionary = main_node.clue_board.attempt_current_synth()
	assert_true(bool(s01_res.get("ok", false)), "S01 synthesized in E2E")
	main_node.clue_board._on_close_pressed()
	await process_frame

	main_node._handle_hotspot("P3-06", { "type": "exit", "target_area": "p4_market", "target_spawn": "start" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p4_market", "transitioned P3 -> P4")

	# ---------------- P4: Supplies + O01 + B02 + Seven (C07 + Recovery) + Wiring + Shop + Save/Reload -> P5 ----------------
	main_node._handle_hotspot("P4-05", { "type": "supply_shelf" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.has_required_supplies(), "P4 required supplies gathered")

	# Optional Battle O01
	main_node._handle_hotspot("P4-10", { "type": "optional_battle", "battle_id": "O01" })
	await process_frame
	await process_frame
	var o01_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	for e: Dictionary in o01_scr.engine.state.enemies:
		e["hp"] = 0
		e["alive"] = false
	o01_scr.engine._check_battle_end()
	o01_scr._check_result_modal()
	await process_frame
	assert_true(main_node.p_state.is_battle_won("O01"), "O01 defeated")
	assert_true(main_node.p_state.shards >= 60, "O01 awarded 60 shards")

	# Mandatory Battle B02
	main_node._handle_hotspot("P4-06", { "type": "story_battle", "battle_id": "B02" })
	await _drain_dialogue(main_node)
	await process_frame
	var b02_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	for e: Dictionary in b02_scr.engine.state.enemies:
		e["hp"] = 0
		e["alive"] = false
	b02_scr.engine._check_battle_end()
	b02_scr._check_result_modal()
	await process_frame
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_battle_won("B02"), "B02 victory recorded")

	# Seven main dialogue (C07) + Data Recovery
	main_node._handle_hotspot("P4-03", { "type": "npc_seven" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.has_clue("C07"), "Seven granted C07")
	assert_true(main_node.p_state.is_flag_true("p4_puzzle_available"), "P4 wiring unlocked")

	main_node._handle_hotspot("P4-03", { "type": "npc_seven" })
	await _drain_dialogue(main_node)
	await process_frame
	if main_node.shop_recovery.visible:
		main_node.shop_recovery.recover_all_missing()
		main_node.shop_recovery._close()
		await process_frame
	assert_true(main_node.p_state.has_clue("C05") and main_node.p_state.has_clue("C09") and main_node.p_state.has_clue("C11") and main_node.p_state.has_clue("C12"), "all 4 optional clues present after Seven recovery")

	# P4 Wiring Puzzle
	main_node._handle_hotspot("P4-07", { "type": "puzzle_wiring" })
	await _drain_dialogue(main_node)
	await process_frame
	assert_true(main_node.wiring_puzzle.visible, "P4 wiring puzzle opened")
	main_node.wiring_puzzle.connect_wire("lighting", "red")
	main_node.wiring_puzzle.connect_wire("power", "yellow")
	main_node.wiring_puzzle.connect_wire("access", "blue")
	assert_true(bool(main_node.wiring_puzzle.verify_connections().get("ok", false)), "P4 wiring solved")
	assert_true(main_node.p_state.is_flag_true("p4_lift_powered"), "P4 lift powered")

	# P4 Shop buy 1 card
	main_node._handle_hotspot("P4-14", { "type": "shop" })
	await process_frame
	assert_true(bool(main_node.shop_recovery.buy_card("vent_cannon").get("ok", false)), "bought vent_cannon in P4 shop")
	main_node.shop_recovery._close()
	await process_frame

	# Mid-run atomic save & reload parity check!
	var snap_before: Dictionary = main_node.p_state.to_save_dict()
	assert_eq(main_node.p_state.save_game(), OK, "mid-run atomic save OK")
	var verify_state: PrologueStateManager = PrologueStateManager.new()
	verify_state.set_prologue_data(main_node.p_data)
	verify_state.set_save_path_for_test(TEST_SAVE_PATH)
	assert_true(verify_state.load_game(), "mid-run save reloads cleanly")
	assert_eq(verify_state.current_area, str(snap_before["current_area"]), "reloaded current_area matches")
	assert_eq(verify_state.shards, int(snap_before["shards"]), "reloaded shards match")
	assert_eq(verify_state.deck_entries.size(), (snap_before["deck_entries"] as Array).size(), "reloaded deck size matches")
	assert_eq(verify_state.clues_found.size(), (snap_before["clues_found"] as Array).size(), "reloaded clues count matches")
	verify_state.free()

	# ---------------- P5: Bidirectional P4<->P5 + Terminal 417 + Upgrade + O02 + B03 -> Confirm P6 ----------------
	main_node._handle_hotspot("P4-09", { "type": "exit", "target_area": "p5_dock", "target_spawn": "from_p4" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p5_dock", "P4 -> P5 via service elevator")
	# Test bidirectional return P5 -> P4 -> P5
	main_node._handle_hotspot("P5-01", { "type": "exit", "target_area": "p4_market", "target_spawn": "from_p5" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p4_market", "P5 -> P4 bidirectional return works")
	main_node._handle_hotspot("P4-09", { "type": "exit", "target_area": "p5_dock", "target_spawn": "from_p4" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p5_dock", "P4 -> P5 re-entry works")

	# Old Terminal 417
	main_node._handle_hotspot("P5-05", { "type": "puzzle_terminal" })
	await _drain_dialogue(main_node)
	await process_frame
	assert_true(main_node.terminal_puzzle.visible, "P5 terminal UI opened")
	assert_true(bool(main_node.terminal_puzzle.submit_password("417").get("ok", false)), "P5 terminal 417 solved")
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.has_clue("C08") and main_node.p_state.has_clue("C10"), "P5 terminal granted C08 & C10")
	assert_eq(main_node.p_state.clues_found.size(), 12, "all 12 clues collected across P1-P5")

	# Upgrade bench (entropy_expander)
	main_node._handle_hotspot("P5-10", { "type": "upgrade_bench" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.modules.has("entropy_expander"), "P5 installed entropy_expander")

	# Optional Battle O02
	main_node._handle_hotspot("P5-09", { "type": "optional_battle", "battle_id": "O02" })
	await process_frame
	await process_frame
	var o02_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	for e: Dictionary in o02_scr.engine.state.enemies:
		e["hp"] = 0
		e["alive"] = false
	o02_scr.engine._check_battle_end()
	o02_scr._check_result_modal()
	await process_frame
	assert_true(main_node.p_state.is_battle_won("O02"), "O02 defeated")

	# Mandatory Battle B03
	main_node._handle_hotspot("P5-07", { "type": "story_battle", "battle_id": "B03" })
	await _drain_dialogue(main_node)
	await process_frame
	var b03_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	for e: Dictionary in b03_scr.engine.state.enemies:
		e["hp"] = 0
		e["alive"] = false
	b03_scr.engine._check_battle_end()
	b03_scr._check_result_modal()
	await process_frame
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_battle_won("B03"), "B03 victory recorded")

	# Exit P5 <-> P6 bidirectional before B04 boss showdown
	main_node._handle_hotspot("P5-08", { "type": "exit", "target_area": "p6_launch", "target_spawn": "from_p5" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p6_launch", "entered P6 Launch Pad")
	assert_eq(main_node.p_state.can_transition("p6_launch", "p5_dock"), true, "P6 can return to P5 for prep before B04")
	main_node._handle_hotspot("P6-01", { "type": "exit", "target_area": "p5_dock", "target_spawn": "from_p6" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p5_dock", "P6 -> P5 prep return works")
	main_node._handle_hotspot("P5-08", { "type": "exit", "target_area": "p6_launch", "target_spawn": "from_p5" })
	await process_frame
	assert_eq(main_node.p_state.current_area, "p6_launch", "P5 -> P6 re-entry works")

	# ---------------- P6: Pre-supply + B04 Survive 8 Turns + Takeoff Ending ----------------
	main_node._handle_hotspot("P6-02", { "type": "pre_supply" })
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_flag_true("p6_pre_supply_claimed"), "P6 pre-supply claimed")

	main_node._handle_hotspot("P6-03", { "type": "story_battle", "battle_id": "B04" })
	await _drain_dialogue(main_node)
	await process_frame
	var b04_scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	assert_true(b04_scr != null, "B04 Boss battle started")
	assert_eq(b04_scr.engine.state.goal_type, "survive_turns", "B04 uses survive_turns")
	assert_eq(b04_scr.engine.state.goal_turns, 8, "B04 goal is 8 turns")
	assert_eq(b04_scr.engine.state.ep_max, 5, "entropy_expander active in B04 (ep_max == 5)")

	# Survive 8 full turns cleanly
	b04_scr.engine.state.player_max_hp = 50000
	b04_scr.engine.state.player_hp = 50000
	for _t: int in range(8):
		b04_scr.handle_confirm_end_turn()
	await process_frame
	await _drain_dialogue(main_node)
	assert_true(main_node.p_state.is_battle_won("B04"), "B04 won after surviving 8 turns")

	# Board K-7 -> Takeoff -> Ending Overlay
	main_node._handle_hotspot("P6-05", { "type": "ending_board" })
	await _drain_dialogue(main_node)
	await process_frame
	await _drain_dialogue(main_node)
	await process_frame
	assert_true(main_node.p_state.prologue_complete, "prologue_complete == true")
	assert_true(main_node.ending_overlay.visible, "Ending overlay visible at completion")

	main_node.queue_free()
	await process_frame
	await process_frame
