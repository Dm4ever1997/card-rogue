extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_worldmap_portals_save.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _run_all()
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


func _run_all() -> void:
	await process_frame
	var tests: Array[String] = [
		"test_418_age_17_consistency",
		"test_branding_zero_card_rogue_in_ui",
		"test_bidirectional_p1_to_p6_portals_and_antisoftlock",
		"test_minimap_realtime_tracking_and_collapse",
		"test_world_map_m_esc_and_stage_presets",
		"test_world_map_fast_travel_and_exploration_feel",
		"test_save_load_position_and_legacy_fallback",
	]
	for t: String in tests:
		var ok_res: Variant = await call(t)
		if ok_res != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)


func test_418_age_17_consistency() -> bool:
	var pd_res: Dictionary = PrologueData.load_all("res://data/prologue")
	assert_true(bool(pd_res.get("ok", false)), "PrologueData loads for 418 age check")
	var pd: PrologueData = pd_res.get("data") as PrologueData
	if pd != null:
		var ages: Dictionary = pd.config.get("character_ages", {}) as Dictionary
		assert_eq(int(roundf(float(ages.get("417", 0)))), 17, "config character_ages 417 == 17")
		assert_eq(int(roundf(float(ages.get("418", 0)))), 17, "config character_ages 418 == 17")

	var files_to_scan: Array[String] = [
		"res://data/prologue/areas.json",
		"res://data/prologue/battles.json",
		"res://data/prologue/clues.json",
		"res://data/prologue/config.json",
		"res://data/prologue/dialogues.json",
		"res://data/prologue/events.json",
		"res://data/prologue/synth.json",
		"res://docs/PROLOGUE_SPEC_V1_1.md",
	]
	var banned_age_tokens: Array[String] = ["26岁", "26 岁", "二十六"]
	for path: String in files_to_scan:
		assert_true(FileAccess.file_exists(path), "audit file exists: %s" % path)
		var txt: String = FileAccess.get_file_as_string(path)
		for tok: String in banned_age_tokens:
			assert_eq(txt.contains(tok), false, "%s has zero '%s'" % [path.get_file(), tok])

	var spec_txt: String = FileAccess.get_file_as_string("res://docs/PROLOGUE_SPEC_V1_1.md")
	assert_true(spec_txt.contains("17 岁") and spec_txt.contains("与 417 同龄"), "PROLOGUE_SPEC explicitly records 418 is 17 (same age as 417)")
	return true


func test_branding_zero_card_rogue_in_ui() -> bool:
	var app_name: String = str(ProjectSettings.get_setting("application/config/name", ""))
	assert_eq(app_name, "逆熵-候鸟", "project.godot config/name is 逆熵-候鸟")

	var scan_dirs: Array[String] = [
		"res://src/prologue/ui",
		"res://src/prologue/world",
		"res://src/prologue/scenes",
		"res://data/prologue",
	]
	var ui_files: Array[String] = ["res://src/ui/battle_screen.gd", "res://src/sim/sim_runner.gd"]
	for dir_path: String in scan_dirs:
		var da: DirAccess = DirAccess.open(dir_path)
		if da == null:
			continue
		da.list_dir_begin()
		var fn: String = da.get_next()
		while fn != "":
			if not da.current_is_dir() and (fn.ends_with(".gd") or fn.ends_with(".json")):
				ui_files.append(dir_path.path_join(fn))
			fn = da.get_next()
		da.list_dir_end()

	for fpath: String in ui_files:
		var content: String = FileAccess.get_file_as_string(fpath)
		# Ignore intentional env-var identifiers like CARD_ROGUE_PROLOGUE_STAGE / CARD_ROGUE_LAYOUT
		var cleaned: String = content.replace("CARD_ROGUE_PROLOGUE_STAGE", "").replace("CARD_ROGUE_LAYOUT", "").replace("CARD_ROGUE_SHOT_DIR", "")
		assert_eq(cleaned.to_lower().contains("card rogue"), false, "no visible 'Card Rogue' string in %s" % fpath)
	return true


func test_bidirectional_p1_to_p6_portals_and_antisoftlock() -> bool:
	_cleanup_save()
	var autoload_ps: PrologueStateManager = root.get_node_or_null("PrologueState") as PrologueStateManager
	if autoload_ps != null:
		autoload_ps.set_save_path_for_test(TEST_SAVE_PATH)

	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)
	main_node.start_new_game(398777)
	await process_frame
	main_node.dialogue_box.visible = false
	main_node.p_state.set_busy(false)

	# 1. Locked portal check & non-empty Chinese lock hint (no silent air wall)
	assert_eq(main_node.p_state.can_transition("p1_pipe", "p2_homes"), false, "P1->P2 locked initially")
	var lock_reason: String = main_node.p_state.get_transition_lock_reason("p1_pipe", "p2_homes")
	assert_true(lock_reason.length() >= 4, "locked portal provides clear unlock hint")

	# 2. Unlock every gate sequentially and test bidirectional round-trips across all 5 links
	var st: PrologueStateManager = main_node.p_state
	st.set_flag("p1_box_opened", true)
	st.set_flag("p2_battle1_won", true)
	st.set_flag("p3_bridge_crossed", true)
	st.set_flag("p4_lift_powered", true)
	st.set_flag("p5_terminal_unlocked", true)
	st.set_flag("p5_battle3_won", true)
	main_node._refresh_area_and_hud()

	var route_hops: Array[Dictionary] = [
		{ "portal": "P1-06", "expect_area": "p2_homes", "return_portal": "P2-01" },
		{ "portal": "P2-01", "expect_area": "p1_pipe", "return_portal": "P1-06" },
		{ "portal": "P1-06", "expect_area": "p2_homes", "return_portal": "P2-01" },
		{ "portal": "P2-05", "expect_area": "p3_bridge", "return_portal": "P3-01" },
		{ "portal": "P3-01", "expect_area": "p2_homes", "return_portal": "P2-05" },
		{ "portal": "P2-05", "expect_area": "p3_bridge", "return_portal": "P3-01" },
		{ "portal": "P3-06", "expect_area": "p4_market", "return_portal": "P4-01" },
		{ "portal": "P4-01", "expect_area": "p3_bridge", "return_portal": "P3-06" },
		{ "portal": "P3-06", "expect_area": "p4_market", "return_portal": "P4-01" },
		{ "portal": "P4-09", "expect_area": "p5_dock", "return_portal": "P5-01" },
		{ "portal": "P5-01", "expect_area": "p4_market", "return_portal": "P4-09" },
		{ "portal": "P4-09", "expect_area": "p5_dock", "return_portal": "P5-01" },
		{ "portal": "P5-08", "expect_area": "p6_launch", "return_portal": "P6-01" },
		{ "portal": "P6-01", "expect_area": "p5_dock", "return_portal": "P5-08" },
		{ "portal": "P5-08", "expect_area": "p6_launch", "return_portal": "P6-01" },
	]

	for hop: Dictionary in route_hops:
		var pid: String = str(hop["portal"])
		var exp_area: String = str(hop["expect_area"])
		var ret_pid: String = str(hop["return_portal"])
		var pinfo: Dictionary = main_node.current_area.get_portal(pid)
		assert_true(not pinfo.is_empty(), "portal %s exists in %s" % [pid, st.current_area])
		# Simulate anti-bounce cooldown expiry then physical walk-in!
		main_node._portal_cooldown = 0.0
		var ppos: Vector2 = pinfo["pos"] as Vector2
		main_node.player.teleport_to(ppos, "right")
		main_node.current_area.update_player_proximity(ppos, true, true)
		await process_frame
		assert_eq(st.current_area, exp_area, "walk-in %s transitioned to %s" % [pid, exp_area])
		assert_true(main_node._portal_cooldown > 0.3, "anti-bounce cooldown armed after entering %s" % exp_area)

		# Verify landing spawn is valid and safely outside return portal walk-in radius!
		var landing: Vector2 = main_node.player.position
		assert_true(landing.x > 40.0 and landing.x < 1880.0 and landing.y > 40.0 and landing.y < 1040.0, "landing pos %s inside bounds of %s" % [str(landing), exp_area])
		var ret_info: Dictionary = main_node.current_area.get_portal(ret_pid)
		assert_true(not ret_info.is_empty(), "return portal %s exists in %s" % [ret_pid, exp_area])
		var dist_to_ret: float = landing.distance_to(ret_info["pos"] as Vector2)
		assert_true(dist_to_ret >= 95.0, "landing in %s is >=95px from return portal %s (actual=%.1f)" % [exp_area, ret_pid, dist_to_ret])

		# P3 anti-softlock check: returning from P4 lands on east platform (x > 1055) and bridge_hop reaches west platform cleanly
		if pid == "P4-01" and exp_area == "p3_bridge":
			assert_true(landing.x > 1055.0, "P4->P3 lands cleanly on east platform (not trapped in gap)")
			main_node._handle_hotspot("P3-07-E", { "type": "bridge_hop", "dest_pos": Vector2(735.0, 595.0), "facing": "left" })
			assert_true(main_node.player.position.x < 835.0, "P3 east->west rope hop crosses broken gap cleanly")
			main_node._handle_hotspot("P3-07-W", { "type": "bridge_hop", "dest_pos": Vector2(1145.0, 595.0), "facing": "right" })
			assert_true(main_node.player.position.x > 1055.0, "P3 west->east rope hop returns cleanly")

	# After B04 won in P6, return portal to P5 seals cleanly for launch finale
	st.set_flag("p6_boss_won", true)
	main_node._refresh_area_and_hud()
	assert_eq(st.can_transition("p6_launch", "p5_dock"), false, "P6->P5 seals after B04 won")

	main_node.queue_free()
	await process_frame
	await process_frame
	return true


func test_minimap_realtime_tracking_and_collapse() -> bool:
	_cleanup_save()
	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)

	main_node.apply_stage_preset("p1_minimap")
	await process_frame
	await process_frame
	assert_true(main_node.hud.visible and main_node.hud.minimap.visible, "p1_minimap shows live minimap")
	assert_eq(main_node.hud.minimap.get_portal_count(), 1, "P1 minimap registers 1 portal")

	var norm1: Vector2 = main_node.hud.minimap.get_player_normalized_pos()
	main_node.player.teleport_to(Vector2(1420.0, 540.0), "right")
	main_node._process(0.016)
	var norm2: Vector2 = main_node.hud.minimap.get_player_normalized_pos()
	assert_true(norm2.x > norm1.x + 0.35, "minimap normalized X tracks player displacement (%.2f -> %.2f)" % [norm1.x, norm2.x])
	assert_true(absf(norm2.x - (1420.0 / 1920.0)) < 0.02, "minimap normalized X matches 1420/1920")
	assert_true(absf(norm2.y - (540.0 / 1080.0)) < 0.02, "minimap normalized Y matches 540/1080")

	# Collapse & expand toggle
	main_node.hud.minimap.toggle_collapsed()
	assert_eq(main_node.hud.minimap.is_collapsed(), true, "minimap collapses cleanly")
	main_node.hud.minimap.toggle_collapsed()
	assert_eq(main_node.hud.minimap.is_collapsed(), false, "minimap expands cleanly")

	main_node.queue_free()
	await process_frame
	await process_frame
	return true


func test_world_map_m_esc_and_stage_presets() -> bool:
	_cleanup_save()
	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)

	# 1. Stage preset 'world_map' enters P4 mid-run & opens M map directly
	main_node.apply_stage_preset("world_map")
	await process_frame
	await process_frame
	assert_true(main_node.world_map.is_map_open(), "world_map preset opens WorldMapOverlay")
	assert_eq(main_node.world_map.get_current_area_id(), "p4_market", "world_map preset positions player in P4")
	assert_eq(main_node.world_map.get_marked_objective_area(), "p4_market", "world_map marks objective in active area")
	var expected_floors: Array[String] = ["5F", "7F", "8F", "9F"]
	assert_eq(main_node.world_map.get_floor_order(), expected_floors, "WorldMap vertical floor stack matches 00-overview.png (5F->7F->8F->9F)")
	var pnorm: Vector2 = main_node.world_map.get_player_marker_normalized()
	assert_true(absf(pnorm.x - (820.0 / 1920.0)) < 0.02 and absf(pnorm.y - (780.0 / 1080.0)) < 0.02, "WorldMap player marker matches normalized (820, 780)")
	assert_eq(main_node.hud.minimap.visible, false, "minimap hidden while full WorldMap is open")
	assert_eq(main_node.hud._bottom_right_bar.visible, false, "explore bottom bar hidden while WorldMap is open")

	# 2. Close with Esc key event -> restores exploration controls & minimap
	var ev_esc: InputEventKey = InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	ev_esc.pressed = true
	main_node.world_map._unhandled_input(ev_esc)
	await process_frame
	main_node._process(0.016)
	assert_eq(main_node.world_map.is_map_open(), false, "Esc closes WorldMapOverlay")
	assert_eq(main_node.hud.minimap.visible, true, "minimap restores after closing WorldMap")
	assert_eq(main_node.hud._bottom_right_bar.visible, true, "explore bar restores after closing WorldMap")

	# 3. Re-open with M key event and close again with M key event
	var ev_m: InputEventKey = InputEventKey.new()
	ev_m.keycode = KEY_M
	ev_m.pressed = true
	main_node._unhandled_input(ev_m)
	await process_frame
	assert_eq(main_node.world_map.is_map_open(), true, "M opens WorldMapOverlay")
	main_node.world_map._unhandled_input(ev_m)
	await process_frame
	assert_eq(main_node.world_map.is_map_open(), false, "M closes WorldMapOverlay")

	main_node.queue_free()
	await process_frame
	await process_frame
	return true


func test_world_map_fast_travel_and_exploration_feel() -> bool:
	_cleanup_save()
	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)

	# 1. Start in world_map preset (P4 unlocked P1..P5, P6 locked)
	main_node.apply_stage_preset("world_map")
	await process_frame
	await process_frame

	var tbtn: Button = main_node.world_map.get_travel_button()
	assert_true(tbtn != null, "WorldMapOverlay exposes FastTravelButton")
	# Current area -> disabled
	main_node.world_map.select_area("p4_market")
	assert_eq(main_node.world_map.can_fast_travel_to("p4_market"), false, "cannot fast travel to current area p4_market")
	assert_eq(tbtn.disabled, true, "travel button disabled for current area")

	# Locked area P6 -> disabled with unlock hint
	main_node.world_map.select_area("p6_launch")
	assert_eq(main_node.world_map.is_area_unlocked("p6_launch"), false, "p6_launch is locked before B03")
	assert_eq(main_node.world_map.can_fast_travel_to("p6_launch"), false, "cannot fast travel to locked p6_launch")
	assert_eq(tbtn.disabled, true, "travel button disabled for locked p6_launch")
	assert_true(tbtn.text.contains("未解锁"), "locked travel button shows unlock condition")
	assert_eq(main_node.world_map.request_fast_travel_selected(), false, "request_fast_travel_selected blocks locked area")

	# Unlocked area P1 -> enabled, full details fit 1280x720 with 0 clipping / 0 scrollbar, and teleports smoothly
	main_node.world_map.select_area("p1_pipe")
	await process_frame
	await process_frame
	var p1_content_h: float = main_node.world_map._inspect_body_lbl.get_combined_minimum_size().y
	var p1_view_h: float = main_node.world_map._inspect_scroll.size.y
	assert_true(p1_view_h > 40.0 and p1_content_h <= p1_view_h + 1.0, "Fix 2: P1 inspector fits without half-line clipping (content=%.1f <= view=%.1f)" % [p1_content_h, p1_view_h])
	assert_eq(main_node.world_map._inspect_scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "Fix 2: P1 inspector shows no unnecessary scrollbar")
	assert_eq(main_node.world_map.is_area_unlocked("p1_pipe"), true, "p1_pipe is unlocked")
	assert_eq(main_node.world_map.can_fast_travel_to("p1_pipe"), true, "can fast travel to unlocked p1_pipe")
	assert_eq(tbtn.disabled, false, "travel button enabled for unlocked p1_pipe")
	assert_true(main_node.world_map.request_fast_travel_selected(), "fast travel to p1_pipe triggered")
	await process_frame
	await process_frame
	assert_eq(main_node.world_map.is_map_open(), false, "WorldMap closes after fast travel")
	assert_eq(main_node.p_state.current_area, "p1_pipe", "player fast-traveled to p1_pipe")
	assert_true(main_node.p_state.has_save(), "fast travel auto-saved game")

	# Clicking minimap canvas opens WorldMapOverlay directly
	var click_ev: InputEventMouseButton = InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	main_node.hud.minimap._on_canvas_gui_input(click_ev)
	await process_frame
	assert_eq(main_node.world_map.is_map_open(), true, "clicking minimap opens WorldMapOverlay")
	main_node.world_map.close_map()
	await process_frame

	# P6 post-B04 finale lock blocks leaving P6 via fast travel
	main_node.p_state.record_battle_result("B03", "victory")
	main_node._enter_gameplay_area("p6_launch", "start")
	main_node.p_state.set_flag("p6_boss_won", true)
	main_node._on_hud_world_map_requested()
	await process_frame
	main_node.world_map.select_area("p1_pipe")
	assert_eq(main_node.world_map.can_fast_travel_to("p1_pipe"), false, "P6 post-B04 finale locks fast travel away")
	assert_eq(tbtn.disabled, true, "travel button disabled during P6 launch finale")
	main_node.world_map.close_map()
	await process_frame

	# Exploration feel: mouse-steering walk + WASD priority + foot dust spawn
	main_node.player.input_locked = false
	main_node.p_state.set_busy(false)
	main_node.player.teleport_to(Vector2(500.0, 860.0), "right")
	main_node.player.set_mouse_walk_target_for_test(true, Vector2(900.0, 860.0))
	var m_dir: Vector2 = main_node.player.compute_move_direction(Vector2.ZERO)
	assert_true(m_dir.x > 0.9, "mouse-walk computes normalized direction toward cursor")
	var kb_dir: Vector2 = main_node.player.compute_move_direction(Vector2(-1.0, 0.0))
	assert_true(kb_dir.x < -0.9, "WASD/arrow input takes strict priority over mouse-walk")
	main_node.player._physics_process(0.14)
	assert_true(main_node.player.get_dust_particle_count() >= 1, "walking spawns subtle foot dust particles")
	main_node.player.set_mouse_walk_target_for_test(false)

	main_node.queue_free()
	await process_frame
	await process_frame
	return true


func test_save_load_position_and_legacy_fallback() -> bool:
	_cleanup_save()
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_save_path_for_test(TEST_SAVE_PATH)
	st.ensure_data_loaded()
	st.new_game(398555)
	st.enter_area("p5_dock", "from_p4", Vector2(915.0, 815.0))
	assert_eq(st.save_game(), OK, "save with custom player_pos succeeds")

	var st2: PrologueStateManager = PrologueStateManager.new()
	st2.set_save_path_for_test(TEST_SAVE_PATH)
	st2.ensure_data_loaded()
	assert_true(st2.load_game(), "load restores area & exact coordinates")
	assert_eq(st2.current_area, "p5_dock", "restored area p5_dock")
	assert_eq(st2.player_pos, Vector2(915.0, 815.0), "restored exact player_pos (915, 815)")

	# Legacy save missing player_pos falls back safely to default spawn
	var legacy_dict: Dictionary = st.to_save_dict()
	legacy_dict.erase("player_pos")
	var st3: PrologueStateManager = PrologueStateManager.new()
	st3.ensure_data_loaded()
	assert_true(st3.apply_save_dict(legacy_dict), "legacy save without player_pos loads cleanly")
	assert_eq(st3.player_pos, Vector2(305.0, 835.0), "legacy save falls back to p5_dock from_p4 spawn")

	st.free()
	st2.free()
	st3.free()
	return true
