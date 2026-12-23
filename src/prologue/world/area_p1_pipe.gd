class_name AreaP1Pipe
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p1_pipe"
	bg_path = "map/p1_pipe/background.png"
	primary_light_pos = Vector2(180.0, 770.0)
	primary_light_color = Color(1.0, 0.80, 0.42, 0.22)
	primary_light_radius = 440.0
	particle_mode = "steam"

	register_spawn("start", Vector2(180.0, 855.0))


func _build_area_collisions() -> void:
	# Top abyss/pipes wall
	add_wall_rect(Rect2(0.0, 0.0, 1920.0, 425.0))
	# Upper-left chasm (above lower walkway & left of central stairs)
	add_wall_rect(Rect2(0.0, 425.0, 800.0, 310.0))
	add_wall_rect(Rect2(345.0, 735.0, 605.0, 75.0))
	# Left chasm below bottom-left platform
	add_wall_rect(Rect2(0.0, 945.0, 985.0, 135.0))
	# Abyss right of lower-right alcove and below right upper platform
	add_wall_rect(Rect2(1245.0, 620.0, 675.0, 460.0))
	# Small block between stairs and lower-right alcove
	add_wall_rect(Rect2(1130.0, 550.0, 115.0, 300.0))
	# Far right wall past door
	add_wall_rect(Rect2(1830.0, 425.0, 90.0, 220.0))
	# Right upper ceiling above jog
	add_wall_rect(Rect2(1225.0, 425.0, 695.0, 40.0))


func _build_foreground_occluders() -> void:
	add_fg_beam(Rect2(315.0, 915.0, 650.0, 22.0), Color(0.11, 0.14, 0.18, 0.82))
	add_fg_beam(Rect2(1340.0, 602.0, 460.0, 20.0), Color(0.11, 0.14, 0.18, 0.80))


func _build_area_entities() -> void:
	# Decorative work lamp near start
	var lamp: PrologueMapActor = PrologueMapActor.new()
	lamp.setup_prop("work_lamp", "work_lamp.png", "none", 0.56, 0.90)
	add_actor("work_lamp", Vector2(115.0, 795.0), lamp)

	# Leak 1
	var leak1: PrologueMapActor = PrologueMapActor.new()
	leak1.setup_prop("P1-02", "pipe_leak.png", "main", 0.62, 0.78, "漏点 1")
	leak1.enable_steam(true)
	add_actor("P1-02", Vector2(465.0, 845.0), leak1)
	add_interactable("P1-02", Vector2(465.0, 865.0), 85.0, "interact", "修补漏点 1", { "hotspot_id": "P1-02", "type": "leak", "leak_index": 1 }, leak1)

	# Leak 2
	var leak2: PrologueMapActor = PrologueMapActor.new()
	leak2.setup_prop("P1-03", "pipe_leak.png", "main", 0.62, 0.78, "漏点 2")
	leak2.enable_steam(true)
	add_actor("P1-03", Vector2(785.0, 845.0), leak2)
	add_interactable("P1-03", Vector2(785.0, 865.0), 85.0, "interact", "修补漏点 2", { "hotspot_id": "P1-03", "type": "leak", "leak_index": 2 }, leak2)

	# Leak 3 (on upper platform)
	var leak3: PrologueMapActor = PrologueMapActor.new()
	leak3.setup_prop("P1-04", "pipe_leak.png", "main", 0.62, 0.78, "漏点 3")
	leak3.enable_steam(true)
	add_actor("P1-04", Vector2(1070.0, 480.0), leak3)
	add_interactable("P1-04", Vector2(1070.0, 505.0), 90.0, "interact", "修补漏点 3", { "hotspot_id": "P1-04", "type": "leak", "leak_index": 3 }, leak3)

	# Optional tool cache (lower-right alcove)
	var cache: PrologueMapActor = PrologueMapActor.new()
	cache.setup_prop("P1-07", "supply_crate.png", "clue", 0.56, 0.85, "遗落工具柜")
	add_actor("P1-07", Vector2(1155.0, 965.0), cache)
	add_interactable("P1-07", Vector2(1155.0, 965.0), 90.0, "interact", "检查遗落工具柜", { "hotspot_id": "P1-07", "type": "optional_cache" }, cache)

	# 312 Box (right upper platform)
	var box: PrologueMapActor = PrologueMapActor.new()
	box.setup_prop("P1-05", "box_312.png", "main", 0.68, 0.88, "312 号分线箱")
	add_actor("P1-05", Vector2(1490.0, 545.0), box)
	add_interactable("P1-05", Vector2(1490.0, 560.0), 95.0, "interact", "撬开 312 号分线箱", { "hotspot_id": "P1-05", "type": "story_box" }, box)

	# Exit door to P2
	var exit_door: PrologueMapActor = PrologueMapActor.new()
	exit_door.setup_prop("P1-06", "elevator_door.png", "exit", 0.66, 0.90, "前往第九层·聚居区")
	add_actor("P1-06", Vector2(1765.0, 545.0), exit_door)
	add_interactable("P1-06", Vector2(1745.0, 555.0), 95.0, "interact", "推开检修门（前往聚居区）", { "hotspot_id": "P1-06", "type": "exit", "target_area": "p2_homes", "target_spawn": "start" }, exit_door)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var l1: bool = p_state.is_flag_true("p1_leak_1")
	var l2: bool = p_state.is_flag_true("p1_leak_2")
	var l3: bool = p_state.is_flag_true("p1_leak_3")
	var leaks_count: int = int(l1) + int(l2) + int(l3)
	var box_done: bool = p_state.is_flag_true("p1_box_opened")
	var cache_done: bool = p_state.is_reward_claimed("P1_TOOL_CACHE")

	var a1: PrologueMapActor = get_actor("P1-02")
	if a1 != null:
		a1.enable_steam(not l1)
		a1.set_marker_state(not l1, "main")
	set_interactable_active("P1-02", not l1)

	var a2: PrologueMapActor = get_actor("P1-03")
	if a2 != null:
		a2.enable_steam(not l2)
		a2.set_marker_state(not l2, "main")
	set_interactable_active("P1-03", not l2)

	var a3: PrologueMapActor = get_actor("P1-04")
	if a3 != null:
		a3.enable_steam(not l3)
		a3.set_marker_state(not l3 and leaks_count >= 2, "main")
	set_interactable_active("P1-04", not l3)

	var ac: PrologueMapActor = get_actor("P1-07")
	if ac != null:
		ac.set_marker_state(not cache_done, "clue")
	set_interactable_active("P1-07", not cache_done)

	var ab: PrologueMapActor = get_actor("P1-05")
	if ab != null:
		ab.set_marker_state(not box_done and leaks_count >= 3, "main")
	set_interactable_active("P1-05", not box_done)

	var ae: PrologueMapActor = get_actor("P1-06")
	if ae != null:
		ae.set_marker_state(box_done, "exit")
	set_interactable_active("P1-06", true)
	set_interactable_prompt("P1-06", "推开检修门（前往聚居区）" if box_done else "检修门（先修完漏点并检查分线箱）")

	blackout_factor = 0.85 if box_done else 0.0


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null:
		return Vector2(465.0, 865.0)
	if not p_state.is_flag_true("p1_leak_1"):
		return Vector2(465.0, 865.0)
	if not p_state.is_flag_true("p1_leak_2"):
		return Vector2(785.0, 865.0)
	if not p_state.is_flag_true("p1_leak_3"):
		return Vector2(1070.0, 505.0)
	if not p_state.is_flag_true("p1_box_opened"):
		return Vector2(1490.0, 560.0)
	return Vector2(1745.0, 555.0)
