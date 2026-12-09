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

## A new contact hit hard enough to be heard. kind: "marble", "track", "peg", "diverter",
## "switch", "gate" or "funnel"; strength: approach speed in m/s.
signal impact(kind: String, strength: float, other: Object, pos: Vector3)

## Approach speed (m/s) below which a new contact is silent (rolling, resting).
const IMPACT_MIN_SPEED := 0.45
## Seconds between two impact sounds of the same kind from one marble.
const IMPACT_COOLDOWN := 0.05

## True while touching the track (not just another marble): drives the rolling sound.
var on_track := false
## Set by the race: false keeps the rolling loop quiet (before the start).
var sound_enabled := true

static var _physics_material: PhysicsMaterial

var _roll: AudioStreamPlayer3D
var _roll_level := 0.0
var _prev_v := Vector3.ZERO
var _prev_contacts := {}
var _cooldown := {}
## Physics ticks to ignore impacts for (after a teleport).
var _quiet_ticks := 0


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
	# Contacts are read in _integrate_forces for impact and rolling sounds.
	contact_monitor = true
	max_contacts_reported = 6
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
	_roll = AudioStreamPlayer3D.new()
	_roll.name = "Roll"
	_roll.bus = &"SFX"
	_roll.stream = SoundBank.roll_loop()
	_roll.unit_size = 4.0
	_roll.max_distance = 40.0
	_roll.volume_db = -80.0
	_roll.max_polyphony = 1
	add_child(_roll)


func _ready() -> void:
	if _roll.stream != null:
		_roll.play(randf() * 1.9)


func _process(delta: float) -> void:
	if _roll == null:
		return
	var speed := linear_velocity.length()
	var want := 0.0
	if sound_enabled and on_track:
		want = pow(clampf(speed / 5.0, 0.0, 1.0), 0.8)
	_roll_level = lerpf(_roll_level, want, 1.0 - exp(-12.0 * delta))
	_roll.volume_db = linear_to_db(maxf(_roll_level * 0.7, 0.0001))
	_roll.pitch_scale = clampf(0.7 + speed * 0.09, 0.7, 1.6)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var v := state.linear_velocity
	var touching_track := false
	var contacts := {}
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		var shape_idx := state.get_contact_collider_shape(i)
		if not (other is Marble):
			touching_track = true
		var key := "%d:%d" % [state.get_contact_collider_id(i), shape_idx]
		contacts[key] = true
		if _quiet_ticks > 0 or _prev_contacts.has(key):
			continue
		var kind := surface_kind(other, shape_idx)
		if kind == "marble":
			# Both marbles see the contact: only the lower index plays it.
			if (other as Marble).index < index:
				continue
		var strength := 0.0
		if kind == "marble":
			# The other marble's velocity has already changed: use how hard this one was knocked.
			strength = (v - _prev_v).length() * 1.5
		else:
			var n := state.get_contact_local_normal(i)
			var rel := _prev_v - state.get_contact_collider_velocity_at_position(i)
			strength = absf(rel.dot(n))
		if strength < IMPACT_MIN_SPEED:
			continue
		var now := Time.get_ticks_msec() / 1000.0
		if now - float(_cooldown.get(kind, -1.0)) < IMPACT_COOLDOWN:
			continue
		_cooldown[kind] = now
		impact.emit(kind, strength, other, state.transform.origin)
	_prev_contacts = contacts
	on_track = touching_track
	_prev_v = v
	if _quiet_ticks > 0:
		_quiet_ticks -= 1


## What a marble hit, for picking a sound: CollisionShape3D (or body) meta "sfx", else "track".
static func surface_kind(other: Object, shape_idx: int) -> String:
	if other is Marble:
		return "marble"
	var body := other as CollisionObject3D
	if body == null:
		return "track"
	var owner_id := body.shape_find_owner(shape_idx)
	var node := body.shape_owner_get_owner(owner_id) as Node
	if node != null and node.has_meta("sfx"):
		return String(node.get_meta("sfx"))
	if body.has_meta("sfx"):
		return String(body.get_meta("sfx"))
	return "track"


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
	_prev_v = velocity
	_quiet_ticks = 3
	reset_physics_interpolation()
