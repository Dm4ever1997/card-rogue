extends SceneTree


func _get_out_dir() -> String:
	var env_dir: String = OS.get_environment("CARD_ROGUE_SHOT_DIR")
	if env_dir != "":
		return env_dir
	return ProjectSettings.globalize_path("user://screenshots")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_get_out_dir())
	await _run_v3_showcase()
	ArtRegistry.clear_cache()
	UnitToken.clear_shared_mesh()
	quit(0)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _wait_seconds(sec: float) -> void:
	var target_ms: int = Time.get_ticks_msec() + int(roundf(sec * 1000.0))
	while Time.get_ticks_msec() < target_ms:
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


func _run_v3_showcase() -> void:
	var packed: PackedScene = load("res://src/ui/battle_screen.tscn") as PackedScene
	var bs: BattleScreen = packed.instantiate() as BattleScreen
	root.add_child(bs)
	await _wait_seconds(0.15)

	# Shot 1: Boss Opening Entrance mid-choreography (letterbox, clean boss title ribbon, 417 dash afterimages, Boss landing!)
	bs.start_new_battle("singularity", "z2_boss_smelter", 777, true)
	bs._card_preview.hide_preview()
	await _wait_seconds(0.32)
	await _save_shot("v3_01_boss_intro.png")
	await _wait_seconds(1.0)

	# Shot 2: Weak-Point Critical Hit (kinetic/gold X-slash, golden crit speed-lines, punch zoom, -1850 弱点!, full settled hand!)
	bs.start_new_battle("furnace", "z1_riot_pair", 2026, false)
	bs._card_preview.hide_preview()
	await _wait_seconds(1.05)
	var enemies: Array[Dictionary] = bs.engine.state.get_alive_enemies()
	if not enemies.is_empty():
		var e0: Dictionary = enemies[0]
		var e_pos: Vector2 = bs._stage.get_tile_center_global(int(e0.get("tile", 3)))
		var p_pos: Vector2 = bs._stage.get_tile_center_global(bs.engine.state.player_tile)
		bs.vfx.spawn_kinetic_pierce(p_pos, e_pos, true)
		bs.vfx.spawn_slash(e_pos, -0.35, 114.0, UiTheme.COL_THERMAL, true)
		bs.vfx.spawn_slash(e_pos, 0.72, 118.0, Color(1.95, 1.35, 0.35), true)
		bs.vfx.spawn_crit_lines(e_pos, 140.0, UiTheme.COL_GOLD)
		bs.vfx.spawn_number(e_pos, "-1850 弱点!", UiTheme.COL_GOLD, 1.50)
		if bs._stage._tokens.has("player"):
			bs._stage._tokens["player"].play_lunge(1.0, bs.vfx)
		var ek0: String = "e_%d" % int(e0.get("uid", -1))
		if bs._stage._tokens.has(ek0):
			bs._stage._tokens[ek0].play_hit_react(true, Color(1.95, 1.58, 0.58), 1.0)
		bs.juice.punch_zoom(0.032, 0.24)
		bs.juice.add_trauma(0.28)
		await _wait_frames(3)
		await _save_shot("v3_02_weak_crit_combo.png")
		await _wait_seconds(0.45)

	# Shot 3: Shield Break Moment (14 spinning cyan hex glass shards + shockwave + 破盾!)
	bs.start_new_battle("catapult", "z1_riot_pair", 2027, false)
	bs._card_preview.hide_preview()
	await _wait_seconds(1.05)
	var e_sb: Array[Dictionary] = bs.engine.state.get_alive_enemies()
	if not e_sb.is_empty():
		var et: Dictionary = e_sb[0]
		var sp: Vector2 = bs._stage.get_tile_center_global(int(et.get("tile", 3)))
		bs.vfx.spawn_shield_ripple(sp, true)
		bs.vfx.spawn_number(sp + Vector2(0, -44), "破盾!", Color("#93C5FD"), 1.38)
		var eks: String = "e_%d" % int(et.get("uid", -1))
		if bs._stage._tokens.has(eks):
			bs._stage._tokens[eks].play_shield_break()
		await _wait_frames(5)
		await _save_shot("v3_03_shield_break.png")
		await _wait_seconds(0.45)

	# Shot 4: Player Hurt & Enemy Counter-Attack (radial crimson vignette, telegraph glint, enemy lunge, 417 flinch!)
	bs.start_new_battle("furnace", "z1_riot_pair", 2028, false)
	bs._card_preview.hide_preview()
	await _wait_seconds(1.05)
	var e_ph: Array[Dictionary] = bs.engine.state.get_alive_enemies()
	var pp: Vector2 = bs._stage.get_tile_center_global(bs.engine.state.player_tile)
	if not e_ph.is_empty():
		var attacker: Dictionary = e_ph[0]
		var ep: Vector2 = bs._stage.get_tile_center_global(int(attacker.get("tile", 3)))
		var eka: String = "e_%d" % int(attacker.get("uid", -1))
		if bs._stage._tokens.has(eka):
			bs._stage._tokens[eka].play_windup_telegraph(-1.0, bs.vfx)
		bs.vfx.spawn_beam(ep, pp, UiTheme.COL_DANGER, 0.30)
	bs.vfx.spawn_player_hurt_vignette(true, false)
	bs.vfx.spawn_burst(pp, 26, UiTheme.COL_DANGER, 320.0, Vector2(-1.0, -0.3))
	bs.vfx.spawn_number(pp + Vector2(18.0, -14.0), "-900", UiTheme.COL_DANGER, 1.40)
	if bs._stage._tokens.has("player"):
		bs._stage._tokens["player"].play_hit_react(true, Color(1.75, 0.34, 0.24), -1.0)
	bs.juice.add_kick(Vector2(-12.0, 2.5))
	await _wait_frames(3)
	await _save_shot("v3_04_player_hurt.png")
	await _wait_seconds(0.45)

	# Shot 5: Smooth Molten Ember Death Dissolve (organic FBM erosion edge + ember/ash shatter!)
	bs.start_new_battle("furnace", "z1_riot_pair", 2029, false)
	bs._card_preview.hide_preview()
	await _wait_seconds(1.05)
	var e_dd: Array[Dictionary] = bs.engine.state.get_alive_enemies()
	if not e_dd.is_empty():
		var victim: Dictionary = e_dd[0]
		var ekv: String = "e_%d" % int(victim.get("uid", -1))
		var vp: Vector2 = bs._stage.get_tile_center_global(int(victim.get("tile", 3)))
		if bs._stage._tokens.has(ekv):
			bs._stage._tokens[ekv].set_dissolve_preview(0.48)
		bs.vfx.spawn_death_shatter(vp, UiTheme.COL_THERMAL, false)
		await _wait_frames(4)
		await _save_shot("v3_05_death_dissolve.png")
		await _wait_seconds(0.25)

	bs.queue_free()
	await _wait_frames(4)
