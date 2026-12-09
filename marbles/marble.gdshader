shader_type spatial;
// One shader for every marble. Each marble's material sets its own colour, pattern,
// number and finish, so new looks need no new textures.
//   style 0 = solid colour, 1 = striped (white ball, colour band), 2 = banded (colour ball,
//   thin white band round the middle and white poles).
//   number 0 = no number; 1-99 is drawn in a white spot on two opposite sides.
//   Finish: metallic / roughness / specular, plus "sheen", a soft fake studio reflection
//   (the race sky is black, so metal would otherwise reflect nothing and look dark).

uniform vec3 base_color : source_color = vec3(0.9, 0.2, 0.25);
uniform vec3 accent_color : source_color = vec3(0.96, 0.96, 0.94);
uniform vec3 number_color : source_color = vec3(0.06, 0.06, 0.08);
uniform int style = 0;
uniform int number = 0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.22;
uniform float specular : hint_range(0.0, 1.0) = 0.6;
uniform float sheen : hint_range(0.0, 1.0) = 0.15;

// Half-width of the striped band and the white band (as |normal.y|).
const float STRIPE_HALF = 0.5;
const float BAND_HALF = 0.2;
const float POLE = 0.95;
// Size of the number spot (sine of its angular radius).
const float SPOT = 0.42;

// 5x7 pixel digits 0-9, one row per entry from the top, 5 bits per row (bit 4 = left).
const int DIGITS[70] = {
	14, 17, 19, 21, 25, 17, 14,
	4, 12, 4, 4, 4, 4, 14,
	14, 17, 1, 2, 4, 8, 31,
	31, 2, 4, 2, 1, 17, 14,
	2, 6, 10, 18, 31, 2, 2,
	31, 16, 30, 1, 1, 17, 14,
	6, 8, 16, 30, 17, 17, 14,
	31, 1, 2, 4, 8, 8, 8,
	14, 17, 17, 14, 17, 17, 14,
	14, 17, 17, 15, 1, 2, 12
};

varying vec3 obj_n;

void vertex() {
	obj_n = normalize(VERTEX);
}

// 1.0 where digit d covers point g (g in [0,1]^2, y up), else 0.0.
float digit_mask(int d, vec2 g) {
	if (g.x < 0.0 || g.x >= 1.0 || g.y < 0.0 || g.y >= 1.0) {
		return 0.0;
	}
	int col = int(floor(g.x * 5.0));
	int row = 6 - int(floor(g.y * 7.0));
	int bits = DIGITS[clamp(d, 0, 9) * 7 + row];
	return float((bits >> (4 - col)) & 1);
}

void fragment() {
	vec3 n = normalize(obj_n);
	vec3 col = base_color;
	float ay = abs(n.y);
	if (style == 1) {
		col = ay < STRIPE_HALF ? base_color : accent_color;
	} else if (style == 2) {
		col = (ay < BAND_HALF || ay > POLE) ? accent_color : base_color;
	}
	if (number > 0 && abs(n.x) > 0.5) {
		// Spot on the +X and -X sides; mirror the -X side so both read the right way round.
		vec2 p = vec2(-n.z * sign(n.x), n.y) / SPOT;
		float r = length(p);
		if (r < 1.0) {
			col = accent_color;
			int tens = number / 10;
			int ones = number - tens * 10;
			float ink = 0.0;
			// Glyph cell: 0.5 wide, 0.7 tall (spot radius = 1).
			vec2 cell = vec2(0.5, 0.7);
			if (tens > 0) {
				ink = max(digit_mask(tens, (p - vec2(-0.55, -0.35)) / cell),
						digit_mask(ones, (p - vec2(0.05, -0.35)) / cell));
			} else {
				ink = digit_mask(ones, (p - vec2(-0.25, -0.35)) / cell);
			}
			col = mix(col, number_color, ink);
		}
	}
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	// Fake studio reflection: bright from above, dim below, fading with roughness.
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 refl = reflect(-world_v, world_n);
	float sky = smoothstep(-0.2, 0.9, refl.y);
	float fresnel = pow(1.0 - clamp(dot(world_n, world_v), 0.0, 1.0), 3.0);
	vec3 tint = mix(vec3(1.0), col, metallic);
	EMISSION = tint * sheen * (1.0 - roughness) * (sky * 0.6 + fresnel * 0.4);
}
