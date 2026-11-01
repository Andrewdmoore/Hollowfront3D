shader_type sky;
// Space round Ashfall (the title screen; later the shuttle): a deep starfield all round, a subtle violet-teal nebula
// band (the 2D title art's), the ringed gas giant of the Ashen Reaches sky (scenes/test/outpost_sky.gdshader: the same
// projection, ring and Cassini gap) and the sun with its glare. Ashfall itself is a mesh (ashfall_planet.gdshader).

uniform vec3 space_color : source_color = vec3(0.006, 0.008, 0.018);
uniform vec3 sun_direction = vec3(0.55, 0.25, -0.8);   // direction TOWARDS the sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.90, 0.74);
uniform float sun_size = 0.016;
uniform float glare = 1.0;

uniform float star_density : hint_range(0.0, 0.05) = 0.011;
uniform float star_brightness = 2.6;
uniform vec3 nebula_color_a : source_color = vec3(0.36, 0.12, 0.48);
uniform vec3 nebula_color_b : source_color = vec3(0.08, 0.32, 0.46);
uniform float nebula_strength : hint_range(0.0, 1.0) = 0.30;
uniform vec3 nebula_axis = vec3(0.25, 0.85, 0.45);   // the band runs round the sky across this axis

uniform vec3 planet_direction = vec3(-0.78, 0.30, -0.55);
uniform float planet_radius = 0.11;
uniform vec3 planet_color_a : source_color = vec3(0.86, 0.68, 0.48);
uniform vec3 planet_color_b : source_color = vec3(0.58, 0.40, 0.33);
uniform vec3 ring_color : source_color = vec3(0.86, 0.80, 0.68);
uniform float ring_tilt = 0.28;
uniform float ring_angle = -0.38;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
	               mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
	               mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

float stars(vec3 d, float scale, float density) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h > density) {
		return 0.0;
	}
	vec3 centre = cell + vec3(hash13(cell + 7.1), hash13(cell + 3.7), hash13(cell + 1.9));
	float dist = length(p - centre);
	float size = 0.10 + 0.25 * hash13(cell + 11.3);
	return smoothstep(size, 0.0, dist) * (0.35 + 0.65 * hash13(cell + 5.5));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sd = normalize(sun_direction);
	vec3 col = space_color;

	// --- the nebula: a soft band round the sky, two colours
	float band = exp(-pow(dot(d, normalize(nebula_axis)) * 2.6, 2.0));
	float neb = fbm(d * 2.4 + vec3(3.1, 0.0, 1.7));
	float neb2 = fbm(d * 5.0 - vec3(1.3, 2.0, 0.4));
	vec3 nebula = mix(nebula_color_a, nebula_color_b, smoothstep(0.35, 0.7, neb2));
	col += nebula * smoothstep(0.38, 0.8, neb) * (0.4 + 0.6 * neb2) * band * nebula_strength;
	col += nebula_color_a * band * 0.012;

	// --- the gas giant + its ring
	vec3 P = normalize(planet_direction);
	vec3 R = normalize(cross(P, vec3(0.0, 1.0, 0.0)));
	vec3 U = cross(R, P);
	float facing = dot(d, P);
	float cover = 0.0;
	if (facing > 0.0) {
		vec2 q = vec2(dot(d, R), dot(d, U)) / facing / planet_radius;
		float ca = cos(ring_angle);
		float sa = sin(ring_angle);
		vec2 rq = vec2(ca * q.x - sa * q.y, sa * q.x + ca * q.y);
		float re = length(vec2(rq.x, rq.y / ring_tilt));
		float ring_band = smoothstep(1.32, 1.40, re) * (1.0 - smoothstep(2.20, 2.30, re));
		ring_band *= 0.55 + 0.45 * smoothstep(-0.2, 0.6, sin(re * 26.0));
		ring_band *= 1.0 - 0.75 * smoothstep(1.78, 1.80, re) * (1.0 - smoothstep(1.86, 1.88, re));
		float ring_lit = 0.35 + 0.65 * clamp(dot(sd, U) * 0.5 + 0.6, 0.0, 1.0);
		vec3 ring_rgb = ring_color * ring_lit * 0.8;
		bool front = rq.y < 0.0;
		float r2 = dot(q, q);
		if (!front && r2 > 1.0) {
			col = mix(col, ring_rgb, ring_band * 0.8);
			cover = max(cover, ring_band);
		}
		if (r2 <= 1.0) {
			float z = sqrt(1.0 - r2);
			vec3 N = normalize(q.x * R + q.y * U - z * P);
			float lit = clamp(dot(N, sd) * 1.1 + 0.05, 0.0, 1.0);
			lit = max(lit, 0.03);
			vec2 axis = vec2(-sin(ring_angle), cos(ring_angle));
			float lat = dot(q, axis);
			float bands = sin(lat * 13.0 + fbm(vec3(q * 3.0, 1.0)) * 2.5);
			vec3 surf = mix(planet_color_a, planet_color_b, smoothstep(-0.4, 0.6, bands));
			surf *= 1.0 - 0.25 * pow(r2, 2.0);
			col = mix(col, surf * lit, smoothstep(1.0, 0.97, r2));
			cover = 1.0;
		}
		if (front) {
			col = mix(col, ring_rgb, ring_band * 0.9);
			cover = max(cover, ring_band);
		}
	}

	// --- stars: a fine field and a few bright ones, denser along the nebula band
	float s = stars(d, 170.0, star_density * (0.7 + 0.8 * band)) + stars(d, 60.0, star_density * 0.35) * 1.6;
	col += vec3(s) * star_brightness * (1.0 - cover) * mix(vec3(0.85, 0.9, 1.0), vec3(1.0, 0.92, 0.8), hash13(floor(d * 170.0)));

	// --- the sun: disc, halo, a wide glare
	float sdot = dot(d, sd);
	float disc = smoothstep(cos(sun_size), cos(sun_size * 0.8), sdot);
	col += sun_color * (disc * 30.0 + pow(max(sdot, 0.0), 400.0) * 2.0 + pow(max(sdot, 0.0), 60.0) * 0.18 * glare + pow(max(sdot, 0.0), 8.0) * 0.015 * glare);

	COLOR = col;
}
