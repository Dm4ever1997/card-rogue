class_name WindowFit
extends RefCounted
## Opens the main window at a comfortable LOGICAL size on HiDPI (Retina) screens.
## Godot sizes macOS windows in physical pixels, so a 1280x720 window on a 2x screen
## shows up as only 640x360 points. We scale by the screen factor and clamp to the
## usable screen area (keeping 16:9), then centre the window.

const TARGET_LOGICAL: Vector2i = Vector2i(1280, 720)
const MAX_USABLE_FRACTION: float = 0.92


static func fit_main_window(win: Window) -> void:
	if win == null or DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return
	# Respect an explicit --resolution / fullscreen request from the command line.
	for a: String in OS.get_cmdline_args():
		if a == "--resolution" or a.begins_with("--resolution=") or a == "--fullscreen" or a == "-f" or a == "--maximized" or a == "-m":
			return
	if win.mode != Window.MODE_WINDOWED:
		return
	var screen: int = win.current_screen
	var scale: float = maxf(1.0, DisplayServer.screen_get_scale(screen))
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var target: Vector2 = Vector2(TARGET_LOGICAL) * scale
	if usable.size.x > 0 and usable.size.y > 0:
		var max_sz: Vector2 = Vector2(usable.size) * MAX_USABLE_FRACTION
		var k: float = minf(1.0, minf(max_sz.x / target.x, max_sz.y / target.y))
		target *= k
	var new_size: Vector2i = Vector2i(roundi(target.x), roundi(target.y))
	if new_size.x <= win.size.x and new_size.y <= win.size.y:
		return
	win.size = new_size
	if usable.size.x > 0 and usable.size.y > 0:
		win.position = usable.position + Vector2i((Vector2(usable.size - new_size) * 0.5).floor())
