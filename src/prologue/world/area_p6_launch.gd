class_name AreaP6Launch
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p6_launch"
	bg_path = "map/p6_launch/background.png"
	primary_light_pos = Vector2(1410.0, 360.0)
	primary_light_color = Color(0.86, 0.95, 1.0, 0.24)
	primary_light_radius = 520.0
	particle_mode = "mist"

	register_spawn("start", Vector2(350.0, 885.0))
	register_spawn("from_p5", Vector2(350.0, 885.0))
	register_spawn("retry_b04", Vector2(930.0, 685.0))


func _build_area_collisions() -> void:
	# Left & top wall above arrival pad and catwalk
	add_wall_rect(Rect2(0.0, 0.0, 175.0, 1080.0))
	add_wall_polygon(PackedVector2Array([
		Vector2(175.0, 0.0),
		Vector2(1920.0, 0.0),
		Vector2(1920.0, 345.0),
		Vector2(1060.0, 345.0),
		Vector2(985.0, 560.0),
		Vector2(445.0, 770.0),
		Vector2(175.0, 770.0),
	]))
	# Bottom chasm under catwalk & south of launch pad
	add_wall_polygon(PackedVector2Array([
		Vector2(175.0, 985.0),
		Vector2(455.0, 985.0),
		Vector2(455.0, 925.0),
		Vector2(1045.0, 710.0),
		Vector2(1170.0, 785.0),
		Vector2(1755.0, 785.0),
		Vector2(1755.0, 345.0),
		Vector2(1920.0, 345.0),
		Vector2(1920.0, 1080.0),
		Vector2(175.0, 1080.0),
	]))


func _build_foreground_occluders() -> void:
	pass


func _build_area_entities() -> void:
	# Return elevator on arrival pad -> back to P5 Dock (open until B04 boss is won & takeoff begins!)
	var ret_p5: PrologueMapActor = PrologueMapActor.new()
	ret_p5.setup_marker_only("P6-01", "exit", "升降机 ← 7F 旧船坞")
	add_actor("P6-01", Vector2(215.0, 885.0), ret_p5)
	add_portal(
		"P6-01",
		Vector2(215.0, 885.0),
		"p5_dock",
		"from_p6",
		"升降机 ← 7F 旧船坞",
		"left",
		"K-7 引擎已点火，无法再退回船坞",
		52.0,
		96.0,
		ret_p5
	)

	# Hero Vehicle: K-7 Shuttle standing ready on the octagonal launch pad!
	var k7: PrologueMapActor = PrologueMapActor.new()
	k7.setup_prop("k7_shuttle", "k7_shuttle.png", "none", 1.0, 0.74)
	add_actor("k7_shuttle", Vector2(1475.0, 505.0), k7)

	# 418 & Crew pre-boss supply checkpoint on catwalk (P6-02)
	var a418: PrologueMapActor = PrologueMapActor.new()
	a418.setup_npc_sheet("P6-02", "npc_418_sheet.png", 4, 4, 96, 128, 118, "main", "418（战前补给）")
	add_actor("P6-02", Vector2(735.0, 745.0), a418)
	add_interactable("P6-02", Vector2(735.0, 765.0), 105.0, "proximity", "418 战前补给", { "hotspot_id": "P6-02", "type": "pre_supply" }, a418)

	# Fann Boss Showdown at octagonal pad entry (P6-03 -> B04 survive 8 turns)
	var fann: PrologueMapActor = PrologueMapActor.new()
	fann.setup_npc_sheet("P6-03", "npc_fann.png", 2, 1, 96, 128, 118, "main", "凡恩（最终阻截）")
	add_actor("P6-03", Vector2(1135.0, 610.0), fann)
	add_interactable("P6-03", Vector2(1120.0, 625.0), 115.0, "proximity", "凡恩阻截", { "hotspot_id": "P6-03", "type": "story_battle", "battle_id": "B04" }, fann)

	# K-7 Boarding Hatch (P6-05 -> Takeoff & Ending)
	var hatch: PrologueMapActor = PrologueMapActor.new()
	hatch.setup_marker_only("P6-05", "exit", "登上 K-7 起飞")
	add_actor("P6-05", Vector2(1385.0, 625.0), hatch)
	add_interactable("P6-05", Vector2(1385.0, 625.0), 105.0, "interact", "登上 K-7 维护艇（起飞离开夜城）", { "hotspot_id": "P6-05", "type": "ending_board" }, hatch)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var got_pre: bool = p_state.is_flag_true("p6_pre_supply_claimed")
	var boss_won: bool = p_state.is_battle_won("B04")

	set_portal_state("P6-01", p_state.can_transition("p6_launch", "p5_dock"))

	var a_418: PrologueMapActor = get_actor("P6-02")
	if a_418 != null:
		a_418.set_marker_state(not got_pre, "main")
	set_interactable_active("P6-02", not got_pre)

	var a_fann: PrologueMapActor = get_actor("P6-03")
	if a_fann != null:
		a_fann.visible = not boss_won
		a_fann.set_marker_state(not boss_won, "main")
	set_interactable_active("P6-03", not boss_won)

	var a_hatch: PrologueMapActor = get_actor("P6-05")
	if a_hatch != null:
		a_hatch.set_marker_state(boss_won, "exit")
	set_interactable_active("P6-05", boss_won)


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_flag_true("p6_pre_supply_claimed"):
		return Vector2(735.0, 765.0)
	if not p_state.is_battle_won("B04"):
		return Vector2(1120.0, 625.0)
	return Vector2(1385.0, 625.0)
