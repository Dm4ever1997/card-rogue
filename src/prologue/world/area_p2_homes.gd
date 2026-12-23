class_name AreaP2Homes
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p2_homes"
	bg_path = "map/p2_homes/background.png"
	primary_light_pos = Vector2(1420.0, 560.0)
	primary_light_color = Color(0.86, 0.94, 1.0, 0.24)
	primary_light_radius = 420.0
	particle_mode = "dust"

	register_spawn("start", Vector2(215.0, 875.0))
	register_spawn("from_p1", Vector2(215.0, 875.0))
	register_spawn("from_p3", Vector2(1665.0, 375.0))
	register_spawn("retry_b01", Vector2(1240.0, 740.0))


func _build_area_collisions() -> void:
	# Top-left shacks (west of side alley)
	add_wall_rect(Rect2(0.0, 0.0, 460.0, 765.0))
	# Top cap of side alley
	add_wall_rect(Rect2(460.0, 0.0, 200.0, 405.0))
	# Central shack cluster (east of side alley, north of main street)
	add_wall_polygon(PackedVector2Array([
		Vector2(635.0, 0.0),
		Vector2(1540.0, 0.0),
		Vector2(1540.0, 425.0),
		Vector2(1385.0, 590.0),
		Vector2(1170.0, 760.0),
		Vector2(635.0, 760.0),
	]))
	# Bottom shack row
	add_wall_polygon(PackedVector2Array([
		Vector2(0.0, 955.0),
		Vector2(1320.0, 955.0),
		Vector2(1610.0, 735.0),
		Vector2(1800.0, 520.0),
		Vector2(1800.0, 0.0),
		Vector2(1920.0, 0.0),
		Vector2(1920.0, 1080.0),
		Vector2(0.0, 1080.0),
	]))
	# Top gate cap past east exit
	add_wall_rect(Rect2(1540.0, 0.0, 260.0, 195.0))


func _build_foreground_occluders() -> void:
	pass


func _build_area_entities() -> void:
	# West return portal to P1 Pipe (bidirectional!)
	var ret_p1: PrologueMapActor = PrologueMapActor.new()
	ret_p1.setup_marker_only("P2-01", "exit", "返回：管廊 (9F)")
	add_actor("P2-01", Vector2(80.0, 875.0), ret_p1)
	add_portal(
		"P2-01",
		Vector2(80.0, 875.0),
		"p1_pipe",
		"from_p2",
		"返回：管廊 (9F)",
		"left",
		"需开启管廊检修门",
		52.0,
		96.0,
		ret_p1
	)

	# NPC: Gatekeeper Old Li
	var old_li: PrologueMapActor = PrologueMapActor.new()
	old_li.setup_npc_sheet("P2-02", "npc_old_li.png", 2, 1, 96, 128, 118, "npc", "门房老李")
	add_actor("P2-02", Vector2(760.0, 815.0), old_li)
	add_interactable("P2-02", Vector2(760.0, 825.0), 90.0, "interact", "与门房老李交谈", { "hotspot_id": "P2-02", "type": "npc" }, old_li)

	# Clue object: Quota Board (C05)
	var quota: PrologueMapActor = PrologueMapActor.new()
	quota.setup_prop("P2-06", "clue_chip.png", "clue", 0.56, 0.72, "配额公示屏")
	add_actor("P2-06", Vector2(1075.0, 785.0), quota)
	add_interactable("P2-06", Vector2(1075.0, 800.0), 85.0, "interact", "查看配额公示屏", { "hotspot_id": "P2-06", "type": "clue_object", "clue_id": "C05" }, quota)

	# Side alley Event Anchor B1 (Child / Broken Radio)
	var b1_npc: PrologueMapActor = PrologueMapActor.new()
	b1_npc.setup_npc_sheet("P2-03", "npc_child.png", 2, 1, 96, 128, 118, "event", "侧巷偶遇")
	add_actor("P2-03", Vector2(545.0, 520.0), b1_npc)
	add_interactable("P2-03", Vector2(545.0, 550.0), 95.0, "proximity", "侧巷偶遇", { "hotspot_id": "P2-03", "type": "event_anchor", "anchor_id": "B1" }, b1_npc)

	# Scanner gate + Fann checkpoint (P2-04 -> B01)
	var gate: PrologueMapActor = PrologueMapActor.new()
	gate.setup_prop("P2-gate", "scanner_gate.png", "none", 0.78, 0.90)
	add_actor("P2-gate", Vector2(1475.0, 585.0), gate)

	var fann: PrologueMapActor = PrologueMapActor.new()
	fann.setup_npc_sheet("P2-04", "npc_fann.png", 2, 1, 96, 128, 118, "main", "凡恩封锁点")
	add_actor("P2-04", Vector2(1415.0, 625.0), fann)
	add_interactable("P2-04", Vector2(1385.0, 650.0), 110.0, "proximity", "凡恩封锁点", { "hotspot_id": "P2-04", "type": "story_battle", "battle_id": "B01" }, fann)

	# East archway exit to P3 (bidirectional with P3-01)
	var exit_marker: PrologueMapActor = PrologueMapActor.new()
	exit_marker.setup_marker_only("P2-05", "exit", "前往：断桥 (9F)")
	add_actor("P2-05", Vector2(1665.0, 245.0), exit_marker)
	add_portal(
		"P2-05",
		Vector2(1665.0, 245.0),
		"p3_bridge",
		"from_p2",
		"前往：断桥 (9F)",
		"up",
		"需突破东口凡恩核对组",
		52.0,
		98.0,
		exit_marker
	)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var b1_done: bool = p_state.is_event_resolved("B1")
	var b01_won: bool = p_state.is_battle_won("B01")
	var has_c05: bool = p_state.has_clue("C05")

	var a_b1: PrologueMapActor = get_actor("P2-03")
	if a_b1 != null:
		a_b1.set_marker_state(not b1_done, "event")
	set_interactable_active("P2-03", not b1_done)

	var a_q: PrologueMapActor = get_actor("P2-06")
	if a_q != null:
		a_q.set_marker_state(not has_c05, "clue")

	var a_fann: PrologueMapActor = get_actor("P2-04")
	if a_fann != null:
		a_fann.visible = not b01_won
		a_fann.set_marker_state(not b01_won, "main")
	set_interactable_active("P2-04", not b01_won)

	set_portal_state("P2-01", p_state.can_transition("p2_homes", "p1_pipe"))
	set_portal_state("P2-05", p_state.can_transition("p2_homes", "p3_bridge"))


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_battle_won("B01"):
		return Vector2(1385.0, 650.0)
	return Vector2(1665.0, 245.0)
