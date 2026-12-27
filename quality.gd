extends Node
## Finds the sharpest 3D picture that still runs fast. If the game is slower than a fast screen can show,
## it tries a lower 3D resolution, and keeps it only if that really helps. Menus and text stay sharp.

const WINDOW := 1.5              # seconds per measurement
const STEP := 0.15
const ENOUGH := 0.95             # this share of the screen's own speed is as good as it gets
const SMOOTH := 57.0

var scale := 1.0
var _time := 0.0
var _frames := 0
var _skip := true                # the first window after a change is not representative
var _before := 0.0               # speed before the change being tried; 0 = nothing on trial
var screen_hz := 60.0            # how fast the screen runs, worked out from the quickest frames
var testing := false
var _last_tick := 0
var _gaps: Array = []            # milliseconds between recent frames
var _settled := 0.0              # speed at which lowering stopped helping; 0 = still looking


## Edge smoothing takes a third of the frame on a phone, whose pixels are too small to need it.
func _ready() -> void:
	if OS.has_feature("web") and float(JavaScriptBridge.eval("window.devicePixelRatio || 1")) >= 2.0:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED


func _process(delta: float) -> void:
	var tick := Time.get_ticks_usec()
	_gaps.append((tick - _last_tick) / 1000.0)
	_last_tick = tick
	if testing:
		return
	if delta > 0.4:                                    # loading, or the tab was in the background
		_restart()
		return
	_time += delta
	_frames += 1
	if _time < WINDOW:
		return
	var fps := _frames / _time
	_find_screen_hz()
	_time = 0.0
	_frames = 0
	if _skip:
		_skip = false
		return
	if _before > 0.0:
		if fps < _before * 1.06:                       # no real gain: the picture wasn't the problem
			_set_scale(scale + STEP)
			_settled = _before
		_before = 0.0
		return
	if _settled > 0.0:
		if fps < _settled * 0.75:                      # much slower than when we settled: look again
			_settled = 0.0
		return
	# The smoother it already runs, the less sharpness is worth giving up for more.
	var lowest := 0.4
	if fps >= 80.0:
		lowest = 0.85
	elif fps >= SMOOTH:
		lowest = 0.7
	if fps < screen_hz * ENOUGH and scale - STEP >= lowest - 0.001:
		_before = fps
		_set_scale(scale - STEP)


func _set_scale(to: float) -> void:
	scale = to
	get_viewport().scaling_3d_scale = scale
	_restart()


func _restart() -> void:
	_time = 0.0
	_frames = 0
	_skip = true


## Frames can only be shown when the screen refreshes, so the quickest frames are one refresh apart.
## A busy stretch can hide a fast screen, so the highest speed seen counts.
func _find_screen_hz() -> void:
	if _gaps.size() >= 20:
		_gaps.sort()
		var gap: float = _gaps[_gaps.size() / 6]
		for hz in [60.0, 90.0, 120.0]:
			if 1000.0 / gap < hz * 1.12:
				screen_hz = maxf(screen_hz, hz)
				break
	_gaps.clear()


## Switches things off one at a time and times the frames. Drawn extra sharp, so that the screen's own
## speed doesn't hide the differences.
func speed_test(environment: Environment, abyss: Node3D, course: Node3D) -> Array:
	testing = true
	var viewport := get_viewport()
	var lines: Array = []
	viewport.scaling_3d_scale = 1.4
	for what in ["everything on", "no glow", "with edge smoothing", "no sky", "no far grid", "no course", "all of it off"]:
		var all: bool = what == "all of it off"
		var sky := environment.background_mode
		var msaa := viewport.msaa_3d
		environment.glow_enabled = not (all or what == "no glow")
		if what == "with edge smoothing":
			viewport.msaa_3d = Viewport.MSAA_2X
		elif all:
			viewport.msaa_3d = Viewport.MSAA_DISABLED
		if all or what == "no sky":
			environment.background_mode = Environment.BG_COLOR
		abyss.visible = not (all or what == "no far grid")
		course.visible = not (all or what == "no course")
		await get_tree().create_timer(0.5).timeout
		_gaps.clear()
		await get_tree().create_timer(1.8).timeout
		var total := 0.0
		for gap in _gaps:
			total += gap
		lines.append("%s: %.1f ms" % [what, total / maxi(_gaps.size(), 1)])
		environment.glow_enabled = true
		viewport.msaa_3d = msaa
		environment.background_mode = sky
		abyss.visible = true
		course.visible = true
	viewport.scaling_3d_scale = scale
	testing = false
	_gaps.clear()
	_settled = 0.0
	_before = 0.0
	_restart()
	return lines
