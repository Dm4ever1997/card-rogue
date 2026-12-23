extends SceneTree

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1536, 720), Vector2i(1280, 960)]

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _run_all()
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


func _is_inside_scroll(node: Node, stop_at: Node) -> bool:
	var p: Node = node.get_parent()
	while p != null and p != stop_at:
		if p is ScrollContainer or p is FannedHand:
			return true
		p = p.get_parent()
	return false


func _check_bounds(ui: Control, sz: Vector2i, phase_label: String) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(sz))
	var offscreen_count: int = 0
	for node: Node in ui.find_children("*", "Control", true, false):
		var c: Control = node as Control
		if not c.is_visible_in_tree():
			continue
		if _is_inside_scroll(c, ui):
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not screen.encloses(r):
			offscreen_count += 1
			push_error("OFFSCREEN [%s %s] %s: %s" % [phase_label, str(sz), str(ui.get_path_to(c)), str(r)])
	assert_eq(offscreen_count, 0, "all visible controls inside %s during %s" % [str(sz), phase_label])


func _run_all() -> void:
	var packed: PackedScene = load("res://src/ui/battle_screen.tscn") as PackedScene
	assert_true(packed != null, "battle_screen.tscn loads")
	if packed == null:
		return

	# 1. Multi-resolution layout & focus sweep
	for sz: Vector2i in SIZES:
		var vp: SubViewport = SubViewport.new()
		vp.size = sz
		root.add_child(vp)
		var ui: BattleScreen = packed.instantiate() as BattleScreen
		vp.add_child(ui)
		await process_frame
		await process_frame
		_check_bounds(ui, sz, "setup")
		assert_true(vp.gui_get_focus_owner() != null, "setup has focus at %s" % str(sz))

		ui.start_new_battle("furnace", "z1_riot_pair", 42, false)
		await process_frame
		await process_frame
		_check_bounds(ui, sz, "battle")
		assert_true(vp.gui_get_focus_owner() != null, "battle has focus at %s" % str(sz))

		vp.queue_free()
		await process_frame

	# 2. Interactive gameplay flow, VFX, SFX & Juice test at 1280x720
	var vp2: SubViewport = SubViewport.new()
	vp2.size = Vector2i(1280, 720)
	root.add_child(vp2)
	var bs: BattleScreen = packed.instantiate() as BattleScreen
	vp2.add_child(bs)
	await process_frame
	await process_frame

	bs.start_new_battle("furnace", "z1_riot_pair", 42, false)
	await process_frame
	assert_eq(bs._stage.GRID_SIZE, 18, "BattleStage has 18 tiles (2D 6x3)")
	assert_eq(bs.engine.state.grid_size, 18, "battle state grid is 18 tiles")
	assert_true(bs._stage.get_unit_token_count() >= 3, "UnitTokens spawned for player + enemies + barrel")
	_check_2d_stage(bs)
	assert_eq(bs._weather_slots.size(), 4, "4 Weather slots rendered")
	assert_eq(bs._hand.get_card_views().size(), 5, "5 opening hand CardViews rendered in FannedHand")
	assert_true(bs.sfx.get_stream_names().size() >= 32, "SfxSynth generated 32+ stereo PCM streams")
	assert_true(AudioServer.get_bus_index(&"AmbienceDuck") >= 0, "AmbienceDuck bus exists for side-bus ducking")
	assert_true(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(&"Master")) >= 2, "Master has compressor and limiter effects")
	bs._stage.play_battle_intro(bs.engine.state, bs.vfx, bs.juice, bs.sfx)
	bs.juice.punch_zoom(0.032, 0.22)
	bs.juice.reset_now()
	assert_eq(bs._arena_panel.offset_transform_scale, Vector2.ONE, "reset_now restores zoom scale to 1.0")
	assert_true(bs._card_preview != null, "CardPreviewPopup mounted")
	assert_true(bs._pile_viewer != null, "PileViewerOverlay mounted")
	assert_true(bs._settings_overlay != null, "SettingsOverlay mounted")

	# ArtRegistry commercial asset & cutout verification
	for enc_id: String in ["z1_riot_pair", "z2_boss_smelter", "z2_rail_elite", "z3_boss_arbiter"]:
		assert_true(ArtRegistry.get_backdrop_for_encounter(bs.gd, enc_id) != null, "backdrop loads for %s" % enc_id)
	for ft: String in ["attack", "defense", "special", "rare", "status"]:
		assert_true(ArtRegistry.get_card_frame_texture(ft) != null, "card frame loads for %s" % ft)
	assert_true(ArtRegistry.get_unit_texture("player", "417") != null, "player 417 sprite loads")
	for enemy_id: String in ["riot_unit", "raider_unit", "hound_unit", "mortar_unit", "steam_walker", "rail_enforcer", "boss_sweeper", "boss_smelter", "boss_phase_hunter", "boss_arbiter"]:
		assert_true(ArtRegistry.get_unit_texture("enemy", enemy_id) != null, "enemy sprite loads for %s" % enemy_id)
	for obs_id: String in ["force_wall", "barrel"]:
		assert_true(ArtRegistry.get_unit_texture("obstacle", obs_id) != null, "obstacle sprite loads for %s" % obs_id)
	for sum_id: String in ["ember_furnace", "sentry_drone", "gravity_beacon"]:
		assert_true(ArtRegistry.get_unit_texture("summon", sum_id) != null, "summon sprite loads for %s" % sum_id)
	assert_eq(bs.gd.cards.size(), 47, "card database contains all 47 cards")
	for cid_var: Variant in bs.gd.cards.keys():
		var cid_str: String = str(cid_var)
		assert_true(ArtRegistry.get_card_texture(cid_str) != null, "card art loads for %s" % cid_str)
	assert_true(bs._stage.get_backdrop_texture() != null, "live BattleStage backdrop non-null")
	for tok: UnitToken in bs._stage._tokens.values():
		assert_true(tok.get_sprite_texture() != null, "live UnitToken %s sprite non-null" % tok.unit_def_id)
	for cv: CardView in bs._hand.get_card_views():
		assert_true(cv.get_frame_texture() != null, "live CardView %d frame non-null" % cv.instance_id)

	# Element shift emits visual events and updates stage
	bs.trigger_shift("kinetic")
	assert_eq(bs.engine.state.current_element, "kinetic", "UI shift changed element to kinetic")

	# Inject targeted pulse card & execute targeting flow
	var pulse_ci: CardInstance = bs.engine._create_card_instance("pulse", [], bs.engine.state.hand)
	bs.engine.state.ep = 4
	bs.refresh_all(false)
	await process_frame

	bs.handle_card_click(pulse_ci.instance_id)
	assert_eq(bs.ui_mode, "targeting", "clicking targeted card enters targeting mode")
	assert_true(bs._stage._legal_tiles.size() >= 1, "at least one legal target tile highlighted")
	var legal_idx: int = bs._stage._legal_tiles[0]
	var hand_before: int = bs.engine.state.hand.size()
	bs.handle_tile_click(legal_idx)
	assert_eq(bs.ui_mode, "normal", "clicking legal tile finishes play and exits targeting")
	assert_eq(bs.engine.state.hand.size(), hand_before - 1, "played card left hand")

	# Inject tactical_dash (move_to_tile) & verify move_tile targeting highlights legal empty tiles
	var dash_ci: CardInstance = bs.engine._create_card_instance("tactical_dash", [], bs.engine.state.hand)
	bs.engine.state.ep = 4
	bs.refresh_all(false)
	await process_frame
	bs.handle_card_click(dash_ci.instance_id)
	assert_eq(bs.ui_mode, "targeting", "tactical_dash enters move_tile targeting mode")
	assert_true(bs._stage._legal_tiles.size() >= 4, "tactical_dash highlights multiple 2D legal empty tiles")
	bs.handle_tile_click(bs._stage._legal_tiles[0])
	assert_eq(bs.ui_mode, "normal", "tactical_dash move completes and returns to normal")

	# Verify emp_field tile badge & tooltip text on an unoccupied tile
	var emp_tile: int = -1
	for cand_t: int in range(bs.engine.state.grid_size):
		if bs.engine.state.get_entity_at_tile(cand_t).is_empty():
			emp_tile = cand_t
			break
	assert_true(emp_tile >= 0, "found empty tile for emp_field tooltip test")
	GridSystem.place_tile(bs.engine.state, emp_tile, "emp_field", 2, bs.engine, false)
	bs.refresh_all(false)
	var emp_tip: Dictionary = bs._stage.get_tooltip_at_tile(emp_tile)
	assert_eq(str(emp_tip.get("title", "")), "干扰 2T", "emp_field tile badge renders as 干扰 2T")
	assert_true(str(emp_tip.get("body", "")).contains("EP -1"), "emp_field tooltip explains EP -1 debuff")

	# End turn discard flow
	bs.handle_end_turn_button()
	assert_eq(bs.ui_mode, "discard", "end turn enters discard mode")
	if not bs.engine.state.hand.is_empty():
		bs.handle_card_click(bs.engine.state.hand[0].instance_id)
		assert_eq(bs.pending_discards.size(), 1, "discard card toggled")
	bs.handle_confirm_end_turn()
	assert_eq(bs.engine.state.turn, 2, "turn advanced to 2")
	assert_eq(bs.ui_mode, "normal", "returned to normal mode on turn 2")

	# Global Z-Index hierarchy assertions (Modals > Hover Detail > Card Preview > Hand > VFX > Top HUD > Stage)
	assert_eq(bs.z_index, 0, "BattleScreen root z_index == 0")
	assert_eq(bs._arena_panel.z_index, 0, "arena_panel z_index == 0")
	assert_eq(bs._stage._bg_rect.z_index, BattleStage.Z_BG, "stage bg z_index == 0")
	assert_eq(bs._stage._back_atmo.z_index, BattleStage.Z_BACK_ATMO, "stage back_atmo z_index == 1")
	assert_eq(bs._stage._stage_overlay.z_index, BattleStage.Z_GRID, "stage grid z_index == 2")
	assert_eq(bs._stage._front_fx_overlay.z_index, BattleStage.Z_GROUND_FX, "stage ground fx z_index == 3")
	assert_eq(bs._stage._summon_holder.z_index, BattleStage.Z_SUMMONS, "stage summons z_index == 4")
	assert_eq(bs._stage._front_atmo.z_index, BattleStage.Z_FRONT_ATMO, "stage front_atmo z_index == 10")
	assert_eq(bs._top_bar.z_index, BattleScreen.Z_TOP_HUD, "top_bar z_index == 20")
	assert_eq(bs._ui_player_panel.z_index, BattleScreen.Z_TOP_HUD, "unit info player panel z_index == 20")
	assert_eq(bs._ui_enemy_panel.z_index, BattleScreen.Z_TOP_HUD, "unit info enemy panel z_index == 20")
	assert_eq(bs.vfx.z_index, BattleScreen.Z_VFX, "VfxLayer z_index == 24")
	assert_eq(bs._bottom_dock.z_index, BattleScreen.Z_BOTTOM_HUD, "bottom dock z_index == 30")
	assert_true(bs.vfx.z_index < bs._bottom_dock.z_index, "VfxLayer strictly below FannedHand bottom dock")
	assert_eq(bs._card_preview.z_index, BattleScreen.Z_CARD_PREVIEW, "card preview z_index == 45")
	for cv_z: CardView in bs._hand.get_card_views():
		assert_true(bs._bottom_dock.z_index + cv_z.z_index < BattleScreen.Z_CARD_PREVIEW, "hand card effective z < card preview (45)")
	assert_eq(bs._tooltip_panel.z_index, BattleScreen.Z_TOOLTIP, "tooltip panel z_index == 55")
	assert_eq(bs._pile_viewer.z_index, BattleScreen.Z_PILE_VIEWER, "pile viewer z_index == 80")
	assert_eq(bs._log_overlay.z_index, BattleScreen.Z_LOG_OVERLAY, "log overlay z_index == 85")
	assert_eq(bs._settings_overlay.z_index, BattleScreen.Z_SETTINGS_OVERLAY, "settings overlay z_index == 90")
	assert_eq(bs._setup_overlay.z_index, BattleScreen.Z_SETUP_OVERLAY, "setup overlay z_index == 95")
	assert_eq(bs._result_overlay.z_index, BattleScreen.Z_RESULT_OVERLAY, "result overlay z_index == 100")
	assert_true(
		bs._result_overlay.z_index > bs._tooltip_panel.z_index
		and bs._tooltip_panel.z_index > bs._card_preview.z_index
		and bs._card_preview.z_index > bs._bottom_dock.z_index
		and bs._bottom_dock.z_index > bs.vfx.z_index
		and bs.vfx.z_index > bs._arena_panel.z_index,
		"strict monotonic Z-index: modals > tooltip > preview > hand > vfx > stage"
	)

	# Same-frame multi-shield floating number stagger test (P1-2)
	bs.vfx.clear_transient()
	var anchor_p: Vector2 = Vector2(320.0, 360.0)
	var off0: Vector2 = bs.vfx.allocate_number_stagger_offset(anchor_p, 10.0)
	var off1: Vector2 = bs.vfx.allocate_number_stagger_offset(anchor_p, 10.05)
	var off2: Vector2 = bs.vfx.allocate_number_stagger_offset(anchor_p, 10.10)
	assert_eq(off0.y, 0.0, "first floating number at base Y")
	assert_true(absf(off1.y - off0.y) >= 28.0, "second same-frame popup staggered >= 28px")
	assert_true(absf(off2.y - off1.y) >= 28.0, "third same-frame popup staggered >= 28px")
	var off_after: Vector2 = bs.vfx.allocate_number_stagger_offset(anchor_p, 10.50)
	assert_eq(off_after.y, 0.0, "popup after 0.35s window resets to base Y")

	# Selected card aiming arrow origin matches selected card top-center (P1-6)
	var cvs_aim: Array[CardView] = bs._hand.get_card_views()
	if cvs_aim.size() >= 3:
		var mid_cv: CardView = cvs_aim[2]
		var top_c: Vector2 = bs._hand.get_card_top_center_global(mid_cv.instance_id)
		var expected_x: float = bs._hand.global_position.x + mid_cv.position.x + FannedHand.CARD_W * 0.5
		assert_true(absf(top_c.x - expected_x) <= 2.0, "aim arrow start X matches selected card center (got %.1f vs %.1f)" % [top_c.x, expected_x])

	# Player card multi-status wrapping capsules have zero right-edge clipping (P1-1)
	bs.engine.state.player_statuses["burn_mult_turn"] = { "value": 50, "turns": 2 }
	bs.engine.state.player_statuses["next_thermal_extra_turn"] = { "value": 1, "turns": 2 }
	bs.engine.state.player_statuses["emp_vuln"] = { "value": 20, "turns": 1 }
	bs.engine.state.player_statuses["anchor_self"] = { "value": 1, "turns": 2 }
	bs.refresh_all(false)
	await process_frame
	await process_frame
	var panel_rect: Rect2 = bs._ui_player_panel.get_global_rect()
	var clipped_caps: int = 0
	for cap_node: Node in bs._ui_player_status_flow.get_children():
		if cap_node is Control:
			var cr: Rect2 = (cap_node as Control).get_global_rect()
			if cr.end.x > panel_rect.end.x + 1.0 or cr.end.y > panel_rect.end.y + 1.0:
				clipped_caps += 1
	assert_eq(clipped_caps, 0, "all player status capsules stay strictly inside player info card with 0 right/bottom clip")
	assert_eq(bs._hp_bar, null, "redundant top-bar green HP bar removed in favor of left player card")

	# Sequential enemy_turn playback state test (locks input, accelerates on click/skip, finishes cleanly)
	bs.force_enemy_turn_playback_for_test = true
	bs.handle_end_turn_button()
	bs.handle_confirm_end_turn()
	assert_eq(bs.ui_mode, "enemy_turn", "enemy_turn mode entered during sequential playback")
	var hand_sz_locked: int = bs.engine.state.hand.size()
	if hand_sz_locked > 0:
		bs.handle_card_click(bs.engine.state.hand[0].instance_id)
	assert_eq(bs.ui_mode, "enemy_turn", "card clicks ignored while in enemy_turn playback")
	bs.handle_tile_click(0) # skip / accelerate
	for _f: int in range(30):
		if bs.ui_mode != "enemy_turn":
			break
		await process_frame
	bs.force_enemy_turn_playback_for_test = false
	assert_true(bs.ui_mode == "normal" or bs.ui_mode == "result", "enemy_turn playback completed cleanly (mode=%s)" % bs.ui_mode)

	# Result overlay cleans transient VFX & hover
	bs.engine.state.player_hp = 0
	bs.engine._check_battle_end()
	bs._check_result_modal()
	assert_eq(bs.ui_mode, "result", "result modal opened")
	assert_true(bs._result_overlay.visible, "result overlay visible")
	assert_eq(bs._tooltip_panel.visible, false, "tooltip hidden when result modal opens")
	assert_eq(bs._card_preview.visible, false, "card preview hidden when result modal opens")

	# W5 P1-A: Top bar survival goal label fits "生存目标: 第 8/8 回合" & "生存目标：第 8 / 8 回合" with 0 truncation
	var surv_eng: BattleEngine = BattleEngine.create_battle(
		bs.gd, "z1_riot_pair", "furnace", 888, [], [],
		{ "objective": { "type": "survive_turns", "turns": 8 } }
	)
	bs.start_external_battle(surv_eng, { "run_mode": false, "external_result": true, "node_label": "发射台决战" })
	bs.engine.state.turn = 8
	bs.refresh_all(false)
	await process_frame
	await process_frame
	var hud_font: Font = UiTheme.get_ui_font()
	var req_w_compact: float = hud_font.get_string_size("生存目标: 第 8/8 回合", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var req_w_full: float = hud_font.get_string_size("生存目标：第 8 / 8 回合", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	assert_eq(bs._meta_lbl.clip_text, false, "P1-A: top bar goal label has clip_text disabled")
	assert_true(bs._meta_lbl.size.x >= req_w_compact, "P1-A: goal_label width (%.1f) >= '生存目标: 第 8/8 回合' (%.1f)" % [bs._meta_lbl.size.x, req_w_compact])
	assert_true(bs._meta_lbl.size.x >= req_w_full, "P1-A: goal_label width (%.1f) >= '生存目标：第 8 / 8 回合' (%.1f)" % [bs._meta_lbl.size.x, req_w_full])
	_check_bounds(bs, Vector2i(1280, 720), "survive_goal_hud")

	# W5 P1-B: Hovering mid-row Boss NEVER raises z_index above front-row mortar
	bs.start_new_battle("furnace", "z2_boss_smelter", 77, true, BattleScreen.DIFFICULTY_STANDARD)
	await process_frame
	var boss_tile: int = -1
	var boss_uid: int = -1
	for ae_b: Dictionary in bs.engine.state.get_alive_enemies():
		if str(ae_b.get("enemy_id", "")).begins_with("boss_"):
			ae_b["tile"] = 9 # force mid row (y=1, cols 3..4)
			boss_tile = 9
			boss_uid = int(ae_b.get("uid", -1))
			break
	# Ensure a front-row mortar stands in front of the mid-row Boss (y=2, col 3 -> tile 15)
	var mortar_uid: int = bs.engine.state.next_entity_uid
	bs.engine.state.next_entity_uid += 1
	bs.engine.state.enemies.append({
		"uid": mortar_uid, "enemy_id": "mortar_unit", "name": "迫击炮兵",
		"hp": 1200, "max_hp": 1200, "shield": 0, "size_tiles": 1, "tile": 15,
		"weak": "kinetic", "resist": "", "action_index": 0, "statuses": {},
		"displaced_this_turn": false, "locked_tiles": [] as Array[int],
		"planned_pursuit": false, "planned_pursuit_dest": -1, "planned_pursuit_steps": 0,
		"planned_pursuit_shield": 0, "alive": true,
	})
	bs.refresh_all(false)
	await process_frame
	var boss_tok: UnitToken = bs._stage.get_token_for_tile(boss_tile)
	var mortar_tok: UnitToken = bs._stage.get_token_for_tile(15)
	assert_true(boss_tok != null and mortar_tok != null and boss_uid != -1, "P1-B: mid-row Boss and front-row mortar tokens present")
	if boss_tok != null and mortar_tok != null:
		bs._stage.set_hover_tile(boss_tile)
		assert_eq(boss_tok.z_index, BattleStage.Z_UNIT_BASE + 1, "P1-B: hovered mid-row Boss keeps z_index == 5 + row (6)")
		assert_eq(mortar_tok.z_index, BattleStage.Z_UNIT_BASE + 2, "P1-B: front-row mortar keeps z_index == 5 + row (7)")
		assert_true(boss_tok.z_index < mortar_tok.z_index, "P1-B: hovered mid-row Boss z_index < front-row mortar z_index")
		assert_true(boss_tok.is_hover_highlighted(), "P1-B: hovered Boss displays golden contour highlight")
		assert_true(mortar_tok.get_occlusion_alpha() < 0.5, "P1-B: front-row mortar still fades to ~32% for readability")
		bs._stage.set_hover_tile(-1)

	# W5-3: Tactical Drill difficulty switcher (Standard vs High Pressure +35% HP / +25% DMG)
	bs._on_setup_difficulty_selected(BattleScreen.DIFFICULTY_STANDARD)
	assert_true(bs.get_difficulty_battle_opts().is_empty(), "W5-3: standard difficulty uses default 100/100 multipliers")
	bs.start_new_battle("furnace", "z1_riot_pair", 42, false, BattleScreen.DIFFICULTY_STANDARD)
	var std_enemy_hp: int = int(bs.engine.state.enemies[0].get("max_hp", 0))
	assert_eq(bs.engine.state.enemy_dmg_mult_pct, 100, "W5-3: standard enemy_dmg_mult_pct == 100")

	bs._on_setup_difficulty_selected(BattleScreen.DIFFICULTY_HIGH_PRESSURE)
	var hp_opts: Dictionary = bs.get_difficulty_battle_opts()
	assert_eq(int(hp_opts.get("enemy_hp_mult_pct", 0)), 135, "W5-3: high_pressure enemy_hp_mult_pct == 135")
	assert_eq(int(hp_opts.get("boss_hp_mult_pct", 0)), 135, "W5-3: high_pressure boss_hp_mult_pct == 135")
	assert_eq(int(hp_opts.get("enemy_dmg_mult_pct", 0)), 125, "W5-3: high_pressure enemy_dmg_mult_pct == 125")
	bs.start_new_battle("furnace", "z1_riot_pair", 42, false, BattleScreen.DIFFICULTY_HIGH_PRESSURE)
	var hp_enemy_hp: int = int(bs.engine.state.enemies[0].get("max_hp", 0))
	assert_eq(hp_enemy_hp, int(floor(float(std_enemy_hp * 135) / 100.0)), "W5-3: high_pressure scales enemy HP by 135%% (%d -> %d)" % [std_enemy_hp, hp_enemy_hp])
	assert_eq(bs.engine.state.enemy_dmg_mult_pct, 125, "W5-3: high_pressure sets enemy_dmg_mult_pct == 125")
	bs._on_setup_difficulty_selected(BattleScreen.DIFFICULTY_STANDARD)

	# ArenaJuice reduce_shake resets trauma & time scale cleanly
	bs.juice.add_trauma(0.8)
	bs.juice.set_reduce_shake(true)
	assert_eq(bs.juice.trauma, 0.0, "reduce_shake clears trauma")
	assert_eq(bs._arena_panel.offset_transform_position, Vector2.ZERO, "reduce_shake resets offset")
	assert_eq(Engine.time_scale, 1.0, "time_scale stays 1.0")

	vp2.queue_free()
	await process_frame
	ArtRegistry.clear_cache()
	UnitToken.clear_shared_mesh()


func _check_2d_stage(bs: BattleScreen) -> void:
	var stage: BattleStage = bs._stage
	var st: BattleState = bs.engine.state
	assert_eq(stage.get_layout_mode(), "C", "default stage layout profile is C")
	assert_eq(stage.get_backdrop_key(), "bg_zone1_dock_2d", "zone 1 uses the 40-degree 2D backdrop")
	assert_eq(stage.get_row_label_texts(), ["后排", "中排", "前排"] as Array[String], "row labels back/mid/front")

	# 18 perspective tiles inside the stage, above the bottom console and below the top info bar
	var all_inside: bool = true
	for i: int in range(stage.GRID_SIZE):
		var q: PackedVector2Array = stage.get_tile_quad(i)
		for pt: Vector2 in q:
			if pt.x < 0.0 or pt.x > stage.size.x or pt.y < 166.0 or pt.y > stage.size.y - 236.0 + 1.0:
				all_inside = false
	assert_true(all_inside, "all 18 tile quads sit on the floor inside the HUD safe band")
	assert_true(stage.get_tile_quad(0)[0].y < stage.get_tile_quad(12)[0].y, "back row (y=0) drawn above front row (y=2)")
	assert_true(stage.get_tile_rect(12).size.x > stage.get_tile_rect(0).size.x, "front row tiles are wider (perspective)")

	# Feet anchored on the tile centre (2-wide boss would use the midpoint)
	var p_tok: UnitToken = stage.get_token_for_tile(st.player_tile)
	assert_true(p_tok != null, "player token resolvable from its tile")
	if p_tok != null:
		var foot_y: float = p_tok.position.y + p_tok.size.y - UnitToken.FOOT_PAD
		var foot_x: float = p_tok.position.x + p_tok.size.x * 0.5
		var anchor: Vector2 = stage.get_tile_foot_local(st.player_tile)
		assert_true(absf(foot_y - anchor.y) < 1.0 and absf(foot_x - anchor.x) < 1.0, "player feet land on the tile centre")
		assert_true(p_tok.hud_hidden, "overhead HP / intent HUD hidden on stage tokens")
		# Clicking the character art (above its tile) wins over floor tiles behind it
		var hr: Rect2 = p_tok.get_hit_rect_local()
		var art_pt: Vector2 = Vector2(hr.get_center().x, hr.position.y + hr.size.y * 0.3)
		assert_eq(stage.get_tile_at_local_pos(art_pt), st.player_tile, "sprite hit test resolves to the unit tile")
	assert_eq(stage.get_tile_at_local_pos(stage.get_tile_foot_local(0)), 0, "empty floor tile hit test resolves the quad")

	# Hover occlusion: hovering the mid-row enemy fades the front-row enemy in the same column
	var back_tok: UnitToken = stage.get_token_for_tile(9)
	var front_tok: UnitToken = stage.get_token_for_tile(15)
	assert_true(back_tok != null and front_tok != null, "enemies stand on tiles 9 and 15")
	if back_tok != null and front_tok != null:
		stage.set_hover_tile(9)
		assert_true(front_tok.get_occlusion_alpha() < 0.5, "front-row occluder fades to ~32% while the unit behind is hovered")
		assert_eq(back_tok.get_occlusion_alpha(), 1.0, "hovered unit stays opaque")
		assert_eq(back_tok.z_index, BattleStage.Z_UNIT_BASE + 1, "hovered mid-row unit strictly preserves z_index == 5 + row (6)")
		assert_true(back_tok.z_index < front_tok.z_index, "hovered mid-row unit NEVER overtakes front-row z_index")
		assert_true(back_tok.is_hover_highlighted(), "hovered unit activates golden contour highlight")
		stage.set_hover_tile(-1)
		assert_eq(front_tok.get_occlusion_alpha(), 1.0, "occluder restored when hover leaves")
		assert_eq(back_tok.is_hover_highlighted(), false, "hover highlight clears when hover leaves")
		assert_true(front_tok.z_index > back_tok.z_index, "front row draws over the mid row by default")

	# Unit detail tooltip: position, range, friendly fire; flips left for right-side units
	var tip: Dictionary = stage.get_tooltip_at_tile(9)
	var body: String = str(tip.get("body", ""))
	assert_true(body.contains("站位 (3, 1)"), "enemy tooltip shows its (x, y) position")
	assert_true(body.contains("攻击范围"), "enemy tooltip shows attack range")
	assert_true(body.contains("误伤友军"), "enemy tooltip shows friendly-fire flag")
	assert_true(body.contains("弱点") and body.contains("抗性"), "enemy tooltip shows weak / resist")
	var p_tip: String = str(stage.get_tooltip_at_tile(st.player_tile).get("body", ""))
	assert_true(p_tip.contains("站位 (1, 1)"), "player tooltip shows its position")
	bs._on_stage_tile_hovered(9)
	assert_true(bs._tooltip_panel.visible, "hover tooltip visible over an enemy")
	assert_eq(bool(bs._tooltip_panel.get_meta("flipped_left", false)), true, "tooltip flips left for a right-side unit")
	assert_true(bs._tooltip_panel.size.y > 20.0 and bs._tooltip_panel.size.y < 320.0, "enemy hover tooltip height stays compact (<320, got %.1f)" % bs._tooltip_panel.size.y)
	assert_true(bs._tooltip_panel.get_global_rect().end.y <= 720.0 - 236.0 + 4.0, "enemy hover tooltip does not stretch over bottom hand console")
	bs._on_stage_tile_hovered(st.player_tile)
	assert_eq(bool(bs._tooltip_panel.get_meta("flipped_left", true)), false, "tooltip opens right for the left-side player")
	assert_true(bs._tooltip_panel.size.y > 20.0 and bs._tooltip_panel.size.y < 320.0, "player hover tooltip height stays compact (<320, got %.1f)" % bs._tooltip_panel.size.y)
	bs._on_stage_tile_hovered(-1)

	# Top unit info bar: avatar + name for the player and every enemy
	assert_true(bs._ui_player_avatar.texture != null, "player info panel has an avatar")
	assert_true(bs._ui_player_name.text.begins_with("417"), "player info panel shows the unit name")
	assert_true(bs._ui_player_stats_lbl.text.contains("站位(1,1)"), "player info panel shows position")
	var alive: Array[Dictionary] = st.get_alive_enemies()
	assert_eq(bs._ui_enemy_row_refs.size(), alive.size(), "one enemy info row per alive enemy")
	for ri: int in range(mini(alive.size(), bs._ui_enemy_row_refs.size())):
		var ref: Dictionary = bs._ui_enemy_row_refs[ri]
		assert_true((ref["avatar"] as TextureRect).texture != null, "enemy row %d has an avatar" % ri)
		assert_eq((ref["name"] as Label).text, str(alive[ri].get("name", "")), "enemy row %d shows the enemy name" % ri)
		assert_true((ref["intent"] as Label).text != "", "enemy row %d shows the current intent" % ri)
	assert_true(bs._ui_player_panel.get_global_rect().end.y <= 166.5, "unit info bar stays within y 58..166")
	assert_eq(stage._summon_holder.position.y, 170.0, "summon holder moved below the info bar")
