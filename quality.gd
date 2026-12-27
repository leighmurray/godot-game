extends Node
## Finds the sharpest 3D picture that still runs fast. If the game is slower than a fast screen can show,
## it tries a lower 3D resolution, and keeps it only if that really helps. Menus and text stay sharp.

const WINDOW := 1.5              # seconds per measurement
const STEP := 0.15
const FAST := 105.0              # fast enough, even for a 120 Hz screen
const SMOOTH := 57.0

var scale := 1.0
var _time := 0.0
var _frames := 0
var _skip := true                # the first window after a change is not representative
var _before := 0.0               # speed before the change being tried; 0 = nothing on trial
var _settled := 0.0              # speed at which lowering stopped helping; 0 = still looking


func _process(delta: float) -> void:
	if delta > 0.4:                                    # loading, or the tab was in the background
		_restart()
		return
	_time += delta
	_frames += 1
	if _time < WINDOW:
		return
	var fps := _frames / _time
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
	var lowest := 0.7 if fps >= SMOOTH else 0.4
	if fps < FAST and scale - STEP >= lowest - 0.001:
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
