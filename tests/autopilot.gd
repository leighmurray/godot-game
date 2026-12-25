extends SceneTree
## Plays every course with the same stick input a player has, and fails if one can't be cleared.
## Run: godot --headless --path . --fixed-fps 60 --script res://tests/autopilot.gd

const MAX_FRAMES := 60 * 240
# Waypoints are (x, z). "ride" waits for the moving platform, boards it and crosses.
const ROUTES := [
	[Vector2(0, -35)],
	[Vector2(0, -12), Vector2(12, -12), Vector2(12, -29), Vector2(1, -29), Vector2(0, -32), Vector2(0, -38)],
	[Vector2(0, -23.3), "ride", Vector2(0, -47)],
]

var game
var step: int = 0
var boarded: bool = false
var frames: int = 0
var falls: int = 0
var last_state: String = "play"
var cleared: Array = []


func _initialize() -> void:
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)


func _physics_process(_delta: float) -> bool:
	frames += 1
	if frames < 5:
		return false
	if game.state != last_state:
		last_state = game.state
		if last_state == "finished":
			cleared.append(game.level_index)
			print("cleared course %d with %.1fs left, %d falls so far" % [game.level_index + 1, game.time_left, falls])
			if cleared.size() == ROUTES.size():
				print("AUTOPILOT PASS")
				quit(0)
				return true
		else:
			if last_state == "fell":
				falls += 1
				print("fell on course %d at step %d" % [game.level_index + 1, step])
		step = 0
		boarded = false
	if frames > MAX_FRAMES:
		print("AUTOPILOT FAIL: stuck on course %d, step %d, ball %s" % [game.level_index + 1, step, game.ball.global_position])
		quit(1)
		return true
	if game.state == "play":
		_steer()
	return false


func _steer() -> void:
	var route: Array = ROUTES[game.level_index]
	var p := Vector2(game.ball.global_position.x, game.ball.global_position.z)
	var v := Vector2(game.ball.linear_velocity.x, game.ball.linear_velocity.z)
	var target := Vector2.ZERO
	var carry := Vector2.ZERO
	if route[step] is String:
		var mover: Dictionary = game.movers[0]
		var z: float = mover["body"].position.z
		var speed: float = (mover["b"].z - mover["a"].z) * 0.5 * TAU / mover["period"] * sin(game.clock * TAU / mover["period"])
		if not boarded and z > -29.0 and speed >= 0.0:
			boarded = true
		if boarded:
			target = Vector2(0, z)
			carry = Vector2(0, speed)
			if z < -37.0 and absf(p.y - z) < 1.5:
				step += 1
		else:
			target = Vector2(0, -23.3)
	else:
		target = route[step]
		if p.distance_to(target) < 0.6 and step < route.size() - 1:
			step += 1
	var want := ((target - p) * 2.0).limit_length(5.0) + carry
	game.touch_id = 0
	game.stick = ((want - v) * 4.0 / (game.GRAVITY * game.TILT_STRENGTH)).limit_length(1.0)
