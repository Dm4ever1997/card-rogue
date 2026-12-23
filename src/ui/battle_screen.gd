class_name BattleScreen
extends Control

signal battle_completed(result: String, final_state: BattleState)
signal external_battle_finished(outcome: String, final_state: BattleState)
signal return_to_menu_requested

const CORE_IDS: Array[String] = ["furnace", "catapult", "singularity", "phase_prism"]
const DIFFICULTY_STANDARD: String = "standard"
const DIFFICULTY_HIGH_PRESSURE: String = "high_pressure"

# Explicit Global UI Z-Index hierarchy (BattleScreen root = 0)
# Strict monotonic order: Modals (80..100) > Hover Detail (55) > Card Preview (45) > Hand (30..40) > VFX (24) > Top HUD (20) > Stage (0)
const Z_STAGE: int = 0
const Z_TOP_HUD: int = 20
const Z_HEADLINE: int = 22
const Z_VFX: int = 24
const Z_BOTTOM_HUD: int = 30
const Z_CARD_PREVIEW: int = 45
const Z_TOOLTIP: int = 55
const Z_PILE_VIEWER: int = 80
const Z_LOG_OVERLAY: int = 85
const Z_SETTINGS_OVERLAY: int = 90
const Z_SETUP_OVERLAY: int = 95
const Z_RESULT_OVERLAY: int = 100
const ENCOUNTER_IDS: Array[String] = [
	"z1_riot_pair",
	"z1_alley_ambush",
	"z1_steam_elite",
	"z1_boss_sweeper",
	"z2_mortar_squad",
	"z2_rail_elite",
	"z2_boss_smelter",
	"z2_boss_phase_hunter",
	"z3_dual_elite",
	"z3_boss_arbiter",
]

var gd: GameData = null
var engine: BattleEngine = null
var juice: ArenaJuice = null
var sfx: SfxSynth = null
var vfx: VfxLayer = null

var ui_mode: String = "setup" # setup | normal | targeting | discard | enemy_turn | result
var run_mode: bool = false
var external_result: bool = false
var _external_mode: bool = false
var _playback_generation: int = 0
var _skip_enemy_wait: bool = false
var force_enemy_turn_playback_for_test: bool = false
var _bottom_dock: MarginContainer = null
var _meta_shards: int = 0
var _meta_ascension: int = 0
var _meta_node_label: String = ""
var _full_deck_entries: Array = []

var selected_card_id: int = -1
var pending_discards: Array[int] = []
var _dragging_card_id: int = -1
var _hover_stage_tile: int = -1
var _drag_cursor_global: Vector2 = Vector2.ZERO

var setup_core_id: String = "furnace"
var setup_encounter_id: String = "z1_riot_pair"
var setup_use_built_deck: bool = false
var setup_difficulty: String = DIFFICULTY_STANDARD
var setup_seed: int = 20261222
var _last_headline: String = ""
var _toast_timer: float = 0.0

# Layout nodes
var _world_env: WorldEnvironment = null
var _battle_root: Control = null
var _arena_panel: PanelContainer = null
var _stage: BattleStage = null
var _hand: FannedHand = null

# Minimal Iconic Slay-the-Spire Top Bar (single authoritative HP bar lives in left player card)
var _top_bar: PanelContainer = null
var _core_name_lbl: Label = null
var _hp_bar: ProgressBar = null
var _hp_lbl: Label = null
var _shield_chip: Control = null
var _shield_num_lbl: Label = null
var _top_ep_lbl: Label = null
var _mod_strip: HBoxContainer = null
var _meta_lbl: Label = null
var _last_player_hp: int = -1

# Top unit info bar (y 48..156): the single always-on HP / intent source for every unit
var _ui_player_panel: PanelContainer = null
var _ui_player_avatar: TextureRect = null
var _ui_player_elem_icon: TextureRect = null
var _ui_player_name: Label = null
var _ui_player_hp_bar: ProgressBar = null
var _ui_player_hp_lbl: Label = null
var _ui_player_stats_lbl: Label = null
var _ui_player_status_icons: HBoxContainer = null
var _ui_player_status_flow: HFlowContainer = null
var _ui_player_status_lbl: Label = null
var _ui_enemy_panel: PanelContainer = null
var _ui_enemy_rows: VBoxContainer = null
var _ui_enemy_row_refs: Array[Dictionary] = []

var _weather_slots: Array[WeatherAstrolabeSlot] = []
var _weather_meta_lbl: Label = null

var _ov_boiler: OverloadBoilerBar = null
var _cfg_btn: HudIconBtn = null

# Transient guidance/warning ribbon (hidden by default so scene breathes!)
var _headline_pill: PanelContainer = null
var _headline_lbl: Label = null

# Bespoke Forged-Iron Bottom Console
var _left_wing: Control = null
var _right_wing: Control = null
var _left_wing_bg: TextureRect = null
var _right_wing_bg: TextureRect = null
var _ep_reactor: EpReactorWidget = null
var _shift_console: ElementShiftConsole = null
var _phase_lbl: Label = null
var _turn_lbl: Label = null
var _draw_pile: DeckPileWidget = null
var _discard_pile: DeckPileWidget = null
var _exhaust_pile: DeckPileWidget = null
var _end_turn_btn: EndTurnButton = null
var _cancel_btn: Button = null

# Floating helpers & modals
var _card_preview: CardPreviewPopup = null
var _pile_viewer: PileViewerOverlay = null
var _settings_overlay: SettingsOverlay = null
var _tooltip_panel: PanelContainer = null
var _tooltip_inner: Control = null
var _tooltip_title: Label = null
var _tooltip_body: Label = null

var _setup_overlay: PanelContainer = null
var _setup_core_btns: Dictionary[String, Button] = {}
var _setup_core_desc: Label = null
var _setup_enc_opt: OptionButton = null
var _setup_diff_btns: Dictionary[String, Button] = {}
var _setup_built_chk: CheckButton = null
var _setup_seed_spin: SpinBox = null
var _start_btn: Button = null

var _result_overlay: PanelContainer = null
var _result_title_lbl: Label = null
var _result_stats_lbl: Label = null
var _result_new_btn: Button = null

var _log_overlay: PanelContainer = null
var _log_text_lbl: Label = null
var _log_close_btn: Button = null


func _ready() -> void:
	z_index = 0
	theme = UiTheme.build_theme()
	if gd == null:
		var loaded: Dictionary = DataLoader.load_all("res://data")
		if not bool(loaded.get("ok", false)):
			push_error("DataLoader failed: %s" % str(loaded.get("errors", [])))
			return
		gd = loaded["data"] as GameData

	# Enable true 2D HDR Bloom on real GPU (skip headless so tests stay leak-free)
	if DisplayServer.get_name() != "headless":
		_setup_hdr_bloom()
		# Main-scene launch only: open at ~1280x720 logical points on Retina instead of 640x360
		(func() -> void:
			if is_inside_tree() and get_tree().current_scene == self:
				WindowFit.fit_main_window(get_window())
		).call_deferred()

	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#080B10")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	if juice == null:
		juice = ArenaJuice.new()
		add_child(juice)

	if sfx == null:
		sfx = SfxSynth.new()
		add_child(sfx)

	_build_battle_layout()

	vfx = VfxLayer.new()
	vfx.z_index = Z_VFX
	vfx.theme = theme
	add_child(vfx)

	_build_floating_tooltip()
	_card_preview = CardPreviewPopup.new()
	_card_preview.z_index = Z_CARD_PREVIEW
	add_child(_card_preview)

	_pile_viewer = PileViewerOverlay.new()
	_pile_viewer.z_index = Z_PILE_VIEWER
	_pile_viewer.card_hovered_def.connect(_on_preview_def_hovered)
	_pile_viewer.closed.connect(_on_sub_overlay_closed)
	add_child(_pile_viewer)

	_settings_overlay = SettingsOverlay.new()
	_settings_overlay.z_index = Z_SETTINGS_OVERLAY
	_settings_overlay.bind_audio(sfx)
	_settings_overlay.shake_toggled.connect(func(red: bool) -> void: juice.set_reduce_shake(red))
	_settings_overlay.flash_toggled.connect(func(red: bool) -> void:
		juice.reduce_flash = red
		if engine != null:
			vfx.set_overdrive_visual(engine.state.in_overdrive, juice.reduce_flash)
	)
	_settings_overlay.closed.connect(_on_sub_overlay_closed)
	add_child(_settings_overlay)

	_build_setup_overlay()
	_build_result_overlay()
	_build_log_overlay()

	juice.bind_target(_arena_panel)
	if not _external_mode:
		_open_setup_modal()


func _setup_hdr_bloom() -> void:
	_world_env = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_hdr_threshold = 1.14
	env.glow_hdr_scale = 1.6
	env.glow_intensity = 0.36
	env.glow_bloom = 0.08
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_world_env.environment = env
	add_child(_world_env)


func configure_shared(shared_gd: GameData, shared_sfx: SfxSynth) -> void:
	gd = shared_gd
	if shared_sfx != null:
		sfx = shared_sfx


func prepare_external_mode(use_external_result: bool = true) -> void:
	_external_mode = true
	external_result = use_external_result


func _build_battle_layout() -> void:
	_battle_root = Control.new()
	_battle_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_battle_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_battle_root)

	# Full-bleed tactical stage shake wrapper
	_arena_panel = PanelContainer.new()
	_arena_panel.z_index = Z_STAGE
	_arena_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arena_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_battle_root.add_child(_arena_panel)

	_stage = BattleStage.new()
	_stage.z_index = Z_STAGE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.tile_clicked.connect(handle_tile_click)
	_stage.tile_hovered.connect(_on_stage_tile_hovered)
	_arena_panel.add_child(_stage)

	# Transient guidance pill (hidden by default — NO permanent seed banner clutter!)
	_headline_pill = PanelContainer.new()
	_headline_pill.z_index = Z_HEADLINE
	_headline_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headline_pill.anchor_left = 0.28
	_headline_pill.anchor_right = 0.72
	_headline_pill.offset_top = 60.0
	_headline_pill.offset_bottom = 84.0
	_headline_pill.visible = false
	_headline_pill.add_theme_stylebox_override("panel", UiTheme.make_pill_badge(Color(0.05, 0.06, 0.10, 0.88), UiTheme.COL_GOLD, 12, 2))
	_battle_root.add_child(_headline_pill)

	_headline_lbl = Label.new()
	_headline_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headline_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_headline_lbl.clip_text = true
	_headline_lbl.add_theme_font_size_override("font_size", 11)
	_headline_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	_headline_pill.add_child(_headline_lbl)

	# Row 1: Sleek 44px Slay-the-Spire Iconic Top Forge Bar (redundant green HP bar merged into left player card!)
	_top_bar = PanelContainer.new()
	_top_bar.z_index = Z_TOP_HUD
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 44.0
	var top_sb: StyleBoxFlat = UiTheme.make_box(Color(0.04, 0.06, 0.09, 0.90), Color(0.60, 0.46, 0.28, 0.85), 0, 0, 12, 3)
	top_sb.border_width_bottom = 2
	top_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.58)
	top_sb.shadow_size = 8
	_top_bar.add_theme_stylebox_override("panel", top_sb)
	_battle_root.add_child(_top_bar)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	_top_bar.add_child(top_hb)
	top_hb.add_child(_build_player_strip())
	top_hb.add_child(_build_weather_astrolabe())
	top_hb.add_child(_build_right_top_strip())

	_build_unit_info_bar()

	# Row 3: Bespoke Forged-Iron Bottom Hand Console (236px)
	var bottom_dock: MarginContainer = MarginContainer.new()
	bottom_dock.z_index = Z_BOTTOM_HUD
	bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_dock.offset_top = -236.0
	bottom_dock.add_theme_constant_override("margin_left", 10)
	bottom_dock.add_theme_constant_override("margin_right", 10)
	bottom_dock.add_theme_constant_override("margin_bottom", 4)
	_battle_root.add_child(bottom_dock)
	_bottom_dock = bottom_dock

	var bottom_hb: HBoxContainer = HBoxContainer.new()
	bottom_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_hb.add_theme_constant_override("separation", 6)
	bottom_dock.add_child(bottom_hb)

	_left_wing = _build_left_console_wing()
	bottom_hb.add_child(_left_wing)

	_hand = FannedHand.new()
	_hand.card_clicked.connect(handle_card_click)
	_hand.card_drag_started.connect(_on_card_drag_started)
	_hand.card_hovered.connect(_on_hand_card_hovered)
	_hand.card_hovered_view.connect(_on_hand_card_hovered_view)
	bottom_hb.add_child(_hand)

	_right_wing = _build_right_console_wing()
	bottom_hb.add_child(_right_wing)


func _build_player_strip() -> HBoxContainer:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_stretch_ratio = 1.48

	# Compact core title + survival goal / stage label (authoritative HP bar lives in left Player Info Card!)
	var meta_box: PanelContainer = PanelContainer.new()
	meta_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_box.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.06, 0.09, 0.14, 0.88), Color(0.62, 0.48, 0.28, 0.72), 1, 6, 8, 3))
	hb.add_child(meta_box)

	var r1: HBoxContainer = HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	meta_box.add_child(r1)
	_core_name_lbl = _make_hud_lbl("熔炉", 12, UiTheme.COL_GOLD)
	_core_name_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	r1.add_child(_core_name_lbl)
	_meta_lbl = _make_hud_lbl("", 11, UiTheme.COL_TEXT)
	_meta_lbl.custom_minimum_size = Vector2(156.0, 0.0)
	_meta_lbl.clip_text = false
	r1.add_child(_meta_lbl)

	# Compact EP badge with badged commercial stat_ep icon
	var ep_pill: PanelContainer = PanelContainer.new()
	ep_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ep_pill.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.06, 0.09, 0.15, 0.90), Color(0.90, 0.72, 0.34, 0.78), 1, 6, 6, 2))
	hb.add_child(ep_pill)
	var ep_hb: HBoxContainer = HBoxContainer.new()
	ep_hb.add_theme_constant_override("separation", 4)
	ep_pill.add_child(ep_hb)
	ep_hb.add_child(_make_badged_icon(16.0, "stat_ep", UiTheme.COL_GOLD))
	_top_ep_lbl = _make_hud_lbl("4/4", 11, Color("#FEF3C7"))
	_top_ep_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	ep_hb.add_child(_top_ep_lbl)

	# Heater Shield Crest badge (commercial mipmapped stat_shield.png!)
	_shield_chip = Control.new()
	_shield_chip.custom_minimum_size = Vector2(30.0, 30.0)
	_shield_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shield_chip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shield_chip.draw.connect(func() -> void:
		var sc: Vector2 = _shield_chip.size * 0.5
		_shield_chip.draw_circle(sc, 14.0, Color(0.05, 0.09, 0.15, 0.88))
		_shield_chip.draw_arc(sc, 14.0, 0.0, TAU, 20, Color(0.45, 0.78, 1.0, 0.72), 1.2, true)
		var sh_tex: Texture2D = ArtRegistry.get_icon_texture("stat_shield")
		if sh_tex != null:
			_shield_chip.draw_texture_rect(sh_tex, Rect2(sc - Vector2(12.0, 12.0), Vector2(24.0, 24.0)), false)
		else:
			var pts: PackedVector2Array = PackedVector2Array([
				sc + Vector2(0.0, -11.0), sc + Vector2(9.5, -7.0), sc + Vector2(8.0, 3.5),
				sc + Vector2(0.0, 11.5), sc + Vector2(-8.0, 3.5), sc + Vector2(-9.5, -7.0),
			])
			_shield_chip.draw_colored_polygon(pts, Color("#1D4E89"))
	)
	_shield_num_lbl = _make_hud_lbl("0", 9, Color("#FFFFFF"))
	_shield_num_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_shield_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shield_num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shield_num_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield_num_lbl.add_theme_color_override("font_outline_color", Color("#030508"))
	_shield_num_lbl.add_theme_constant_override("outline_size", 4)
	_shield_chip.add_child(_shield_num_lbl)
	hb.add_child(_shield_chip)

	_mod_strip = HBoxContainer.new()
	_mod_strip.add_theme_constant_override("separation", 5)
	_mod_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(_mod_strip)
	return hb


func _build_weather_astrolabe() -> HBoxContainer:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_stretch_ratio = 1.00

	_weather_slots = []
	var tags: Array[String] = ["", "+1", "+2", "+3"]
	for i: int in range(4):
		var slot: WeatherAstrolabeSlot = WeatherAstrolabeSlot.new(i == 0, tags[i])
		var slot_idx: int = i
		slot.slot_hovered.connect(func(entering: bool) -> void: _on_weather_hovered(slot_idx, slot.get_global_rect(), entering))
		hb.add_child(slot)
		_weather_slots.append(slot)

	_weather_meta_lbl = _make_hud_lbl("", 10, UiTheme.COL_GOLD)
	_weather_meta_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_weather_meta_lbl)
	return hb


func _build_right_top_strip() -> HBoxContainer:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_stretch_ratio = 1.05

	_ov_boiler = OverloadBoilerBar.new()
	_ov_boiler.mouse_entered.connect(func() -> void:
		if engine != null:
			_show_tooltip("过载 / 临界 / 狂暴", "60% 临界增伤(+35%/反应+50%)；满 100% 失控狂暴：伤×2、全牌-1费，但碎盾且受伤×2。", UiTheme.COL_CRITICAL, _ov_boiler.get_global_rect())
	)
	_ov_boiler.mouse_exited.connect(_hide_tooltip)
	hb.add_child(_ov_boiler)

	var icons: Array[String] = ["deck", "log", "settings", "config"]
	var tips: Array[String] = ["完整牌组 (D)", "战斗日志 (L)", "音频与显示设置", "切换配置 / 菜单"]
	var cbs: Array[Callable] = [_open_full_deck_viewer, _open_log_overlay, _open_settings_overlay, _on_cfg_or_menu_pressed]
	for i: int in range(4):
		var btn: HudIconBtn = HudIconBtn.new(icons[i])
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.pressed.connect(cbs[i])
		var tip_s: String = tips[i]
		btn.hovered_changed.connect(func(entering: bool) -> void:
			if entering:
				_show_tooltip(tip_s, "", UiTheme.COL_GOLD, btn.get_global_rect())
			else:
				_hide_tooltip()
		)
		hb.add_child(btn)
		if icons[i] == "config":
			_cfg_btn = btn
	return hb


func _build_left_console_wing() -> Control:
	var wing: Control = Control.new()
	wing.custom_minimum_size = Vector2(226.0, 224.0)
	wing.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Forged-iron console backing tray neatly framing Draw Pile & Turn Seal below EP reactor
	_left_wing_bg = TextureRect.new()
	_left_wing_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_wing_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_wing_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_left_wing_bg.position = Vector2(2.0, 124.0)
	_left_wing_bg.size = Vector2(222.0, 100.0)
	wing.add_child(_left_wing_bg)

	# EP Plasma Reactor nestled prominently on upper-left of console
	_ep_reactor = EpReactorWidget.new()
	_ep_reactor.position = Vector2(4.0, 8.0)
	_ep_reactor.size = Vector2(98.0, 98.0)
	wing.add_child(_ep_reactor)

	# 3-Way Tactile Element Shift Switchboard
	_shift_console = ElementShiftConsole.new()
	_shift_console.position = Vector2(106.0, 14.0)
	_shift_console.size = Vector2(114.0, 96.0)
	_shift_console.setup_order(gd.element_order)
	_shift_console.shift_requested.connect(trigger_shift)
	_shift_console.shift_hovered.connect(_on_shift_hovered)
	wing.add_child(_shift_console)

	_phase_lbl = _make_hud_lbl("相变: 无", 9, UiTheme.COL_GOLD)
	_phase_lbl.position = Vector2(8.0, 108.0)
	_phase_lbl.size = Vector2(210.0, 15.0)
	_phase_lbl.clip_text = true
	_phase_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_phase_lbl.add_theme_constant_override("outline_size", 2)
	wing.add_child(_phase_lbl)

	# Physical Stacked Card Draw Pile + Turn Brass Seal inside lower tray
	_draw_pile = DeckPileWidget.new("抽牌堆", UiTheme.COL_GOLD, true)
	_draw_pile.position = Vector2(18.0, 130.0)
	_draw_pile.size = Vector2(72.0, 86.0)
	_draw_pile.pile_clicked.connect(func() -> void: _open_pile_viewer("draw"))
	wing.add_child(_draw_pile)

	var turn_plate: PanelContainer = PanelContainer.new()
	turn_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_plate.position = Vector2(106.0, 154.0)
	turn_plate.size = Vector2(102.0, 38.0)
	turn_plate.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.06, 0.08, 0.12, 0.90), Color(0.68, 0.52, 0.32, 0.84), 1, 6, 6, 3))
	wing.add_child(turn_plate)

	_turn_lbl = _make_hud_lbl("回合 1", 13, UiTheme.COL_GOLD)
	_turn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turn_plate.add_child(_turn_lbl)
	return wing


func _build_right_console_wing() -> Control:
	var wing: Control = Control.new()
	wing.custom_minimum_size = Vector2(182.0, 224.0)
	wing.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_right_wing_bg = TextureRect.new()
	_right_wing_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_wing_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_wing_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_right_wing_bg.position = Vector2(2.0, 124.0)
	_right_wing_bg.size = Vector2(178.0, 100.0)
	wing.add_child(_right_wing_bg)

	_cancel_btn = Button.new()
	_cancel_btn.text = "取消 (Esc)"
	_cancel_btn.position = Vector2(22.0, 6.0)
	_cancel_btn.size = Vector2(138.0, 28.0)
	_cancel_btn.visible = false
	_cancel_btn.add_theme_font_size_override("font_size", 11)
	_cancel_btn.pressed.connect(_on_cancel_action)
	wing.add_child(_cancel_btn)

	_end_turn_btn = EndTurnButton.new()
	_end_turn_btn.position = Vector2(8.0, 42.0)
	_end_turn_btn.size = Vector2(166.0, 74.0)
	_end_turn_btn.pressed.connect(handle_end_turn_button)
	wing.add_child(_end_turn_btn)

	_discard_pile = DeckPileWidget.new("弃牌堆", Color("#93C5FD"), true)
	_discard_pile.position = Vector2(92.0, 130.0)
	_discard_pile.size = Vector2(72.0, 86.0)
	_discard_pile.pile_clicked.connect(func() -> void: _open_pile_viewer("discard"))
	wing.add_child(_discard_pile)

	_exhaust_pile = DeckPileWidget.new("消耗", Color("#F87171"), false)
	_exhaust_pile.position = Vector2(20.0, 148.0)
	_exhaust_pile.size = Vector2(54.0, 52.0)
	_exhaust_pile.pile_clicked.connect(func() -> void: _open_pile_viewer("exhaust"))
	wing.add_child(_exhaust_pile)
	return wing


func _refresh_hud_textures() -> void:
	var wing_tex: Texture2D = ArtRegistry.get_hud_texture("hud_console_wing")
	if _left_wing_bg != null:
		_left_wing_bg.texture = wing_tex
	if _right_wing_bg != null:
		_right_wing_bg.texture = wing_tex
	if _ep_reactor != null:
		_ep_reactor.refresh_bezel()


func _build_floating_tooltip() -> void:
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.clip_contents = true
	_tooltip_panel.anchor_left = 0.0
	_tooltip_panel.anchor_top = 0.0
	_tooltip_panel.anchor_right = 0.0
	_tooltip_panel.anchor_bottom = 0.0
	_tooltip_panel.z_index = Z_TOOLTIP
	_tooltip_panel.visible = false
	_tooltip_panel.custom_minimum_size = Vector2(120.0, 28.0)
	_tooltip_panel.add_theme_stylebox_override("panel", UiTheme.make_tooltip_box(UiTheme.COL_BORDER))
	add_child(_tooltip_panel)

	# Plain Control decouples PanelContainer minimum_size from hidden Label's 0-width autowrap height.
	_tooltip_inner = Control.new()
	_tooltip_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_inner.clip_contents = true
	_tooltip_inner.custom_minimum_size = Vector2(228.0, 24.0)
	_tooltip_panel.add_child(_tooltip_inner)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 3)
	_tooltip_inner.add_child(vb)

	_tooltip_title = _make_hud_lbl("", 12, UiTheme.COL_GOLD)
	_tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tooltip_title.clip_text = true
	vb.add_child(_tooltip_title)

	_tooltip_body = _make_hud_lbl("", 11, UiTheme.COL_TEXT)
	_tooltip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tooltip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_tooltip_body)


func _measure_tooltip_text_h(txt: String, max_w: float, font_sz: int) -> float:
	if txt == "":
		return 0.0
	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else UiTheme.get_ui_font()
	if font != null:
		var msz: Vector2 = font.get_multiline_string_size(
			txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			max_w,
			font_sz,
			-1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
		)
		if msz.y > 0.0:
			return msz.y
	var lines: PackedStringArray = txt.split("\n")
	var total: int = 0
	var chars_per_line: int = maxi(8, int(floor(max_w / maxf(8.0, float(font_sz) * 0.95))))
	for line: String in lines:
		total += int(ceil(float(maxi(1, line.length())) / float(chars_per_line)))
	return float(maxi(1, total)) * float(font_sz + 5)


func _show_tooltip(title: String, body: String, accent: Color, anchor_rect: Rect2, beside: bool = false) -> void:
	if title == "" or _dragging_card_id != -1:
		_tooltip_panel.visible = false
		return
	var tw: float = 264.0 if body != "" else clampf(float(title.length()) * 13.0 + 36.0, 128.0, 228.0)
	var inner_w: float = maxf(96.0, tw - 24.0)
	var title_h: float = maxf(18.0, _measure_tooltip_text_h(title, inner_w, 12))
	# Extra +16px bottom safety margin prevents 2-line attack-range rows from ever clipping!
	var body_h: float = (_measure_tooltip_text_h(body, inner_w, 11) + 22.0) if body != "" else 0.0
	var content_h: float = clampf(title_h + (4.0 + body_h if body != "" else 0.0), 18.0, 290.0)
	var th: float = clampf(content_h + 24.0, 38.0, 314.0)

	_tooltip_title.text = title
	_tooltip_title.add_theme_color_override("font_color", accent)
	_tooltip_body.text = body
	_tooltip_body.visible = (body != "")
	_tooltip_panel.add_theme_stylebox_override("panel", UiTheme.make_tooltip_box(accent))
	_tooltip_inner.custom_minimum_size = Vector2(inner_w, content_h)
	_tooltip_panel.custom_minimum_size = Vector2(tw, th)
	_tooltip_panel.size = Vector2(tw, th)
	_tooltip_panel.visible = true

	var vp_sz: Vector2 = get_viewport_rect().size
	if beside:
		# Smart commercial anchor: float unit detail card in the spacious upper blast-door backdrop
		# (between Player Info Card & Enemy Info Card, below top bar, clear of the 6x3 grid & hand!)
		var flip_left: bool = anchor_rect.get_center().x > vp_sz.x * 0.5
		var safe_left: float = (_ui_player_panel.offset_right + 12.0) if _ui_player_panel != null else 390.0
		var safe_right: float = (vp_sz.x + _ui_enemy_panel.offset_left - 12.0) if _ui_enemy_panel != null else (vp_sz.x - 376.0)
		var bx: float = 0.0
		var by: float = 50.0
		if safe_right - safe_left >= tw + 8.0:
			# Anchor cleanly inside the upper blast-door zone, nudged slightly toward the hovered unit
			var desired_x: float = (anchor_rect.position.x - tw - 12.0) if flip_left else (anchor_rect.end.x + 12.0)
			bx = clampf(desired_x, safe_left, safe_right - tw)
			by = clampf(50.0, 48.0, maxf(48.0, vp_sz.y - 246.0 - th))
		else:
			bx = (anchor_rect.position.x - tw - 10.0) if flip_left else (anchor_rect.end.x + 10.0)
			bx = clampf(bx, 12.0, maxf(12.0, vp_sz.x - tw - 12.0))
			var safe_max_y: float = maxf(162.0, vp_sz.y - 244.0 - th)
			by = clampf(anchor_rect.position.y + 6.0, 162.0, safe_max_y)
		_tooltip_panel.set_meta("flipped_left", flip_left)
		_tooltip_panel.position = Vector2(bx, by)
		return
	_tooltip_panel.set_meta("flipped_left", false)
	var px: float = clampf(anchor_rect.position.x + (anchor_rect.size.x - tw) * 0.5, 12.0, maxf(12.0, vp_sz.x - tw - 12.0))
	var py: float = anchor_rect.end.y + 8.0
	if py + th > vp_sz.y - 12.0:
		py = maxf(60.0, anchor_rect.position.y - th - 8.0)
	_tooltip_panel.position = Vector2(px, py)


func _hide_tooltip() -> void:
	if _tooltip_panel != null:
		_tooltip_panel.visible = false


func _show_transient_headline(msg: String, duration: float = 2.0, persistent: bool = false) -> void:
	_last_headline = msg
	if _headline_pill == null or _headline_lbl == null:
		return
	_headline_lbl.text = msg
	_headline_pill.visible = (msg != "")
	_toast_timer = 0.0 if persistent else duration


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _headline_pill != null and ui_mode == "normal":
			_headline_pill.visible = false


func _build_setup_overlay() -> void:
	_setup_overlay = PanelContainer.new()
	_setup_overlay.z_index = Z_SETUP_OVERLAY
	_setup_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_overlay.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.03, 0.04, 0.07, 0.90), Color.TRANSPARENT, 0, 0, 24, 24))
	add_child(_setup_overlay)

	var center: CenterContainer = CenterContainer.new()
	_setup_overlay.add_child(center)

	var box: PanelContainer = PanelContainer.new()
	box.custom_minimum_size = Vector2(680.0, 0.0)
	box.add_theme_stylebox_override("panel", UiTheme.make_forge_panel(0.96, UiTheme.COL_GOLD, 12, 24, 20))
	center.add_child(box)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)

	var title: Label = _make_hud_lbl("逆熵-候鸟 · 战术演练", 22, UiTheme.COL_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var sub: Label = _make_hud_lbl("自由挑选核心芯片、遭遇关卡与成型卡组，测试连环撞击与狂暴爽杀", 12, UiTheme.COL_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	vb.add_child(_make_hud_lbl("1. 初始核心芯片", 14, UiTheme.COL_GOLD))
	var core_hb: HBoxContainer = HBoxContainer.new()
	core_hb.add_theme_constant_override("separation", 8)
	vb.add_child(core_hb)
	_setup_core_btns = {}
	for cid: String in CORE_IDS:
		var cdef: Dictionary = gd.get_starter_core(cid)
		var cb: Button = Button.new()
		cb.toggle_mode = true
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.text = str(cdef.get("name", cid))
		cb.pressed.connect(_on_setup_core_selected.bind(cid))
		core_hb.add_child(cb)
		_setup_core_btns[cid] = cb

	_setup_core_desc = _make_hud_lbl("", 12, UiTheme.COL_TEXT)
	_setup_core_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_setup_core_desc)

	var enc_hb: HBoxContainer = HBoxContainer.new()
	enc_hb.add_theme_constant_override("separation", 10)
	vb.add_child(enc_hb)
	enc_hb.add_child(_make_hud_lbl("2. 遭遇关卡:", 14, UiTheme.COL_GOLD))
	_setup_enc_opt = OptionButton.new()
	_setup_enc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i: int in range(ENCOUNTER_IDS.size()):
		var eid: String = ENCOUNTER_IDS[i]
		var edef: Dictionary = gd.get_encounter(eid)
		_setup_enc_opt.add_item("区域%d · %s (%s)" % [int(roundf(float(edef.get("zone", 1)))), str(edef.get("name", eid)), str(edef.get("tier", ""))], i)
	_setup_enc_opt.item_selected.connect(func(idx: int) -> void: setup_encounter_id = ENCOUNTER_IDS[idx])
	enc_hb.add_child(_setup_enc_opt)

	var diff_hb: HBoxContainer = HBoxContainer.new()
	diff_hb.add_theme_constant_override("separation", 10)
	vb.add_child(diff_hb)
	diff_hb.add_child(_make_hud_lbl("3. 演练难度:", 14, UiTheme.COL_GOLD))
	_setup_diff_btns = {}
	var diff_defs: Array[Dictionary] = [
		{ "id": DIFFICULTY_STANDARD, "label": "标准模式" },
		{ "id": DIFFICULTY_HIGH_PRESSURE, "label": "逆熵高压（+35% 敌血 / +25% 敌攻）" },
	]
	for dd: Dictionary in diff_defs:
		var did: String = str(dd["id"])
		var db: Button = Button.new()
		db.toggle_mode = true
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.text = str(dd["label"])
		db.pressed.connect(_on_setup_difficulty_selected.bind(did))
		diff_hb.add_child(db)
		_setup_diff_btns[did] = db

	var opt_hb: HBoxContainer = HBoxContainer.new()
	opt_hb.add_theme_constant_override("separation", 14)
	vb.add_child(opt_hb)
	_setup_built_chk = CheckButton.new()
	_setup_built_chk.text = "使用成型 14 卡 + 2 变异 + 2 模块"
	_setup_built_chk.toggled.connect(func(on: bool) -> void: setup_use_built_deck = on)
	opt_hb.add_child(_setup_built_chk)
	opt_hb.add_child(_make_hud_lbl("种子:", 13, UiTheme.COL_MUTED))
	_setup_seed_spin = SpinBox.new()
	_setup_seed_spin.min_value = 1
	_setup_seed_spin.max_value = 99999999
	_setup_seed_spin.value = float(setup_seed)
	_setup_seed_spin.value_changed.connect(func(v: float) -> void: setup_seed = int(roundf(v)))
	opt_hb.add_child(_setup_seed_spin)

	var rand_btn: Button = Button.new()
	rand_btn.text = "随机"
	rand_btn.pressed.connect(func() -> void:
		setup_seed = int(Time.get_ticks_usec() % 90000000) + 1
		_setup_seed_spin.value = float(setup_seed)
	)
	opt_hb.add_child(rand_btn)

	_start_btn = Button.new()
	_start_btn.text = "开始战斗"
	_start_btn.custom_minimum_size = Vector2(0.0, 44.0)
	_start_btn.add_theme_stylebox_override("normal", UiTheme.make_brass_button(Color("#125B4B"), UiTheme.COL_TARGET, 8))
	_start_btn.pressed.connect(func() -> void: start_new_battle(setup_core_id, setup_encounter_id, setup_seed, setup_use_built_deck, setup_difficulty))
	vb.add_child(_start_btn)

	_on_setup_core_selected(setup_core_id)
	_on_setup_difficulty_selected(setup_difficulty)


func _build_result_overlay() -> void:
	_result_overlay = PanelContainer.new()
	_result_overlay.z_index = Z_RESULT_OVERLAY
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.03, 0.04, 0.07, 0.90), Color.TRANSPARENT, 0, 0, 24, 24))
	_result_overlay.visible = false
	add_child(_result_overlay)

	var center: CenterContainer = CenterContainer.new()
	_result_overlay.add_child(center)
	var box: PanelContainer = PanelContainer.new()
	box.custom_minimum_size = Vector2(460.0, 0.0)
	box.add_theme_stylebox_override("panel", UiTheme.make_forge_panel(0.96, UiTheme.COL_GOLD, 12, 24, 20))
	center.add_child(box)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	box.add_child(vb)

	_result_title_lbl = _make_hud_lbl("战斗结束", 24, UiTheme.COL_GOLD)
	_result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_result_title_lbl)

	_result_stats_lbl = _make_hud_lbl("", 14, UiTheme.COL_TEXT)
	_result_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_result_stats_lbl)

	var bhb: HBoxContainer = HBoxContainer.new()
	bhb.add_theme_constant_override("separation", 8)
	vb.add_child(bhb)

	_result_new_btn = Button.new()
	_result_new_btn.text = "新种子再来"
	_result_new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_new_btn.pressed.connect(func() -> void:
		setup_seed = int(Time.get_ticks_usec() % 90000000) + 1
		start_new_battle(setup_core_id, setup_encounter_id, setup_seed, setup_use_built_deck)
	)
	bhb.add_child(_result_new_btn)

	var retry_btn: Button = Button.new()
	retry_btn.text = "同种子重打"
	retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retry_btn.pressed.connect(func() -> void: start_new_battle(setup_core_id, setup_encounter_id, setup_seed, setup_use_built_deck))
	bhb.add_child(retry_btn)

	var cfg_btn: Button = Button.new()
	cfg_btn.text = "更换配置"
	cfg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_btn.pressed.connect(_open_setup_modal)
	bhb.add_child(cfg_btn)


func _build_log_overlay() -> void:
	_log_overlay = PanelContainer.new()
	_log_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_log_overlay.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.03, 0.04, 0.07, 0.90), Color.TRANSPARENT, 0, 0, 32, 32))
	_log_overlay.visible = false
	_log_overlay.z_index = Z_LOG_OVERLAY
	add_child(_log_overlay)

	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiTheme.make_forge_panel(0.96, UiTheme.COL_BORDER, 10, 16, 12))
	_log_overlay.add_child(box)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	box.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	vb.add_child(hdr)
	var title: Label = _make_hud_lbl("战斗结算日志（规则核实时记录）", 16, UiTheme.COL_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_log_close_btn = Button.new()
	_log_close_btn.text = "关闭 (Esc)"
	_log_close_btn.pressed.connect(_close_log_overlay)
	hdr.add_child(_log_close_btn)

	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	_log_text_lbl = _make_hud_lbl("", 12, UiTheme.COL_TEXT)
	_log_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_log_text_lbl)


func _make_hud_lbl(txt: String, font_sz: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	return l


func _set_battle_interactive(enabled: bool) -> void:
	_battle_root.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED
	_battle_root.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED


func _on_setup_core_selected(core_id: String) -> void:
	setup_core_id = core_id
	for cid: String in CORE_IDS:
		_setup_core_btns[cid].set_pressed_no_signal(cid == core_id)
	var cdef: Dictionary = gd.get_starter_core(core_id)
	_setup_core_desc.text = "默认元素: %s · 被动: %s" % [
		UiTheme.element_cn(str(cdef.get("default_element", "kinetic"))),
		str(cdef.get("passive_desc", "")),
	]


func _on_setup_difficulty_selected(diff_id: String) -> void:
	setup_difficulty = DIFFICULTY_HIGH_PRESSURE if diff_id == DIFFICULTY_HIGH_PRESSURE else DIFFICULTY_STANDARD
	for did: String in _setup_diff_btns.keys():
		_setup_diff_btns[did].set_pressed_no_signal(did == setup_difficulty)


func get_difficulty_battle_opts(diff_id: String = "") -> Dictionary:
	var effective: String = diff_id if diff_id != "" else setup_difficulty
	if effective == DIFFICULTY_HIGH_PRESSURE:
		return {
			"enemy_hp_mult_pct": 135,
			"boss_hp_mult_pct": 135,
			"enemy_dmg_mult_pct": 125,
		}
	return {}


func _on_cfg_or_menu_pressed() -> void:
	if run_mode or _external_mode:
		return_to_menu_requested.emit()
	else:
		_open_setup_modal()


func _open_setup_modal() -> void:
	_playback_generation += 1
	_skip_enemy_wait = false
	ui_mode = "setup"
	_dragging_card_id = -1
	_card_preview.z_index = Z_CARD_PREVIEW
	_card_preview.hide_preview()
	_hide_tooltip()
	if _stage != null:
		_stage.clear_hover_and_effects()
	if _headline_pill != null:
		_headline_pill.visible = false
	vfx.clear_transient()
	vfx.set_overdrive_visual(false, juice.reduce_flash)
	_setup_overlay.visible = true
	_result_overlay.visible = false
	_log_overlay.visible = false
	_pile_viewer.visible = false
	_settings_overlay.visible = false
	_set_battle_interactive(false)
	_on_setup_difficulty_selected(setup_difficulty)
	_start_btn.grab_focus()


func _open_settings_overlay() -> void:
	_card_preview.hide_preview()
	_hide_tooltip()
	_settings_overlay.bind_audio(sfx)
	_settings_overlay.sync_accessibility(juice.reduce_shake, juice.reduce_flash)
	_set_battle_interactive(false)
	_settings_overlay.open_overlay()


func _open_pile_viewer(which: String) -> void:
	if engine == null:
		return
	_card_preview.hide_preview()
	_hide_tooltip()
	var st: BattleState = engine.state
	var src: Array[CardInstance] = st.draw_pile
	var title: String = "抽牌堆（按费用排序）"
	var do_sort: bool = true
	if which == "discard":
		src = st.discard_pile
		title = "弃牌堆"
		do_sort = false
	elif which == "exhaust":
		src = st.exhaust_pile
		title = "消耗堆"
		do_sort = false
	var entries: Array = []
	for ci: CardInstance in src:
		entries.append({ "card_id": ci.card_id, "mutations": ci.mutations.duplicate() })
	_set_battle_interactive(false)
	_pile_viewer.open_view(title, entries, gd, do_sort)


func _open_full_deck_viewer() -> void:
	if engine == null:
		return
	_card_preview.hide_preview()
	_hide_tooltip()
	var entries: Array = []
	if not _full_deck_entries.is_empty():
		entries = _full_deck_entries.duplicate(true)
	else:
		var st: BattleState = engine.state
		for arr: Array in [st.draw_pile, st.hand, st.discard_pile, st.exhaust_pile]:
			for ci_var: Variant in arr:
				var ci: CardInstance = ci_var as CardInstance
				if ci != null:
					entries.append({ "card_id": ci.card_id, "mutations": ci.mutations.duplicate() })
	_set_battle_interactive(false)
	_pile_viewer.open_view("完整牌组", entries, gd, true)


func _on_sub_overlay_closed() -> void:
	_card_preview.z_index = Z_CARD_PREVIEW
	_card_preview.hide_preview()
	var blocked: bool = (_setup_overlay.visible or _result_overlay.visible or _log_overlay.visible or _pile_viewer.visible or _settings_overlay.visible)
	_set_battle_interactive(not blocked)
	if not blocked and (ui_mode == "normal" or ui_mode == "targeting" or ui_mode == "discard"):
		_focus_default_battle_control()


func _open_log_overlay() -> void:
	if engine == null:
		return
	_card_preview.hide_preview()
	_hide_tooltip()
	var start_idx: int = maxi(0, engine.state.logs.size() - 80)
	var lines: Array[String] = []
	for i: int in range(start_idx, engine.state.logs.size()):
		lines.append(engine.state.logs[i])
	_log_text_lbl.text = "\n".join(lines) if not lines.is_empty() else "(暂无日志)"
	_log_overlay.visible = true
	_set_battle_interactive(false)
	_log_close_btn.grab_focus()


func _close_log_overlay() -> void:
	_log_overlay.visible = false
	_on_sub_overlay_closed()


func start_external_battle(battle_eng: BattleEngine, meta_info: Dictionary) -> void:
	_playback_generation += 1
	_skip_enemy_wait = false
	_external_mode = true
	run_mode = bool(meta_info.get("run_mode", false))
	external_result = bool(meta_info.get("external_result", external_result))
	_meta_shards = int(meta_info.get("shards", 0))
	_meta_ascension = int(meta_info.get("ascension", 0))
	_meta_node_label = str(meta_info.get("node_label", ""))
	_full_deck_entries = (meta_info.get("deck_entries", []) as Array).duplicate(true)
	engine = battle_eng
	if engine != null:
		engine.drain_visual_events()
	selected_card_id = -1
	_dragging_card_id = -1
	pending_discards = []
	_hover_stage_tile = -1
	ui_mode = "normal"
	_refresh_hud_textures()
	if _stage != null:
		_stage.clear_hover_and_effects()
	if _headline_pill != null:
		_headline_pill.visible = false
	if _setup_overlay != null:
		_setup_overlay.visible = false
	if _result_overlay != null:
		_result_overlay.visible = false
	if _log_overlay != null:
		_log_overlay.visible = false
	if _pile_viewer != null:
		_pile_viewer.visible = false
	if _settings_overlay != null:
		_settings_overlay.visible = false
	if vfx != null:
		vfx.clear_transient()
	_set_battle_interactive(true)
	refresh_all(false)
	_last_player_hp = engine.state.player_hp
	_focus_default_battle_control()
	_play_opening_cinematic()


func start_new_battle(core_id: String, encounter_id: String, seed_val: int, use_built_deck: bool = false, difficulty_id: String = "") -> void:
	_playback_generation += 1
	_skip_enemy_wait = false
	run_mode = false
	external_result = false
	_external_mode = false
	_full_deck_entries = []
	setup_core_id = core_id
	setup_encounter_id = encounter_id
	setup_seed = seed_val
	setup_use_built_deck = use_built_deck
	if difficulty_id != "":
		setup_difficulty = DIFFICULTY_HIGH_PRESSURE if difficulty_id == DIFFICULTY_HIGH_PRESSURE else DIFFICULTY_STANDARD
	var deck_override: Array = []
	var mods: Array[String] = []
	if use_built_deck:
		var arch: Dictionary = _build_archetype(core_id)
		deck_override = arch["deck"] as Array
		mods = arch["modules"] as Array[String]

	var b_opts: Dictionary = get_difficulty_battle_opts(setup_difficulty)
	engine = BattleEngine.create_battle(gd, encounter_id, core_id, seed_val, deck_override, mods, b_opts)
	engine.drain_visual_events()
	selected_card_id = -1
	_dragging_card_id = -1
	pending_discards = []
	_hover_stage_tile = -1
	ui_mode = "normal"
	var base_enc_name: String = str(gd.get_encounter(encounter_id).get("name", encounter_id))
	_meta_node_label = ("%s · 逆熵高压" % base_enc_name) if setup_difficulty == DIFFICULTY_HIGH_PRESSURE else base_enc_name
	_refresh_hud_textures()
	if _stage != null:
		_stage.clear_hover_and_effects()
	if _headline_pill != null:
		_headline_pill.visible = false
	_setup_overlay.visible = false
	_result_overlay.visible = false
	_log_overlay.visible = false
	_pile_viewer.visible = false
	_settings_overlay.visible = false
	vfx.clear_transient()
	_set_battle_interactive(true)
	refresh_all(false)
	_last_player_hp = engine.state.player_hp
	_focus_default_battle_control()
	_play_opening_cinematic()


func _play_opening_cinematic() -> void:
	if engine == null or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	# Slide top bar & bottom console wings in crisply
	if _top_bar != null:
		_top_bar.offset_transform_enabled = true
		_top_bar.offset_transform_position = Vector2(0.0, -56.0)
		var tw_top: Tween = create_tween()
		tw_top.set_ignore_time_scale(true)
		tw_top.tween_property(_top_bar, "offset_transform_position", Vector2.ZERO, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _left_wing != null:
		_left_wing.offset_transform_enabled = true
		_left_wing.offset_transform_position = Vector2(-64.0, 0.0)
		var tw_l: Tween = create_tween()
		tw_l.set_ignore_time_scale(true)
		tw_l.tween_property(_left_wing, "offset_transform_position", Vector2.ZERO, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _right_wing != null:
		_right_wing.offset_transform_enabled = true
		_right_wing.offset_transform_position = Vector2(64.0, 0.0)
		var tw_r: Tween = create_tween()
		tw_r.set_ignore_time_scale(true)
		tw_r.tween_property(_right_wing, "offset_transform_position", Vector2.ZERO, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stage.play_battle_intro(engine.state, vfx, juice, sfx)
	_hand.play_opening_deal(sfx)


func _build_archetype(core_id: String) -> Dictionary:
	var core: Dictionary = gd.get_starter_core(core_id)
	var deck: Array = []
	for cid_var: Variant in (core.get("starter_deck", []) as Array):
		var cid: String = str(cid_var)
		var muts: Array[String] = []
		if cid == "pulse" and deck.is_empty():
			muts.append("echo")
		elif cid == "backdraft" and deck.size() == 2:
			muts.append("vent_discard")
		deck.append({ "card_id": cid, "mutations": muts })
	var mods: Array[String] = []
	if core_id == "furnace":
		deck.append({ "card_id": "deflagration", "mutations": [] })
		deck.append({ "card_id": "solar_beacon", "mutations": [] })
		deck.append({ "card_id": "ember_furnace_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["oxy_amplifier", "white_hot"]
	elif core_id == "catapult":
		deck.append({ "card_id": "battering_ram", "mutations": [] })
		deck.append({ "card_id": "gale_generator", "mutations": [] })
		deck.append({ "card_id": "sentry_drone_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["collision_refund", "overram_weaken"]
	elif core_id == "singularity":
		deck.append({ "card_id": "singularity_crush", "mutations": [] })
		deck.append({ "card_id": "gravity_anchor", "mutations": [] })
		deck.append({ "card_id": "gravity_beacon_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["opening_wells", "grav_light_core"]
	else:
		deck.append({ "card_id": "focus", "mutations": ["phase_zero"] })
		deck.append({ "card_id": "collapse_form", "mutations": [] })
		deck.append({ "card_id": "vent_cannon", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["phase_capacitor", "entropy_expander"]
	return { "deck": deck, "modules": mods }


func trigger_shift(target_elem: String) -> void:
	if engine == null or (ui_mode != "normal" and ui_mode != "targeting"):
		return
	var res: Dictionary = engine.shift_element(target_elem)
	if not bool(res.get("ok", false)):
		_show_transient_headline("无法切换: %s" % _reason_cn(str(res.get("reason", ""))), 1.8)
		refresh_all()
		return
	selected_card_id = -1
	_dragging_card_id = -1
	ui_mode = "normal"
	_card_preview.hide_preview()
	vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
	if _headline_pill != null:
		_headline_pill.visible = false
	var evs: Array[Dictionary] = engine.drain_visual_events()
	refresh_all(true)
	_stage.play_visual_events(evs, vfx, juice, sfx)
	_notify_survive_cleared_if_any(evs)
	_check_result_modal()


func handle_card_click(instance_id: int) -> void:
	if engine == null:
		return
	_card_preview.hide_preview()
	if ui_mode == "discard":
		if pending_discards.has(instance_id):
			pending_discards.erase(instance_id)
		elif pending_discards.size() < 2:
			pending_discards.append(instance_id)
		sfx.play("card_discard", -10.0)
		_show_transient_headline("弃牌阶段: 已选 %d / 2 张，点击「确认结束」", 0.0, true)
		refresh_all()
		return

	if ui_mode != "normal" and ui_mode != "targeting":
		return
	if ui_mode == "targeting" and selected_card_id == instance_id:
		_on_cancel_action()
		return

	var ci: CardInstance = engine.state.get_card_in_hand(instance_id)
	if ci == null:
		return
	var cdef: Dictionary = gd.get_card(ci.card_id)
	if bool(cdef.get("needs_target", false)):
		var legal_tiles: Array[int] = _get_legal_target_tiles(ci)
		if legal_tiles.is_empty():
			var chk: Dictionary = engine.can_play_card(instance_id, {})
			_show_transient_headline("无法打出 %s: %s" % [str(cdef.get("name", "")), _reason_cn(str(chk.get("reason", "no_target")))], 1.8)
			refresh_all()
			return
		selected_card_id = instance_id
		ui_mode = "targeting"
		sfx.play("card_hover", -8.0)
		_show_transient_headline("为 [%s] 选择绿色目标格（右键 / Esc 取消）" % str(cdef.get("name", "")), 0.0, true)
		refresh_all()
		_update_aim_arrow(_stage.get_tile_center_global(legal_tiles[0]), legal_tiles[0])
		return

	_commit_play_card(instance_id, {})


func _on_card_drag_started(instance_id: int, gpos: Vector2) -> void:
	if engine == null or (ui_mode != "normal" and ui_mode != "targeting"):
		return
	_card_preview.hide_preview()
	var ci: CardInstance = engine.state.get_card_in_hand(instance_id)
	if ci == null:
		return
	var cdef: Dictionary = gd.get_card(ci.card_id)
	if bool(cdef.get("needs_target", false)):
		if _get_legal_target_tiles(ci).is_empty():
			return
	else:
		if not bool(engine.can_play_card(instance_id, {}).get("ok", false)):
			return
	_dragging_card_id = instance_id
	selected_card_id = instance_id
	ui_mode = "targeting"
	_drag_cursor_global = gpos
	refresh_all()
	_update_aim_arrow(gpos, _stage.get_tile_at_local_pos(gpos - _stage.global_position))


func _on_hand_card_hovered(instance_id: int, entering: bool) -> void:
	if entering and instance_id != -1 and ui_mode == "normal":
		sfx.play("card_hover", -15.0)


func _on_hand_card_hovered_view(cv: CardView, entering: bool) -> void:
	if not entering or _dragging_card_id != -1 or ui_mode == "targeting" or engine == null or cv == null:
		_card_preview.hide_preview()
		return
	if vfx != null and vfx.is_intro_active():
		_card_preview.hide_preview()
		return
	if not cv.is_mouse_hovered():
		_card_preview.hide_preview()
		return
	var ci: CardInstance = engine.state.get_card_in_hand(cv.instance_id)
	if ci != null:
		_card_preview.show_for_card(ci, engine, cv.get_global_rect(), get_viewport_rect().size)


func _on_preview_def_hovered(card_id: String, muts: Array[String], anchor_rect: Rect2, entering: bool) -> void:
	if not entering:
		_card_preview.z_index = Z_CARD_PREVIEW
		_card_preview.hide_preview()
		return
	_card_preview.z_index = (Z_PILE_VIEWER + 2) if (_pile_viewer != null and _pile_viewer.visible) else Z_CARD_PREVIEW
	var el: String = engine.state.current_element if engine != null else ""
	_card_preview.show_for_card_def(card_id, muts, gd, anchor_rect, get_viewport_rect().size, el)


func _on_weather_hovered(slot_idx: int, rect: Rect2, entering: bool) -> void:
	if not entering or engine == null:
		_hide_tooltip()
		return
	var fc: Array[String] = engine.state.get_weather_forecast()
	if slot_idx < 0 or slot_idx >= fc.size():
		return
	var wid: String = fc[slot_idx]
	var wdef: Dictionary = gd.get_weather(wid)
	var oc_id: String = str(wdef.get("overclock_id", ""))
	var body: String = str(wdef.get("desc", ""))
	if oc_id != "":
		var oc: Dictionary = gd.get_overclock(oc_id)
		body += "\n超频形态[%s]：%s" % [str(oc.get("name", oc_id)), str(oc.get("desc", ""))]
	_show_tooltip("星象 · %s" % str(wdef.get("name", wid)), body, UiTheme.weather_badge_color(wid), rect)


func _on_shift_hovered(elem: String, rect: Rect2, entering: bool) -> void:
	if not entering or engine == null:
		_hide_tooltip()
		return
	var el_def: Dictionary = gd.get_element(elem)
	var pbonus: String = UiTheme.phase_bonus_cn(str(el_def.get("phase_bonus_id", "")))
	_show_tooltip("切换主元素 · %s" % UiTheme.element_cn(elem), "切态成本：%d EP\n相变红利：%s\n解锁 %s 专属卡牌与形态分支。" % [
		engine.get_shift_ep_cost(), pbonus, UiTheme.element_cn(elem),
	], UiTheme.element_color(elem), rect)


func _on_stage_tile_hovered(tile_idx: int) -> void:
	_hover_stage_tile = tile_idx
	if engine == null:
		return
	if ui_mode == "targeting" and selected_card_id != -1 and _dragging_card_id == -1:
		var end_p: Vector2 = _stage.get_tile_center_global(tile_idx) if tile_idx >= 0 else _drag_cursor_global
		if tile_idx >= 0:
			_update_aim_arrow(end_p, tile_idx)
		_hide_tooltip()
	elif ui_mode == "normal" and tile_idx >= 0:
		var tip: Dictionary = _stage.get_tooltip_at_tile(tile_idx)
		if not tip.is_empty():
			_show_tooltip(str(tip["title"]), str(tip["body"]), tip["color"] as Color, _stage.get_tooltip_anchor_rect(tile_idx), true)
		else:
			_hide_tooltip()
	else:
		_hide_tooltip()
	_refresh_stage()


func _input(event: InputEvent) -> void:
	if _dragging_card_id == -1:
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_drag_cursor_global = mm.global_position
		var tidx: int = _stage.get_tile_at_local_pos(mm.global_position - _stage.global_position)
		if tidx != _hover_stage_tile:
			_hover_stage_tile = tidx
			_refresh_stage()
		_update_aim_arrow(mm.global_position, tidx)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			var drag_id: int = _dragging_card_id
			_dragging_card_id = -1
			var ci: CardInstance = engine.state.get_card_in_hand(drag_id)
			if ci == null:
				_on_cancel_action()
				return
			var cdef: Dictionary = gd.get_card(ci.card_id)
			var tidx: int = _stage.get_tile_at_local_pos(mb.global_position - _stage.global_position)
			vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
			if bool(cdef.get("needs_target", false)):
				if tidx >= 0 and _get_legal_target_tiles(ci).has(tidx):
					handle_tile_click(tidx)
				else:
					_on_cancel_action()
			else:
				if mb.global_position.y < _hand.global_position.y - 12.0:
					_commit_play_card(drag_id, {})
				else:
					_on_cancel_action()
			get_viewport().set_input_as_handled()


func handle_tile_click(tile_idx: int) -> void:
	if engine == null:
		return
	if ui_mode == "enemy_turn":
		_skip_enemy_wait = true
		return
	if ui_mode != "targeting":
		return
	var ci: CardInstance = engine.state.get_card_in_hand(selected_card_id)
	if ci == null:
		_on_cancel_action()
		return
	var cdef: Dictionary = gd.get_card(ci.card_id)
	var tgt_kind: String = _infer_target_kind(cdef)
	var tgt_info: Dictionary = { "tile": tile_idx }
	if tgt_kind == "enemy":
		var occ: Dictionary = engine.state.get_entity_at_tile(tile_idx)
		if str(occ.get("kind", "")) != "enemy":
			_show_transient_headline("请选择有敌人的绿色目标格", 1.6)
			refresh_all()
			return
		tgt_info["enemy_uid"] = int(occ.get("uid", -1))
	_commit_play_card(selected_card_id, tgt_info)


func _commit_play_card(instance_id: int, target_info: Dictionary) -> void:
	var start_g: Vector2 = _hand.get_card_center_global(instance_id)
	var res: Dictionary = engine.play_card(instance_id, target_info)
	if not bool(res.get("ok", false)):
		_show_transient_headline("打出失败: %s" % _reason_cn(str(res.get("reason", ""))), 1.8)
		refresh_all()
		return
	if target_info.has("tile"):
		vfx.spawn_card_launch(start_g, _stage.get_tile_center_global(int(target_info["tile"])), UiTheme.element_color(engine.state.current_element))
	selected_card_id = -1
	_dragging_card_id = -1
	ui_mode = "normal"
	_card_preview.hide_preview()
	_hide_tooltip()
	if _headline_pill != null:
		_headline_pill.visible = false
	vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
	sfx.play("card_play", -8.0)
	var evs: Array[Dictionary] = engine.drain_visual_events()
	refresh_all(true)
	_stage.play_visual_events(evs, vfx, juice, sfx)
	_notify_survive_cleared_if_any(evs)
	_check_result_modal()
	if ui_mode == "normal":
		_focus_default_battle_control()


func handle_end_turn_button() -> void:
	if engine == null:
		return
	_card_preview.hide_preview()
	if ui_mode == "discard":
		handle_confirm_end_turn()
		return
	if ui_mode != "normal" and ui_mode != "targeting":
		return
	selected_card_id = -1
	_dragging_card_id = -1
	vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
	if engine.state.hand.is_empty():
		handle_confirm_end_turn()
		return
	ui_mode = "discard"
	pending_discards = []
	_show_transient_headline("弃牌阶段: 最多点选 2 张弃掉，再点「确认结束」", 0.0, true)
	refresh_all()


func handle_confirm_end_turn() -> void:
	if engine == null or ui_mode == "enemy_turn" or ui_mode == "result":
		return
	# Snapshot pre-enemy-turn HUD values so the UI does not teleport straight to final turn-end numbers.
	var pre_snap: Dictionary = _capture_pre_enemy_snapshot()
	var res: Dictionary = engine.end_turn(pending_discards)
	pending_discards = []
	selected_card_id = -1
	_dragging_card_id = -1
	_card_preview.hide_preview()
	_hide_tooltip()
	vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
	if not bool(res.get("ok", false)):
		_show_transient_headline("结束回合失败: %s" % _reason_cn(str(res.get("reason", ""))), 1.8)
		ui_mode = "normal"
		refresh_all()
		return
	var evs: Array[Dictionary] = engine.drain_visual_events()
	var has_enemy_steps: bool = false
	for ev: Dictionary in evs:
		if str(ev.get("type", "")) == "enemy_action_start":
			has_enemy_steps = true
			break
	var run_async: bool = has_enemy_steps and is_inside_tree() and (DisplayServer.get_name() != "headless" or force_enemy_turn_playback_for_test)
	if run_async:
		_playback_generation += 1
		var gen: int = _playback_generation
		_skip_enemy_wait = false
		ui_mode = "enemy_turn"
		_show_transient_headline("敌方依次行动中（按 Space / Enter 或点击空白舞台加速）", 0.0, true)
		_end_turn_btn.set_mode("敌方行动", "...", "idle")
		_cancel_btn.visible = false
		_play_enemy_turn_sequence(evs, pre_snap, gen)
		return

	ui_mode = "normal"
	if _headline_pill != null:
		_headline_pill.visible = false
	refresh_all(true)
	_stage.play_visual_events(evs, vfx, juice, sfx)
	_notify_survive_cleared_if_any(evs)
	if engine.state.result == "ongoing":
		sfx.play("card_draw", -10.0)
		sfx.play("turn_start", -10.0)
		vfx.show_phase_banner("第 %d 回合 · %s" % [engine.state.turn, str(gd.get_weather(engine.state.current_weather_id).get("name", ""))], UiTheme.weather_badge_color(engine.state.current_weather_id))
	_check_result_modal()
	if ui_mode == "normal":
		_focus_default_battle_control()


func _capture_pre_enemy_snapshot() -> Dictionary:
	var st: BattleState = engine.state
	var enemies_map: Dictionary = {}
	for e: Dictionary in st.get_alive_enemies():
		var uid: int = int(e.get("uid", -1))
		enemies_map[uid] = {
			"hp": int(e.get("hp", 0)),
			"max_hp": int(e.get("max_hp", 1)),
			"shield": int(e.get("shield", 0)),
			"tile": int(e.get("tile", 0)),
			"alive": true,
		}
	return {
		"player_hp": st.player_hp,
		"player_max_hp": st.player_max_hp,
		"player_shield": st.player_shield,
		"player_tile": st.player_tile,
		"enemies": enemies_map,
	}


func _apply_incremental_hud_snapshot(snap: Dictionary, acting_uid: int) -> void:
	if engine == null:
		return
	var p_hp: int = int(snap.get("player_hp", engine.state.player_hp))
	var p_max: int = maxi(1, int(snap.get("player_max_hp", engine.state.player_max_hp)))
	var p_sh: int = int(snap.get("player_shield", engine.state.player_shield))
	var p_tile: int = int(snap.get("player_tile", engine.state.player_tile))
	if _hp_bar != null:
		_hp_bar.max_value = float(p_max)
		_hp_bar.value = float(p_hp)
		_hp_lbl.text = "%d / %d" % [p_hp, p_max]
	if _shield_chip != null:
		_shield_chip.visible = (p_sh > 0 or engine.state.shield_blocked_until_turn_start)
		_shield_num_lbl.text = "!" if engine.state.shield_blocked_until_turn_start else str(p_sh)
	if _ui_player_hp_bar != null:
		_ui_player_hp_bar.max_value = float(p_max)
		_ui_player_hp_bar.value = float(p_hp)
		_ui_player_hp_lbl.text = "%d / %d" % [p_hp, p_max]
		var row_n: Array[String] = ["后排", "中排", "前排"]
		var pyy: int = clampi(engine.state.tile_y(p_tile), 0, 2)
		_ui_player_stats_lbl.text = "盾 %d%s · 过载 %d%% · 闪避 %d · 站位(%d,%d)%s" % [
			p_sh, "(禁)" if engine.state.shield_blocked_until_turn_start else "",
			int(floor(float(engine.state.overload) / 100.0)), engine.state.player_dodge,
			engine.state.tile_x(p_tile), pyy, row_n[pyy],
		]
	var enemies_map: Dictionary = snap.get("enemies", {}) as Dictionary
	for ref: Dictionary in _ui_enemy_row_refs:
		var r_uid: int = int(ref.get("uid", -1))
		var name_l: Label = ref.get("name") as Label
		var hp_l: Label = ref.get("hp") as Label
		var bar_p: ProgressBar = ref.get("bar") as ProgressBar
		if name_l != null and is_instance_valid(name_l):
			name_l.add_theme_color_override("font_color", UiTheme.COL_GOLD if r_uid == acting_uid else Color("#F7E6D8"))
		if enemies_map.has(r_uid):
			var es: Dictionary = enemies_map[r_uid] as Dictionary
			var ehp: int = int(es.get("hp", 0))
			var emax: int = maxi(1, int(es.get("max_hp", 1)))
			var esh: int = int(es.get("shield", 0))
			if bar_p != null and is_instance_valid(bar_p):
				bar_p.max_value = float(emax)
				bar_p.value = float(ehp)
			if hp_l != null and is_instance_valid(hp_l):
				hp_l.text = "%d / %d%s" % [ehp, emax, ("  盾 %d" % esh) if esh > 0 else ""]


func _wait_skippable(seconds: float, gen: int) -> bool:
	if _playback_generation != gen or not is_inside_tree():
		return false
	if _skip_enemy_wait:
		await get_tree().process_frame
		return _playback_generation == gen and is_inside_tree()
	var step_s: float = 0.03
	var elapsed: float = 0.0
	while elapsed < seconds:
		if _playback_generation != gen or not is_inside_tree():
			return false
		if _skip_enemy_wait:
			break
		var dt: float = minf(step_s, seconds - elapsed)
		if DisplayServer.get_name() == "headless":
			await get_tree().process_frame
			elapsed += step_s
		else:
			await get_tree().create_timer(dt, true, false, true).timeout
			elapsed += dt
	return _playback_generation == gen and is_inside_tree()


func _play_enemy_turn_sequence(evs: Array[Dictionary], pre_snap: Dictionary, gen: int) -> void:
	# Partition visual events into sequential per-enemy groups + post-enemy EoT events
	var groups: Array[Dictionary] = []
	var post_events: Array[Dictionary] = []
	var cur_group: Dictionary = {}
	for ev: Dictionary in evs:
		var t: String = str(ev.get("type", ""))
		if t == "enemy_action_start":
			cur_group = { "start": ev, "events": [] as Array[Dictionary], "end": {} }
			groups.append(cur_group)
		elif t == "enemy_action_end":
			if not cur_group.is_empty():
				cur_group["end"] = ev
				cur_group = {}
		elif not cur_group.is_empty():
			(cur_group["events"] as Array[Dictionary]).append(ev)
		else:
			post_events.append(ev)

	var running_snap: Dictionary = pre_snap.duplicate(true)
	var enemies_snap: Dictionary = running_snap.get("enemies", {}) as Dictionary

	for g: Dictionary in groups:
		if _playback_generation != gen or not is_inside_tree():
			return
		var start_ev: Dictionary = g["start"] as Dictionary
		var group_evs: Array[Dictionary] = g["events"] as Array[Dictionary]
		var end_ev: Dictionary = g["end"] as Dictionary
		var euid: int = int(start_ev.get("uid", -1))
		var ename: String = str(start_ev.get("enemy_name", ""))
		var act_name: String = str(start_ev.get("action_name", "行动"))
		var is_pursuit: bool = bool(start_ev.get("is_pursuit", false))
		var intent_tiles: Array[int] = []
		for t_var: Variant in (start_ev.get("intent_tiles", []) as Array):
			intent_tiles.append(int(t_var))
		var move_dest: int = -1
		for gev: Dictionary in group_evs:
			if str(gev.get("type", "")) == "enemy_move":
				move_dest = int(gev.get("to_tile", -1))
		var bubble: String = "%s · %s" % [ename, act_name]
		_stage.set_active_enemy_highlight(euid, intent_tiles, bubble, is_pursuit, move_dest)
		_apply_incremental_hud_snapshot(running_snap, euid)

		if not await _wait_skippable(0.20, gen):
			return

		var combo: int = 0
		for gev: Dictionary in group_evs:
			if _playback_generation != gen or not is_inside_tree():
				return
			var gt: String = str(gev.get("type", ""))
			# Skip redundant generic "move" event when enemy_move already animates the enemy
			if gt == "move" and str(gev.get("kind", "")) == "enemy":
				continue
			if gt == "move" and str(gev.get("kind", "")) == "player":
				_stage.animate_token_move_to_tile("player", int(gev.get("to_tile", running_snap["player_tile"])), 0.18)
				running_snap["player_tile"] = int(gev.get("to_tile", running_snap["player_tile"]))
			_stage.play_single_visual_event(gev, vfx, juice, sfx, combo)
			combo += 1

		# Merge incremental snapshot from end_ev (or last event with snapshot fields)
		var snap_src: Dictionary = end_ev if not end_ev.is_empty() else start_ev
		if snap_src.has("player_hp"):
			running_snap["player_hp"] = int(snap_src.get("player_hp", running_snap["player_hp"]))
			running_snap["player_shield"] = int(snap_src.get("player_shield", running_snap["player_shield"]))
			running_snap["player_tile"] = int(snap_src.get("player_tile", running_snap["player_tile"]))
		if enemies_snap.has(euid) and snap_src.has("enemy_hp"):
			var es: Dictionary = enemies_snap[euid] as Dictionary
			es["hp"] = int(snap_src.get("enemy_hp", es["hp"]))
			es["shield"] = int(snap_src.get("enemy_shield", es["shield"]))
			es["tile"] = int(snap_src.get("enemy_tile", es["tile"]))
			es["alive"] = bool(snap_src.get("enemy_alive", true))
		_apply_incremental_hud_snapshot(running_snap, euid)

		if not await _wait_skippable(0.26, gen):
			return

		_stage.clear_active_enemy_highlight()
		if not await _wait_skippable(0.10, gen):
			return

	if _playback_generation != gen or not is_inside_tree():
		return

	_stage.clear_active_enemy_highlight()
	_stage.clear_preview_tile_effects()
	_skip_enemy_wait = false
	ui_mode = "normal"
	if _headline_pill != null:
		_headline_pill.visible = false
	refresh_all(true)
	if not post_events.is_empty():
		_stage.play_visual_events(post_events, vfx, juice, sfx)
		_notify_survive_cleared_if_any(post_events)
	if engine.state.result == "ongoing":
		sfx.play("card_draw", -10.0)
		sfx.play("turn_start", -10.0)
		vfx.show_phase_banner("第 %d 回合 · %s" % [engine.state.turn, str(gd.get_weather(engine.state.current_weather_id).get("name", ""))], UiTheme.weather_badge_color(engine.state.current_weather_id))
	_check_result_modal()
	if ui_mode == "normal":
		_focus_default_battle_control()


func _exit_tree() -> void:
	_playback_generation += 1


func _on_cancel_action() -> void:
	if _settings_overlay.visible:
		_settings_overlay.close_overlay()
		return
	if _pile_viewer.visible:
		_pile_viewer.close_overlay()
		return
	if _log_overlay.visible:
		_close_log_overlay()
		return
	if ui_mode == "targeting" or ui_mode == "discard" or _dragging_card_id != -1:
		selected_card_id = -1
		_dragging_card_id = -1
		pending_discards = []
		ui_mode = "normal"
		_card_preview.hide_preview()
		if _headline_pill != null:
			_headline_pill.visible = false
		vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
		refresh_all()
		_focus_default_battle_control()


func _unhandled_input(event: InputEvent) -> void:
	if _setup_overlay.visible or _result_overlay.visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and (ui_mode == "targeting" or ui_mode == "discard"):
			_on_cancel_action()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if not ek.pressed or ek.echo:
			return
		if ui_mode == "enemy_turn":
			if ek.keycode == KEY_SPACE or ek.keycode == KEY_ENTER or ek.keycode == KEY_KP_ENTER:
				_skip_enemy_wait = true
				get_viewport().set_input_as_handled()
			return
		if ek.keycode == KEY_ESCAPE:
			_on_cancel_action()
			get_viewport().set_input_as_handled()
		elif not _log_overlay.visible and not _pile_viewer.visible and not _settings_overlay.visible:
			if ek.keycode == KEY_1:
				trigger_shift(gd.element_order[0])
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_2:
				trigger_shift(gd.element_order[1])
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_3:
				trigger_shift(gd.element_order[2])
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_E:
				handle_end_turn_button()
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_D:
				_open_full_deck_viewer()
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_L:
				_open_log_overlay()
				get_viewport().set_input_as_handled()


func _check_result_modal() -> void:
	if engine == null or engine.state.result == "ongoing":
		return
	_playback_generation += 1
	_skip_enemy_wait = false
	ui_mode = "result"
	_card_preview.z_index = Z_CARD_PREVIEW
	_card_preview.hide_preview()
	_hide_tooltip()
	if _stage != null:
		_stage.clear_hover_and_effects()
	if _headline_pill != null:
		_headline_pill.visible = false
	vfx.clear_transient()
	var st: BattleState = engine.state
	var is_win: bool = (st.result == "victory")
	sfx.play("victory" if is_win else "defeat", -6.0)
	if external_result:
		_result_overlay.visible = false
		_set_battle_interactive(false)
		external_battle_finished.emit(st.result, st)
		battle_completed.emit(st.result, st)
		return
	if run_mode:
		battle_completed.emit(st.result, st)
		return
	_result_title_lbl.text = "战斗胜利" if is_win else "战斗失败"
	_result_title_lbl.add_theme_color_override("font_color", UiTheme.COL_TARGET if is_win else UiTheme.COL_DANGER)
	_result_stats_lbl.text = "回合数: %d   剩余生命: %d / %d\n失控狂暴: %d 次   碰撞: %d 次   环境反应: %d 次\n红框受击: %d 次   闪避红框: %d 次   切换元素: %d 次" % [
		st.turn, st.player_hp, st.player_max_hp,
		st.stats_overdrives, st.stats_collisions, st.stats_reactions,
		st.stats_red_box_hit, st.stats_red_box_dodged, st.stats_shifts,
	]
	_result_overlay.z_index = Z_RESULT_OVERLAY
	_result_overlay.visible = true
	_set_battle_interactive(false)
	_result_new_btn.grab_focus()


func refresh_all(animate: bool = true) -> void:
	if engine == null:
		return
	vfx.set_overdrive_visual(engine.state.in_overdrive, juice.reduce_flash)
	sfx.set_weather_ambience(engine.state.current_weather_id, engine.state.in_overdrive)
	_refresh_top_hud()
	_refresh_unit_info_bar()
	_refresh_stage(animate)
	_refresh_hand_and_piles(animate)


func _refresh_top_hud() -> void:
	var st: BattleState = engine.state
	var core: Dictionary = gd.get_starter_core(st.starter_core_id)
	_core_name_lbl.text = str(core.get("name", st.starter_core_id)).left(4)
	_core_name_lbl.add_theme_color_override("font_color", UiTheme.element_color(st.current_element).lerp(Color.WHITE, 0.25))
	if run_mode:
		_meta_lbl.text = "A%d · %d" % [_meta_ascension, _meta_shards]
	elif st.goal_type == "survive_turns" and st.goal_turns > 0:
		var shown_turn: int = mini(st.turn, st.goal_turns)
		_meta_lbl.text = "生存目标：第 %d / %d 回合" % [shown_turn, st.goal_turns]
	else:
		_meta_lbl.text = _meta_node_label

	if _hp_bar != null:
		_hp_bar.max_value = float(maxi(1, st.player_max_hp))
		_hp_bar.value = float(st.player_hp)
		_hp_lbl.text = "%d / %d" % [st.player_hp, st.player_max_hp]
	if _top_ep_lbl != null:
		_top_ep_lbl.text = "%d/%d" % [st.ep, st.ep_max]
	if _last_player_hp > 0 and st.player_hp < _last_player_hp and DisplayServer.get_name() != "headless" and _ui_player_hp_bar != null:
		_ui_player_hp_bar.add_theme_stylebox_override("fill", UiTheme.make_box(Color("#E5484D"), Color("#FCA5A5"), 0, 3, 0, 0))
		var tw_hp: Tween = create_tween()
		tw_hp.set_ignore_time_scale(true)
		tw_hp.tween_interval(0.22)
		tw_hp.tween_callback(func() -> void:
			if is_instance_valid(_ui_player_hp_bar):
				_ui_player_hp_bar.add_theme_stylebox_override("fill", UiTheme.make_box(Color("#2EA075"), Color("#56CFA0"), 0, 3, 0, 0))
		)
	_last_player_hp = st.player_hp
	_shield_chip.visible = (st.player_shield > 0 or st.shield_blocked_until_turn_start)
	_shield_num_lbl.text = "!" if st.shield_blocked_until_turn_start else str(st.player_shield)

	# Circular brass Module / Relic Icon Medallions (zero verbose text pills!)
	for ch: Node in _mod_strip.get_children():
		ch.queue_free()
	var shown_mods: int = mini(st.modules.size(), 6)
	for mi: int in range(shown_mods):
		var mid: String = st.modules[mi]
		var mdef: Dictionary = gd.get_module(mid)
		var aff: String = str(mdef.get("affinity", "universal"))
		var col: Color = UiTheme.element_color(aff)
		var med: Control = Control.new()
		med.custom_minimum_size = Vector2(26.0, 26.0)
		med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		med.mouse_filter = Control.MOUSE_FILTER_STOP
		var ch_txt: String = str(mdef.get("name", mid)).left(1)
		med.draw.connect(func() -> void:
			var mc: Vector2 = med.size * 0.5
			med.draw_circle(mc, 12.0, Color(0.08, 0.10, 0.14, 0.96))
			med.draw_circle(mc, 10.5, Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.96))
			med.draw_arc(mc, 11.5, 0.0, TAU, 18, col.lerp(UiTheme.COL_GOLD, 0.35), 1.6, true)
		)
		var ml: Label = _make_hud_lbl(ch_txt, 10, col.lerp(Color.WHITE, 0.30))
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ml.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ml.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		med.add_child(ml)
		med.mouse_entered.connect(func() -> void: _show_tooltip("模块 · %s" % str(mdef.get("name", mid)), str(mdef.get("desc", "")), col, med.get_global_rect()))
		med.mouse_exited.connect(_hide_tooltip)
		_mod_strip.add_child(med)

	# Celestial Astrolabe Weather Dial (icon-first!)
	var forecast: Array[String] = st.get_weather_forecast()
	for i: int in range(4):
		var wid: String = forecast[i]
		var wdef: Dictionary = gd.get_weather(wid)
		var short_n: String = str(wdef.get("name", wid))
		var mult_s: String = UiTheme.weather_short_tag(wdef)
		var oc_on: bool = (i == 0 and st.weather_overclock_turns > 0)
		_weather_slots[i].set_weather(wid, short_n, mult_s, oc_on)

	var meta_parts: Array[String] = []
	if st.weather_lock_turns > 0:
		meta_parts.append("锁%d" % st.weather_lock_turns)
	if st.secondary_weather_turns > 0 and st.secondary_weather_id != "":
		meta_parts.append("+%s" % str(gd.get_weather(st.secondary_weather_id).get("name", "")).left(2))
	_weather_meta_lbl.text = " ".join(meta_parts)

	# Industrial Overload Boiler Tube
	_ov_boiler.update_overload(st.overload, st.in_overdrive, st.is_critical())

	# EP Plasma Reactor + Element Shift Switchboard
	_ep_reactor.update_state(st.ep, st.ep_max, st.current_element, st.in_overdrive, st.capacitor_stored_ep, st.capacitor_turns)

	var can_map: Dictionary = {}
	for i: int in range(3):
		var el: String = gd.element_order[i]
		can_map[el] = bool(engine.can_shift_element(el).get("ok", false))
	_shift_console.update_state(st.current_element, engine.get_shift_ep_cost(), can_map)

	var lock_s: String = " · 锁%dT" % st.element_lock_turns if st.element_lock_turns > 0 else ""
	_phase_lbl.text = "相变: %s%s" % [UiTheme.phase_bonus_cn(st.active_phase_bonus), lock_s]


func _refresh_stage(animate: bool = true) -> void:
	if engine == null or _stage == null:
		return
	var legal_tiles: Array[int] = []
	var push_delta: int = 0
	if ui_mode == "targeting" and selected_card_id != -1:
		var sel_ci: CardInstance = engine.state.get_card_in_hand(selected_card_id)
		if sel_ci != null:
			legal_tiles = _get_legal_target_tiles(sel_ci)
			push_delta = _estimate_push_pull(sel_ci)
	_stage.sync_from_state(engine.state, ui_mode == "targeting", legal_tiles, _hover_stage_tile, push_delta, animate)


func _refresh_hand_and_piles(animate: bool = true) -> void:
	var st: BattleState = engine.state
	if st.goal_type == "survive_turns" and st.goal_turns > 0:
		_turn_lbl.text = "回合 %d/%d" % [mini(st.turn, st.goal_turns), st.goal_turns]
	else:
		_turn_lbl.text = "回合 %d" % st.turn
	_draw_pile.set_count(st.draw_pile.size())
	_discard_pile.set_count(st.discard_pile.size())
	_exhaust_pile.set_count(st.exhaust_pile.size())
	if _draw_pile.is_inside_tree():
		_hand.set_deal_origin(_draw_pile.global_position + _draw_pile.size * 0.5)

	_hand.sync_hand(engine, ui_mode, selected_card_id, pending_discards, animate)

	var any_playable: bool = false
	for cv: CardView in _hand.get_card_views():
		if cv.is_playable:
			any_playable = true
			break

	if ui_mode == "discard":
		_end_turn_btn.set_mode("确认结束", "已弃 %d / 2" % pending_discards.size(), "discard")
		_cancel_btn.visible = true
	elif ui_mode == "targeting":
		_end_turn_btn.set_mode("结束回合", "[ E ]", "idle")
		_cancel_btn.visible = true
	else:
		var glow_m: String = "ready" if (not any_playable or st.ep <= 0) else "idle"
		_end_turn_btn.set_mode("结束回合", "[ E ]", glow_m)
		_cancel_btn.visible = false


func _update_aim_arrow(end_global: Vector2, hover_tile: int) -> void:
	if selected_card_id == -1 or engine == null:
		vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
		return
	var ci: CardInstance = engine.state.get_card_in_hand(selected_card_id)
	if ci == null:
		vfx.set_aim_arrow(false, Vector2.ZERO, Vector2.ZERO, UiTheme.COL_TARGET)
		return
	var cdef: Dictionary = gd.get_card(ci.card_id)
	var start_g: Vector2 = _hand.get_card_top_center_global(selected_card_id)
	var col: Color = UiTheme.element_color(engine.state.current_element)
	var preview: String = str(cdef.get("name", ""))
	if hover_tile >= 0:
		var tgt_k: String = _infer_target_kind(cdef)
		if tgt_k == "move_tile" and bool(engine.can_play_card(ci.instance_id, { "tile": hover_tile }).get("ok", false)):
			var tx: int = engine.state.tile_x(hover_tile)
			var ty: int = engine.state.tile_y(hover_tile)
			var old_min: int = 999
			var new_min: int = 999
			for ae: Dictionary in engine.state.get_alive_enemies():
				old_min = mini(old_min, GridSystem.enemy_distance_to_tile(engine.state, ae, engine.state.player_tile))
				new_min = mini(new_min, GridSystem.enemy_distance_to_tile(engine.state, ae, hover_tile))
			var fwd_s: String = " · 前压+25%伤!" if new_min < old_min else ""
			preview = "移至 (%d,%d)%s" % [tx, ty, fwd_s]
			col = UiTheme.COL_GOLD if new_min < old_min else UiTheme.COL_TARGET
		else:
			var occ: Dictionary = engine.state.get_entity_at_tile(hover_tile)
			if str(occ.get("kind", "")) == "enemy":
				var e: Dictionary = engine.state.get_enemy_by_uid(int(occ.get("uid", -1)))
				if not e.is_empty():
					var est: int = _estimate_card_damage(ci, e)
					var weak_s: String = " 弱点!" if str(e.get("weak", "")) == engine.state.current_element and str(cdef.get("scope", "")) != "universal" else ""
					var push_d: int = _estimate_push_pull(ci)
					var push_s: String = (" · 推%d" % push_d if push_d > 0 else (" · 拉%d" % absi(push_d) if push_d < 0 else ""))
					preview = "伤 %d%s%s" % [est, weak_s, push_s] if est > 0 else "%s%s" % [preview, push_s]
					col = UiTheme.COL_GOLD if weak_s != "" else UiTheme.COL_TARGET
	vfx.set_aim_arrow(true, start_g, end_global, col, preview)


func _estimate_card_damage(ci: CardInstance, enemy: Dictionary) -> int:
	var cdef: Dictionary = gd.get_card(ci.card_id)
	var scope: String = str(cdef.get("scope", "universal"))
	var elem: String = engine.state.current_element if scope != "universal" else "universal"
	var base: int = 0
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		if str(od.get("op", "")) == "damage":
			base += int(roundf(float(od.get("value", 0)))) * maxi(1, int(roundf(float(od.get("hits", 1)))))
	if base <= 0:
		return 0
	return engine.compute_damage(enemy, base, scope, elem, 100, 100, 100)


func _estimate_push_pull(ci: CardInstance) -> int:
	var cdef: Dictionary = gd.get_card(ci.card_id)
	var st: BattleState = engine.state
	var delta: int = 0
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		var op_n: String = str(od.get("op", ""))
		if op_n == "push":
			delta += int(roundf(float(od.get("value", 1))))
		elif op_n == "pull":
			delta -= int(roundf(float(od.get("value", 1))))
	if str(cdef.get("scope", "")) == "form":
		var by_e: Dictionary = cdef.get("by_element", {}) as Dictionary
		var br: Dictionary = by_e.get(st.current_element, {}) as Dictionary
		for bop_raw: Variant in (br.get("ops", []) as Array):
			var bod: Dictionary = bop_raw as Dictionary
			var bop_n: String = str(bod.get("op", ""))
			if bop_n == "push":
				delta += int(roundf(float(bod.get("value", 1))))
			elif bop_n == "pull":
				delta -= int(roundf(float(bod.get("value", 1))))
	return delta


func _focus_default_battle_control() -> void:
	var cvs: Array[CardView] = _hand.get_card_views()
	if not cvs.is_empty():
		cvs[0].grab_focus()
	elif _end_turn_btn != null:
		_end_turn_btn.grab_focus()


func _get_legal_target_tiles(ci: CardInstance) -> Array[int]:
	var out: Array[int] = []
	var cdef: Dictionary = gd.get_card(ci.card_id)
	var tgt_kind: String = _infer_target_kind(cdef)
	if tgt_kind == "enemy":
		for e: Dictionary in engine.state.get_alive_enemies():
			var chk: Dictionary = engine.can_play_card(ci.instance_id, { "enemy_uid": int(e.get("uid", -1)) })
			if bool(chk.get("ok", false)):
				var base_t: int = int(e.get("tile", 0))
				var sz_t: int = int(e.get("size_tiles", 1))
				for dt: int in range(sz_t):
					if not out.has(base_t + dt):
						out.append(base_t + dt)
	else:
		for t: int in range(engine.state.grid_size):
			var chk2: Dictionary = engine.can_play_card(ci.instance_id, { "tile": t })
			if bool(chk2.get("ok", false)):
				out.append(t)
	return out


func _infer_target_kind(cdef: Dictionary) -> String:
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		var op_n: String = str(od.get("op", ""))
		if op_n == "move_to_tile":
			return "move_tile"
		if op_n == "spawn_obstacle":
			return "empty_tile"
		if op_n == "place_tile" and str(od.get("target", "")) == "tile":
			return "tile"
		if op_n == "pull_to_center" and str(od.get("center", "target_tile")) == "target_tile":
			return "tile"
		if str(od.get("target", "")) == "enemy":
			return "enemy"
	return "enemy"


# ---------------------------------------------------------------------------
# Top unit info bar: player panel (left) + one row per enemy (right), avatar + name first
# ---------------------------------------------------------------------------

func _info_panel_style() -> StyleBoxFlat:
	var sb: StyleBoxFlat = UiTheme.make_box(Color(0.04, 0.06, 0.09, 0.84), Color(0.60, 0.46, 0.28, 0.80), 1, 6, 8, 5)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 6
	return sb


func _make_icon_rect(side: float, icon_id: String = "") -> TextureRect:
	var ir: TextureRect = TextureRect.new()
	ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ir.custom_minimum_size = Vector2(side, side)
	ir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ir.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if icon_id != "":
		ir.texture = ArtRegistry.get_icon_texture(icon_id)
	return ir


func _make_badged_icon(side: float, icon_id: String = "", rim_col: Color = Color(0.76, 0.62, 0.38, 0.72), tex_override: Texture2D = null) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb: StyleBoxFlat = UiTheme.make_box(Color(0.05, 0.08, 0.13, 0.92), rim_col, 1, 4, 2, 2)
	box.add_theme_stylebox_override("panel", sb)
	var ir: TextureRect = _make_icon_rect(side, icon_id)
	if tex_override != null:
		ir.texture = tex_override
	box.add_child(ir)
	box.set_meta("icon_rect", ir)
	return box


func _make_avatar_rect(side: float) -> TextureRect:
	var avatar_rect: TextureRect = TextureRect.new()
	avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_rect.custom_minimum_size = Vector2(side, side)
	avatar_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return avatar_rect


func _make_info_hp_bar(min_w: float, h: float, fill: Color) -> Array:
	var bar_wrap: Control = Control.new()
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_wrap.custom_minimum_size = Vector2(min_w, h)
	bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar: ProgressBar = ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", UiTheme.make_box(Color("#080B10"), Color("#6B5538"), 1, 3, 0, 0))
	bar.add_theme_stylebox_override("fill", UiTheme.make_box(fill, fill.lightened(0.20), 0, 3, 0, 0))
	bar_wrap.add_child(bar)
	var lbl: Label = _make_hud_lbl("", 10, Color("#FFFFFF"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_color_override("font_outline_color", Color("#020305"))
	lbl.add_theme_constant_override("outline_size", 4)
	bar_wrap.add_child(lbl)
	return [bar_wrap, bar, lbl]


func _build_unit_info_bar() -> void:
	# Left: player core panel (authoritative HP / shield / wrapping status pills — zero right clipping!)
	_ui_player_panel = PanelContainer.new()
	_ui_player_panel.name = "UnitInfoPlayer"
	_ui_player_panel.z_index = Z_TOP_HUD
	_ui_player_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_player_panel.clip_contents = true
	_ui_player_panel.anchor_left = 0.0
	_ui_player_panel.anchor_right = 0.0
	_ui_player_panel.offset_left = 10.0
	_ui_player_panel.offset_right = 382.0
	_ui_player_panel.offset_top = 48.0
	_ui_player_panel.offset_bottom = 160.0
	_ui_player_panel.add_theme_stylebox_override("panel", _info_panel_style())
	_battle_root.add_child(_ui_player_panel)

	var phb: HBoxContainer = HBoxContainer.new()
	phb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phb.add_theme_constant_override("separation", 8)
	_ui_player_panel.add_child(phb)
	_ui_player_avatar = _make_avatar_rect(64.0)
	phb.add_child(_ui_player_avatar)

	var pvb: VBoxContainer = VBoxContainer.new()
	pvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pvb.alignment = BoxContainer.ALIGNMENT_CENTER
	pvb.add_theme_constant_override("separation", 2)
	phb.add_child(pvb)
	var pname_hb: HBoxContainer = HBoxContainer.new()
	pname_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pname_hb.add_theme_constant_override("separation", 5)
	pvb.add_child(pname_hb)
	var elem_badge: PanelContainer = _make_badged_icon(16.0, "elem_kinetic", UiTheme.COL_GOLD)
	_ui_player_elem_icon = elem_badge.get_meta("icon_rect") as TextureRect
	pname_hb.add_child(elem_badge)
	_ui_player_name = _make_hud_lbl("417", 13, UiTheme.COL_GOLD)
	_ui_player_name.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_ui_player_name.clip_text = true
	_ui_player_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui_player_name.custom_minimum_size = Vector2(60.0, 0.0)
	pname_hb.add_child(_ui_player_name)
	var hp_parts: Array = _make_info_hp_bar(120.0, 15.0, Color("#248C66"))
	pvb.add_child(hp_parts[0] as Control)
	_ui_player_hp_bar = hp_parts[1] as ProgressBar
	_ui_player_hp_lbl = hp_parts[2] as Label
	_ui_player_stats_lbl = _make_hud_lbl("", 10, UiTheme.COL_TEXT)
	_ui_player_stats_lbl.clip_text = true
	_ui_player_stats_lbl.custom_minimum_size = Vector2(60.0, 0.0)
	pvb.add_child(_ui_player_stats_lbl)

	# Auto-wrapping compact rounded status capsule flow (0 right-edge text clipping even with 5+ statuses!)
	_ui_player_status_flow = HFlowContainer.new()
	_ui_player_status_flow.name = "PlayerStatusFlow"
	_ui_player_status_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_player_status_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui_player_status_flow.add_theme_constant_override("h_separation", 4)
	_ui_player_status_flow.add_theme_constant_override("v_separation", 2)
	pvb.add_child(_ui_player_status_flow)

	# Kept synchronized (hidden) as canonical aggregated status readout for automated inspection
	_ui_player_status_icons = HBoxContainer.new()
	_ui_player_status_icons.visible = false
	pvb.add_child(_ui_player_status_icons)
	_ui_player_status_lbl = _make_hud_lbl("", 10, UiTheme.COL_MUTED)
	_ui_player_status_lbl.visible = false
	pvb.add_child(_ui_player_status_lbl)

	# Right: enemy roster (one row per enemy)
	_ui_enemy_panel = PanelContainer.new()
	_ui_enemy_panel.name = "UnitInfoEnemies"
	_ui_enemy_panel.z_index = Z_TOP_HUD
	_ui_enemy_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_enemy_panel.clip_contents = true
	_ui_enemy_panel.anchor_left = 1.0
	_ui_enemy_panel.anchor_right = 1.0
	_ui_enemy_panel.offset_left = -376.0
	_ui_enemy_panel.offset_right = -10.0
	_ui_enemy_panel.offset_top = 48.0
	_ui_enemy_panel.offset_bottom = 160.0
	_ui_enemy_panel.add_theme_stylebox_override("panel", _info_panel_style())
	_battle_root.add_child(_ui_enemy_panel)
	_ui_enemy_rows = VBoxContainer.new()
	_ui_enemy_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_enemy_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_ui_enemy_rows.add_theme_constant_override("separation", 4)
	_ui_enemy_panel.add_child(_ui_enemy_rows)


func _make_status_capsule(txt: String, icon_id: String, accent: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.06, 0.09, 0.14, 0.92), Color(accent.r, accent.g, accent.b, 0.78), 1, 5, 4, 1))
	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 3)
	pill.add_child(hb)
	if icon_id != "":
		var ir: TextureRect = _make_icon_rect(12.0, icon_id)
		hb.add_child(ir)
	var lbl: Label = _make_hud_lbl(txt, 9, accent.lerp(Color.WHITE, 0.42))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)
	return pill


func _refresh_unit_info_bar() -> void:
	if engine == null or _ui_player_panel == null:
		return
	var st: BattleState = engine.state
	var core: Dictionary = gd.get_starter_core(st.starter_core_id)
	var el_col: Color = UiTheme.element_color(st.current_element)
	_ui_player_avatar.texture = ArtRegistry.get_unit_avatar("player", "417")
	if _ui_player_elem_icon != null:
		_ui_player_elem_icon.texture = ArtRegistry.get_element_icon(st.current_element)
	_ui_player_name.text = "417 · %s" % str(core.get("name", st.starter_core_id))
	_ui_player_name.add_theme_color_override("font_color", el_col.lerp(UiTheme.COL_GOLD, 0.45))
	_ui_player_hp_bar.max_value = float(maxi(1, st.player_max_hp))
	_ui_player_hp_bar.value = float(st.player_hp)
	_ui_player_hp_lbl.text = "%d / %d" % [st.player_hp, st.player_max_hp]
	var row_n: Array[String] = ["后排", "中排", "前排"]
	var pyy: int = clampi(st.tile_y(st.player_tile), 0, 2)
	_ui_player_stats_lbl.text = "盾 %d%s · 过载 %d%% · 闪避 %d · 站位(%d,%d)%s" % [
		st.player_shield, "(禁)" if st.shield_blocked_until_turn_start else "",
		int(floor(float(st.overload) / 100.0)), st.player_dodge,
		st.tile_x(st.player_tile), pyy, row_n[pyy],
	]
	var parts: Array[String] = ["%s相" % UiTheme.element_cn(st.current_element)]
	var capsules: Array[Dictionary] = [
		{ "txt": "%s相" % UiTheme.element_cn(st.current_element), "icon": "elem_" + st.current_element, "col": el_col },
	]
	if st.active_phase_bonus != "":
		var pb_txt: String = "相变:%s" % UiTheme.phase_bonus_cn(st.active_phase_bonus)
		parts.append(pb_txt)
		capsules.append({ "txt": pb_txt, "icon": "elem_" + st.current_element, "col": UiTheme.COL_GOLD })
	if st.element_lock_turns > 0:
		var lk_txt: String = "元素锁定%dT" % st.element_lock_turns
		parts.append(lk_txt)
		capsules.append({ "txt": lk_txt, "icon": "stat_resist", "col": UiTheme.COL_MUTED })
	if st.in_overdrive:
		parts.append("失控狂暴")
		capsules.append({ "txt": "失控狂暴", "icon": "stat_overload", "col": UiTheme.COL_OVERDRIVE })
	for sk: Variant in st.player_statuses.keys():
		var sk_s: String = str(sk)
		var sdict: Dictionary = st.player_statuses[sk] as Dictionary
		var st_cn: String = UiTheme.status_cn(sk_s, sdict)
		parts.append(st_cn)
		var ic_id: String = UiTheme.status_icon_id(sk_s)
		var scol: Color = UiTheme.COL_THERMAL if sk_s.contains("burn") or sk_s.contains("thermal") else (Color("#A78BFA") if sk_s == "emp_vuln" else UiTheme.COL_KINETIC)
		capsules.append({ "txt": st_cn, "icon": ic_id, "col": scol })
	if _ui_player_status_flow != null:
		for ch_c: Node in _ui_player_status_flow.get_children():
			_ui_player_status_flow.remove_child(ch_c)
			ch_c.queue_free()
		for cap: Dictionary in capsules:
			_ui_player_status_flow.add_child(_make_status_capsule(str(cap["txt"]), str(cap["icon"]), cap["col"] as Color))
	_ui_player_status_lbl.text = " · ".join(parts)

	# Enemy rows (rebuilt each refresh; at most 3 fit the 112 px band)
	for ch: Node in _ui_enemy_rows.get_children():
		_ui_enemy_rows.remove_child(ch)
		ch.queue_free()
	_ui_enemy_row_refs = []
	var shown: int = 0
	for e: Dictionary in st.get_alive_enemies():
		if shown >= 3:
			break
		shown += 1
		_ui_enemy_rows.add_child(_build_enemy_info_row(st, e))


func _build_enemy_info_row(st: BattleState, e: Dictionary) -> HBoxContainer:
	var eid: String = str(e.get("enemy_id", ""))
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0.0, 32.0)
	var av: TextureRect = _make_avatar_rect(32.0)
	av.texture = ArtRegistry.get_unit_avatar("enemy", eid)
	row.add_child(av)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	row.add_child(vb)

	var l1: HBoxContainer = HBoxContainer.new()
	l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l1.add_theme_constant_override("separation", 4)
	vb.add_child(l1)
	var name_lbl: Label = _make_hud_lbl(str(e.get("name", eid)), 11, Color("#F7E6D8"))
	name_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	name_lbl.clip_text = true
	name_lbl.custom_minimum_size = Vector2(64.0, 0.0)
	l1.add_child(name_lbl)
	var wr: Array[String] = []
	var weak: String = str(e.get("weak", ""))
	var resist: String = str(e.get("resist", ""))
	if weak != "":
		l1.add_child(_make_badged_icon(14.0, "stat_weak", UiTheme.element_color(weak).lerp(Color.WHITE, 0.25)))
		wr.append("弱%s" % UiTheme.element_cn(weak).left(1))
	if resist != "":
		l1.add_child(_make_badged_icon(14.0, "stat_resist", Color("#94A3B8")))
		wr.append("抗%s" % UiTheme.element_cn(resist).left(1))
	var wr_lbl: Label = _make_hud_lbl(" ".join(wr), 10, UiTheme.element_color(weak).lerp(Color.WHITE, 0.20) if weak != "" else UiTheme.COL_MUTED)
	l1.add_child(wr_lbl)
	var e_sts: Dictionary = e.get("statuses", {}) as Dictionary
	if e_sts.has("burn"):
		l1.add_child(_make_badged_icon(14.0, "stat_burn", UiTheme.COL_THERMAL))
	if e_sts.has("weaken"):
		l1.add_child(_make_badged_icon(14.0, "stat_weak", Color("#FCD34D")))
	var intent_kind: String = _enemy_intent_kind(st, e)
	var intent_rim: Color = Color("#FF6B63") if intent_kind == "attack" else (UiTheme.COL_GOLD if intent_kind == "pursuit" or intent_kind == "hazard" else UiTheme.COL_KINETIC)
	var intent_badge: PanelContainer = _make_badged_icon(16.0, "", intent_rim, ArtRegistry.get_intent_icon(intent_kind))
	var intent_lbl: Label = _make_hud_lbl(_enemy_intent_text(st, e), 10, Color("#FECACA"))
	intent_lbl.clip_text = true
	intent_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intent_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	intent_lbl.custom_minimum_size = Vector2(40.0, 0.0)
	l1.add_child(intent_lbl)
	l1.add_child(intent_badge)

	var hp_parts: Array = _make_info_hp_bar(100.0, 14.0, Color("#B92D36"))
	vb.add_child(hp_parts[0] as Control)
	var bar: ProgressBar = hp_parts[1] as ProgressBar
	var hp_lbl: Label = hp_parts[2] as Label
	bar.max_value = float(maxi(1, int(e.get("max_hp", 1))))
	bar.value = float(int(e.get("hp", 0)))
	var sh: int = int(e.get("shield", 0))
	hp_lbl.text = "%d / %d%s" % [int(e.get("hp", 0)), int(e.get("max_hp", 1)), ("  盾 %d" % sh) if sh > 0 else ""]
	_ui_enemy_row_refs.append({ "uid": int(e.get("uid", -1)), "avatar": av, "name": name_lbl, "intent": intent_lbl, "hp": hp_lbl, "bar": bar })
	return row


func _enemy_intent_kind(_st: BattleState, e: Dictionary) -> String:
	if bool(e.get("planned_pursuit", false)):
		return "pursuit"
	var edef: Dictionary = gd.get_enemy(str(e.get("enemy_id", "")))
	var acts: Array = edef.get("actions", []) as Array
	if acts.is_empty():
		return "special"
	var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
	var admg: int = int(roundf(float(act.get("damage", 0))))
	var ash: int = int(roundf(float(act.get("self_shield", 0))))
	var places_hazard: bool = (str(act.get("place_tile", "")) != "" or str(act.get("tile_id", "")) != "")
	if admg > 0:
		return "hazard" if (bool(act.get("friendly_fire", false)) or places_hazard) else "attack"
	if ash > 0:
		return "defend"
	if places_hazard:
		return "hazard"
	return "special"


func _enemy_intent_text(st: BattleState, e: Dictionary) -> String:
	if bool(e.get("planned_pursuit", false)):
		var p_steps: int = int(e.get("planned_pursuit_steps", 1))
		var p_sh: int = int(e.get("planned_pursuit_shield", 0))
		return "前压%d格 +盾%d" % [p_steps, p_sh] if p_sh > 0 else "前压%d格" % p_steps
	var edef: Dictionary = gd.get_enemy(str(e.get("enemy_id", "")))
	var acts: Array = edef.get("actions", []) as Array
	if acts.is_empty():
		return "待机"
	var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
	var nm: String = str(act.get("name", "行动"))
	var admg: int = int(roundf(float(act.get("damage", 0))))
	if admg > 0:
		admg = int(floor(float(admg * st.enemy_dmg_mult_pct) / 100.0))
		if (e.get("statuses", {}) as Dictionary).has("weaken"):
			admg = int(floor(float(admg * 70) / 100.0))
		if st.in_overdrive:
			admg = int(floor(float(admg * 200) / 100.0))
		return "攻%d %s" % [admg, nm]
	var ash: int = int(roundf(float(act.get("self_shield", 0))))
	if ash > 0:
		return "盾+%d %s" % [ash, nm]
	return nm


func _notify_survive_cleared_if_any(evs: Array[Dictionary]) -> void:
	for ev: Dictionary in evs:
		if str(ev.get("type", "")) == "survive_cleared":
			var msg: String = str(ev.get("message", "清理队已停，闸门仍在充能"))
			_show_transient_headline(msg, 3.0, false)
			return


func _reason_cn(reason: String) -> String:
	match reason:
		"no_ep", "not_enough_ep":
			return "EP 不足"
		"player_anchored":
			return "锚定中无法位移"
		"wrong_element":
			return "主元素不符"
		"element_locked":
			return "元素锁定中"
		"same_element":
			return "已是当前元素"
		"out_of_range":
			return "目标超出射程"
		"tile_occupied":
			return "目标格已被占用"
		"no_target":
			return "无合法目标"
		"max_discard":
			return "最多弃 2 张"
		"discard_not_in_hand":
			return "弃牌不在手牌中"
		"not_found":
			return "卡牌不存在"
		_:
			return reason
