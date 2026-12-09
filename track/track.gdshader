shader_type spatial;
render_mode cull_disabled;
// One shader for the whole track when a TrackStyle is set (inspector only for now).
// Finish = metallic / roughness / specular. Patterns are drawn in world space, so the
// meshes need no UVs:
//   pattern 0 = plain, 1 = streaks (stretched noise), 2 = stripes (wide bands of
//   pattern_color by height, like the striped marbles), 3 = bands (thin rings, like the
//   banded marbles). The track always runs downhill, so height bands cross the track.

uniform vec3 albedo : source_color = vec3(0.79, 0.83, 0.87);
uniform vec3 pattern_color : source_color = vec3(1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.35;
uniform float specular : hint_range(0.0, 1.0) = 0.4;
uniform int pattern = 0;
uniform float pattern_strength : hint_range(0.0, 1.0) = 0.5;
uniform float streak_scale = 1.0;
uniform float streak_angle = 0.0;
uniform float band_spacing = 3.0;
uniform float offset = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float amount = 0.0;
	if (pattern == 1) {
		vec2 dir = vec2(cos(streak_angle), sin(streak_angle));
		vec2 p = vec2(dot(world_pos.xz, dir) * 0.25, dot(world_pos.xz, vec2(-dir.y, dir.x)) * 4.0 + world_pos.y * 2.0);
		p = p * streak_scale + vec2(offset * 17.0, offset * 5.0);
		float n = vnoise(p) * 0.65 + vnoise(p * 2.3) * 0.35;
		float w = fwidth(n) + 0.02;
		amount = smoothstep(0.62 - w, 0.62 + w, n);
	} else if (pattern == 2 || pattern == 3) {
		float f = fract(world_pos.y / max(band_spacing, 0.1) + offset);
		float w = fwidth(world_pos.y / max(band_spacing, 0.1)) + 0.002;
		float half_width = pattern == 2 ? 0.25 : 0.06;
		float d = abs(f - 0.5);
		amount = 1.0 - smoothstep(half_width - w, half_width + w, d);
	}
	ALBEDO = mix(albedo, pattern_color, amount * pattern_strength);
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
