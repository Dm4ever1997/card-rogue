class_name PrologueTheme
extends RefCounted

# Commercial Deep-Navy & Brushed-Gold Palette (Prologue《断光》)
const COL_NAVY_DEEP: Color = Color("#0C1320")
const COL_NAVY_MID: Color = Color("#141E30")
const COL_NAVY_CARD: Color = Color("#1A263C")
const COL_NAVY_HOVER: Color = Color("#22324F")
const COL_GOLD: Color = Color("#D4A853")
const COL_GOLD_BRIGHT: Color = Color("#F0C975")
const COL_GOLD_DIM: Color = Color("#6E5A36")
const COL_TEXT: Color = Color("#EDF2F7")
const COL_TEXT_WARM: Color = Color("#F8F1E1")
const COL_MUTED: Color = Color("#94A3B8")
const COL_CYAN: Color = Color("#38BDF8")
const COL_AMBER: Color = Color("#F59E0B")
const COL_RED: Color = Color("#E06C75")
const COL_GREEN: Color = Color("#34D399")
const COL_CRT_BG: Color = Color("#061411")
const COL_CRT_TEXT: Color = Color("#5CE6A0")
const COL_CRT_BORDER: Color = Color("#2FA676")

# Wave 2 commercial map icons (128x128 RGBA with mipmaps)
const MAP_ICON_PATHS: Dictionary = {
	"player": "res://assets/icons/map_player.png",
	"objective": "res://assets/icons/map_quest.png",
	"quest": "res://assets/icons/map_quest.png",
	"portal_open": "res://assets/icons/map_door.png",
	"portal_locked": "res://assets/icons/map_door.png",
	"door": "res://assets/icons/map_door.png",
	"elevator": "res://assets/icons/map_elevator.png",
	"k7": "res://assets/icons/map_k7.png",
	"clue": "res://assets/icons/map_clue.png",
	"puzzle": "res://assets/icons/map_clue.png",
	"battle_optional": "res://assets/icons/map_battle.png",
	"battle": "res://assets/icons/map_battle.png",
	"shop": "res://assets/icons/map_shop.png",
}

static var _tex_cache: Dictionary[String, Texture2D] = {}


static func load_tex_optional(rel_path: String) -> Texture2D:
	var full: String = rel_path if rel_path.begins_with("res://") else ("res://assets/prologue/" + rel_path)
	if _tex_cache.has(full):
		return _tex_cache[full]
	if not ResourceLoader.exists(full) and not FileAccess.file_exists(full):
		return null
	return load_tex(rel_path)


static func load_map_icon(slot_key: String) -> Texture2D:
	var rel: String = str(MAP_ICON_PATHS.get(slot_key, ""))
	if rel == "":
		return null
	return load_tex_optional(rel)


static func load_branding(file_name: String) -> Texture2D:
	if file_name == "":
		return null
	return load_tex_optional("res://assets/branding/" + file_name)


static func load_tex(rel_path: String) -> Texture2D:
	var full: String = rel_path if rel_path.begins_with("res://") else ("res://assets/prologue/" + rel_path)
	if _tex_cache.has(full):
		return _tex_cache[full]
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = ResourceLoader.load(full) as Texture2D
	if tex == null and FileAccess.file_exists(full):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(full))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[full] = tex
	return tex


static func load_portrait(portrait_id: String) -> Texture2D:
	if portrait_id == "":
		return null
	return load_tex("portraits/%s.png" % portrait_id)


static func load_avatar(avatar_id: String) -> Texture2D:
	if avatar_id == "":
		return null
	return load_tex("avatars/%s.png" % avatar_id)


static func load_sprite(sprite_file: String) -> Texture2D:
	if sprite_file == "":
		return null
	return load_tex("sprites/%s" % sprite_file)


static func load_prop(prop_file: String) -> Texture2D:
	if prop_file == "":
		return null
	return load_tex("props/%s" % prop_file)


static func load_icon(icon_name: String) -> Texture2D:
	if icon_name == "":
		return null
	return load_tex("icons/%s.png" % icon_name)


static func clear_cache() -> void:
	_tex_cache.clear()


static func make_panel(
	bg: Color = Color(0.047, 0.075, 0.125, 0.95),
	border: Color = COL_GOLD,
	border_w: int = 1,
	radius: int = 8,
	pad_h: int = 14,
	pad_v: int = 10
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.border_width_top = maxi(border_w, 2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0.0, 3.0)
	return sb


static func make_button(
	bg: Color,
	border: Color,
	radius: int = 6,
	pad_h: int = 14,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


static func make_pill(bg: Color, border: Color, pad_h: int = 10, pad_v: int = 4) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


static func build_theme() -> Theme:
	var th: Theme = Theme.new()
	var reg: Font = UiTheme.get_ui_font()
	var bld: Font = UiTheme.get_ui_font_bold()
	th.default_font = reg
	th.default_font_size = 16
	th.set_font("font", "Button", bld)
	th.set_font("font", "Label", reg)
	th.set_font("font", "LineEdit", reg)

	th.set_color("font_color", "Label", COL_TEXT)
	th.set_color("font_color", "Button", COL_TEXT_WARM)
	th.set_color("font_hover_color", "Button", Color("#FFF8E8"))
	th.set_color("font_pressed_color", "Button", COL_GOLD_BRIGHT)
	th.set_color("font_focus_color", "Button", COL_GOLD_BRIGHT)
	th.set_color("font_disabled_color", "Button", Color("#5B677A"))

	th.set_stylebox("panel", "PanelContainer", make_panel())
	th.set_stylebox("normal", "Button", make_button(COL_NAVY_CARD, COL_GOLD_DIM))
	th.set_stylebox("hover", "Button", make_button(COL_NAVY_HOVER, COL_GOLD_BRIGHT))
	th.set_stylebox("pressed", "Button", make_button(Color("#2B3B58"), COL_GOLD_BRIGHT))
	th.set_stylebox("focus", "Button", make_button(COL_NAVY_HOVER, COL_GOLD))
	th.set_stylebox("disabled", "Button", make_button(Color("#0F1623"), Color("#2D3A4F")))

	var le_normal: StyleBoxFlat = make_button(Color("#0A101B"), COL_GOLD_DIM, 6, 12, 8)
	var le_focus: StyleBoxFlat = make_button(Color("#0E1726"), COL_GOLD_BRIGHT, 6, 12, 8)
	th.set_stylebox("normal", "LineEdit", le_normal)
	th.set_stylebox("focus", "LineEdit", le_focus)
	th.set_color("font_color", "LineEdit", COL_TEXT_WARM)
	th.set_color("font_placeholder_color", "LineEdit", COL_MUTED)
	th.set_color("caret_color", "LineEdit", COL_GOLD_BRIGHT)

	var sb_track: StyleBoxFlat = make_button(Color("#0B111C"), COL_GOLD_DIM, 4, 2, 2)
	var sb_fill: StyleBoxFlat = make_button(COL_GOLD, COL_GOLD_BRIGHT, 4, 2, 2)
	th.set_stylebox("slider", "HSlider", sb_track)
	th.set_stylebox("grabber_area", "HSlider", sb_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", sb_fill)
	return th


static func style_primary_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button(Color("#243554"), COL_GOLD, 6, 18, 10))
	btn.add_theme_stylebox_override("hover", make_button(Color("#324A72"), COL_GOLD_BRIGHT, 6, 18, 10))
	btn.add_theme_stylebox_override("pressed", make_button(Color("#3F5B88"), COL_GOLD_BRIGHT, 6, 18, 10))
	btn.add_theme_stylebox_override("focus", make_button(Color("#324A72"), COL_GOLD_BRIGHT, 6, 18, 10))
	btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT)


static func style_danger_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button(Color("#381822"), COL_RED, 6, 16, 9))
	btn.add_theme_stylebox_override("hover", make_button(Color("#4F202E"), Color("#F59AA2"), 6, 16, 9))
	btn.add_theme_stylebox_override("pressed", make_button(Color("#662637"), Color("#F59AA2"), 6, 16, 9))
	btn.add_theme_color_override("font_color", Color("#FCE8EA"))
