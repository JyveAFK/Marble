class_name Marble
extends RigidBody3D
## One racing marble. Each has small stats (STATS: speed, acceleration, weight, bounce,
## balanced so none is simply better) and its own look: colour, number, pattern (solid / striped / banded) and finish (glossy /
## matte / metallic), all drawn by one shared shader (marble.gdshader).

const NAMES := ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink"]
const COLORS := [Color("e63946"), Color("f4842d"), Color("f6c90e"), Color("3bb273"),
	Color("1fb5ad"), Color("2f6fde"), Color("8e5bd8"), Color("f06ba8")]

## Jyve's own marble names (Race.marble_names, inspector only). An empty or missing entry
## keeps the colour name.
static var custom_names := PackedStringArray()


## The name shown for marble i: its custom name if one is set, else its colour.
static func name_of(i: int) -> String:
	if i < custom_names.size() and custom_names[i].strip_edges() != "":
		return custom_names[i].strip_edges()
	return NAMES[i]


## Reads Race.marble_names as saved on a race scene's root node, without building the
## scene, so the title screen's picker shows the same names as the race.
static func names_in_scene(path: String) -> PackedStringArray:
	var scene := load(path) as PackedScene
	if scene == null:
		return PackedStringArray()
	var state := scene.get_state()
	for j in state.get_node_property_count(0):
		if state.get_node_property_name(0, j) == &"marble_names":
			return PackedStringArray(state.get_node_property_value(0, j))
	return PackedStringArray()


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

## True while touching the track (not just another marble).
var on_track := false


var _prev_v := Vector3.ZERO
var _prev_contacts := {}
var _cooldown := {}
## Physics ticks to ignore impacts for (after a teleport).
var _quiet_ticks := 0


static func create(i: int) -> Marble:
	var m := Marble.new()
	m.index = i
	m.marble_name = name_of(i)
	m.color = COLORS[i]
	m.style = LOOKS[i][0]
	m.finish = LOOKS[i][1]
	m.number = i + 1
	m.name = "Marble%d_%s" % [i + 1, NAMES[i]]
	m._build()
	return m


func _build() -> void:
	var r := TrackConst.MARBLE_RADIUS
	mass = 1.0 + float(stat(2) - 3) * WEIGHT_PER_POINT
	continuous_cd = true
	can_sleep = false
	angular_damp = 0.3
	var pm := PhysicsMaterial.new()
	pm.friction = 0.5
	pm.bounce = 0.25 + float(stat(3) - 3) * BOUNCE_PER_POINT
	physics_material_override = pm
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
	mi.material_override = make_material(color, style, finish, number)
	# Marbles cast no real shadow (cheaper, and no shadow-map shimmer on web/mobile): a soft
	# blob on the floor below stands in for it. They still receive light and specular.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_blob = MeshInstance3D.new()
	_blob.name = "BlobShadow"
	_blob.mesh = _blob_mesh()
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob.top_level = true
	_blob.visible = false
	add_child(_blob)


## Blob shadow: how far below the marble's centre the floor is looked for (m), and how
## dark it is when the marble sits on the floor (fades out with height).
const BLOB_REACH := 1.5
const BLOB_ALPHA := 0.55

var _blob: MeshInstance3D
static var _blob_shared: PlaneMesh


static func _blob_mesh() -> PlaneMesh:
	if _blob_shared != null:
		return _blob_shared
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 1))
	g.set_color(1, Color(0, 0, 0, 0))
	g.add_point(0.45, Color(0, 0, 0, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.albedo_color = Color(1, 1, 1, BLOB_ALPHA)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var r := TrackConst.MARBLE_RADIUS
	_blob_shared = PlaneMesh.new()
	_blob_shared.size = Vector2(r * 2.6, r * 2.6)
	_blob_shared.material = mat
	return _blob_shared


func _physics_process(_delta: float) -> void:
	_place_blob()


## Puts the blob on the first non-marble surface below the marble.
func _place_blob() -> void:
	if _blob == null or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var from := global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * BLOB_REACH)
	var skip: Array[RID] = [get_rid()]
	q.exclude = skip
	var hit := {}
	for _try in 3:
		hit = space.intersect_ray(q)
		if hit.is_empty() or not (hit.collider is Marble):
			break
		skip.append((hit.collider as Marble).get_rid())
		q.exclude = skip
	if hit.is_empty() or hit.collider is Marble:
		_blob.visible = false
		return
	var n: Vector3 = hit.normal
	var p: Vector3 = hit.position
	var r := TrackConst.MARBLE_RADIUS
	var h := clampf((from.distance_to(p) - r) / (BLOB_REACH - r), 0.0, 1.0)
	var was_visible := _blob.visible
	_blob.visible = true
	var b := Basis(Quaternion(Vector3.UP, n)).scaled(Vector3.ONE * lerpf(1.0, 1.6, h))
	_blob.global_transform = Transform3D(b, p + n * 0.01)
	_blob.transparency = h
	if not was_visible:
		_blob.reset_physics_interpolation()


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


## How each marble looks, by index: pattern and finish (see marble.gdshader). Every marble
## also carries its number (index + 1), pool-ball style.
const STYLES := ["solid", "striped", "banded"]
const FINISHES := {
	"glossy": {"metallic": 0.0, "roughness": 0.12, "specular": 0.75, "sheen": 0.25},
	"matte": {"metallic": 0.0, "roughness": 0.75, "specular": 0.3, "sheen": 0.0},
	"metallic": {"metallic": 0.85, "roughness": 0.28, "specular": 0.5, "sheen": 0.6},
}
const LOOKS := [
	["solid", "glossy"], ["striped", "matte"], ["solid", "metallic"], ["striped", "glossy"],
	["banded", "metallic"], ["solid", "matte"], ["striped", "metallic"], ["banded", "glossy"],
]

static var _shader: Shader

## M6 marble stats, 1-5 each, every marble's adding up to 12 so none is simply better:
## [speed, acceleration, weight, bounce]. Each point away from 3 is a small nudge (see
## the *_PER_POINT constants), well under the race-place rules, so races stay chaotic.
const STAT_NAMES := ["Speed", "Acceleration", "Weight", "Bounce"]
const STATS := [
	[4, 3, 2, 3], [3, 4, 3, 2], [2, 3, 4, 3], [3, 2, 3, 4],
	[4, 2, 4, 2], [2, 4, 2, 4], [3, 3, 3, 3], [5, 3, 2, 2],
]
## Top speed: +-1.2% per point.
const SPEED_PER_POINT := 0.012
## Speed-up push on slow stretches: +-8% per point.
const ACCEL_PER_POINT := 0.08
## Mass (how hard it knocks others and how little it's knocked): +-6% per point.
const WEIGHT_PER_POINT := 0.06
## Bounciness: +-0.04 per point (0.25 at 3).
const BOUNCE_PER_POINT := 0.04

## Pattern ("solid", "striped" or "banded"), finish ("glossy", "matte" or "metallic") and number.
var style := "solid"
var finish := "glossy"
var number := 0


## When false (the default, set from Race.use_marble_stats) every marble rolls exactly
## the same: every stat counts as 3.
static var use_stats := false


## Stat k (0 speed, 1 acceleration, 2 weight, 3 bounce) of this marble, 1-5 (3 when stats are off).
func stat(k: int) -> int:
	if not use_stats:
		return 3
	return int(STATS[index][k]) if index < STATS.size() else 3


## Top speed factor from the speed stat (1.0 at 3).
func speed_factor() -> float:
	return 1.0 + float(stat(0) - 3) * SPEED_PER_POINT


## Speed-up factor from the acceleration stat (1.0 at 3).
func accel_factor() -> float:
	return 1.0 + float(stat(1) - 3) * ACCEL_PER_POINT


## A material for one marble, from the one shared marble shader.
static func make_material(c: Color, p_style := "solid", p_finish := "glossy", p_number := 0) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://marbles/marble.gdshader") as Shader
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("base_color", c)
	m.set_shader_parameter("style", maxi(STYLES.find(p_style), 0))
	m.set_shader_parameter("number", p_number)
	var f: Dictionary = FINISHES.get(p_finish, FINISHES.glossy)
	for key: String in f:
		m.set_shader_parameter(key, f[key])
	return m


## Teleports the marble (checkpoint resets), keeping interpolation from smearing it.
func teleport(pos: Vector3, velocity: Vector3) -> void:
	global_position = pos
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_prev_v = velocity
	_quiet_ticks = 3
	reset_physics_interpolation()
	if _blob != null:
		_blob.visible = false
