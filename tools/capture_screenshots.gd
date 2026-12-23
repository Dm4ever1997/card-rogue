extends SceneTree

func _get_out_dir() -> String:
	var env_dir: String = OS.get_environment("CARD_ROGUE_SHOT_DIR")
	if env_dir != "":
		return env_dir
	return ProjectSettings.globalize_path("user://screenshots")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_get_out_dir())
	await _run_battle_gallery()
	ArtRegistry.clear_cache()
	UnitToken.clear_shared_mesh()
	quit(0)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var path: String = _get_out_dir().path_join(filename)
		var err: Error = img.save_png(path)
		print("CAPTURED %s (%dx%d) err=%d" % [path, img.get_width(), img.get_height(), int(err)])
	else:
		push_error("EMPTY IMAGE for " + filename)


func _run_battle_gallery() -> void:
	var packed: PackedScene = load("res://src/ui/battle_screen.tscn") as PackedScene
	var bs: BattleScreen = packed.instantiate() as BattleScreen
	root.add_child(bs)
	await _wait_frames(8)

	# 1. Zone 1 Dock Calm (clean idle state, bespoke console, heroic proportions, zero text clutter!)
	bs.start_new_battle("furnace", "z1_riot_pair", 2026, false)
	bs.engine.state.modules = ["oxy_amplifier", "white_hot", "collision_refund"]
	bs.engine.state.player_shield = 420
	bs.refresh_all(false)
	await _wait_frames(18)
	await _save_shot("v2_01_dock_calm.png")

	# 2. Live 4-frame motion sequence strip (~0.45s apart) showing breathing, scarf wave, plasma swirl & particles
	for f_idx: int in range(4):
		await _wait_frames(22)
		await _save_shot("motion_%d.png" % f_idx)

	# 3. LIVE MID-ACTION SLASH / IMPACT FRAME!
	var enemies: Array[Dictionary] = bs.engine.state.get_alive_enemies()
	if not enemies.is_empty():
		var e0: Dictionary = enemies[0]
		var e_tile: int = int(e0.get("tile", 3))
		var p_pos: Vector2 = bs._stage.get_tile_center_global(bs.engine.state.player_tile)
		var e_pos: Vector2 = bs._stage.get_tile_center_global(e_tile)
		bs.vfx.spawn_beam(p_pos, e_pos, UiTheme.COL_THERMAL, 0.35)
		bs.vfx.spawn_slash(e_pos, -0.35, 118.0, UiTheme.COL_THERMAL, true)
		bs.vfx.spawn_ring(e_pos, 138.0, UiTheme.COL_GOLD, 0.45)
		bs.vfx.spawn_burst(e_pos, 34, UiTheme.COL_THERMAL, 420.0, Vector2(1.0, -0.35))
		bs.vfx.spawn_number(e_pos, "-1420 弱点!", UiTheme.COL_GOLD, 1.48)
		if bs._stage._tokens.has("player"):
			bs._stage._tokens["player"].play_lunge(1.0, bs.vfx)
		var e_key: String = "e_%d" % int(e0.get("uid", -1))
		if bs._stage._tokens.has(e_key):
			bs._stage._tokens[e_key].play_hit_react(true)
		bs.juice.add_trauma(0.35)
		await _wait_frames(4)
		await _save_shot("v2_02_action_slash.png")
		await _wait_frames(24)

	# 4. Zone 2 Boss Smelter Overdrive + Heatwave/Solar Storm + Fire + Gravity Well + Summons + Aim Arc
	bs.start_new_battle("singularity", "z2_boss_smelter", 777, true)
	var st: BattleState = bs.engine.state
	st.in_overdrive = true
	st.overload = 10000
	st.current_weather_id = "heatwave"
	st.weather_overclock_id = "solar_storm"
	st.weather_overclock_turns = 2
	st.summons = [
		{ "summon_id": "ember_furnace", "turns": 3 },
		{ "summon_id": "gravity_beacon", "turns": 2 },
	]
	GridSystem.place_tile(st, 3, "fire", 2, bs.engine, false)
	GridSystem.place_tile(st, 4, "gravity_well", 2, bs.engine, false)
	var sing_ci: CardInstance = bs.engine._create_card_instance("singularity_crush", ["echo"], st.hand)
	bs.refresh_all(false)
	await _wait_frames(12)
	bs.handle_card_click(sing_ci.instance_id)
	await _wait_frames(4)
	bs._update_aim_arrow(bs._stage.get_tile_center_global(4), 4)
	await _wait_frames(10)
	await _save_shot("v2_03_smelter_overdrive.png")

	# 5. Zone 2 Gale Shaft during Gale weather (wind ribbons + scarf whip + cyan kinetic!)
	bs.start_new_battle("catapult", "z2_rail_elite", 512, true)
	var st2: BattleState = bs.engine.state
	st2.current_element = "kinetic"
	st2.current_weather_id = "gale"
	st2.overload = 6800
	GridSystem.place_tile(st2, 2, "accel_rail", 2, bs.engine, false)
	GridSystem.place_tile(st2, 3, "oxygen", 2, bs.engine, false)
	bs.refresh_all(false)
	await _wait_frames(22)
	await _save_shot("v2_04_gale_wind.png")

	# 6. Zone 3 Arbiter Cathedral during Aurora weather (aurora ribbons + stardust + hovering boss!)
	bs.start_new_battle("phase_prism", "z3_boss_arbiter", 909, true)
	var st3: BattleState = bs.engine.state
	st3.current_element = "gravity"
	st3.current_weather_id = "aurora"
	st3.weather_overclock_id = "prism_aurora"
	st3.weather_overclock_turns = 2
	st3.overload = 4200
	bs.refresh_all(false)
	await _wait_frames(24)
	await _save_shot("v2_05_gravity_aurora.png")

	bs.queue_free()
	await _wait_frames(2)
