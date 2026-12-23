class_name AreaP3Bridge
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p3_bridge"
	bg_path = "map/p3_bridge/background.png"
	primary_light_pos = Vector2(560.0, 420.0)
	primary_light_color = Color(1.0, 0.80, 0.45, 0.24)
	primary_light_radius = 460.0
	particle_mode = "wind"

	register_spawn("start", Vector2(180.0, 885.0))
	register_spawn("after_bridge", Vector2(1175.0, 600.0))


func _build_area_collisions() -> void:
	# Top abyss above left platform
	add_wall_rect(Rect2(0.0, 0.0, 1450.0, 495.0))
	# STRICT BROKEN BRIDGE GAP WALL (x=835..1055) - cannot walk across gap; must cross via P3-03 script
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
	add_fg_beam(Rect2(540.0, 678.0, 290.0, 18.0), Color(0.11, 0.14, 0.19, 0.80))
	add_fg_beam(Rect2(1065.0, 678.0, 280.0, 18.0), Color(0.11, 0.14, 0.19, 0.80))


func _build_area_entities() -> void:
	# Bridgehead trigger on west broken edge (P3-03 -> scripted crossing + 418 naming + C06 + S01 tutorial)
	var bridge_mark: PrologueMapActor = PrologueMapActor.new()
	bridge_mark.setup_marker_only("P3-03", "main", "断桥桥头")
	add_actor("P3-03", Vector2(760.0, 595.0), bridge_mark)
	add_interactable("P3-03", Vector2(760.0, 595.0), 95.0, "proximity", "断桥桥头", { "hotspot_id": "P3-03", "type": "bridge_cross" }, bridge_mark)

	# NPC 418 on east side of broken bridge (using full 4x4 npc_418_sheet.png!)
	var npc_418: PrologueMapActor = PrologueMapActor.new()
	npc_418.setup_npc_sheet("P3-04", "npc_418_sheet.png", 4, 4, 96, 128, 118, "main", "418")
	add_actor("P3-04", Vector2(1340.0, 585.0), npc_418)
	add_interactable("P3-04", Vector2(1340.0, 595.0), 95.0, "interact", "与 418 交谈 / 打开线索板", { "hotspot_id": "P3-04", "type": "npc_418_clue" }, npc_418)

	# Optional high scope (C12)
	var scope: PrologueMapActor = PrologueMapActor.new()
	scope.setup_prop("P3-05", "clue_chip.png", "clue", 0.56, 0.72, "天幕观测镜")
	add_actor("P3-05", Vector2(1685.0, 560.0), scope)
	add_interactable("P3-05", Vector2(1685.0, 575.0), 90.0, "interact", "使用高处观测镜", { "hotspot_id": "P3-05", "type": "clue_object", "clue_id": "C12" }, scope)

	# Event anchor C1 on east balcony
	var c1_worker: PrologueMapActor = PrologueMapActor.new()
	c1_worker.setup_npc_sheet("P3-C1", "npc_worker.png", 2, 1, 96, 128, 118, "event", "平台偶遇")
	add_actor("P3-C1", Vector2(1610.0, 745.0), c1_worker)
	add_interactable("P3-C1", Vector2(1610.0, 745.0), 90.0, "proximity", "平台偶遇", { "hotspot_id": "P3-C1", "type": "event_anchor", "anchor_id": "C1" }, c1_worker)

	# Exit freight elevator (top-right cyan lit)
	var exit_lift: PrologueMapActor = PrologueMapActor.new()
	exit_lift.setup_marker_only("P3-06", "exit", "前往第八层·黑市仓")
	add_actor("P3-06", Vector2(1735.0, 260.0), exit_lift)
	add_interactable("P3-06", Vector2(1735.0, 270.0), 95.0, "interact", "乘货梯下行（前往黑市仓）", { "hotspot_id": "P3-06", "type": "exit", "target_area": "p4_market", "target_spawn": "start" }, exit_lift)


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

	var a_ex: PrologueMapActor = get_actor("P3-06")
	if a_ex != null:
		a_ex.set_marker_state(crossed, "exit")
	set_interactable_active("P3-06", crossed)


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_flag_true("p3_bridge_crossed"):
		return Vector2(760.0, 595.0)
	if not p_state.is_flag_true("clue_tutorial_done"):
		return Vector2(1340.0, 595.0)
	return Vector2(1735.0, 270.0)
