class_name AreaP3Bridge
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p3_bridge"
	bg_path = "map/p3_bridge/background.png"
	primary_light_pos = Vector2(560.0, 420.0)
	primary_light_color = Color(1.0, 0.80, 0.45, 0.24)
	primary_light_radius = 460.0
	particle_mode = "wind"

	register_spawn("start", Vector2(215.0, 845.0))
	register_spawn("from_p2", Vector2(215.0, 845.0))
	register_spawn("after_bridge", Vector2(1175.0, 600.0))
	register_spawn("from_p4", Vector2(1650.0, 365.0))


func _build_area_collisions() -> void:
	# Top abyss above left platform
	add_wall_rect(Rect2(0.0, 0.0, 1450.0, 495.0))
	# STRICT BROKEN BRIDGE GAP WALL (x=835..1055) - cannot walk across air; cross via P3-03 script or post-cross rope jump!
	add_wall_rect(Rect2(835.0, 495.0, 220.0, 585.0))
	# Left chasm below left platform (east of entry ramp)
	add_wall_rect(Rect2(340.0, 700.0, 495.0, 380.0))
	# Left outer wall beside entry ramp
	add_wall_rect(Rect2(0.0, 700.0, 70.0, 380.0))
	# Right chasm below right bridge & platform (leaving lower balcony x=1500..1735, y=690..820 open)
	add_wall_rect(Rect2(1055.0, 700.0, 445.0, 380.0))
	add_wall_rect(Rect2(1500.0, 825.0, 420.0, 255.0))
	add_wall_rect(Rect2(1740.0, 700.0, 180.0, 125.0))
	# Upper-right walls framing diagonal ramp to elevator
	add_wall_polygon(PackedVector2Array([
		Vector2(1450.0, 0.0),
		Vector2(1690.0, 0.0),
		Vector2(1690.0, 215.0),
		Vector2(1450.0, 445.0),
	]))
	add_wall_polygon(PackedVector2Array([
		Vector2(1820.0, 0.0),
		Vector2(1920.0, 0.0),
		Vector2(1920.0, 495.0),
		Vector2(1635.0, 495.0),
		Vector2(1820.0, 305.0),
	]))
	add_wall_rect(Rect2(1690.0, 0.0, 130.0, 200.0))


func _build_foreground_occluders() -> void:
	pass


func _build_area_entities() -> void:
	# West ramp return portal to P2 (bidirectional with P2-05)
	var ret_p2: PrologueMapActor = PrologueMapActor.new()
	ret_p2.setup_marker_only("P3-01", "exit", "返回：聚居区 (9F)")
	add_actor("P3-01", Vector2(175.0, 965.0), ret_p2)
	add_portal(
		"P3-01",
		Vector2(175.0, 965.0),
		"p2_homes",
		"from_p3",
		"返回：聚居区 (9F)",
		"down",
		"需从聚居区东口打通通路",
		52.0,
		96.0,
		ret_p2
	)

	# Bridgehead trigger on west broken edge (P3-03 -> scripted crossing + 418 naming + C06 + S01 tutorial)
	var bridge_mark: PrologueMapActor = PrologueMapActor.new()
	bridge_mark.setup_marker_only("P3-03", "main", "断桥桥头")
	add_actor("P3-03", Vector2(760.0, 595.0), bridge_mark)
	add_interactable("P3-03", Vector2(760.0, 595.0), 95.0, "proximity", "断桥桥头", { "hotspot_id": "P3-03", "type": "bridge_cross" }, bridge_mark)

	# Bidirectional rope-jump crossings AFTER p3_bridge_crossed (refined warm-copper + cool-cyan coiled rope anchor!)
	var rope_w: PrologueMapActor = PrologueMapActor.new()
	rope_w.setup_rope_anchor("P3-07-W", "跃回东平台")
	add_actor("P3-07-W", Vector2(780.0, 595.0), rope_w)
	add_interactable("P3-07-W", Vector2(780.0, 595.0), 90.0, "interact", "借绳索跃回东侧平台", {
		"hotspot_id": "P3-07-W",
		"type": "bridge_hop",
		"dest_pos": Vector2(1145.0, 595.0),
		"facing": "right",
	}, rope_w)

	var rope_e: PrologueMapActor = PrologueMapActor.new()
	rope_e.setup_rope_anchor("P3-07-E", "跃回西平台")
	add_actor("P3-07-E", Vector2(1110.0, 595.0), rope_e)
	add_interactable("P3-07-E", Vector2(1110.0, 595.0), 90.0, "interact", "借绳索跃回西侧平台（往聚居区）", {
		"hotspot_id": "P3-07-E",
		"type": "bridge_hop",
		"dest_pos": Vector2(735.0, 595.0),
		"facing": "left",
	}, rope_e)

	# NPC 418 on east side of broken bridge (using full 4x4 npc_418_sheet.png!)
	var npc_418: PrologueMapActor = PrologueMapActor.new()
	npc_418.setup_npc_sheet("P3-04", "npc_418_sheet.png", 4, 4, 96, 128, 118, "main", "418")
	add_actor("P3-04", Vector2(1340.0, 585.0), npc_418)
	add_interactable("P3-04", Vector2(1340.0, 595.0), 95.0, "interact", "与 418 交谈 / 打开线索板", { "hotspot_id": "P3-04", "type": "npc_418_clue" }, npc_418)

	# Optional high scope (C12) - chip scaled to 0.58x relative to Wave 3 (~0.325)
	var scope: PrologueMapActor = PrologueMapActor.new()
	scope.setup_prop("P3-05", "clue_chip.png", "clue", 0.325, 0.72, "天幕观测镜")
	add_actor("P3-05", Vector2(1685.0, 560.0), scope)
	add_interactable("P3-05", Vector2(1685.0, 575.0), 90.0, "interact", "使用高处观测镜", { "hotspot_id": "P3-05", "type": "clue_object", "clue_id": "C12" }, scope)

	# Event anchor C1 on east balcony
	var c1_worker: PrologueMapActor = PrologueMapActor.new()
	c1_worker.setup_npc_sheet("P3-C1", "npc_worker.png", 2, 1, 96, 128, 118, "event", "平台偶遇")
	add_actor("P3-C1", Vector2(1610.0, 745.0), c1_worker)
	add_interactable("P3-C1", Vector2(1610.0, 745.0), 90.0, "proximity", "平台偶遇", { "hotspot_id": "P3-C1", "type": "event_anchor", "anchor_id": "C1" }, c1_worker)

	# Exit freight elevator (top-right cyan lit, bidirectional with P4-01)
	var exit_lift: PrologueMapActor = PrologueMapActor.new()
	exit_lift.setup_marker_only("P3-06", "exit", "升降机 → 8F 黑市仓")
	add_actor("P3-06", Vector2(1735.0, 245.0), exit_lift)
	add_portal(
		"P3-06",
		Vector2(1735.0, 245.0),
		"p4_market",
		"from_p3",
		"升降机 → 8F 黑市仓",
		"up",
		"需在断桥与 418 会合并渡过断口",
		52.0,
		98.0,
		exit_lift
	)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var crossed: bool = p_state.is_flag_true("p3_bridge_crossed")
	var tut_done: bool = p_state.is_flag_true("clue_tutorial_done")
	var has_c12: bool = p_state.has_clue("C12")
	var c1_done: bool = p_state.is_event_resolved("C1")

	var a_br: PrologueMapActor = get_actor("P3-03")
	if a_br != null:
		a_br.set_marker_state(not crossed, "main")
	set_interactable_active("P3-03", not crossed)

	var a_rw: PrologueMapActor = get_actor("P3-07-W")
	if a_rw != null:
		a_rw.set_marker_state(crossed, "exit")
	set_interactable_active("P3-07-W", crossed)

	var a_re: PrologueMapActor = get_actor("P3-07-E")
	if a_re != null:
		a_re.set_marker_state(crossed, "exit")
	set_interactable_active("P3-07-E", crossed)

	var a_418: PrologueMapActor = get_actor("P3-04")
	if a_418 != null:
		a_418.set_marker_state(crossed and not tut_done, "main" if not tut_done else "npc")
	set_interactable_active("P3-04", crossed)

	var a_sc: PrologueMapActor = get_actor("P3-05")
	if a_sc != null:
		a_sc.set_marker_state(crossed and not has_c12, "clue")
	set_interactable_active("P3-05", crossed)

	var a_c1: PrologueMapActor = get_actor("P3-C1")
	if a_c1 != null:
		a_c1.set_marker_state(crossed and not c1_done, "event")
	set_interactable_active("P3-C1", crossed and not c1_done)

	set_portal_state("P3-01", p_state.can_transition("p3_bridge", "p2_homes"))
	set_portal_state("P3-06", p_state.can_transition("p3_bridge", "p4_market"))


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_flag_true("p3_bridge_crossed"):
		return Vector2(760.0, 595.0)
	if not p_state.is_flag_true("clue_tutorial_done"):
		return Vector2(1340.0, 595.0)
	return Vector2(1735.0, 245.0)
