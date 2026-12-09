class_name Daylight
extends RefCounted
## Time of day for the sky, the sun (or moon) and the ambient light, from a few presets,
## like the time-of-day choices in Downhill Surf and Solar Punk Glider. "Match my clock"
## (the default) blends the presets by the player's local time. The sky is the cheap
## world/sky.gdshader, fine on web and phones.
##
## Choices (GameSettings.time_of_day): see NAMES.

const NAMES := ["Match my clock", "Morning", "Midday", "Golden hour", "Night", "Black (classic)"]
enum { CLOCK, MORNING, MIDDAY, GOLDEN, NIGHT, BLACK }

const PRESETS := {
	MORNING: {"zenith": Color(0.22, 0.47, 0.86), "horizon": Color(0.86, 0.9, 0.95), "below": Color(0.45, 0.5, 0.6),
		"sun": Color(1.0, 0.9, 0.78), "energy": 1.1, "elev": 18.0, "azim": 62.0,
		"ambient": Color(0.64, 0.72, 0.9), "ambient_energy": 0.55, "stars": 0.0, "glow": 0.35, "disc": 1.0},
	MIDDAY: {"zenith": Color(0.12, 0.38, 0.85), "horizon": Color(0.68, 0.84, 0.97), "below": Color(0.4, 0.48, 0.58),
		"sun": Color(1.0, 0.96, 0.9), "energy": 1.25, "elev": 58.0, "azim": -10.0,
		"ambient": Color(0.62, 0.7, 0.88), "ambient_energy": 0.6, "stars": 0.0, "glow": 0.3, "disc": 1.0},
	GOLDEN: {"zenith": Color(0.24, 0.32, 0.66), "horizon": Color(1.0, 0.68, 0.44), "below": Color(0.45, 0.35, 0.38),
		"sun": Color(1.0, 0.66, 0.36), "energy": 1.3, "elev": 8.0, "azim": -60.0,
		"ambient": Color(0.6, 0.5, 0.66), "ambient_energy": 0.5, "stars": 0.0, "glow": 0.5, "disc": 1.0},
	NIGHT: {"zenith": Color(0.015, 0.03, 0.1), "horizon": Color(0.07, 0.12, 0.25), "below": Color(0.02, 0.03, 0.07),
		"sun": Color(0.62, 0.72, 1.0), "energy": 0.45, "elev": 38.0, "azim": -25.0,
		"ambient": Color(0.2, 0.26, 0.45), "ambient_energy": 0.45, "stars": 1.0, "glow": 0.15, "disc": 0.8},
	BLACK: {"zenith": Color.BLACK, "horizon": Color.BLACK, "below": Color.BLACK,
		"sun": Color(1, 1, 1), "energy": 0.9, "elev": 35.0, "azim": -35.0,
		"ambient": Color.BLACK, "ambient_energy": 0.0, "stars": 0.0, "glow": 0.0, "disc": 0.0},
}
## Match my clock: [hour, preset] keyframes over the day, blended in between.
const CLOCK_KEYS := [[0.0, NIGHT], [5.0, NIGHT], [7.0, MORNING], [10.5, MIDDAY], [15.0, MIDDAY],
	[18.0, GOLDEN], [19.5, GOLDEN], [21.0, NIGHT], [24.0, NIGHT]]

static var _sky_material: ShaderMaterial


## The preset to show for a choice; for Match my clock, the blend for this hour (0-24).
static func values(choice: int, hour := -1.0) -> Dictionary:
	if choice != CLOCK:
		return PRESETS.get(choice, PRESETS[MIDDAY])
	if hour < 0.0:
		var now := Time.get_time_dict_from_system()
		hour = float(now.hour) + float(now.minute) / 60.0
	for i in CLOCK_KEYS.size() - 1:
		var a: Array = CLOCK_KEYS[i]
		var b: Array = CLOCK_KEYS[i + 1]
		if hour >= float(a[0]) and hour <= float(b[0]):
			var f := (hour - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			return blend(PRESETS[a[1]], PRESETS[b[1]], f)
	return PRESETS[NIGHT]


static func blend(a: Dictionary, b: Dictionary, f: float) -> Dictionary:
	var out := {}
	for k: String in a:
		var va: Variant = a[k]
		var vb: Variant = b[k]
		if va is Color:
			out[k] = (va as Color).lerp(vb as Color, f)
		elif k == "azim":
			out[k] = rad_to_deg(lerp_angle(deg_to_rad(float(va)), deg_to_rad(float(vb)), f))
		else:
			out[k] = lerpf(float(va), float(vb), f)
	return out


## Applies a time-of-day choice to an environment and its sun.
static func apply(choice: int, env: Environment, sun: DirectionalLight3D) -> void:
	var v := values(choice)
	if sun != null:
		sun.rotation = Vector3(-deg_to_rad(float(v.elev)), deg_to_rad(float(v.azim)), 0.0)
		sun.light_color = v.sun
		sun.light_energy = v.energy
	if env == null:
		return
	if _sky_material == null:
		_sky_material = ShaderMaterial.new()
		_sky_material.shader = load("res://world/sky.gdshader") as Shader
	if env.sky == null:
		env.sky = Sky.new()
	env.sky.sky_material = _sky_material
	# Small radiance maps: the sky only lights reflections softly, and stays cheap on web.
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = v.ambient
	env.ambient_light_energy = v.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_sky_material.set_shader_parameter("zenith_color", v.zenith)
	_sky_material.set_shader_parameter("horizon_color", v.horizon)
	_sky_material.set_shader_parameter("below_color", v.below)
	var disc: float = v.disc
	_sky_material.set_shader_parameter("sun_color", (v.sun as Color) * disc)
	_sky_material.set_shader_parameter("sun_glow", float(v.glow))
	_sky_material.set_shader_parameter("sun_size", 0.9995 if disc > 0.0 else 2.0)
	_sky_material.set_shader_parameter("stars", float(v.stars))
	var to_sun := Vector3.BACK
	if sun != null:
		to_sun = sun.global_transform.basis.z.normalized() if sun.is_inside_tree() else sun.transform.basis.z.normalized()
	_sky_material.set_shader_parameter("sun_dir", to_sun)
