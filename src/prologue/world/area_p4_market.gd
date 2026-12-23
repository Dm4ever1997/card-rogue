class_name AreaP4Market
extends PrologueAreaBase


func _configure_area_meta() -> void:
	area_id = "p4_market"
	bg_path = "map/p4_market/background.png"
	primary_light_pos = Vector2(920.0, 660.0)
	primary_light_color = Color(1.0, 0.78, 0.40, 0.22)
	primary_light_radius = 520.0
	particle_mode = "warm_dust"

	register_spawn("start", Vector2(265.0, 760.0))
	register_spawn("from_p3", Vector2(265.0, 760.0))
	register_spawn("from_p5", Vector2(1600.0, 285.0))
	register_spawn("retry_b02", Vector2(1340.0, 775.0))
	register_spawn("retry_o01", Vector2(290.0, 420.0))


func _build_area_collisions() -> void:
	# Outer left wall
	add_wall_rect(Rect2(0.0, 0.0, 175.0, 1080.0))
	# Top wall above O01 alcove and back room
	add_wall_rect(Rect2(175.0, 0.0, 1745.0, 200.0))
	# Big dark void between O01 alcove (x<=620) and back power room (x>=1330), including stalls upper area
	add_wall_rect(Rect2(625.0, 200.0, 700.0, 505.0))
	# Stall strip south edge blocker (x=375..1325, y=350..705)
	add_wall_rect(Rect2(375.0, 350.0, 250.0, 355.0))
	# East wall of east bay & back room
	add_wall_rect(Rect2(1830.0, 0.0, 90.0, 1080.0))
	# Wall between back power room and east loading bay (leaving ramp x=1485..1625 open!)
	add_wall_rect(Rect2(1325.0, 350.0, 160.0, 240.0))
	add_wall_rect(Rect2(1625.0, 350.0, 205.0, 240.0))
	# Bottom wall below market hall
	add_wall_rect(Rect2(175.0, 895.0, 1745.0, 185.0))


func _build_foreground_occluders() -> void:
	pass


func _build_area_entities() -> void:
	# Return freight elevator to P3 Bridge (bottom-left painted bulkhead door, bidirectional with P3-06!)
	var ret_p3: PrologueMapActor = PrologueMapActor.new()
	ret_p3.setup_marker_only("P4-01", "exit", "升降机 ← 9F 断桥")
	add_actor("P4-01", Vector2(240.0, 870.0), ret_p3)
	add_portal(
		"P4-01",
		Vector2(240.0, 870.0),
		"p3_bridge",
		"from_p4",
		"升降机 ← 9F 断桥",
		"down",
		"需由第九层断桥货梯下行至此",
		52.0,
		96.0,
		ret_p3
	)

	# NPCs along market stalls
	var ines: PrologueMapActor = PrologueMapActor.new()
	ines.setup_npc_sheet("P4-02", "npc_ines.png", 2, 1, 96, 128, 118, "npc", "伊内斯")
	add_actor("P4-02", Vector2(520.0, 735.0), ines)
	add_interactable("P4-02", Vector2(520.0, 750.0), 85.0, "interact", "与伊内斯交谈", { "hotspot_id": "P4-02", "type": "npc" }, ines)

	var seven: PrologueMapActor = PrologueMapActor.new()
	seven.setup_npc_sheet("P4-03", "npc_seven.png", 2, 1, 96, 128, 118, "main", "7 号")
	add_actor("P4-03", Vector2(745.0, 735.0), seven)
	add_interactable("P4-03", Vector2(745.0, 750.0), 90.0, "interact", "与 7 号交谈 / 数据回收", { "hotspot_id": "P4-03", "type": "npc_seven" }, seven)

	var miao: PrologueMapActor = PrologueMapActor.new()
	miao.setup_npc_sheet("P4-04", "npc_miao.png", 2, 1, 96, 128, 118, "npc", "苗岚")
	add_actor("P4-04", Vector2(960.0, 735.0), miao)
	add_interactable("P4-04", Vector2(960.0, 750.0), 85.0, "interact", "与苗岚交谈", { "hotspot_id": "P4-04", "type": "npc" }, miao)

	# Clue object: Migration Poster (C11) - scaled to 0.58x relative (~0.30) and nudged clear of wood table edge
	var poster: PrologueMapActor = PrologueMapActor.new()
	poster.setup_prop("P4-12", "clue_chip.png", "clue", 0.30, 0.72, "迁徙宣传单")
	add_actor("P4-12", Vector2(1046.0, 768.0), poster)
	add_interactable("P4-12", Vector2(1046.0, 772.0), 80.0, "interact", "查看迁徙宣传单", { "hotspot_id": "P4-12", "type": "clue_object", "clue_id": "C11" }, poster)

	# Black Market Merchant (Fixed Shard Shop) - nudged cleanly to x=1170 for ample margin from right edge arrow
	var merchant: PrologueMapActor = PrologueMapActor.new()
	merchant.setup_npc_sheet("P4-14", "npc_merchant.png", 2, 1, 96, 128, 118, "clue", "黑市固定兑换")
	add_actor("P4-14", Vector2(1170.0, 735.0), merchant)
	add_interactable("P4-14", Vector2(1170.0, 750.0), 90.0, "interact", "黑市商人（光铸点固定兑换）", { "hotspot_id": "P4-14", "type": "shop" }, merchant)

	# Supply Crate Shelf (P4-05)
	var supplies: PrologueMapActor = PrologueMapActor.new()
	supplies.setup_prop("P4-05", "supply_crate.png", "main", 0.65, 0.85, "补给货架")
	add_actor("P4-05", Vector2(885.0, 855.0), supplies)
	add_interactable("P4-05", Vector2(885.0, 845.0), 95.0, "interact", "清点补给货架（氧2/燃4/生1）", { "hotspot_id": "P4-05", "type": "supply_shelf" }, supplies)

	# Event Anchor D1
	var d1_mark: PrologueMapActor = PrologueMapActor.new()
	d1_mark.setup_marker_only("P4-11", "event", "旧货摊偶遇")
	add_actor("P4-11", Vector2(615.0, 845.0), d1_mark)
	add_interactable("P4-11", Vector2(615.0, 845.0), 85.0, "proximity", "旧货摊偶遇", { "hotspot_id": "P4-11", "type": "event_anchor", "anchor_id": "D1" }, d1_mark)

	# Story Battle B02 (East bay ambush)
	var b02_mark: PrologueMapActor = PrologueMapActor.new()
	b02_mark.setup_marker_only("P4-06", "main", "黑市正门堵截")
	add_actor("P4-06", Vector2(1465.0, 690.0), b02_mark)
	add_interactable("P4-06", Vector2(1465.0, 710.0), 105.0, "proximity", "黑市正门", { "hotspot_id": "P4-06", "type": "story_battle", "battle_id": "B02" }, b02_mark)

	# Optional Visible Enemy O01 in top-left alcove
	var o01: PrologueMapActor = PrologueMapActor.new()
	o01.setup_enemy_sprite("P4-10", "enemy_o1_cargo.png", 92.0, "失控搬运机（可选）")
	add_actor("P4-10", Vector2(435.0, 285.0), o01)
	add_interactable("P4-10", Vector2(435.0, 285.0), 92.0, "proximity", "失控搬运机", { "hotspot_id": "P4-10", "type": "optional_battle", "battle_id": "O01" }, o01)

	# Power Box Wiring Puzzle (P4-07) in back room
	var pbox: PrologueMapActor = PrologueMapActor.new()
	pbox.setup_prop("P4-07", "power_box.png", "clue", 0.68, 0.88, "后仓配电箱")
	add_actor("P4-07", Vector2(1485.0, 265.0), pbox)
	add_interactable("P4-07", Vector2(1485.0, 285.0), 95.0, "interact", "接入后仓配电箱", { "hotspot_id": "P4-07", "type": "puzzle_wiring" }, pbox)

	# Service Elevator (P4-09 <-> P5-01 bidirectional)
	var lift: PrologueMapActor = PrologueMapActor.new()
	lift.setup_prop("P4-09", "elevator_door.png", "exit", 0.68, 0.90, "服务电梯 → 7F 旧船坞")
	add_actor("P4-09", Vector2(1745.0, 255.0), lift)
	add_portal(
		"P4-09",
		Vector2(1745.0, 260.0),
		"p5_dock",
		"from_p4",
		"服务电梯 → 7F 旧船坞",
		"up",
		"需完成后仓配电箱接线通电",
		52.0,
		98.0,
		lift
	)


func refresh_visual_state(p_state: PrologueStateManager) -> void:
	if p_state == null:
		return
	var got_sup: bool = p_state.is_reward_claimed("P4_SUPPLIES")
	var b02_won: bool = p_state.is_battle_won("B02")
	var c07_got: bool = p_state.is_flag_true("p4_c07")
	var powered: bool = p_state.is_flag_true("p4_lift_powered")
	var o01_won: bool = p_state.is_battle_won("O01")
	var d1_done: bool = p_state.is_event_resolved("D1")
	var has_c11: bool = p_state.has_clue("C11")

	var a_sup: PrologueMapActor = get_actor("P4-05")
	if a_sup != null:
		a_sup.set_marker_state(not got_sup, "main")
	set_interactable_active("P4-05", not got_sup)

	var a_b02: PrologueMapActor = get_actor("P4-06")
	if a_b02 != null:
		a_b02.set_marker_state(got_sup and not b02_won, "main")
	set_interactable_active("P4-06", got_sup and not b02_won)

	var a_7: PrologueMapActor = get_actor("P4-03")
	if a_7 != null:
		a_7.set_marker_state(b02_won and not c07_got, "main" if (b02_won and not c07_got) else "npc")

	var a_pb: PrologueMapActor = get_actor("P4-07")
	if a_pb != null:
		a_pb.set_marker_state(c07_got and not powered, "main" if c07_got else "clue")

	set_portal_state("P4-01", p_state.can_transition("p4_market", "p3_bridge"))
	set_portal_state("P4-09", p_state.can_transition("p4_market", "p5_dock"))

	var a_o01: PrologueMapActor = get_actor("P4-10")
	if a_o01 != null:
		a_o01.visible = not o01_won
		a_o01.set_marker_state(not o01_won, "enemy")
	set_interactable_active("P4-10", not o01_won)

	var a_d1: PrologueMapActor = get_actor("P4-11")
	if a_d1 != null:
		a_d1.set_marker_state(not d1_done, "event")
	set_interactable_active("P4-11", not d1_done)

	var a_p: PrologueMapActor = get_actor("P4-12")
	if a_p != null:
		a_p.set_marker_state(not has_c11, "clue")


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	if p_state == null or not p_state.is_reward_claimed("P4_SUPPLIES"):
		return Vector2(885.0, 845.0)
	if not p_state.is_battle_won("B02"):
		return Vector2(1465.0, 690.0)
	if not p_state.is_flag_true("p4_c07"):
		return Vector2(745.0, 750.0)
	if not p_state.is_flag_true("p4_lift_powered"):
		return Vector2(1485.0, 285.0)
	return Vector2(1745.0, 260.0)
