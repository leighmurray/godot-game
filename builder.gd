extends RefCounted
## Builds course pieces: floors, light tubes, moving parts, pads, gems and the gate.

signal gem_touched(gem: Area3D, body: Node3D)
signal goal_touched(body: Node3D)
signal pad_touched(body: Node3D, velocity: Vector3, is_jump: bool)

var root: Node3D
var movers: Array = []
var spinners: Array = []
var floor_material: StandardMaterial3D
var loose_material: StandardMaterial3D
var rim: StandardMaterial3D

var _gem: PackedScene = load("res://assets/crystal.glb")
var _gate: PackedScene = load("res://assets/gate.glb")
var _bumper: PackedScene = load("res://assets/bumper.glb")
var _albedo := texture("floor_albedo.png")
var _glow := texture("floor_glow.png")
var _normal := texture("floor_normal.png")
var _rough := texture("floor_rough.png")


## Loads a texture with mipmaps, so tiles stay smooth in the distance.
static func texture(file: String) -> ImageTexture:
	var image: Image = (load("res://assets/" + file) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func begin(new_root: Node3D, line_color: Color, rim_color: Color) -> void:
	root = new_root
	movers.clear()
	spinners.clear()
	floor_material = _make_floor_material(line_color, true)
	loose_material = _make_floor_material(line_color, false)
	rim = glow_material(rim_color)


func build(level: Dictionary) -> void:
	var flat: Array = level["boxes"].filter(func(entry: Array) -> bool: return entry.size() == 2)
	for entry in level["boxes"]:
		add_floor(entry, flat if entry.size() == 2 else [])
	for point in level.get("crumbles", []):
		add_crumble(point)
	for entry in level.get("movers", []):
		var mover := AnimatableBody3D.new()
		mover.position = entry["a"]
		_add_box(mover, entry["size"], loose_material)
		_add_rims(mover, entry["size"], [])
		root.add_child(mover)
		movers.append({"body": mover, "a": entry["a"], "b": entry["b"], "period": entry["period"]})
	for entry in level.get("spinners", []):
		var spinner := AnimatableBody3D.new()
		spinner.position = entry["at"]
		var bar := Vector3(entry["length"], 0.6, 0.4)
		_add_box(spinner, bar, loose_material)
		_add_rims(spinner, bar, [])
		root.add_child(spinner)
		spinners.append({"body": spinner, "speed": entry["speed"]})
	for point in level.get("bumpers", []):
		add_bumper(point)
	for entry in level.get("boosts", []):
		add_pad(entry["at"], entry["velocity"], false)
	for entry in level.get("jumps", []):
		add_pad(entry["at"], entry["velocity"], true)
	for point in level["crystals"]:
		add_gem(point)
	if level.has("goal"):
		add_goal(level["goal"])


func animate(clock: float) -> void:
	for mover in movers:
		var phase: float = 0.5 - 0.5 * cos(clock * TAU / float(mover["period"]))
		var a: Vector3 = mover["a"]
		mover["body"].position = a.lerp(mover["b"], phase)
	for spinner in spinners:
		spinner["body"].rotation.y = clock * float(spinner["speed"])


func add_floor(entry: Array, neighbours: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = entry[0]
	if entry.size() > 2:
		body.rotation_degrees = entry[2]
	_add_box(body, entry[1], loose_material if entry.size() > 2 else floor_material)
	_add_rims(body, entry[1], neighbours)
	root.add_child(body)
	return body


## A tile that shakes and drops soon after it is touched, then comes back.
func add_crumble(point: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = point
	var size := Vector3(2.5, 1, 2.5)
	_add_box(body, size, loose_material)
	_add_rims(body, size, [])
	body.add_to_group("crumbles")
	body.set_meta("home", point)
	root.add_child(body)
	return body


func crumble(body: StaticBody3D) -> bool:
	if body.has_meta("busy"):
		return false
	body.set_meta("busy", true)
	var home: Vector3 = body.get_meta("home")
	var tween := body.create_tween()
	body.set_meta("tween", tween)
	for i in 6:                                        # 1.3 s of warning
		tween.tween_property(body, "position", home + Vector3(0, -0.03 * (i % 2), 0), 1.3 / 6.0)
	tween.tween_property(body, "position", home + Vector3(0, -30, 0), 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(1.6)
	tween.tween_callback(func() -> void:
		body.position = home
		body.remove_meta("busy"))
	return true


## Puts every fallen or shaking tile back.
func restore_crumbles() -> void:
	for body in root.get_tree().get_nodes_in_group("crumbles"):
		if body.has_meta("busy"):
			(body.get_meta("tween") as Tween).kill()
			body.position = body.get_meta("home")
			body.remove_meta("busy")


func add_bumper(point: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = point
	var shape := CylinderShape3D.new()
	shape.radius = 0.8
	shape.height = 2.0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 1.0
	body.add_child(collider)
	body.add_child(_bumper.instantiate())
	body.add_to_group("bumpers")
	root.add_child(body)
	return body


## Boost pads (cyan) set your speed; jump pads (green) throw you into the air.
func add_pad(point: Vector3, velocity: Vector3, is_jump: bool) -> Area3D:
	var pad := _area(point, Vector3(1.8, 0.5, 1.8), Vector3(0, 0.25, 0))
	var material := glow_material(Color("4dff6a") if is_jump else Color("38d9ff"))
	if is_jump:
		for i in 3:
			var ring := TorusMesh.new()
			ring.outer_radius = 0.9 - i * 0.27
			ring.inner_radius = ring.outer_radius - 0.09
			ring.material = material
			var ring_visual := MeshInstance3D.new()
			ring_visual.mesh = ring
			ring_visual.position.y = 0.03
			ring_visual.scale.y = 0.4
			pad.add_child(ring_visual)
	else:
		var arrows := Node3D.new()
		arrows.rotation.y = atan2(-velocity.x, -velocity.z)
		pad.add_child(arrows)
		for i in 3:
			for side in [-1.0, 1.0]:
				var bar := _add_mesh(arrows, Vector3(0.95, 0.05, 0.16), Vector3(side * 0.36, 0.03, 0.75 - i * 0.6), material)
				bar.rotation.y = -side * 0.7
	pad.body_entered.connect(func(body: Node3D) -> void: pad_touched.emit(body, velocity, is_jump))
	return pad


func add_gem(point: Vector3) -> Area3D:
	var gem := Area3D.new()
	gem.position = point
	var shape := SphereShape3D.new()
	shape.radius = 0.75
	var collider := CollisionShape3D.new()
	collider.shape = shape
	gem.add_child(collider)
	gem.add_child(_gem.instantiate())
	gem.add_to_group("gems")
	gem.body_entered.connect(func(body: Node3D) -> void: gem_touched.emit(gem, body))
	root.add_child(gem)
	return gem


func add_goal(point: Vector3) -> void:
	var goal := _area(point, Vector3(2.6, 3.0, 0.6), Vector3(0, 1.5, 0))
	goal.add_child(_gate.instantiate())
	goal.body_entered.connect(func(body: Node3D) -> void: goal_touched.emit(body))


static func glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _area(point: Vector3, size: Vector3, offset: Vector3) -> Area3D:
	var area := Area3D.new()
	area.position = point
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = offset
	area.add_child(collider)
	root.add_child(area)
	return area


## "fixed" floors line their tiles up across the world; ramps and moving parts carry their own.
func _make_floor_material(line_color: Color, fixed: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = _albedo
	material.emission_enabled = true
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission = line_color
	material.emission_texture = _glow
	material.normal_enabled = true
	material.normal_texture = _normal
	material.roughness_texture = _rough
	material.roughness = 1.0
	material.metallic = 0.3
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_triplanar = true
	material.uv1_world_triplanar = fixed
	material.uv1_triplanar_sharpness = 8.0
	material.uv1_scale = Vector3(0.5, 0.5, 0.5)
	return material


func _add_box(body: PhysicsBody3D, size: Vector3, material: Material) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_add_mesh(body, size, Vector3.ZERO, material)


func _add_mesh(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = offset
	parent.add_child(visual)
	return visual


## Light tubes along the top and bottom edges. They are only visual, so the ball rolls over them.
## Parts of an edge that open onto a neighbouring floor are left out, so joined floors look like one.
func _add_rims(body: Node3D, size: Vector3, neighbours: Array) -> void:
	for along_x in [true, false]:
		var length: float = size.x if along_x else size.z
		var depth: float = size.z if along_x else size.x
		for side in [-0.5, 0.5]:
			var run_start := 0.0
			var steps := roundi(length * 2.0)          # checked every half unit
			var piece := length / steps
			for i in steps + 1:
				var closed := i == steps
				if not closed:
					var along: float = -length * 0.5 + (i + 0.5) * piece
					var out: float = depth * side + signf(side) * 0.05
					var probe := body.position + (Vector3(along, 0, out) if along_x else Vector3(out, 0, along))
					for other in neighbours:
						var gap: Vector3 = (probe - other[0]).abs()
						var half: Vector3 = other[1] * 0.5
						if gap.x < half.x and gap.z < half.z and gap.y < 0.01:
							closed = true
							break
				if closed:
					var span := i * piece - run_start
					if span > 0.01:
						var mid := -length * 0.5 + run_start + span * 0.5
						for y in [size.y * 0.5, -size.y * 0.5]:
							if along_x:
								_add_mesh(body, Vector3(span + 0.1, 0.1, 0.1), Vector3(mid, y, depth * side), rim)
							else:
								_add_mesh(body, Vector3(0.1, 0.1, span + 0.1), Vector3(depth * side, y, mid), rim)
					run_start = (i + 1) * piece
