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
	assert_eq(bs._stage.GRID_SIZE, 6, "BattleStage has 6 pads")
	assert_true(bs._stage.get_unit_token_count() >= 3, "UnitTokens spawned for player + enemies + barrel")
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
	assert_eq(bs.gd.cards.size(), 45, "card database contains all 45 cards")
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

	# End turn discard flow
	bs.handle_end_turn_button()
	assert_eq(bs.ui_mode, "discard", "end turn enters discard mode")
	if not bs.engine.state.hand.is_empty():
		bs.handle_card_click(bs.engine.state.hand[0].instance_id)
		assert_eq(bs.pending_discards.size(), 1, "discard card toggled")
	bs.handle_confirm_end_turn()
	assert_eq(bs.engine.state.turn, 2, "turn advanced to 2")
	assert_eq(bs.ui_mode, "normal", "returned to normal mode on turn 2")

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
