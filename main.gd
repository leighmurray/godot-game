extends Node3D
## Marble Drift: tilt the world to roll Zip the robot, in a glass ball, over floating courses.
## Touch and drag anywhere (or use the arrow keys / WASD) to tilt.
## Course data is in level_data.gd, course pieces in builder.gd and all menus in hud.gd.

const Data := preload("res://level_data.gd")
const Builder := preload("res://builder.gd")
const Hud := preload("res://hud.gd")
const Ball := preload("res://ball.gd")

const BALL_RADIUS := 0.5
const GRAVITY := 30.0
const TILT_STRENGTH := 0.5      # sideways pull at full tilt, as a fraction of gravity
const FALL_DEPTH := 14.0
const STICK_RADIUS := 110.0
const CAMERA_OFFSET := Vector3(0, 4.0, 6.6)
const BUMPER_KICK := 9.0
const SAVE_PATH := "user://save.cfg"
const LOCK_COURSES := false     # true makes players open the courses one by one
const RUSH_TIME := 60.0
const RUSH_GEMS := 6

var mode: String = "title"      # title, course, rush, endless
var state: String = "play"      # play, fell, finished, timeout
var state_timer: float = 0.0
var clock: float = 0.0
var level_index: int = 0
var time_left: float = 0.0
var gems_total: int = 0
var gems_got: int = 0
var falls: int = 0
var start_pos: Vector3 = Vector3.ZERO

var level_root: Node3D
var builder: Builder
var hud: Hud
var ball: Ball
var robot: Node3D
var robot_parts: Dictionary = {}
var stride: float = 0.0
var camera: Camera3D
var abyss: MeshInstance3D
var abyss_material: ShaderMaterial
var sky_material: ShaderMaterial
var sounds: Dictionary = {}
var rng := RandomNumberGenerator.new()

var stick: Vector2 = Vector2.ZERO   # raw input, each axis -1..1
var tilt: Vector2 = Vector2.ZERO    # smoothed
var touch_id: int = -1
var touch_origin: Vector2 = Vector2.ZERO
var touch_at: Vector2 = Vector2.ZERO
var keys_held: bool = false         # keys still down from before a respawn are ignored

# Endless mode
var pieces: Array = []              # built sections: {x, near, far, width, kind, nodes}
var planned: Dictionary = {}        # the next section, already chosen but not built
var wall: MeshInstance3D
var wall_z: float = 0.0
var farthest_z: float = 0.0

# Saved progress
var stars: Array = []
var best_times: Array = []
var unlocked: int = 0
var best_rush: int = 0
var best_endless: int = 0
var muted: bool = false


func _ready() -> void:
	rng.randomize()
	_load_progress()
	builder = Builder.new()
	builder.gem_touched.connect(_on_gem_touched)
	builder.goal_touched.connect(_on_goal_touched)
	builder.pad_touched.connect(_on_pad_touched)
	_build_world()
	_build_sounds()
	hud = Hud.new()
	hud.chosen.connect(_on_menu)
	add_child(hud)
	AudioServer.set_bus_mute(0, muted)
	show_title()


# ---------------------------------------------------------------- menus and modes

func _on_menu(action: String, value: int) -> void:
	get_tree().paused = false
	sounds["click"].play()
	match action:
		"title":
			show_title()
		"select":
			hud.show_select(stars, unlocked if LOCK_COURSES else Data.COURSES.size())
		"course":
			play_course(value)
		"next":
			play_course(level_index + 1)
		"rush":
			play_rush()
		"endless":
			play_endless()
		"retry":
			match mode:
				"rush": play_rush()
				"endless": play_endless()
				_: play_course(level_index)
		"pause":
			if state == "play" or state == "fell":
				hud.show_pause(muted)
				get_tree().paused = true
		"resume":
			hud.show_play()
		"mute":
			muted = not muted
			AudioServer.set_bus_mute(0, muted)
			_save_progress()
			if mode == "title":
				hud.show_title(muted, best_rush, best_endless)
			else:
				hud.show_pause(muted)
				get_tree().paused = true


## The title screen sits over the first course, with the camera circling Zip.
func show_title() -> void:
	_load_level(Data.COURSES[0], 0)
	mode = "title"
	_play_music("music")
	hud.show_title(muted, best_rush, best_endless)


func play_course(index: int) -> void:
	level_index = index % Data.COURSES.size()
	var level: Dictionary = Data.COURSES[level_index]
	var world := level_index / Data.PER_WORLD
	_load_level(level, world)
	mode = "course"
	time_left = level["time"]
	hud.title_label.text = "%d  %s" % [level_index + 1, level["name"]]
	_play_music("music" if world != 1 else "music_fast")
	hud.show_play()


func play_rush() -> void:
	_load_level(Data.RUSH, 1)
	mode = "rush"
	time_left = RUSH_TIME
	for i in RUSH_GEMS:
		_drop_rush_gem()
	hud.title_label.text = "Gem Rush"
	_play_music("music_fast")
	hud.show_play()


func play_endless() -> void:
	_load_level({"start": Vector3(0, 1, 0), "line": Color("ff5b2e"), "rim": Color("35e8ff"), "boxes": [], "crystals": []}, 2)
	mode = "endless"
	pieces.clear()
	planned = {"x": 0.0, "near": 5.0, "far": -14.0, "width": 7.0, "kind": "plain"}
	while pieces.size() < 9:
		_build_next_piece()
	wall_z = 22.0
	farthest_z = 0.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(120, 50, 0.5)
	var material := Builder.glow_material(Color(1.0, 0.05, 0.35, 0.55))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	wall = MeshInstance3D.new()
	wall.mesh = mesh
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level_root.add_child(wall)
	hud.title_label.text = "Endless"
	_play_music("music_fast")
	hud.show_play()


func _load_level(level: Dictionary, world: int) -> void:
	if level_root != null:
		level_root.queue_free()
		for gem in get_tree().get_nodes_in_group("gems"):
			gem.remove_from_group("gems")
	level_root = Node3D.new()
	add_child(level_root)
	builder.begin(level_root, level["line"], level["rim"])
	builder.build(level)
	var look: Dictionary = Data.WORLDS[world]
	sky_material.set_shader_parameter("horizon", look["horizon"])
	sky_material.set_shader_parameter("haze", look["haze"])
	abyss_material.set_shader_parameter("tint", look["grid"])
	gems_total = level["crystals"].size()
	gems_got = 0
	falls = 0
	clock = 0.0
	start_pos = level["start"]
	touch_id = -1
	stick = Vector2.ZERO
	_respawn()
	_set_state("play", "")


func _respawn() -> void:
	ball.place_at(start_pos)
	robot.rotation.y = 0.0
	builder.restore_crumbles()
	camera.global_position = start_pos + CAMERA_OFFSET
	# Start level: a thumb that is still down steers from where it is now.
	tilt = Vector2.ZERO
	stick = Vector2.ZERO
	touch_origin = touch_at
	keys_held = true
	if touch_id != -1:
		hud.set_stick(true, touch_origin, stick)


func _set_state(new_state: String, message: String) -> void:
	state = new_state
	ball.linear_damp = 3.0 if new_state in ["finished", "over"] else 0.05
	state_timer = 0.0
	hud.message_label.text = message


# ---------------------------------------------------------------- progress

func _load_progress() -> void:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)                               # a missing file just means a new player
	for i in Data.COURSES.size():
		stars.append(int(file.get_value("stars", str(i), 0)))
		best_times.append(float(file.get_value("times", str(i), 0.0)))
	unlocked = int(file.get_value("game", "unlocked", 0))
	best_rush = int(file.get_value("game", "rush", 0))
	best_endless = int(file.get_value("game", "endless", 0))
	muted = bool(file.get_value("game", "muted", false))


func _save_progress() -> void:
	var file := ConfigFile.new()
	for i in Data.COURSES.size():
		file.set_value("stars", str(i), stars[i])
		file.set_value("times", str(i), best_times[i])
	file.set_value("game", "unlocked", unlocked)
	file.set_value("game", "rush", best_rush)
	file.set_value("game", "endless", best_endless)
	file.set_value("game", "muted", muted)
	file.save(SAVE_PATH)


func _show_course_result() -> void:
	var level: Dictionary = Data.COURSES[level_index]
	var took: float = level["time"] - time_left
	var all_gems := gems_got == gems_total
	var fast: bool = took <= level["par"]
	var earned := 1 + int(all_gems) + int(fast)
	var record: bool = best_times[level_index] == 0.0 or took < best_times[level_index]
	if record:
		best_times[level_index] = took
	stars[level_index] = maxi(stars[level_index], earned)
	var has_next := level_index + 1 < Data.COURSES.size()
	if has_next:
		unlocked = maxi(unlocked, level_index + 1)
	_save_progress()
	hud.show_result("Course clear!" if has_next else "You beat them all!", [
		"Time %.1f s%s" % [took, "   new best!" if record else "   best %.1f s" % best_times[level_index]],
		"Gems %d of %d%s" % [gems_got, gems_total, "   star!" if all_gems else ""],
		"Beat %.0f s%s" % [level["par"], "   star!" if fast else " for a star"],
	], earned, has_next)


func _show_rush_result() -> void:
	var record := gems_got > best_rush
	best_rush = maxi(best_rush, gems_got)
	_save_progress()
	hud.show_result("Time's up!", ["%d gems" % gems_got, "New best!" if record else "Best %d" % best_rush], -1, false)


func _show_endless_result() -> void:
	var score := endless_score()
	var record := score > best_endless
	best_endless = maxi(best_endless, score)
	_save_progress()
	hud.show_result("Run over", ["%d m" % score, "%d gems, worth 5 m each" % gems_got, "New best!" if record else "Best %d m" % best_endless], -1, false)


# ---------------------------------------------------------------- things the ball touches

func _on_gem_touched(gem: Area3D, body: Node3D) -> void:
	if body != ball or ball.placing or state != "play" or mode == "title" or gem.is_queued_for_deletion():
		return
	gems_got += 1
	sounds["pickup"].pitch_scale = 1.0 + 0.06 * (gems_got % 12)
	sounds["pickup"].play()
	gem.queue_free()
	if mode == "rush":
		_drop_rush_gem.call_deferred()


func _on_goal_touched(body: Node3D) -> void:
	if body == ball and not ball.placing and state == "play" and mode == "course":
		sounds["goal"].play()
		_set_state("finished", "Goal!")


func _on_pad_touched(body: Node3D, velocity: Vector3, is_jump: bool) -> void:
	if body != ball or ball.placing or state != "play":
		return
	ball.linear_velocity = velocity
	sounds["jump" if is_jump else "boost"].play()


func _on_ball_hit(body: Node) -> void:
	if state != "play" or ball.placing:
		return
	if body.is_in_group("bumpers"):
		var away: Vector3 = ball.global_position - (body as Node3D).global_position
		away.y = 0.0
		away = away.normalized()
		var velocity := ball.linear_velocity
		velocity -= away * velocity.dot(away)
		ball.linear_velocity = velocity + away * BUMPER_KICK
		sounds["bumper"].play()
		var tween := body.create_tween()
		tween.tween_property(body.get_child(1), "scale", Vector3(1.25, 1.1, 1.25), 0.05)
		tween.tween_property(body.get_child(1), "scale", Vector3.ONE, 0.25)
	elif body.is_in_group("crumbles"):
		if builder.crumble(body as StaticBody3D):
			sounds["crumble"].play()


func _drop_rush_gem() -> void:
	for attempt in 30:
		var point := Vector3(rng.randf_range(-9.0, 9.0), 0.9, rng.randf_range(-9.0, 9.0))
		var clear := point.distance_to(ball.global_position) > 4.0
		for bumper in Data.RUSH["bumpers"]:
			clear = clear and Vector2(point.x - bumper.x, point.z - bumper.z).length() > 1.8
		for gem in get_tree().get_nodes_in_group("gems"):
			clear = clear and point.distance_to(gem.position) > 2.0
		if clear or attempt == 29:
			builder.add_gem(point)
			return


# ---------------------------------------------------------------- endless mode

func endless_score() -> int:
	return maxi(0, roundi(-farthest_z)) + gems_got * 5


## Chooses the section after "last". Sections always overlap by at least 2.4 units, so there is a way on.
func _plan_after(last: Dictionary) -> Dictionary:
	var distance := absf(last["far"])
	var hard := clampf(distance / 500.0, 0.0, 1.0)     # 0 at the start, 1 from 500 m
	var kinds := ["plain", "plain", "bumpers", "narrow", "boost"]
	if distance > 60.0:
		kinds.append_array(["jump", "crumble", "bumpers"])
	if distance > 200.0:
		kinds.append_array(["jump", "crumble", "narrow"])
	var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
	if last["kind"] in ["jump", "boost"]:
		kind = "plain"                                 # always somewhere safe to land
	var width := 5.0 - hard
	var length := 10.0
	var near: float = last["far"]
	match kind:
		"narrow":
			width = 2.5 if hard < 0.5 else 2.0
			length = 9.0
		"bumpers":
			width = 8.0
			length = 14.0
		"crumble":
			width = 2.5
			length = 7.5
		"jump":
			length = 8.0
	if last["kind"] == "jump":
		near -= 6.0
		width = 7.0
		length = 14.0
	width = roundf(width * 2.0) / 2.0
	var room: float = maxf(0.0, (last["width"] + width) * 0.5 - 2.4)
	if last["kind"] in ["jump", "boost"]:
		room = 0.0
	var x: float = last["x"] + roundf(rng.randf_range(-room, room) * 2.0) / 2.0
	return {"x": x, "near": near, "far": near - length, "width": width, "kind": kind}


func _piece_box(piece: Dictionary) -> Array:
	return [Vector3(piece["x"], -0.5, (piece["near"] + piece["far"]) * 0.5), Vector3(piece["width"], 1, piece["near"] - piece["far"])]


func _build_next_piece() -> void:
	var piece := planned
	planned = _plan_after(piece)
	var x: float = piece["x"]
	var near: float = piece["near"]
	var far: float = piece["far"]
	var middle := (near + far) * 0.5
	var nodes: Array = []
	if piece["kind"] == "crumble":
		for i in 3:
			nodes.append(builder.add_crumble(Vector3(x, -0.5, near - 1.25 - i * 2.5)))
	else:
		var neighbours: Array = []
		if planned["kind"] != "crumble":
			neighbours.append(_piece_box(planned))
		if not pieces.is_empty() and pieces.back()["kind"] != "crumble":
			neighbours.append(_piece_box(pieces.back()))
		nodes.append(builder.add_floor(_piece_box(piece), neighbours))
	match piece["kind"]:
		"bumpers":
			for i in 3:
				nodes.append(builder.add_bumper(Vector3(x + (2.3 if i % 2 == 0 else -2.3), 0, near - 3.0 - i * 4.0)))
		"jump":
			nodes.append(builder.add_pad(Vector3(x, 0, far + 1.5), Vector3(0, 14, -11), true))
		"boost":
			nodes.append(builder.add_pad(Vector3(x, 0, middle), Vector3(0, 0, -16), false))
	if not pieces.is_empty() and piece["kind"] != "boost":
		var side: float = maxf(0.0, piece["width"] * 0.5 - 1.2)
		if piece["kind"] == "bumpers":
			side = 0.6
		nodes.append(builder.add_gem(Vector3(x + rng.randf_range(-side, side), 0.9, middle)))
	piece["nodes"] = nodes
	pieces.append(piece)


func _update_endless(delta: float) -> void:
	farthest_z = minf(farthest_z, ball.global_position.z)
	var speed := clampf(3.5 + absf(farthest_z) * 0.009, 3.5, 8.5)
	wall_z = minf(wall_z - speed * delta, ball.global_position.z + 26.0)
	wall.position = Vector3(ball.global_position.x, 0, wall_z)
	while pieces.back()["far"] > ball.global_position.z - 75.0:
		_build_next_piece()
	while pieces.size() > 1 and pieces[0]["far"] > wall_z + 3.0:
		for node in pieces.pop_front()["nodes"]:
			if is_instance_valid(node):                # collected gems are already gone
				node.queue_free()
	if wall_z < ball.global_position.z + 0.4:
		sounds["fall"].play()
		_set_state("finished", "Caught!")


# ---------------------------------------------------------------- world and sound

func _build_world() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://sky.gdshader") as Shader
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY        # reflections are baked once, not per frame
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a5fb0")
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.55
	env.glow_hdr_scale = 0.45
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-65, 25, 0)
	light.light_color = Color("a9b4ff")
	light.light_energy = 0.6
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 60.0
	add_child(light)

	abyss_material = ShaderMaterial.new()
	abyss_material.shader = load("res://abyss.gdshader") as Shader
	var abyss_mesh := PlaneMesh.new()
	abyss_mesh.size = Vector2(500, 500)
	abyss_mesh.material = abyss_material
	abyss = MeshInstance3D.new()
	abyss.mesh = abyss_mesh
	add_child(abyss)

	camera = Camera3D.new()
	camera.fov = 75.0
	add_child(camera)

	# The ball: clear glass with glowing seams, so you can see it roll.
	ball = Ball.new()
	ball.gravity_scale = 0.0          # gravity is applied by hand so it can be tilted
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	ball.angular_damp = 0.4
	ball.body_entered.connect(_on_ball_hit)
	var ball_physics := PhysicsMaterial.new()
	ball_physics.friction = 1.0
	ball_physics.bounce = 0.25
	ball.physics_material_override = ball_physics
	var ball_shape := SphereShape3D.new()
	ball_shape.radius = BALL_RADIUS
	var ball_collider := CollisionShape3D.new()
	ball_collider.shape = ball_shape
	ball.add_child(ball_collider)
	var glass := StandardMaterial3D.new()
	glass.albedo_texture = Builder.texture("ball.png")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	glass.emission_enabled = true
	glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	glass.emission = Color.WHITE
	glass.emission_texture = Builder.texture("ball_glow.png")
	glass.roughness = 0.15
	glass.clearcoat_enabled = true
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = BALL_RADIUS
	ball_mesh.height = BALL_RADIUS * 2.0
	ball_mesh.material = glass
	var ball_visual := MeshInstance3D.new()
	ball_visual.mesh = ball_mesh
	ball.add_child(ball_visual)
	var ball_light := OmniLight3D.new()     # the ball lights the floor around it
	ball_light.light_color = Color("ff7ac0")
	ball_light.light_energy = 1.2
	ball_light.omni_range = 4.5
	ball_light.light_cull_mask = 1          # layer 2 is the robot, which sits right at the light
	ball.add_child(ball_light)
	add_child(ball)

	robot = (load("res://assets/robot.glb") as PackedScene).instantiate()
	add_child(robot)
	for part in ["LegL", "LegR", "ArmL", "ArmR"]:
		robot_parts[part] = robot.find_child(part, true, false)
	for mesh in robot.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2


func _build_sounds() -> void:
	for sound_name in ["pickup", "fall", "bumper", "goal", "timeout", "boost", "jump", "crumble", "click", "roll", "music", "music_fast"]:
		var stream := load("res://assets/%s.wav" % sound_name) as AudioStreamWAV
		if sound_name == "roll" or sound_name.begins_with("music"):
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		sounds[sound_name] = player
	for tune in ["music", "music_fast"]:
		sounds[tune].volume_db = -9.0
		sounds[tune].process_mode = Node.PROCESS_MODE_ALWAYS
	sounds["click"].process_mode = Node.PROCESS_MODE_ALWAYS
	sounds["roll"].volume_db = -80.0


var _tune: String = "music"
var _heard_input: bool = false


func _play_music(tune: String) -> void:
	_tune = tune
	if not _heard_input:
		return                                         # browsers only allow sound after a touch or key press
	for other in ["music", "music_fast"]:
		if other != tune:
			sounds[other].stop()
	if not sounds[tune].playing:
		sounds[tune].play()


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not _heard_input and (event is InputEventScreenTouch or event is InputEventKey) and event.pressed:
		_heard_input = true
		sounds["roll"].play()
		_play_music(_tune)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and hud.screen == null:
		_on_menu("pause", 0)
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1 and not hud.blocks(event.position):
			touch_id = event.index
			touch_origin = event.position
			touch_at = event.position
			stick = Vector2.ZERO
			hud.set_stick(true, touch_origin, stick)
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			stick = Vector2.ZERO
			hud.set_stick(false, touch_origin, stick)
	elif event is InputEventScreenDrag and event.index == touch_id:
		touch_at = event.position
		stick = ((event.position - touch_origin) / STICK_RADIUS).limit_length(1.0)
		hud.set_stick(true, touch_origin, stick)


func _read_keys() -> Vector2:
	var keys := Vector2.ZERO
	keys.x = float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
	keys.y = float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
	if keys == Vector2.ZERO:
		keys_held = false
	return Vector2.ZERO if keys_held else keys.limit_length(1.0)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	clock += delta
	builder.animate(clock)
	var wanted := stick if touch_id != -1 else _read_keys()
	if state != "play" or mode == "title":
		wanted = Vector2.ZERO
	tilt = tilt.lerp(wanted, clampf(delta * 8.0, 0.0, 1.0))
	# Screen right is world +X; screen up is world -Z (away from the camera).
	var pull := Vector3(tilt.x * TILT_STRENGTH, -1.0, tilt.y * TILT_STRENGTH)
	if state != "finished" and state != "over":   # the ball floats to a stop behind the result screen
		ball.apply_central_force(pull * GRAVITY * ball.mass)
	if mode == "endless" and state == "play" and not ball.placing:
		_update_endless(delta)


func _process(delta: float) -> void:
	state_timer += delta
	if mode != "title":
		_update_rules(delta)
	_animate_robot(delta)
	var rolling := ball.linear_velocity.length() if state == "play" and ball.get_contact_count() > 0 else 0.0
	var loudness := clampf(rolling / 14.0, 0.0, 1.0)
	sounds["roll"].volume_db = lerpf(sounds["roll"].volume_db, linear_to_db(maxf(loudness * 0.8, 0.0001)), clampf(delta * 12.0, 0.0, 1.0))
	sounds["roll"].pitch_scale = 0.7 + loudness * 0.8
	for gem in get_tree().get_nodes_in_group("gems"):
		gem.rotate_y(delta * 2.5)
	_move_camera(delta)


func _update_rules(delta: float) -> void:
	if ball.placing:
		return
	if state == "play":
		if mode != "endless":
			time_left = maxf(time_left - delta, 0.0)
		if ball.global_position.y < start_pos.y - FALL_DEPTH:
			falls += 1
			sounds["fall"].play()
			_set_state("fell", "Fell off!")
		elif mode != "endless" and time_left == 0.0:
			sounds["timeout"].play()
			_set_state("timeout", "Time's up!")
	elif state == "fell" and state_timer > 1.0:
		if mode == "endless":
			_set_state("over", "")
			_show_endless_result()
		else:
			_respawn()
			_set_state("play", "")
	elif state == "timeout" and state_timer > 1.5:
		_set_state("over", "")
		if mode == "rush":
			_show_rush_result()
		else:
			hud.show_result("Out of time", ["Gems %d of %d" % [gems_got, gems_total]], 0, false)
	elif state == "finished" and state_timer > 1.5:
		_set_state("over", "")
		if mode == "endless":
			_show_endless_result()
		else:
			_show_course_result()

	if mode == "endless":
		hud.time_label.text = "%d m" % endless_score()
		hud.gem_label.text = "%d gems" % gems_got
	elif mode == "rush":
		hud.time_label.text = "%04.1f" % time_left
		hud.gem_label.text = "%d gems" % gems_got
	else:
		hud.time_label.text = "%04.1f" % time_left
		hud.gem_label.text = "%d / %d" % [gems_got, gems_total]


## The camera trails the ball and rolls with the tilt, so the world looks tilted.
func _move_camera(delta: float) -> void:
	var target := ball.global_position
	abyss.position = Vector3(target.x, -22, target.z)
	if mode == "title":
		var angle := clock * 0.35
		camera.global_position = target + Vector3(sin(angle) * 2.6, 1.0, -cos(angle) * 2.6)
		camera.look_at(target + Vector3(0, -0.35, 0))
		return
	target.y = maxf(target.y, start_pos.y - FALL_DEPTH)
	camera.global_position = camera.global_position.lerp(target + CAMERA_OFFSET, clampf(delta * 6.0, 0.0, 1.0))
	camera.look_at(target + Vector3(0, 0.6, -2.0))
	camera.rotate_object_local(Vector3(0, 0, 1), tilt.x * 0.22)
	camera.rotate_object_local(Vector3(1, 0, 0), -tilt.y * 0.08)


## Zip stays upright inside the ball, turns to face the way it rolls and runs to keep up.
func _animate_robot(delta: float) -> void:
	robot.global_position = ball.global_position
	var flat := Vector3(ball.linear_velocity.x, 0, ball.linear_velocity.z)
	var speed := flat.length()
	var swing := 0.0
	var arm_lift := 0.0
	if mode == "title":
		arm_lift = 2.7 + sin(clock * 7.0) * 0.35           # wave
	elif state == "fell" or ball.global_position.y < -5.0:
		stride += delta * 26.0                            # panic
		swing = 0.9
		arm_lift = 2.6
	elif mode == "course" and state in ["finished", "over"]:
		stride += delta * 11.0                            # dance
		swing = 0.35
		arm_lift = 2.8
		robot.rotate_y(delta * 6.0)
		robot.global_position.y += absf(sin(stride)) * 0.04
	else:
		stride += delta * minf(speed * 2.6, 24.0)
		swing = clampf(speed * 0.22, 0.0, 0.95)
		if ball.get_contact_count() == 0:
			arm_lift = 1.5                                 # airborne
		if speed > 0.4:
			robot.rotation.y = lerp_angle(robot.rotation.y, atan2(-flat.x, -flat.z), clampf(delta * 10.0, 0.0, 1.0))
		robot.global_position.y += absf(cos(stride)) * 0.02 * swing
	robot_parts["LegL"].rotation.x = sin(stride) * swing
	robot_parts["LegR"].rotation.x = -sin(stride) * swing
	robot_parts["ArmL"].rotation.x = arm_lift - sin(stride) * swing if mode != "title" else 0.0
	robot_parts["ArmR"].rotation.x = arm_lift + sin(stride) * swing
