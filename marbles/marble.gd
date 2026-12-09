class_name Marble
extends RigidBody3D
## One racing marble. All eight are identical apart from colour: the race is pure
## physics luck. The look is clean, opaque plastic with a white band so the roll shows.

const NAMES := ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink"]
const COLORS := [Color("e63946"), Color("f4842d"), Color("f6c90e"), Color("3bb273"),
	Color("1fb5ad"), Color("2f6fde"), Color("8e5bd8"), Color("f06ba8")]

## Index 0-7, also the start lane.
var index := 0
var marble_name := ""
var color := Color.WHITE

static var _physics_material: PhysicsMaterial


static func create(i: int) -> Marble:
	var m := Marble.new()
	m.index = i
	m.marble_name = NAMES[i]
	m.color = COLORS[i]
	m.name = "Marble%d_%s" % [i + 1, m.marble_name]
	m._build()
	return m


func _build() -> void:
	var r := TrackConst.MARBLE_RADIUS
	mass = 1.0
	continuous_cd = true
	can_sleep = false
	angular_damp = 0.3
	if _physics_material == null:
		_physics_material = PhysicsMaterial.new()
		_physics_material.friction = 0.5
		_physics_material.bounce = 0.25
	physics_material_override = _physics_material
	var shape := SphereShape3D.new()
	shape.radius = r
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	add_child(cs)
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = make_material(color)
	add_child(mi)


## Plastic material with a white band round the equator and white pole dots.
static func make_material(c: Color) -> StandardMaterial3D:
	var w := 64
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var v := (float(y) + 0.5) / float(h)
		var band := absf(v - 0.5) < 0.07 or v < 0.1 or v > 0.9
		for x in w:
			img.set_pixel(x, y, Color.WHITE if band else c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.22
	m.metallic_specular = 0.6
	m.clearcoat_enabled = true
	m.clearcoat = 0.5
	m.clearcoat_roughness = 0.15
	return m


## Teleports the marble (checkpoint resets), keeping interpolation from smearing it.
func teleport(pos: Vector3, velocity: Vector3) -> void:
	global_position = pos
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
