shader_type sky;
// A light sky for every platform (web and phones included): a colour gradient from the
// horizon up to the zenith, a darker band below the horizon, a sun (or moon) disc with a
// soft glow, and stars at night. No TIME, so Godot only redraws the sky's lighting when a
// setting changes. Colours and the sun direction come from Daylight.

uniform vec3 zenith_color : source_color = vec3(0.12, 0.38, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.84, 0.97);
uniform vec3 below_color : source_color = vec3(0.35, 0.42, 0.5);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
// Unit vector pointing at the sun (or moon).
uniform vec3 sun_dir = vec3(0.3, 0.6, -0.7);
// Angular size of the disc (cosine threshold) and strength of the glow round it.
uniform float sun_size = 0.9995;
uniform float sun_glow = 0.35;
uniform float stars = 0.0;
uniform float star_density = 0.9985;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;
	vec3 col;
	if (up >= 0.0) {
		col = mix(horizon_color, zenith_color, pow(clamp(up, 0.0, 1.0), 0.55));
	} else {
		col = mix(horizon_color, below_color, clamp(-up * 4.0, 0.0, 1.0));
	}
	vec3 s = normalize(sun_dir);
	float cs = dot(d, s);
	// Glow, then the disc itself (only above the horizon).
	col += sun_color * sun_glow * pow(clamp(cs, 0.0, 1.0), 64.0);
	col += sun_color * pow(clamp(cs, 0.0, 1.0), 8.0) * sun_glow * 0.25;
	if (up > -0.02) {
		col = mix(col, sun_color * 1.6, smoothstep(sun_size, sun_size + 0.0003, cs));
	}
	if (stars > 0.0 && up > 0.0) {
		vec3 cell = floor(d * 260.0);
		float h = hash(cell);
		float star = step(star_density, h) * (0.4 + 0.6 * hash(cell + 7.1));
		col += vec3(star) * stars * smoothstep(0.0, 0.25, up);
	}
	COLOR = col;
}
