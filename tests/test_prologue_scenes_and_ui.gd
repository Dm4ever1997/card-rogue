extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_scenes_ui_save.json"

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
		"test_all_63_assets_and_player_animations",
		"test_all_six_area_scenes_load_cleanly",
		"test_prologue_audio_beds_and_sfx",
		"test_ui_panels_clue_wiring_terminal_shop_recovery",
		"test_battle_bg_overrides_and_standard_encounters_intact",
		"test_stage_presets_and_title_screen",
	]
	for t: String in tests:
		var ok_res: Variant = await call(t)
		if ok_res != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)


func test_all_63_assets_and_player_animations() -> bool:
	# 6 map backgrounds
	for aid: String in ["p1_pipe", "p2_homes", "p3_bridge", "p4_market", "p5_dock", "p6_launch"]:
		var tex: Texture2D = PrologueTheme.load_tex("map/%s/background.png" % aid)
		assert_true(tex != null, "map background loads: %s" % aid)
		if tex != null:
			assert_eq(tex.get_size(), Vector2(1920.0, 1080.0), "map %s is 1920x1080" % aid)

	# 12 portraits + 12 avatars
	var chars: Array[String] = ["417", "418", "chen", "child", "fann", "ines", "merchant", "miao", "old_li", "seven", "toma", "worker"]
	for cid: String in chars:
		assert_true(PrologueTheme.load_portrait(cid) != null, "portrait loads: %s" % cid)
		var av: Texture2D = PrologueTheme.load_avatar(cid)
		assert_true(av != null, "avatar loads: %s" % cid)
		if av != null:
			assert_eq(av.get_size(), Vector2(256.0, 256.0), "avatar %s is 256x256" % cid)

	# 15 sprites
	var sprites: Array[String] = [
		"hero_417_sheet.png", "npc_418_sheet.png", "npc_418.png",
		"npc_chen.png", "npc_child.png", "npc_fann.png", "npc_ines.png",
		"npc_merchant.png", "npc_miao.png", "npc_old_li.png", "npc_seven.png",
		"npc_toma.png", "npc_worker.png", "enemy_o1_cargo.png", "enemy_o2_patrol.png",
	]
	for sp: String in sprites:
		assert_true(PrologueTheme.load_sprite(sp) != null, "sprite loads: %s" % sp)

	# 10 props + 4 icons + 4 battle BGs
	var props: Array[String] = [
		"pipe_leak.png", "box_312.png", "work_lamp.png", "supply_crate.png",
		"power_box.png", "old_terminal.png", "scanner_gate.png", "elevator_door.png",
		"clue_chip.png", "k7_shuttle.png",
	]
	for pr: String in props:
		assert_true(PrologueTheme.load_prop(pr) != null, "prop loads: %s" % pr)
	for ic: String in ["oxygen_tank", "fuel_rod", "bio_sample", "light_shard"]:
		assert_true(PrologueTheme.load_icon(ic) != null, "icon loads: %s" % ic)
	for bbg: String in ["bg_prologue_p2_homes", "bg_prologue_p4_market", "bg_prologue_p5_dock", "bg_prologue_p6_launch"]:
		assert_true(PrologueTheme.load_tex("battle_bg/%s.png" % bbg) != null, "battle_bg loads: %s" % bbg)

	# Hero 417 4-way animation integrity
	var player: ProloguePlayerController = ProloguePlayerController.new()
	root.add_child(player)
	await process_frame
	assert_true(player.sprite != null and player.sprite.sprite_frames != null, "hero AnimatedSprite2D built")
	assert_eq(player.sprite.offset, Vector2(0.0, -54.0), "hero sprite foot offset is (0, -54)")
	for d: String in ["down", "left", "right", "up"]:
		assert_true(player.sprite.sprite_frames.has_animation("idle_" + d), "hero has idle_%s" % d)
		assert_true(player.sprite.sprite_frames.has_animation("walk_" + d), "hero has walk_%s" % d)
		assert_eq(player.sprite.sprite_frames.get_frame_count("walk_" + d), 4, "hero walk_%s has 4 frames" % d)
	player.queue_free()
	await process_frame
	return true


func test_all_six_area_scenes_load_cleanly() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	var pd_res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	var pd: PrologueData = pd_res.get("data") as PrologueData
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_prologue_data(pd)
	st.new_game(39810)

	for aid: String in ["p1_pipe", "p2_homes", "p3_bridge", "p4_market", "p5_dock", "p6_launch"]:
		var path: String = "res://src/prologue/scenes/areas/%s.tscn" % aid
		var packed: PackedScene = load(path) as PackedScene
		assert_true(packed != null, "area scene loads: %s" % path)
		if packed == null:
			continue
		var area: PrologueAreaBase = packed.instantiate() as PrologueAreaBase
		root.add_child(area)
		await process_frame
		assert_eq(area.area_id, aid, "area_id matches %s" % aid)
		assert_true(area.get_background_texture() != null, "area %s has non-null background" % aid)
		assert_true(area.get_collision_polygon_count() >= 6, "area %s has visual-aligned collision polygons" % aid)
		assert_true(area.actors.size() >= 4, "area %s placed NPC/prop/marker actors" % aid)
		assert_true(area.interactables.size() >= 3, "area %s has interactables" % aid)
		area.refresh_visual_state(st)
		if aid == "p5_dock" or aid == "p6_launch":
			var k7: PrologueMapActor = area.get_actor("k7_shuttle")
			assert_true(k7 != null and k7.sprite_tex != null, "area %s mounts k7_shuttle prop" % aid)
		area.queue_free()
		await process_frame

	st.free()
	return true


func test_prologue_audio_beds_and_sfx() -> bool:
	var aud: PrologueAudio = PrologueAudio.new()
	root.add_child(aud)
	await process_frame
	var beds: Array[String] = aud.get_area_bed_ids()
	for expected_bed: String in ["title", "p1_pipe", "p2_homes", "p3_bridge", "p4_market", "p5_dock", "p6_launch"]:
		assert_true(beds.has(expected_bed), "PrologueAudio has ambient bed: %s" % expected_bed)
	var sfx_names: Array[String] = aud.get_sfx_names()
	for expected_sfx: String in ["footstep", "ui_click", "dialogue_blip", "clue_get", "synth_ok", "wire_snap", "term_key", "term_unlock", "door_slide", "leak_fix"]:
		assert_true(sfx_names.has(expected_sfx), "PrologueAudio has SFX: %s" % expected_sfx)
	aud.set_area_ambience("p1_pipe")
	assert_eq(aud.current_area_id, "p1_pipe", "PrologueAudio switches active area bed")
	aud.set_battle_ducked(true)
	assert_eq(aud.battle_ducked, true, "PrologueAudio ducks during battle")
	aud.set_battle_ducked(false)
	assert_eq(aud.battle_ducked, false, "PrologueAudio restores after battle")
	aud.queue_free()
	await process_frame
	return true


func test_ui_panels_clue_wiring_terminal_shop_recovery() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	var pd_res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	var pd: PrologueData = pd_res.get("data") as PrologueData
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_prologue_data(pd)
	st.set_save_path_for_test(TEST_SAVE_PATH)
	st.new_game(39820)

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)

	# 1. Clue Board S01 tutorial + wrong & right synthesis
	for cid: String in ["C01", "C02", "C03", "C04", "C06"]:
		st.add_clue(cid, false)
	var cb: PrologueClueBoard = PrologueClueBoard.new()
	vp.add_child(cb)
	await process_frame
	cb.open_board(st, pd, true)
	assert_eq(cb.is_tutorial_mode(), true, "ClueBoard enters S01 tutorial mode")
	cb.set_slot(0, "C01")
	cb.set_slot(1, "C02")
	cb.set_slot(2, "C03")
	var bad_syn: Dictionary = cb.attempt_current_synth()
	assert_eq(bool(bad_syn.get("ok", true)), false, "invalid clue combo rejected")
	cb.place_clue_in_next_slot("C01")
	cb.place_clue_in_next_slot("C03")
	cb.place_clue_in_next_slot("C04")
	var ok_syn: Dictionary = cb.attempt_current_synth()
	assert_true(bool(ok_syn.get("ok", false)), "S01 tutorial synth succeeded")
	assert_eq(str(ok_syn.get("synth_id", "")), "S01", "S01 id returned")
	assert_eq(cb.is_tutorial_mode(), false, "tutorial exits after S01 completed")
	assert_true(st.is_flag_true("clue_tutorial_done"), "clue_tutorial_done saved in state")

	# 2. P4 Power Box Wiring Puzzle
	var wp: PrologueWiringPuzzle = PrologueWiringPuzzle.new()
	vp.add_child(wp)
	await process_frame
	wp.open_puzzle(st)
	wp.connect_wire("lighting", "blue")
	wp.connect_wire("power", "yellow")
	wp.connect_wire("access", "red")
	assert_eq(bool(wp.verify_connections().get("ok", true)), false, "wrong wiring rejected by UI")
	wp.connect_wire("lighting", "red")
	wp.connect_wire("power", "yellow")
	wp.connect_wire("access", "blue")
	assert_true(bool(wp.verify_connections().get("ok", false)), "correct wiring solved by UI")
	assert_true(st.is_flag_true("p4_lift_powered"), "p4_lift_powered flag set")
	assert_eq(st.shards, 20, "wiring awarded 20 shards")

	# 3. P5 CRT Terminal 417
	var tp: PrologueTerminalPuzzle = PrologueTerminalPuzzle.new()
	vp.add_child(tp)
	await process_frame
	tp.open_terminal(st)
	tp.append_digit("3")
	tp.append_digit("1")
	tp.append_digit("2")
	assert_eq(bool(tp.submit_password().get("ok", true)), false, "wrong terminal code 312 rejected")
	tp.append_digit("4")
	tp.append_digit("1")
	tp.append_digit("7")
	assert_true(bool(tp.submit_password().get("ok", false)), "terminal code 417 accepted")
	assert_true(st.has_clue("C08") and st.has_clue("C10"), "terminal unlocked C08 and C10")

	# 4. P4 Fixed Shop (anti-dup + anti-overspend) & Seven's Data Recovery
	var sr: PrologueShopRecoveryModal = PrologueShopRecoveryModal.new()
	vp.add_child(sr)
	await process_frame
	sr.open_shop(st, pd, gd)
	# Currently 20 shards < 30 -> cannot buy vent_cannon
	assert_eq(bool(sr.buy_card("vent_cannon").get("ok", true)), false, "shop blocks overspend")
	st.add_shards(40) # now 60
	assert_true(bool(sr.buy_card("vent_cannon").get("ok", false)), "shop buys vent_cannon for 30")
	assert_eq(st.shards, 30, "shards reduced to 30")
	assert_eq(bool(sr.buy_card("vent_cannon").get("ok", true)), false, "shop blocks duplicate buy")

	sr.open_recovery(st, pd)
	var rec: Array[String] = sr.recover_all_missing()
	assert_eq(rec.size(), 4, "Seven's Data Recovery restores all 4 missing optional clues")
	assert_true(st.has_clue("C05") and st.has_clue("C09") and st.has_clue("C11") and st.has_clue("C12"), "C05/C09/C11/C12 recovered")

	vp.queue_free()
	st.free()
	await process_frame
	return true


func test_battle_bg_overrides_and_standard_encounters_intact() -> bool:
	var core_res: Dictionary = DataLoader.load_all("res://data")
	var gd: GameData = core_res.get("data") as GameData
	var pd_res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	var pd: PrologueData = pd_res.get("data") as PrologueData
	var st: PrologueStateManager = PrologueStateManager.new()
	st.set_prologue_data(pd)
	st.new_game(39830)

	# 1. Existing 10 encounters keep original backdrop mapping unchanged!
	var std_map: Dictionary = {
		"z1_riot_pair": "bg_zone1_dock_2d",
		"z2_boss_smelter": "bg_zone2_smelter_2d",
		"z2_rail_elite": "bg_zone2_gale_shaft_2d",
		"z3_boss_arbiter": "bg_zone3_arbiter_2d",
	}
	for enc_var: Variant in std_map.keys():
		var enc_id: String = str(enc_var)
		var tex: Texture2D = ArtRegistry.get_backdrop_for_encounter(gd, enc_id)
		assert_true(tex != null, "standard backdrop non-null for %s" % enc_id)
		if tex != null:
			assert_eq(tex.resource_path.get_file().get_basename(), str(std_map[enc_var]), "standard encounter %s backdrop unchanged" % enc_id)

	# 2. Prologue battles B01-B04 + O01-O02 apply the 4 custom battle backgrounds & valid BG_GRID bounds!
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	var bridge: PrologueBattleBridge = PrologueBattleBridge.new()
	vp.add_child(bridge)
	await process_frame

	var expected_bgs: Dictionary = {
		"B01": "bg_prologue_p2_homes",
		"B02": "bg_prologue_p4_market",
		"B03": "bg_prologue_p5_dock",
		"B04": "bg_prologue_p6_launch",
		"O01": "bg_prologue_p4_market",
		"O02": "bg_prologue_p5_dock",
	}
	for bid_var: Variant in expected_bgs.keys():
		var bid: String = str(bid_var)
		await bridge.start_battle(bid, st, pd, gd)
		await process_frame
		var screen: BattleScreen = bridge.get_active_screen()
		assert_true(screen != null, "BattleScreen active for %s" % bid)
		if screen != null:
			assert_eq(screen.external_result, true, "%s uses external_result" % bid)
			var key: String = screen._stage.get_backdrop_key()
			assert_eq(key, str(expected_bgs[bid_var]), "%s loads custom backdrop %s" % [bid, str(expected_bgs[bid_var])])
			assert_true(BattleStage.BG_GRID.has(key), "BG_GRID calibrated for %s" % key)
			var all_ok: bool = true
			for ti: int in range(BattleStage.GRID_SIZE):
				for pt: Vector2 in screen._stage.get_tile_quad(ti):
					if pt.x < 0.0 or pt.x > 1280.0 or pt.y < 166.0 or pt.y > 720.0 - 236.0 + 1.0:
						all_ok = false
			assert_true(all_ok, "%s 6x3 perspective grid fits cleanly inside HUD safe band" % bid)
		bridge.close_battle()
		await process_frame

	vp.queue_free()
	st.free()
	await process_frame
	return true


func test_stage_presets_and_title_screen() -> bool:
	_cleanup_save()
	var autoload_ps: PrologueStateManager = root.get_node_or_null("PrologueState") as PrologueStateManager
	if autoload_ps != null:
		autoload_ps.set_save_path_for_test(TEST_SAVE_PATH)
	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	assert_true(packed != null, "prologue_main.tscn loads")
	if packed == null:
		return true

	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)
	await process_frame
	assert_true(main_node.title_overlay.visible, "default launch shows clean title screen")

	for preset: String in ["title", "p1", "p3_clue_board", "p4_market", "p4_wiring", "p4_shop", "p5_dock", "p5_terminal", "p6_boss", "ending"]:
		main_node.apply_stage_preset(preset)
		await process_frame
		await process_frame
		match preset:
			"title":
				assert_true(main_node.title_overlay.visible, "preset title shows title_overlay")
			"p1":
				assert_eq(main_node.p_state.current_area, "p1_pipe", "preset p1 enters p1_pipe")
			"p3_clue_board":
				assert_true(main_node.clue_board.visible and main_node.clue_board.is_tutorial_mode(), "preset p3_clue_board opens S01 tutorial")
			"p4_market":
				assert_eq(main_node.p_state.current_area, "p4_market", "preset p4_market enters p4_market")
			"p4_wiring":
				assert_true(main_node.wiring_puzzle.visible, "preset p4_wiring opens wiring puzzle")
			"p4_shop":
				assert_true(main_node.shop_recovery.visible, "preset p4_shop opens shop UI")
			"p5_dock":
				assert_eq(main_node.p_state.current_area, "p5_dock", "preset p5_dock enters p5_dock")
			"p5_terminal":
				assert_true(main_node.terminal_puzzle.visible, "preset p5_terminal opens CRT terminal")
			"p6_boss":
				assert_true(main_node.battle_bridge.get_active_screen() != null, "preset p6_boss starts B04 battle")
				main_node.battle_bridge.close_battle()
				main_node._in_battle = false
			"ending":
				assert_true(main_node.ending_overlay.visible, "preset ending shows ending overlay")

	main_node.queue_free()
	await process_frame
	await process_frame
	return true
