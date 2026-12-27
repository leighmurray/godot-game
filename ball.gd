extends RigidBody3D
## The ball. Moving a rigid body has to happen inside the physics step; done anywhere else, the
## physics engine can overwrite the new position with the old one.

var placing: bool = false       # true until the physics step has carried out place_at()
var _spot: Vector3


func place_at(spot: Vector3) -> void:
	_spot = spot
	placing = true
	global_position = spot
	reset_physics_interpolation()


func _integrate_forces(body: PhysicsDirectBodyState3D) -> void:
	if placing:
		body.transform = Transform3D(Basis.IDENTITY, _spot)
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		placing = false
		reset_physics_interpolation.call_deferred()    # jump there, don't glide
