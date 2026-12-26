extends SceneTree
## Plays every course with the same stick input a player has, and fails if one can't be cleared.
## Run: godot --headless --path . --fixed-fps 60 --script res://tests/autopilot.gd

const MAX_FRAMES := 60 * 300
# Waypoints are (x, z). {"ride"} waits at a point for a moving platform, boards it and crosses.
# {"spin"} waits for a bar to pass, then circles its hub in the same direction the bar turns.
const ROUTES := [
	[Vector2(0, -35)],
	[Vector2(0, -12), Vector2(12, -12), Vector2(12, -29), Vector2(1, -29), Vector2(0, -32), Vector2(0, -38)],
	[Vector2(0, -23.3), {"ride": 0, "wait": Vector2(0, -23.3)}, Vector2(0, -47)],
	[Vector2(0, -9), Vector2(2.2, -13), Vector2(0, -17), Vector2(2.2, -21), Vector2(0, -25), Vector2(0, -38)],
	[Vector2(0, -6.1), {"spin": 0}, Vector2(0, -17.5), Vector2(0, -24.1), {"spin": 1}, Vector2(0, -35.5), Vector2(0, -42)],
	[Vector2(0, -4), Vector2(0, -19.5), Vector2(14.5, -19.5), Vector2(14.5, -20.3), {"ride": 0, "wait": Vector2(14.5, -20.3)},
		Vector2(14.5, -38.5), Vector2(14.5, -56)],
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
				print("fell on course %d at step %d, x %.1f z %.1f, clock %.1f" % [game.level_index + 1, step, game.ball.global_position.x, game.ball.global_position.z, game.clock])
		step = 0
		boarded = false
	if frames > MAX_FRAMES or falls > 8:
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
	var top_speed := 5.0
	if route[step] is Dictionary and route[step].has("ride"):
		var mover: Dictionary = game.movers[route[step]["ride"]]
		var at := Vector2(mover["body"].position.x, mover["body"].position.z)
		var travel := Vector2(mover["b"].x - mover["a"].x, mover["b"].z - mover["a"].z)
		var angle: float = game.clock * TAU / mover["period"]
		var velocity: Vector2 = travel * 0.5 * TAU / mover["period"] * sin(angle)
		var phase := 0.5 - 0.5 * cos(angle)
		if not boarded and phase < 0.06 and sin(angle) < 0.1 and p.distance_to(route[step]["wait"]) < 0.5:
			boarded = true
		if boarded:
			target = at
			carry = velocity
			if phase > 0.95 and p.distance_to(at) < 1.5:
				step += 1
				boarded = false
		else:
			target = route[step]["wait"]
	elif route[step] is Dictionary:
		var spinner: Dictionary = game.spinners[route[step]["spin"]]
		var hub := Vector2(spinner["body"].position.x, spinner["body"].position.z)
		var turn := -signf(spinner["speed"])
		var angle := (p - hub).angle()
		if not boarded:
			target = hub + Vector2(0, 4.9)
			var ahead := fposmod(turn * (-spinner["body"].rotation.y - angle), PI)
			if ahead > 2.2 and ahead < 2.7 and p.distance_to(target) < 0.5:
				boarded = true
		if boarded:
			top_speed = 6.0
			target = hub + Vector2.from_angle(angle + turn * 0.6) * 3.4
			carry = Vector2.from_angle(angle + turn * PI * 0.5) * 2.5
			if p.y < hub.y - 2.9:
				step += 1
				boarded = false
	else:
		target = route[step]
		if p.distance_to(target) < 0.4 and step < route.size() - 1:
			step += 1
	var want := ((target - p) * 2.0).limit_length(top_speed) + carry
	game.touch_id = 0
	game.stick = ((want - v) * 4.0 / (game.GRAVITY * game.TILT_STRENGTH)).limit_length(1.0)
