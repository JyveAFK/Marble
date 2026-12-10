class_name TrackMaterials
extends RefCounted
## The clean, opaque plastic palette for track and obstacles. Materials are cached and shared.

const COLORS := {
	"track": Color("c9d3de"),
	"track_alt": Color("7fb2e5"),
	"start": Color("ffd23f"),
	"gate": Color("ff5a5f"),
	"finish": Color("dcdcdc"),
	"finish_bar": Color("222831"),
	"peg_board": Color("4ecdc4"),
	"peg": Color("ff6b6b"),
	"diverter_board": Color("a29bfe"),
	"diverter": Color("ffd23f"),
	"funnel": Color("ff9f43"),
	"wavy_channel": Color("1dd1a1"),
	"s_channel": Color("48dbfb"),
	"wavy_s": Color("10ac84"),
	"ridge": Color("ff7f50"),
	"pinball": Color("3c40c6"),
	"bumper": Color("ff3f5f"),
	"kicker": Color("2ed573"),
	"flipper_bay": Color("5f6fd8"),
	"flipper": Color("f5f6fa"),
	"chokepoint": Color("ffb142"),
	"dish": Color("f8a5c2"),
	"fork_post": Color("70a1ff"),
	"staggered_gates": Color("eccc68"),
	"gate_wall": Color("57606f"),
	"stairs": Color("7bed9f"),
	"split_chamber": Color("a4b0be"),
	"island": Color("ff6348"),
	"route0": Color("54a0ff"),
	"route1": Color("ff6b9d"),
	"route2": Color("feca57"),
	"route3": Color("5f27cd"),
	"route4": Color("1dd1a1"),
	"route5": Color("ff9f43"),
	"switch": Color("ffd23f"),
	"sensor": Color(1.0, 1.0, 1.0, 0.0),
}

## Plain plastic finish (TrackStyle's default matches these).
const ROUGHNESS := 0.35
const METALLIC := 0.0
const SPECULAR := 0.4

static var _cache := {}
static var _shader: Shader


## The plain plastic material for a colour key: the track shader (track/track.gdshader),
## which also draws the marbles' shadows on it.
static func get_material(name: String) -> ShaderMaterial:
	if _cache.has(name):
		return _cache[name]
	if _shader == null:
		_shader = load("res://track/track.gdshader")
	var c: Color = COLORS.get(name, Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", Color(c.r, c.g, c.b))
	m.set_shader_parameter("roughness", ROUGHNESS)
	m.set_shader_parameter("metallic", METALLIC)
	m.set_shader_parameter("specular", SPECULAR)
	_cache[name] = m
	return m


## The colour key a cached material was made for, or "" if it is not one of ours.
static func name_of(mat: Material) -> String:
	for key: String in _cache:
		if _cache[key] == mat:
			return key
	return ""
