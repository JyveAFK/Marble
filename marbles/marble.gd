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
	if i < NAMES.size():
		return NAMES[i]
	return "%s %d" % [NAMES[i % NAMES.size()], i + 1]


## Most marbles a race can have (Race.marble_count, for testing big fields).
const MAX_MARBLES := 32


## Colour of marble i. Marbles 9-32 (test fields) reuse the eight colours, darker,
## lighter or shifted a little per set of eight.
static func color_of(i: int) -> Color:
	var base: Color = COLORS[i % COLORS.size()]
	match (i / COLORS.size()) % 4:
		1:
			return base.darkened(0.3)
		2:
			return base.lightened(0.35)
		3:
			return Color.from_hsv(fposmod(base.h + 0.05, 1.0), base.s * 0.8, base.v * 0.85)
	return base


## [pattern, finish] of marble i. Marbles 9-32 step through the other patterns and
## finishes so each set of eight mixes solids, stripes and bands differently.
static func look_of(i: int) -> Array:
	var base: Array = LOOKS[i % LOOKS.size()]
	var set_i := i / LOOKS.size()
	if set_i == 0:
		return base
	var fin_keys: Array = FINISHES.keys()
	var st: String = STYLES[(STYLES.find(base[0]) + set_i) % STYLES.size()]
	var fi: String = fin_keys[(fin_keys.find(base[1]) + set_i * 2) % fin_keys.size()]
	return [st, fi]


## Reads Race.marble_names as saved on a race scene's root node, without building the
## scene, so the title screen's picker shows the same names as the race.
static func names_in_scene(path: String) -> PackedStringArray:
	return PackedStringArray(scene_value(path, &"marble_names", PackedStringArray()))


## A property's value as saved on a scene's root node (default if it isn't saved there,
## i.e. left at the script's default).
static func scene_value(path: String, prop: StringName, fallback: Variant) -> Variant:
	var scene := load(path) as PackedScene
	if scene == null:
		return fallback
	var state := scene.get_state()
	for j in state.get_node_property_count(0):
		if state.get_node_property_name(0, j) == prop:
			return state.get_node_property_value(0, j)
	return fallback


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
	m.color = color_of(i)
	var look := look_of(i)
	m.style = look[0]
	m.finish = look[1]
	m.number = i + 1
	m.name = "Marble%d_%s" % [i + 1, NAMES[i % NAMES.size()]]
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
	# Marbles cast no real shadow (cheaper, and no shadow-map shimmer on web/mobile): the
	# track's shader darkens the floor under each one instead (see update_shadows). They
	# still receive light and specular.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Soft shadow under marbles, drawn by the track's shader (track/track.gdshader): up to
## SHADOW_SLOTS marbles (the nearest to the camera, see update_shadows) go to the global
## shader uniforms marble_shadow_0..7 (xyz = centre, w = darkness), and every track
## surface below one within SHADOW_REACH is darkened.
## Being part of the track's own surface, it follows curves, bumps and edges exactly, and
## works on every renderer (Decal nodes don't work in Compatibility). Must match the
## shader's REACH.
const SHADOW_REACH := 1.5
const SHADOW_ALPHA := 0.55
const SHADOW_SLOTS := 8


## Puts marble shadows into the track shader's slots: the SHADOW_SLOTS marbles nearest
## to `from` (the camera) get one; unused slots are cleared. Called by Race every frame.
static func update_shadows(marbles: Array, from: Vector3) -> void:
	var near: Array = []
	for m in marbles:
		var mb := m as Marble
		if mb != null and is_instance_valid(mb) and mb.is_inside_tree() and mb.visible:
			near.append(mb)
	if near.size() > SHADOW_SLOTS:
		near.sort_custom(func(a: Marble, b: Marble) -> bool:
			return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for k in SHADOW_SLOTS:
		var v := Vector4.ZERO
		if k < near.size():
			var p := (near[k] as Marble).get_global_transform_interpolated().origin
			v = Vector4(p.x, p.y, p.z, SHADOW_ALPHA)
		RenderingServer.global_shader_parameter_set("marble_shadow_%d" % k, v)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var v := state.linear_velocity
	var touching_track := false
	var contacts := {}
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		var shape_idx := state.get_contact_collider_shape(i)
		if not (other is Marble):
			touching_track = true
		# Integer key: cheaper than a string per contact per tick in a big pack.
		var key := state.get_contact_collider_id(i) * 64 + shape_idx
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

## What every marble is made of, looks only (setup page "Material", saved in GameSettings).
## Colours, patterns and numbers stay; Classic uses each marble's own finish above.
const MATERIALS := ["Classic", "Glass", "Steel", "Wood", "Radioactive"]
enum { CLASSIC, GLASS, STEEL, WOOD, RADIOACTIVE }
## Surface settings per material, in place of the marble's own finish.
const MATERIAL_FINISHES := {
	GLASS: {"metallic": 0.0, "roughness": 0.04, "specular": 0.9, "sheen": 0.3},
	STEEL: {"metallic": 0.6, "roughness": 0.24, "specular": 0.6, "sheen": 0.5},
	WOOD: {"metallic": 0.0, "roughness": 0.55, "specular": 0.35, "sheen": 0.08},
	RADIOACTIVE: {"metallic": 0.0, "roughness": 0.35, "specular": 0.4, "sheen": 0.0},
}
static var material_kind := CLASSIC

static var _shader: Shader
## Glass is see-through, which needs a shader of its own (same code, see marble_look.gdshaderinc).
static var _glass_shader: Shader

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


## A material for one marble, from the shared marble shader, in the material picked
## (material_kind).
static func make_material(c: Color, p_style := "solid", p_finish := "glossy", p_number := 0) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://marbles/marble.gdshader") as Shader
		_glass_shader = load("res://marbles/marble_glass.gdshader") as Shader
	var m := ShaderMaterial.new()
	m.shader = _glass_shader if material_kind == GLASS else _shader
	m.set_shader_parameter("kind", material_kind)
	m.set_shader_parameter("base_color", c)
	m.set_shader_parameter("style", maxi(STYLES.find(p_style), 0))
	m.set_shader_parameter("number", p_number)
	var f: Dictionary = MATERIAL_FINISHES.get(material_kind, FINISHES.get(p_finish, FINISHES.glossy))
	for key: String in f:
		m.set_shader_parameter(key, f[key])
	return m


## Redraws the marble in the material picked now.
func refresh_material() -> void:
	($Mesh as MeshInstance3D).material_override = make_material(color, style, finish, number)


## Teleports the marble (checkpoint resets), keeping interpolation from smearing it.
func teleport(pos: Vector3, velocity: Vector3) -> void:
	global_position = pos
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_prev_v = velocity
	_quiet_ticks = 3
	reset_physics_interpolation()
