extends RefCounted
## Builds course pieces: floors, light tubes, moving parts, pads, gems and the gate.

signal gem_touched(gem: Area3D, body: Node3D)
signal goal_touched(body: Node3D)
signal pad_touched(body: Node3D, velocity: Vector3, is_shot: bool)

const Track := preload("res://track.gd")
const GRAVITY := 30.0
const DRAG := 0.15               # the ball's own damping plus the engine's default 0.1

var root: Node3D
var movers: Array = []
var shots: Array = []            # {from, to, time}, kept for the tests
var track: Track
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
	track = Track.new()
	movers.clear()
	shots.clear()
	loose_material = _make_floor_material(line_color)
	loose_material.uv1_triplanar = true
	loose_material.uv1_triplanar_sharpness = 8.0
	loose_material.uv1_scale = Vector3(0.5, 0.5, 0.5)
	floor_material = _make_floor_material(line_color)
	rim = glow_material(rim_color)
	rim.cull_mode = BaseMaterial3D.CULL_DISABLED


func build(level: Dictionary) -> void:
	add_track(level.get("track", []))
	for dish in level.get("dishes", []):
		var middle: Vector3 = track.place(Vector2(dish["at"], 0)).origin if dish.has("at") else Vector3.ZERO
		if dish.has("at"):
			middle.y -= dish["depth"]
		add_dish(middle, dish["radius"], dish["depth"], dish["hole"])
	for d in level.get("crumbles", []):
		var spot := track.place(Vector2(d, 0))
		spot.origin.y -= 0.5
		add_crumble(spot)
	for entry in level.get("slides", []):
		var spot := track.place(Vector2(entry["at"], 0))
		var size := Vector3(3, 1.8, 1)
		var mover := AnimatableBody3D.new()
		spot.origin += spot.basis.y * 1.2
		mover.transform = spot
		mover.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		_add_box(mover, size, loose_material)
		_add_rims(mover, size)
		root.add_child(mover)
		var swing: Vector3 = spot.basis.x * float(entry["reach"])
		movers.append({"body": mover, "a": spot.origin - swing, "b": spot.origin + swing, "period": entry["period"],
			"phase": entry["phase"], "d": entry["at"], "reach": entry["reach"]})
	for post in level.get("posts", []):
		var dish: Dictionary = level["dishes"][0]
		add_bumper(Vector3(post.x, float(dish["depth"]) * post.length_squared() / pow(dish["radius"], 2) - 0.1, post.y))
	for entry in level.get("boosts", []):
		var spot := track.place(Vector2(entry.x, entry.y))
		add_pad(spot, -spot.basis.z * float(entry.z))
	for entry in level.get("shots", []):
		add_shot(track.place(entry["from"]), track.place(entry["to"]).origin, entry["time"])
	for at in level["gems"]:
		add_gem(gem_spot(at))
	if level.has("name"):
		add_goal(track.place(Vector2(track.length() - 3.0, 0)))


func gem_spot(at: Vector2) -> Vector3:
	var spot := track.place(at)
	return spot.origin + spot.basis.y * 0.9


func animate(clock: float) -> void:
	for mover in movers:
		var phase: float = 0.5 - 0.5 * cos((clock / float(mover["period"]) + float(mover["phase"])) * TAU)
		var a: Vector3 = mover["a"]
		mover["body"].position = a.lerp(mover["b"], phase)


## Lays more track after what is already there. Returns the new bodies.
func add_track(segments: Array) -> Array:
	var bodies: Array = []
	for run in track.extend(segments):
		bodies.append(_add_run(run))
	return bodies


func _add_run(run: Dictionary) -> StaticBody3D:
	var rows: Array = run["samples"]
	var strips := 2
	for sample in rows:
		if absf(sample["curl"]) > 0.01:
			strips = 14
	var top := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var under := PackedVector3Array()
	var down := PackedVector3Array()
	for sample in rows:
		for j in strips + 1:
			var side: float = sample["width"] * (float(j) / strips - 0.5)
			var spot := Track.surface(sample, side)
			top.append(spot.origin)
			normals.append(spot.basis.y)
			tangents.append_array([spot.basis.x.x, spot.basis.x.y, spot.basis.x.z, 1.0])
			uvs.append(Vector2(side * 0.5, -float(sample["d"]) * 0.5))
			under.append(spot.origin - spot.basis.y * 0.45)
			down.append(-spot.basis.y)
	var count := top.size()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	var below := PackedInt32Array()
	for i in rows.size() - 1:
		for j in strips:
			var a := i * (strips + 1) + j
			var c := a + strips + 1
			for k in [a, c, c + 1, a, c + 1, a + 1]:
				indices.append(k)
				faces.append(top[k])
			below.append_array([count + a, count + c + 1, count + c, count + a, count + a + 1, count + c + 1])
	indices.append_array(below)
	top.append_array(under)
	normals.append_array(down)
	tangents.append_array(tangents.duplicate())
	uvs.append_array(uvs.duplicate())
	var body := _surface_body(top, normals, tangents, uvs, indices, faces, floor_material)

	# Light tubes along both edges, and across the ends where the floor stops.
	var tubes := {"points": PackedVector3Array(), "indices": PackedInt32Array()}
	for edge in [-0.5, 0.5]:
		for depth in [0.0, 0.45]:
			var line: Array = []
			for sample in rows:
				var spot := Track.surface(sample, sample["width"] * edge)
				line.append([spot.origin - spot.basis.y * depth, spot.basis.x, spot.basis.y])
			_tube(tubes, line)
	for cap in [["cap_start", 0], ["cap_end", -1]]:
		if run[cap[0]]:
			var sample: Dictionary = rows[cap[1]]
			for depth in [0.0, 0.45]:
				var line: Array = []
				for j in strips + 1:
					var spot := Track.surface(sample, sample["width"] * (float(j) / strips - 0.5))
					line.append([spot.origin - spot.basis.y * depth, spot.basis.z, spot.basis.y])
				_tube(tubes, line)
	_add_tubes(body, tubes)
	return body


## A round bowl. "at" is the lowest point; a hole in the middle is optional.
func add_dish(at: Vector3, radius: float, depth: float, hole: float) -> StaticBody3D:
	var rings := 14
	var spokes := 56
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	for i in rings + 1:
		var r := lerpf(hole, radius, float(i) / rings)
		for j in spokes + 1:
			var angle := TAU * j / spokes
			var out := Vector3(cos(angle), 0, sin(angle))
			points.append(at + out * r + Vector3(0, depth * r * r / (radius * radius), 0))
			normals.append((Vector3.UP - out * (2.0 * depth * r / (radius * radius))).normalized())
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
			uvs.append(Vector2(out.x, out.z) * r * 0.5)
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	for i in rings:
		for j in spokes:
			var a := i * (spokes + 1) + j
			var c := a + spokes + 1
			if i == 0 and hole == 0.0:
				for k in [a, c, c + 1]:
					indices.append(k)
					faces.append(points[k])
				continue
			for k in [a, c, c + 1, a, c + 1, a + 1]:
				indices.append(k)
				faces.append(points[k])
	var material := floor_material.duplicate() as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := _surface_body(points, normals, tangents, uvs, indices, faces, material)
	var tubes := {"points": PackedVector3Array(), "indices": PackedInt32Array()}
	for r in ([hole, radius] if hole > 0.0 else [radius]):
		var line: Array = []
		for j in spokes + 1:
			var out := Vector3(cos(TAU * j / spokes), 0, sin(TAU * j / spokes))
			line.append([at + out * r + Vector3(0, depth * r * r / (radius * radius), 0), out, Vector3.UP])
		_tube(tubes, line)
	_add_tubes(body, tubes)
	return body


## The Comet Drop target: a flat disc with scoring rings, given as [radius, colour] from the outside in.
func add_target(at: Vector3, rings: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CylinderShape3D.new()
	shape.radius = rings[0][0]
	shape.height = 1.0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = -0.5
	body.add_child(collider)
	for i in rings.size():
		var disc := CylinderMesh.new()
		disc.top_radius = rings[i][0]
		disc.bottom_radius = rings[i][0]
		disc.height = 1.0 if i == 0 else 0.1
		disc.radial_segments = 48
		disc.material = glow_material((rings[i][1] as Color).darkened(0.72))
		var visual := MeshInstance3D.new()
		visual.mesh = disc
		visual.position.y = 0.05 * i - disc.height * 0.5
		body.add_child(visual)
		var hoop := TorusMesh.new()
		hoop.outer_radius = rings[i][0]
		hoop.inner_radius = rings[i][0] - 0.25
		hoop.rings = 48
		hoop.material = glow_material(rings[i][1])
		var hoop_visual := MeshInstance3D.new()
		hoop_visual.mesh = hoop
		hoop_visual.position.y = 0.05 * i + 0.02
		hoop_visual.scale.y = 0.5
		body.add_child(hoop_visual)
	root.add_child(body)
	return body


func _surface_body(points: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, uvs: PackedVector2Array,
		indices: PackedInt32Array, faces: PackedVector3Array, material: Material) -> StaticBody3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.add_child(collider)
	body.add_child(visual)
	root.add_child(body)
	return body


## Adds a thin square tube through a line of [point, sideways, up] to "tubes".
func _tube(tubes: Dictionary, line: Array) -> void:
	const HALF := 0.055
	var points: PackedVector3Array = tubes["points"]
	var indices: PackedInt32Array = tubes["indices"]
	var first := points.size()
	for entry in line:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(entry[0] + (entry[1] * corner.x + entry[2] * corner.y) * HALF)
	for i in line.size() - 1:
		for k in 4:
			var a := first + i * 4 + k
			var b := first + i * 4 + (k + 1) % 4
			indices.append_array([a, b, b + 4, a, b + 4, a + 4])
	tubes["points"] = points
	tubes["indices"] = indices


func _add_tubes(body: Node3D, tubes: Dictionary) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tubes["points"]
	arrays[Mesh.ARRAY_INDEX] = tubes["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, rim)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(visual)


## A tile that shakes and drops soon after it is touched, then comes back.
func add_crumble(spot: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = spot
	var size := Vector3(2.5, 1, 2.5)
	_add_box(body, size, loose_material)
	_add_rims(body, size)
	body.add_to_group("crumbles")
	body.set_meta("home", spot.origin)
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


## Boost pads (cyan arrows) set your speed.
func add_pad(spot: Transform3D, velocity: Vector3) -> void:
	var pad := _area(spot, Vector3(1.8, 0.6, 1.8), Vector3(0, 0.3, 0))
	var material := glow_material(Color("38d9ff"))
	for i in 3:
		for side in [-1.0, 1.0]:
			var bar := _add_mesh(pad, Vector3(0.95, 0.05, 0.16), Vector3(side * 0.36, 0.04, 0.75 - i * 0.6), material)
			bar.rotation.y = -side * 0.7
	pad.body_entered.connect(func(body: Node3D) -> void: pad_touched.emit(body, velocity, false))


## Shots (gold rings) throw the ball to a far point: the risky shortcut.
func add_shot(spot: Transform3D, to: Vector3, time: float) -> void:
	var pad := _area(spot, Vector3(1.5, 0.6, 1.5), Vector3(0, 0.3, 0))
	var material := glow_material(Color("ffc21a"))
	for i in 3:
		var ring := TorusMesh.new()
		ring.outer_radius = 0.8 - i * 0.25
		ring.inner_radius = ring.outer_radius - 0.09
		ring.material = material
		var visual := MeshInstance3D.new()
		visual.mesh = ring
		visual.position.y = 0.04
		visual.scale.y = 0.4
		pad.add_child(visual)
	var target := to + Vector3(0, 0.5, 0)
	shots.append({"from": spot.origin, "to": target, "time": time})
	pad.body_entered.connect(func(body: Node3D) -> void:
		var way := target - body.global_position
		var reach := (1.0 - exp(-DRAG * time)) / DRAG  # how far a speed of 1 gets in that time, with drag
		way.y += GRAVITY * (time - reach) / DRAG
		pad_touched.emit(body, way / reach, true))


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


func add_goal(spot: Transform3D) -> void:
	var goal := _area(spot, Vector3(2.6, 3.0, 0.8), Vector3(0, 1.5, 0))
	goal.add_child(_gate.instantiate())
	goal.body_entered.connect(func(body: Node3D) -> void: goal_touched.emit(body))


static func glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _area(spot: Transform3D, size: Vector3, offset: Vector3) -> Area3D:
	var area := Area3D.new()
	area.transform = spot
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = offset
	area.add_child(collider)
	root.add_child(area)
	return area


func _make_floor_material(line_color: Color) -> StandardMaterial3D:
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


## Light tubes round the top and bottom edges of a box. They are only visual.
func _add_rims(body: Node3D, size: Vector3) -> void:
	for y in [size.y * 0.5, -size.y * 0.5]:
		for side in [-0.5, 0.5]:
			_add_mesh(body, Vector3(size.x + 0.1, 0.1, 0.1), Vector3(0, y, size.z * side), rim)
			_add_mesh(body, Vector3(0.1, 0.1, size.z + 0.1), Vector3(size.x * side, y, 0), rim)
