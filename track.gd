extends RefCounted
## A track is a list of segments laid end to end, like a slot-car set. Each segment is a dictionary:
##   len    length along the ground          turn   degrees turned over the segment, + is right
##   rise   height gained (negative = drop)  ease   "in" keeps getting steeper: a take-off ramp
##   width  floor width (kept until changed) curl   degrees each side bends up: 0 flat, 80 half-pipe,
##   bank   lean into the turn, degrees             negative = a rounded ridge (kept until changed)
##   wave   Vector2(height, count) of bumps  gap    true leaves the floor out
## Positions on a track are written Vector2(distance along, distance to the right of the middle).

const STEP := 0.6

var samples: Array = []                          # {d, pos, right, up, ahead, heading, width, curl, gap}
var points := PackedVector3Array()               # the same positions, packed for fast searching

var _pos := Vector3.ZERO
var _heading := 0.0
var _d := 0.0
var _width := 6.0
var _curl := 0.0
var _bank := 0.0
var _fresh := true                               # nothing to blend from: at the start and after a gap


func length() -> float:
	return _d


func heading() -> float:
	return _heading


## Adds segments and returns the floors to build: [{samples, cap_start, cap_end}].
func extend(segments: Array) -> Array:
	var runs: Array = []
	var run: Dictionary = {}
	for segment in segments:
		var gap: bool = segment.get("gap", false)
		var width: float = segment.get("width", _width)
		var curl: float = deg_to_rad(segment["curl"]) if segment.has("curl") else _curl
		var turn: float = deg_to_rad(segment.get("turn", 0.0))
		var bank: float = deg_to_rad(segment.get("bank", 0.0)) * signf(turn)
		if gap and not run.is_empty():
			run["cap_end"] = true
			run = {}
		if _fresh:
			_width = width
			_curl = curl
			_bank = bank
		if not gap and run.is_empty():
			run = {"samples": [], "cap_start": _fresh, "cap_end": false}
			runs.append(run)
			run["samples"].append(_add_sample(_frame(segment, 0.0), _width, _curl, _bank, false))
		var steps := ceili(segment["len"] / STEP)
		var from := _pos
		var base := _pos.y
		for i in range(1, steps + 1):
			var t := float(i) / steps
			var middle := _heading + turn * (t - 0.5 / steps)
			from += Vector3(sin(middle), 0, -cos(middle)) * (float(segment["len"]) / steps)
			from.y = base + _height(segment, t)
			_pos = from
			_d += float(segment["len"]) / steps
			var blend := smoothstep(0.0, 1.0, minf(t / 0.45, 1.0))
			var frame := _frame(segment, t)
			frame["heading"] = _heading + turn * t
			var sample := _add_sample(frame, lerpf(_width, width, blend), lerpf(_curl, curl, blend), lerpf(_bank, bank, blend), gap)
			if not gap:
				run["samples"].append(sample)
		_heading += turn
		_width = width
		_curl = curl
		_bank = bank
		_fresh = gap
	return runs


func _height(segment: Dictionary, t: float) -> float:
	var rise: float = segment.get("rise", 0.0)
	var height := rise * (t * t if segment.get("ease", "") == "in" else smoothstep(0.0, 1.0, t))
	if segment.has("wave"):
		var wave: Vector2 = segment["wave"]
		height += wave.x * 0.5 * (1.0 - cos(t * TAU * wave.y))
	return height


func _frame(segment: Dictionary, t: float) -> Dictionary:
	var a := maxf(t - 0.01, 0.0)
	var b := minf(t + 0.01, 1.0)
	return {"heading": _heading, "slope": (_height(segment, b) - _height(segment, a)) / ((b - a) * float(segment["len"]))}


func _add_sample(frame: Dictionary, width: float, curl: float, bank: float, gap: bool) -> Dictionary:
	var h: float = frame["heading"]
	var ahead := Vector3(sin(h), frame["slope"], -cos(h)).normalized()
	var right := Vector3(cos(h), 0, sin(h))
	var up := right.cross(ahead)
	var sample := {"d": _d, "pos": _pos, "ahead": ahead, "heading": h, "width": width, "curl": curl, "gap": gap,
		"right": right * cos(bank) - up * sin(bank), "up": up * cos(bank) + right * sin(bank)}
	samples.append(sample)
	points.append(_pos)
	return sample


## The floor "side" units right of the middle: x points right along the floor, y straight out of it.
static func surface(sample: Dictionary, side: float) -> Transform3D:
	var right: Vector3 = sample["right"]
	var up: Vector3 = sample["up"]
	var x := side
	var y := 0.0
	var angle := 0.0
	if absf(sample["curl"]) > 0.001:
		var radius: float = sample["width"] * 0.5 / sample["curl"]
		angle = side / radius
		x = radius * sin(angle)
		y = radius * (1.0 - cos(angle))
	return Transform3D(Basis(right * cos(angle) + up * sin(angle), up * cos(angle) - right * sin(angle), -sample["ahead"]),
		sample["pos"] + right * x + up * y)


func index_at(d: float) -> int:
	var low := 0
	var high := samples.size() - 1
	while low < high:
		var middle := (low + high) / 2
		if samples[middle]["d"] < d:
			low = middle + 1
		else:
			high = middle
	return low


func place(at: Vector2) -> Transform3D:
	var sample: Dictionary = samples[index_at(at.x)]
	var spot := surface(sample, at.y)
	spot.origin += sample["ahead"] * (at.x - float(sample["d"]))
	return spot


func nearest(to: Vector3) -> Dictionary:
	var best := 0
	var best_distance := INF
	for i in points.size():
		var distance := points[i].distance_squared_to(to)
		if distance < best_distance:
			best_distance = distance
			best = i
	return samples[best]


func forget_before(d: float) -> void:
	var count := index_at(d)
	samples = samples.slice(count)
	points = points.slice(count)
