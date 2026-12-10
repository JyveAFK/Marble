class_name TrackStyle
extends Resource
## Look of the track: finish and an optional pattern, drawn by one shared shader
## (track/track.gdshader). INSPECTOR ONLY for now: set it on the Track node (TrackBuilder)
## in race.tscn or on the track overview scene's root to try looks; with none set the track
## keeps its plain plastic look. Changes made while the game runs are applied at once.

enum Finish { PLASTIC, GLOSSY, METALLIC, MATTE, CUSTOM }
enum Pattern { NONE, STREAKS, STRIPES, BANDS }

## metallic, roughness, specular for each preset finish (PLASTIC = today's look).
const FINISHES := {
	Finish.PLASTIC: [0.0, 0.35, 0.4],
	Finish.GLOSSY: [0.0, 0.08, 0.7],
	Finish.METALLIC: [0.85, 0.28, 0.5],
	Finish.MATTE: [0.0, 0.9, 0.15],
}
## Track colours that are items (pegs, bumpers, gates...): they take the finish but never
## the pattern.
const ITEM_KEYS := ["peg", "bumper", "diverter", "kicker", "switch", "gate", "start", "finish",
	"finish_bar", "island", "ridge", "fork_post", "gate_wall", "flipper"]
## Sections cycle through this many looks when variation is above 0.
const VARIANTS := 4

@export_group("Finish")
## Preset finish. CUSTOM uses the three sliders below.
@export var finish: Finish = Finish.PLASTIC:
	set(v):
		finish = v
		emit_changed()
@export_range(0.0, 1.0) var metallic := 0.0:
	set(v):
		metallic = v
		emit_changed()
@export_range(0.0, 1.0) var roughness := 0.35:
	set(v):
		roughness = v
		emit_changed()
@export_range(0.0, 1.0) var specular := 0.4:
	set(v):
		specular = v
		emit_changed()

@export_group("Pattern")
@export var pattern: Pattern = Pattern.NONE:
	set(v):
		pattern = v
		emit_changed()
## Size of the streaks: higher = smaller, busier streaks.
@export_range(0.1, 8.0) var streak_scale := 1.0:
	set(v):
		streak_scale = v
		emit_changed()
## How strongly the pattern colour shows (streaks, stripes and bands).
@export_range(0.0, 1.0) var streak_strength := 0.5:
	set(v):
		streak_strength = v
		emit_changed()
@export var streak_color := Color.WHITE:
	set(v):
		streak_color = v
		emit_changed()
## Metres of drop between stripes / bands.
@export_range(0.5, 20.0) var band_spacing := 3.0:
	set(v):
		band_spacing = v
		emit_changed()

@export_group("Variation")
## 0 = every section looks the same. Higher = sections differ in shade, pattern offset and
## angle, and some sections drop the pattern ("streaks in sections").
@export_range(0.0, 1.0) var variation := 0.0:
	set(v):
		variation = v
		emit_changed()
## Ignore the values above and pick a look from the track seed, to preview per-seed styles.
@export var randomise_from_seed := false:
	set(v):
		randomise_from_seed = v
		emit_changed()
## Added to the seed when randomising, to flick through looks for one track.
@export var seed_offset := 0:
	set(v):
		seed_offset = v
		emit_changed()

var _cache := {}
static var _shader: Shader


## The style actually used for a track: itself, or a random one when randomise_from_seed.
func resolved(track_seed: int) -> TrackStyle:
	if not randomise_from_seed:
		return self
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([track_seed, seed_offset, "track_style"])
	var s := TrackStyle.new()
	s.finish = rng.randi_range(0, Finish.MATTE) as Finish
	s.pattern = rng.randi_range(0, Pattern.BANDS) as Pattern
	s.streak_scale = rng.randf_range(0.5, 3.0)
	s.streak_strength = rng.randf_range(0.25, 0.7)
	var tints := [Color.WHITE, Color(0.08, 0.08, 0.1), Color("ffd23f"), Color("2f6fde"), Color("e63946")]
	s.streak_color = tints[rng.randi() % tints.size()]
	s.band_spacing = rng.randf_range(2.0, 6.0)
	s.variation = rng.randf_range(0.0, 0.6)
	return s


## Shader material for a track colour key (TrackMaterials.COLORS) in a given section.
func material_for(key: String, section: int, track_seed: int) -> ShaderMaterial:
	var bucket := posmod(section, VARIANTS) if variation > 0.0 else 0
	var ck := "%s:%d" % [key, bucket]
	if _cache.has(ck):
		return _cache[ck]
	if _shader == null:
		_shader = load("res://track/track.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([track_seed, seed_offset, bucket])
	var vals: Array = FINISHES.get(finish, [metallic, roughness, specular])
	var base: Color = TrackMaterials.COLORS.get(key, Color.WHITE)
	var strength := streak_strength
	if bucket > 0:
		base.h = fposmod(base.h + rng.randf_range(-0.06, 0.06) * variation, 1.0)
		base.v = clampf(base.v + rng.randf_range(-0.2, 0.2) * variation, 0.0, 1.0)
		if rng.randf() < variation * 0.5:
			strength = 0.0
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", base)
	m.set_shader_parameter("metallic", vals[0])
	m.set_shader_parameter("roughness", vals[1])
	m.set_shader_parameter("specular", vals[2])
	m.set_shader_parameter("pattern", 0 if key in ITEM_KEYS else int(pattern))
	m.set_shader_parameter("pattern_color", streak_color)
	m.set_shader_parameter("pattern_strength", strength)
	m.set_shader_parameter("streak_scale", streak_scale)
	m.set_shader_parameter("streak_angle", rng.randf_range(-0.6, 0.6) * variation)
	m.set_shader_parameter("band_spacing", band_spacing)
	m.set_shader_parameter("offset", rng.randf() if bucket > 0 else 0.0)
	_cache[ck] = m
	return m


## Drops cached materials (after a value changed).
func clear_cache() -> void:
	_cache.clear()
