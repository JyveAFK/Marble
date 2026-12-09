extends Node3D
## M0 smoke scene: a sphere rolls down a ramp. Proves rendering and Jolt physics run on
## each export target.

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2b3440")
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.4
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ramp := StaticBody3D.new()
	ramp.rotation_degrees = Vector3(0, 0, -12)
	var ramp_shape := CollisionShape3D.new()
	ramp_shape.shape = BoxShape3D.new()
	ramp_shape.shape.size = Vector3(20, 0.4, 4)
	ramp.add_child(ramp_shape)
	var ramp_mesh := MeshInstance3D.new()
	ramp_mesh.mesh = BoxMesh.new()
	ramp_mesh.mesh.size = Vector3(20, 0.4, 4)
	ramp_mesh.material_override = TrackMaterials.get_material("track")
	ramp.add_child(ramp_mesh)
	add_child(ramp)
	var ball := RigidBody3D.new()
	ball.position = Vector3(-8, 3, 0)
	ball.continuous_cd = true
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = TrackConst.MARBLE_RADIUS
	ball.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = SphereMesh.new()
	mesh.mesh.radius = TrackConst.MARBLE_RADIUS
	mesh.mesh.height = TrackConst.MARBLE_RADIUS * 2.0
	mesh.material_override = TrackMaterials.get_material("gate")
	ball.add_child(mesh)
	add_child(ball)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4, 12)
	add_child(cam)
	cam.look_at(Vector3(0, 0, 0))
	DebugOverlay.seed_text = "test sphere"
	await get_tree().create_timer(3.0).timeout
	print("test_sphere: ball at %s after 3 s" % ball.position)
