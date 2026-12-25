// How every marble is drawn, shared by marble.gdshader and marble_glass.gdshader (which
// defines GLASS). Each marble's material sets its own colour, pattern, number and finish,
// so new looks need no new textures.
//   kind (Marble.MATERIALS): 0 classic, 1 glass, 2 steel, 3 wood, 4 radioactive.
//   style 0 = solid colour, 1 = striped (white ball, colour band), 2 = banded (colour ball,
//   thin white band round the middle and white poles).
//   number 0 = no number; 1-99 is drawn in a white spot on two opposite sides.
//   Finish: metallic / roughness / specular, plus "sheen", a soft fake studio reflection
//   (the race sky is black, so metal would otherwise reflect nothing and look dark).

uniform vec3 base_color : source_color = vec3(0.9, 0.2, 0.25);
uniform vec3 accent_color : source_color = vec3(0.96, 0.96, 0.94);
uniform vec3 number_color : source_color = vec3(0.06, 0.06, 0.08);
uniform int kind = 0;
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
const float SPOT = 0.6;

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
// From the camera to this point, in the marble's own space.
varying vec3 obj_view;

void vertex() {
	obj_n = normalize(VERTEX);
	obj_view = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth noise, 0-1.
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Wood grain, 0 (pale) to 1 (dark ring): rings round a tilted trunk, plus fine fibres.
float wood_grain(vec3 n) {
	vec3 p = n + vec3(0.9, 0.0, 0.35);
	p += (noise3(n * 1.8) - 0.5) * 0.25;
	float ring = fract(length(p.xz + p.y * vec2(0.12, 0.2)) * 4.0);
	ring = smoothstep(0.0, 0.75, ring) * (1.0 - smoothstep(0.85, 1.0, ring));
	float fibre = noise3(vec3(n.x * 22.0, n.y * 3.0, n.z * 22.0));
	return clamp(ring * 0.75 + fibre * 0.35, 0.0, 1.0);
}

// Radiation trefoil at the two poles: 1.0 on a blade or the centre dot.
float trefoil(vec3 n) {
	float r = length(n.xz) / 0.62;
	if (r > 1.0) {
		return 0.0;
	}
	float blade = step(0.0, cos(atan(n.z, n.x) * 3.0)) * step(0.32, r) * step(r, 0.9);
	return max(blade, step(r, 0.2));
}

#ifdef GLASS
// The twisted ribbon of colour inside a glass marble: how much of it a ray sees.
float ribbon(vec3 entry, vec3 dir) {
	float vanes = style == 0 ? 1.0 : (style == 1 ? 1.5 : 2.0);
	float len = max(-2.0 * dot(entry, dir), 0.0);
	float seen = 0.0;
	for (int i = 0; i < 12; i++) {
		vec3 p = entry + dir * len * (float(i) + 0.5) / 12.0;
		float r = length(p.xz);
		float sheet = abs(sin((atan(p.z, p.x) + p.y * 1.8) * vanes)) * r;
		float edge = 0.72 * sqrt(max(1.0 - p.y * p.y * 1.3, 0.0));
		seen += (1.0 - smoothstep(0.06, 0.16, sheet)) * (1.0 - smoothstep(edge - 0.1, edge, r));
	}
	return clamp(seen * 0.45, 0.0, 1.0);
}
#endif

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
	float ay = abs(n.y);
	bool accent = (style == 1 && ay >= STRIPE_HALF) || (style == 2 && (ay < BAND_HALF || ay > POLE));
	vec3 paint = base_color;
	vec3 plain = accent_color;
	vec3 glow = vec3(0.0);
	if (kind == 2) {
		// Steel: anodised colour, bare brushed metal where the pattern is white.
		float brushed = 0.9 + 0.2 * noise3(vec3(n.x * 3.0, n.y * 60.0, n.z * 3.0));
		paint = mix(vec3(0.62, 0.65, 0.7), base_color, 0.8) * brushed;
		plain = vec3(0.62, 0.65, 0.7) * brushed;
	} else if (kind == 3) {
		// Wood: stained in the marble's colour, bare pale wood where the pattern is white.
		float grain = wood_grain(n);
		paint = base_color * mix(vec3(1.0, 0.95, 0.85), vec3(0.55, 0.44, 0.36), grain);
		plain = mix(vec3(0.86, 0.66, 0.42), vec3(0.5, 0.31, 0.16), grain);
	} else if (kind == 4) {
		// Radioactive: glows in the marble's colour, with slow drifting hot spots.
		float hot = noise3(n * 3.0 + vec3(0.0, TIME * 0.35, 0.0));
		float pulse = 0.85 + 0.15 * sin(TIME * 2.2);
		float dark = trefoil(n);
		glow = base_color * (0.35 + 1.1 * hot) * pulse * (1.0 - dark);
		paint = mix(base_color * 0.55, vec3(0.03), dark);
		plain = mix(vec3(0.1, 0.11, 0.1), base_color * 0.6, dark);
		if (accent) {
			glow = base_color * 0.9 * pulse * dark;
		}
	}
	vec3 col = accent ? plain : paint;
	bool in_spot = false;
	if (number > 0 && abs(n.x) > 0.5) {
		// Spot on the +X and -X sides; mirror the -X side so both read the right way round.
		vec2 p = vec2(-n.z * sign(n.x), n.y) / SPOT;
		float r = length(p);
		if (r < 1.0) {
			in_spot = true;
			glow = vec3(0.0);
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
	// The number's spot is painted on, whatever the marble is made of.
	float metal = in_spot && kind != 0 ? 0.0 : metallic;
	METALLIC = metal;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	// Fake studio reflection: bright from above, dim below, fading with roughness.
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 refl = reflect(-world_v, world_n);
	float sky = smoothstep(-0.2, 0.9, refl.y);
	float fresnel = pow(1.0 - clamp(dot(world_n, world_v), 0.0, 1.0), 3.0);
	vec3 tint = mix(vec3(1.0), col, metal);
	EMISSION = tint * sheen * (1.0 - roughness) * (sky * 0.6 + fresnel * 0.4);
	EMISSION += glow + (kind == 4 && !in_spot ? base_color * fresnel * 0.8 : vec3(0.0));
#ifdef GLASS
	if (!in_spot) {
		vec3 dir = refract(normalize(obj_view), n, 1.0 / 1.45);
		float core = ribbon(n, dir);
		// Tinted clear glass round a solid ribbon of the marble's colour.
		vec3 tinted = mix(base_color, accent ? vec3(1.0) : base_color, 0.45);
		ALBEDO = mix(tinted, base_color, core);
		EMISSION += base_color * (0.12 + core * 0.3);
		ALPHA = clamp(max(mix(accent ? 0.28 : 0.5, 0.97, core), fresnel * 1.2 + 0.1) + sky * 0.1, 0.0, 1.0);
	}
#endif
}
