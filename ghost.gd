extends MeshInstance3D
## Records each try at a course and plays the best one back as a see-through ball to race against.
## The best run of every course is kept in its own small file.

const RATE := 20.0               # positions a second
const MARKS := 3                 # checkpoints, evenly spread along the course

var shown := true                # the player can switch the ghost off
var course := -1
var time := 0.0                  # the best run's time, 0 if there is none
var path := PackedVector3Array()
var splits := PackedFloat32Array()
var new_path := PackedVector3Array()       # the run being played now
var new_splits := PackedFloat32Array()
var _stamp := 0


func _ready() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 24
	ball.rings = 12
	var glow := ShaderMaterial.new()
	glow.shader = load("res://ghost.gdshader") as Shader
	ball.material = glow
	mesh = ball
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


static func file_name(index: int) -> String:
	return "user://ghost_%02d.dat" % (index + 1)


func open(index: int, level: Dictionary) -> void:
	course = index
	_stamp = var_to_str(level).hash()              # a ghost of an older shape of the course is no use
	time = 0.0
	path = PackedVector3Array()
	splits = PackedFloat32Array()
	restart()
	var file := FileAccess.open(file_name(index), FileAccess.READ)
	if file == null:
		return
	var data: Variant = file.get_var()
	if data is Dictionary and data.get("stamp") == _stamp and data.get("path") is PackedVector3Array and data.get("splits") is PackedFloat32Array:
		time = float(data["time"])
		path = data["path"]
		splits = data["splits"]


func close() -> void:
	course = -1
	hide()


func restart() -> void:
	new_path = PackedVector3Array()
	new_splits = PackedFloat32Array()


## Notes where the ball is. "along" goes from 0 at the start to 1 at the goal. On passing a checkpoint,
## returns how far behind the best run it is (below zero: ahead); otherwise NAN.
func record(at: Vector3, clock: float, along: float) -> float:
	while new_path.size() <= clock * RATE:
		new_path.append(at)
	var gap := NAN
	while new_splits.size() < MARKS and along >= float(new_splits.size() + 1) / (MARKS + 1):
		new_splits.append(clock)
		if splits.size() >= new_splits.size():
			gap = clock - splits[new_splits.size() - 1]
	return gap


## Keeps the run just finished if it is the best one.
func finish(took: float, at: Vector3) -> void:
	if time > 0.0 and took >= time:
		return
	while new_splits.size() < MARKS:
		new_splits.append(took)
	new_path.append(at)
	time = took
	path = new_path.duplicate()
	splits = new_splits.duplicate()
	var file := FileAccess.open(file_name(course), FileAccess.WRITE)
	if file != null:
		file.store_var({"stamp": _stamp, "time": time, "path": path, "splits": splits})
		file.close()


func place_at(clock: float) -> Vector3:
	var step := clampf(clock * RATE, 0.0, path.size() - 1.0)
	var i := mini(int(step), path.size() - 2)
	return path[i].lerp(path[i + 1], step - i)


func show_at(clock: float, ball_seen: Vector3) -> void:
	visible = shown and course >= 0 and path.size() > 1 and clock < time
	if visible:
		global_position = place_at(clock)
		var strength := smoothstep(0.5, 2.5, global_position.distance_to(ball_seen))
		((mesh as SphereMesh).material as ShaderMaterial).set_shader_parameter("strength", strength)
