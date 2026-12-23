class_name AreaP5Dock
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p5_dock"
	bg_path = "map/p5_dock/background.png"
	primary_light_pos = Vector2(1310.0, 560.0)
	primary_light_color = Color(0.84, 0.92, 1.0, 0.22)
	primary_light_radius = 480.0
	particle_mode = "sparks"

	register_spawn("from_p4", Vector2(305.0, 835.0))
	register_spawn("start", Vector2(305.0, 835.0))
	register_spawn("from_p6", Vector2(1705.0, 475.0))
	register_spawn("retry_b03", Vector2(1140.0, 855.0))
	register_spawn("retry_o02", Vector2(275.0, 560.0))


func _build_area_collisions() -> void:
	# Top cavern & old ships abyss (leaving cave alcove x=120..445, y=315..475 and east lift x=1625..1795, y=300..885 open)
	add_wall_rect(Rect2(0.0, 0.0, 1920.0, 305.0))
	add_wall_rect(Rect2(0.0, 305.0, 115.0, 775.0))
	# Between cave bridge and mid-left platform
	add_wall_rect(Rect2(445.0, 305.0, 225.0, 445.0))
	add_wall_rect(Rect2(340.0, 475.0, 105.0, 240.0))
	add_wall_rect(Rect2(115.0, 475.0, 105.0, 240.0))
	# Abyss above mid-left platform & K-7 upper rails
	add_wall_rect(Rect2(670.0, 305.0, 955.0, 235.0))
	# K-7 Shuttle inner hull pad (player walks around south & west deck smoothly!)
	add_wall_rect(Rect2(1015.0, 540.0, 585.0, 235.0))
	# Bottom chasm below walkways
	add_wall_rect(Rect2(115.0, 950.0, 1805.0, 130.0))
	add_wall_rect(Rect2(450.0, 880.0, 480.0, 70.0))
	# Right outer wall
	add_wall_rect(Rect2(1805.0, 305.0, 115.0, 775.0))


func _build_foreground_occluders() -> void:
	pass


func _build_area_entities() -> void:
	# Hero Vehicle: K-7 Shuttle parked cleanly inside the reserved berth!
	var k7: PrologueMapActor = PrologueMapActor.new()
	k7.setup_prop("k7_shuttle", "k7_shuttle.png", "none", 0.96, 0.72)
	add_actor("k7_shuttle", Vector2(1310.0, 650.0), k7)

	# Return service elevator to P4 (bidirectional with P4-09)
	var ret_lift: PrologueMapActor = PrologueMapActor.new()
	ret_lift.setup_marker_only("P5-01", "exit", "服务电梯 ← 8F 黑市仓")
	add_actor("P5-01", Vector2(165.0, 835.0), ret_lift)
	add_portal(
		"P5-01",
		Vector2(165.0, 835.0),
		"p4_market",
		"from_p5",
		"服务电梯 ← 8F 黑市仓",
		"left",
		"需先为黑市后仓服务电梯供电",
		52.0,
		96.0,
		ret_lift
	)

	# NPCs: Old Chen & Toma (firmly planted on inner steel deck plates, well clear of railings!)
	var chen: PrologueMapActor = PrologueMapActor.new()
	chen.setup_npc_sheet("P5-02", "npc_chen.png", 2, 1, 96, 128, 118, "npc", "老陈")
	add_actor("P5-02", Vector2(585.0, 818.0), chen)
	add_interactable("P5-02", Vector2(585.0, 818.0), 85.0, "interact", "与老陈交谈", { "hotspot_id": "P5-02", "type": "npc" }, chen)

	var toma: PrologueMapActor = PrologueMapActor.new()
	toma.setup_npc_sheet("P5-03", "npc_toma.png", 2, 1, 96, 128, 118, "npc", "托马")
	add_actor("P5-03", Vector2(825.0, 735.0), toma)
	add_interactable("P5-03", Vector2(825.0, 735.0), 85.0, "interact", "与托马交谈", { "hotspot_id": "P5-03", "type": "npc" }, toma)

	# Event Anchor E1 (Empty Ship / Dockhand goggled worker - moved solidly inside steel deck clear of top rail!)
	var e1_actor: PrologueMapActor = PrologueMapActor.new()
	e1_actor.setup_npc_sheet("P5-04", "npc_worker.png", 2, 1, 96, 128, 118, "event", "空船偶遇")
	add_actor("P5-04", Vector2(790.0, 636.0), e1_actor)
	add_interactable("P5-04", Vector2(790.0, 636.0), 90.0, "proximity", "空船偶遇", { "hotspot_id": "P5-04", "type": "event_anchor", "anchor_id": "E1" }, e1_actor)

	# Old Terminal Password Puzzle (417 -> C08/C10)
	var term: PrologueMapActor = PrologueMapActor.new()
	term.setup_prop("P5-05", "old_terminal.png", "main", 0.68, 0.88, "旧船坞终端")
	add_actor("P5-05", Vector2(935.0, 785.0), term)
	add_interactable("P5-05", Vector2(935.0, 805.0), 95.0, "interact", "接入旧船坞终端", { "hotspot_id": "P5-05", "type": "puzzle_terminal" }, term)

	# Optional Upgrade Workbench (entropy_expander)
	var bench: PrologueMapActor = PrologueMapActor.new()
	bench.setup_prop("P5-10", "supply_crate.png", "clue", 0.60, 0.86, "模块改造台")
	add_actor("P5-10", Vector2(1110.0, 875.0), bench)
	add_interactable("P5-10", Vector2(1110.0, 865.0), 85.0, "interact", "船坞工作台（安装余熵扩容模块）", { "hotspot_id": "P5-10", "type": "upgrade_bench" }, bench)

	# K-7 Guard Battle B03 (south boarding ramp of K-7)
	var b03_mark: PrologueMapActor = PrologueMapActor.new()
	b03_mark.setup_marker_only("P5-07", "main", "K-7 船位 / 守卫机")
	add_actor("P5-07", Vector2(1345.0, 845.0), b03_mark)
	add_interactable("P5-07", Vector2(1345.0, 845.0), 105.0, "proximity", "船坞守卫机", { "hotspot_id": "P5-07", "type": "story_battle", "battle_id": "B03" }, b03_mark)

	# Optional Visible Enemy O02 in northwest cave alcove
	var o02: PrologueMapActor = PrologueMapActor.new()
	o02.setup_enemy_sprite("P5-09", "enemy_o2_patrol.png", 92.0, "废弃巡逻机（可选）")
	add_actor("P5-09", Vector2(280.0, 390.0), o02)
	add_interactable("P5-09", Vector2(280.0, 390.0), 92.0, "proximity", "废弃巡逻机", { "hotspot_id": "P5-09", "type": "optional_battle", "battle_id": "O02" }, o02)

	# Launch Lift to P6 (top-right heavy blast doors, bidirectional with P6-01 until B04 completes!)
	var exit_p6: PrologueMapActor = PrologueMapActor.new()
	exit_p6.setup_prop("P5-08", "elevator_door.png", "exit", 0.72, 0.90, "升降机 → 5F 发射台")
	add_actor("P5-08", Vector2(1705.0, 335.0), exit_p6)
	add_portal(
		"P5-08",
		Vector2(1705.0, 340.0),
		"p6_launch",
		"from_p5",
		"升降机 → 5F 发射台",
		"up",
		"需解锁旧终端(417)并击败船坞守卫机",
		52.0,
		100.0,
		exit_p6
	)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var unlocked: bool = p_state.is_flag_true("p5_terminal_unlocked")
	var b03_won: bool = p_state.is_battle_won("B03")
	var upg_done: bool = p_state.is_reward_claimed("P5_UPGRADE")
	var o02_won: bool = p_state.is_battle_won("O02")
	var e1_done: bool = p_state.is_event_resolved("E1")

	var a_t: PrologueMapActor = get_actor("P5-05")
	if a_t != null:
		a_t.set_marker_state(not unlocked, "main")

	var a_b: PrologueMapActor = get_actor("P5-10")
	if a_b != null:
		a_b.set_marker_state(unlocked and not upg_done, "clue")
	set_interactable_active("P5-10", unlocked and not upg_done)

	var a_b03: PrologueMapActor = get_actor("P5-07")
	if a_b03 != null:
		a_b03.set_marker_state(unlocked and not b03_won, "main")
	set_interactable_active("P5-07", unlocked and not b03_won)

	var a_o02: PrologueMapActor = get_actor("P5-09")
	if a_o02 != null:
		a_o02.visible = not o02_won
		a_o02.set_marker_state(not o02_won, "enemy")
	set_interactable_active("P5-09", not o02_won)

	var a_e1: PrologueMapActor = get_actor("P5-04")
	if a_e1 != null:
		a_e1.set_marker_state(not e1_done, "event")
	set_interactable_active("P5-04", not e1_done)

	set_portal_state("P5-01", p_state.can_transition("p5_dock", "p4_market"))
	set_portal_state("P5-08", p_state.can_transition("p5_dock", "p6_launch"))


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_flag_true("p5_terminal_unlocked"):
		return Vector2(935.0, 805.0)
	if not p_state.is_battle_won("B03"):
		return Vector2(1345.0, 845.0)
	return Vector2(1705.0, 340.0)
