extends CanvasLayer
## Everything drawn over the game: the in-game readouts, the tilt stick and all menu screens.
## Buttons report back through the "chosen" signal.

signal chosen(action: String, value: int)

const Data := preload("res://level_data.gd")
const Quality := preload("res://quality.gd")
const PINK := Color("ff2d95")
const CYAN := Color("35e8ff")
const GOLD := Color("ffd23d")

class StickView extends Control:
	var origin := Vector2.ZERO
	var knob := Vector2.ZERO
	var active := false

	func _draw() -> void:
		if active:
			draw_arc(origin, 110.0, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 5.0)
			draw_circle(origin + knob * 110.0, 40.0, Color(1, 1, 1, 0.45))


class Stars extends Control:
	var count := 0
	var radius := 14.0

	func _draw() -> void:
		for i in 3:
			var centre := Vector2(size.x * 0.5 + (i - 1) * radius * 2.4, size.y * 0.5)
			var points := PackedVector2Array()
			for k in 10:
				points.append(centre + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * (radius if k % 2 == 0 else radius * 0.45))
			draw_colored_polygon(points, Color("ffd23d") if i < count else Color(1, 1, 1, 0.16))


var stick_view: StickView
var play_box: Control
var title_label: Label
var time_label: Label
var gem_label: Label
var message_label: Label
var speed_label: Label
var pause_button: Button
var retry_button: Button
var gap_label: Label             # ahead of or behind the best run
var _gap_left: float = 0.0
var fps_label: Label
var quality: Quality
var version: String = FileAccess.get_file_as_string("res://version.txt").strip_edges()
var on_title: bool = false
var _frames: int = 0
var _elapsed: float = 0.0
var _slowest: float = 0.0
var screen: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	play_box = _full(Control.new())
	add_child(play_box)
	stick_view = StickView.new()
	play_box.add_child(_full(stick_view))
	title_label = _readout(HORIZONTAL_ALIGNMENT_LEFT, 27)
	time_label = _readout(HORIZONTAL_ALIGNMENT_CENTER, 54)
	gem_label = _readout(HORIZONTAL_ALIGNMENT_RIGHT, 34)
	speed_label = _readout(HORIZONTAL_ALIGNMENT_LEFT, 40)
	speed_label.offset_top = 78.0
	message_label = _readout(HORIZONTAL_ALIGNMENT_CENTER, 72)
	_full(message_label)
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_button = _button("Pause", "pause", 0, CYAN, Vector2(130, 60), 26)
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.position += Vector2(-154, 78)
	play_box.add_child(pause_button)
	retry_button = _button("Retry", "again", 0, PINK, Vector2(130, 60), 26)
	retry_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	retry_button.position += Vector2(-154, 154)
	retry_button.mouse_filter = Control.MOUSE_FILTER_IGNORE      # main.gd checks it, so that any finger can press it
	play_box.add_child(retry_button)
	gap_label = _readout(HORIZONTAL_ALIGNMENT_CENTER, 42)
	gap_label.offset_top = 92.0
	play_box.hide()
	fps_label = _text("v" + version, 24, Color("5dff7a"))
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	fps_label.position += Vector2(20, -50)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.z_index = 10                             # stays on top of the menus
	add_child(fps_label)
	quality = Quality.new()
	add_child(quality)


## Frames a second, and what the slowest single frame would come to: that one is the stutter you feel.
func _process(delta: float) -> void:
	_frames += 1
	_elapsed += delta
	if _gap_left > 0.0 and not get_tree().paused:
		_gap_left -= delta
		if _gap_left <= 0.0:
			gap_label.text = ""
	_slowest = maxf(_slowest, delta)
	if _elapsed >= 0.5:
		fps_label.text = "v%s   %d fps   low %d   sharpness %d%%   screen %d Hz" % [version, roundi(_frames / _elapsed), roundi(1.0 / _slowest), roundi(quality.scale * 100.0), roundi(quality.screen_hz)]
		_frames = 0
		_elapsed = 0.0
		_slowest = 0.0


# ---------------------------------------------------------------- screens

func show_play(can_retry: bool) -> void:
	_clear()
	retry_button.visible = can_retry
	play_box.show()


func show_title(muted: bool, best_rush: int, best_endless: int, best_run: float, newer: String) -> void:
	var box := _open(0.25)
	on_title = true
	box.add_child(_text("MARBLE DRIFT", 84, PINK))
	box.add_child(_text("Tilt the world. Mind the edge.", 30, Color.WHITE))
	box.add_child(_gap(350))
	if newer != "":
		box.add_child(_button("Update ready: load v" + newer, "update", 0, Color.WHITE, Vector2(560, 72), 30))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(_button("Adventure", "select", 0, PINK, Vector2(272, 92), 36))
	row.add_child(_button("Full run\n" + ("best " + clock_text(best_run) if best_run > 0.0 else "all %d courses" % Data.COURSES.size()), "run", 0, Color("b06bff"), Vector2(272, 92), 26))
	box.add_child(row)
	box.add_child(_button("Gem Rush" + ("   best %d" % best_rush if best_rush > 0 else ""), "rush", 0, GOLD))
	box.add_child(_button("Endless" + ("   best %d m" % best_endless if best_endless > 0 else ""), "endless", 0, CYAN))
	box.add_child(_button("Party: pass the phone", "party", 0, Color("5dff7a")))
	box.add_child(_button("Sound: off" if muted else "Sound: on", "mute", 0, Color("8a8fd0"), Vector2(560, 72), 30))


func show_select(stars: Array, unlocked: int) -> void:
	var box := _open(0.72)
	var total := 0
	for count in stars:
		total += count
	box.add_child(_text("Choose a course", 52, Color.WHITE))
	box.add_child(_text("%d of %d stars" % [total, Data.COURSES.size() * 3], 30, GOLD))
	for world in Data.WORLDS.size():
		var h: Vector3 = Data.WORLDS[world]["horizon"]
		var color := Color(h.x, h.y, h.z).lerp(Color.WHITE, 0.3)
		box.add_child(_text(Data.WORLDS[world]["name"], 34, color))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 12)
		box.add_child(grid)
		for i in range(world * Data.PER_WORLD, (world + 1) * Data.PER_WORLD):
			var open := i <= unlocked
			var button := _button("%d  %s\n " % [i + 1, Data.COURSES[i]["name"]] if open else "%d  Locked" % (i + 1), "course", i, color, Vector2(316, 104), 26)
			button.disabled = not open
			grid.add_child(button)
			if open:
				var row := Stars.new()
				row.count = stars[i]
				row.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.add_child(row)
				row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				row.offset_top = -44
				row.offset_bottom = -8
	box.add_child(_button("Back", "title", 0, Color("8a8fd0"), Vector2(560, 72), 30))


## "stars" below zero hides the star row (used by the challenge modes).
func show_result(title: String, lines: Array, stars: int, has_next: bool) -> void:
	var box := _open(0.6)
	box.add_child(_text(title, 64, PINK))
	if stars >= 0:
		var row := Stars.new()
		row.count = stars
		row.radius = 46.0
		row.custom_minimum_size = Vector2(560, 120)
		box.add_child(row)
	for line in lines:
		box.add_child(_text(line, 34, Color.WHITE))
	box.add_child(_gap(30))
	if has_next:
		box.add_child(_button("Next course", "next", 0, PINK))
	box.add_child(_button("Play again", "retry", 0, CYAN))
	box.add_child(_button("Menu", "title", 0, Color("8a8fd0")))


func show_party(players: int) -> void:
	var box := _open(0.72)
	box.add_child(_text("Party", 72, Color("5dff7a")))
	box.add_child(_text("One phone, three rounds.\nPass it on after every turn.", 32, Color.WHITE))
	box.add_child(_gap(20))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	for count in [2, 3, 4]:
		row.add_child(_button("%d players" % count, "players", count, Color("5dff7a") if count == players else Color("4a4f80"), Vector2(178, 84), 28))
	box.add_child(_gap(20))
	box.add_child(_button("Comet Drop", "party_comet", 0, PINK))
	box.add_child(_text("Fly off the ramp, steer, stop on the bullseye", 26, Color.WHITE))
	box.add_child(_button("Gem Grab", "party_gems", 0, GOLD))
	box.add_child(_text("Most gems in 25 seconds", 26, Color.WHITE))
	box.add_child(_gap(20))
	box.add_child(_button("Back", "title", 0, Color("8a8fd0"), Vector2(560, 72), 30))


## Between turns: what just happened, the scores, and whose turn it is. next < 0 means the game is over.
func show_turn(title: String, scores: Array, next: int, hint: String) -> void:
	var box := _open(0.72)
	box.add_child(_text(title, 60, Color("5dff7a")))
	box.add_child(_gap(16))
	for i in scores.size():
		box.add_child(_text("Player %d     %d" % [i + 1, scores[i]], 40, GOLD if scores[i] == scores.max() and scores[i] > 0 else Color.WHITE))
	box.add_child(_gap(16))
	if next >= 0:
		box.add_child(_text(hint, 30, Color.WHITE))
		box.add_child(_button("Player %d: go!" % (next + 1), "turn", 0, PINK))
	else:
		box.add_child(_button("Play again", "party", 0, PINK))
	box.add_child(_button("Menu", "title", 0, Color("8a8fd0")))


func show_pause(muted: bool, can_restart: bool, ghost: bool, in_run: bool) -> void:
	var box := _open(0.6)
	box.add_child(_text("Paused", 64, Color.WHITE))
	box.add_child(_gap(30))
	box.add_child(_button("Resume", "resume", 0, PINK))
	if can_restart:
		box.add_child(_button("Restart full run" if in_run else "Restart", "retry", 0, CYAN))
	box.add_child(_button("Ghost: on" if ghost else "Ghost: off", "ghost", 0, Color("8a8fd0")))
	box.add_child(_button("Sound: off" if muted else "Sound: on", "mute", 0, Color("8a8fd0")))
	box.add_child(_button("Speed test", "speed", 0, Color("8a8fd0")))
	box.add_child(_button("Menu", "title", 0, Color("8a8fd0")))


func show_testing() -> void:
	_clear()
	play_box.hide()


func show_speed(lines: Array) -> void:
	var box := _open(0.75)
	box.add_child(_text("Speed test", 60, CYAN))
	box.add_child(_text("Time per frame, lower is faster. v%s" % version, 28, Color.WHITE))
	box.add_child(_gap(16))
	for line in lines:
		box.add_child(_text(line, 34, Color.WHITE))
	box.add_child(_gap(16))
	box.add_child(_button("Back", "back_to_pause", 0, PINK))


## Hundredths of a second, with minutes when there are any.
static func clock_text(seconds: float) -> String:
	var hundredths := int(seconds * 100.0 + 0.01)
	if hundredths < 6000:
		return "%d.%02d" % [hundredths / 100, hundredths % 100]
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


static func gap_text(gap: float) -> String:
	return ("+" if gap >= 0.0 else "-") + clock_text(absf(gap))


## Shows for a moment how far ahead (green) or behind (red) the player is.
func show_gap(gap: float) -> void:
	_say(gap_text(gap), Color("5dff7a") if gap < 0.0 else Color("ff4d5e"), 2.0)


func show_hurry(seconds: int) -> void:
	_say("%d left" % seconds, GOLD, 0.3)


func _say(text: String, color: Color, seconds: float) -> void:
	gap_label.text = text
	gap_label.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.25))
	gap_label.add_theme_color_override("font_outline_color", color.darkened(0.7))
	_gap_left = seconds


func over_button(button: Button, point: Vector2) -> bool:
	return screen == null and play_box.visible and button.visible and button.get_global_rect().grow(12.0).has_point(point)


## True when a touch here belongs to a menu or the pause button, not to the tilt stick.
func blocks(point: Vector2) -> bool:
	return screen != null or not play_box.visible or over_button(pause_button, point) or over_button(retry_button, point)


func set_stick(active: bool, origin: Vector2, knob: Vector2) -> void:
	stick_view.active = active
	stick_view.origin = origin
	stick_view.knob = knob
	stick_view.queue_redraw()


# ---------------------------------------------------------------- pieces

func _clear() -> void:
	on_title = false
	if screen != null:
		screen.queue_free()
		screen = null


func _open(dim: float) -> VBoxContainer:
	_clear()
	play_box.hide()
	set_stick(false, Vector2.ZERO, Vector2.ZERO)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.0, 0.05, dim)
	screen = _full(shade)
	add_child(screen)
	var centre := CenterContainer.new()
	screen.add_child(_full(centre))
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	centre.add_child(box)
	return box


func _full(control: Control) -> Control:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not control is ColorRect:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.45))
	label.add_theme_color_override("font_outline_color", color.darkened(0.55))
	label.add_theme_constant_override("outline_size", maxi(6, roundi(font_size * 0.18)))
	return label


func _readout(alignment: HorizontalAlignment, font_size: int) -> Label:
	var label := _text("", font_size, PINK)
	label.horizontal_alignment = alignment
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 24.0
	label.offset_right = -24.0
	label.offset_top = 20.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_box.add_child(label)
	return label


func _button(text: String, action: String, value: int, color: Color, size := Vector2(560, 92), font_size := 38) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = size
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		var strength: float = {"normal": 0.22, "hover": 0.32, "pressed": 0.6, "disabled": 0.06}[state]
		style.bg_color = Color(0.03, 0.02, 0.09).lerp(color, strength)
		style.bg_color.a = 0.88
		style.border_color = color if state != "disabled" else Color(1, 1, 1, 0.14)
		style.set_border_width_all(3)
		style.set_corner_radius_all(16)
		if state != "disabled":
			style.shadow_color = Color(color, 0.28)
			style.shadow_size = 10
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(func() -> void: chosen.emit(action, value))
	return button
