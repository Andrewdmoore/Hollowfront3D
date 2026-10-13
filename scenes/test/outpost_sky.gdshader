shader_type sky;
// Ashen Reaches sky: gradient + sun disc, dusty amber horizon glow at dawn/dusk,
// stars and a faint nebula that fade in at night, and a large ringed gas giant
// hanging low over the horizon. Colours are driven by DayNightCycle.gd.

uniform vec3 sky_top_color : source_color = vec3(0.22, 0.42, 0.70);
uniform vec3 sky_horizon_color : source_color = vec3(0.80, 0.74, 0.64);
uniform vec3 ground_color : source_color = vec3(0.30, 0.26, 0.22);
uniform vec3 sun_direction = vec3(0.4, 0.8, 0.3);   // direction TOWARDS the sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.80);
uniform float sun_size = 0.022;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float dust_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dust_color : source_color = vec3(1.0, 0.55, 0.22);

uniform float star_density : hint_range(0.0, 0.05) = 0.006;
uniform float star_brightness = 2.2;
uniform vec3 nebula_color_a : source_color = vec3(0.42, 0.16, 0.52);
uniform vec3 nebula_color_b : source_color = vec3(0.10, 0.38, 0.50);
uniform float nebula_strength : hint_range(0.0, 1.0) = 0.22;

uniform vec3 planet_direction = vec3(-0.80, 0.17, 0.55);
uniform float planet_radius = 0.20;                 // tangent-plane radius
uniform vec3 planet_color_a : source_color = vec3(0.86, 0.68, 0.48);
uniform vec3 planet_color_b : source_color = vec3(0.58, 0.40, 0.33);
uniform vec3 ring_color : source_color = vec3(0.86, 0.80, 0.68);
uniform float ring_tilt = 0.28;                     // ellipse squash of the ring
uniform float ring_angle = -0.38;                   // ring roll around the view axis
uniform float planet_day_visibility : hint_range(0.0, 1.0) = 0.55;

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

float stars(vec3 d) {
	vec3 p = d * 160.0;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h > star_density) {
		return 0.0;
	}
	vec3 centre = cell + vec3(hash13(cell + 7.1), hash13(cell + 3.7), hash13(cell + 1.9));
	float dist = length(p - centre);
	float size = 0.10 + 0.25 * hash13(cell + 11.3);
	return smoothstep(size, 0.0, dist) * (0.4 + 0.6 * hash13(cell + 5.5));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sd = normalize(sun_direction);
	float y = d.y;

	// --- base gradient
	vec3 col;
	if (y >= 0.0) {
		float t = pow(smoothstep(0.0, 0.65, y), 0.7);
		col = mix(sky_horizon_color, sky_top_color, t);
	} else {
		col = mix(sky_horizon_color, ground_color, smoothstep(0.0, 0.15, -y));
	}

	// --- dusty amber horizon glow, strongest towards the sun's azimuth
	vec2 dh = normalize(d.xz + vec2(1e-5));
	vec2 sh = normalize(sd.xz + vec2(1e-5));
	float toward_sun = pow(max(dot(dh, sh), 0.0), 3.0);
	float band = exp(-abs(y) * 7.0);
	col += dust_color * dust_glow * band * (0.35 + 0.9 * toward_sun);
	col = mix(col, col * vec3(1.0, 0.93, 0.85), dust_glow * 0.25);   // dusty tint overall

	// --- night layers (above horizon only)
	float above = smoothstep(-0.02, 0.08, y);
	float neb = fbm(d * 2.2 + vec3(3.1, 0.0, 1.7));
	float neb2 = fbm(d * 4.5 - vec3(1.3, 2.0, 0.4));
	vec3 nebula = mix(nebula_color_a, nebula_color_b, smoothstep(0.35, 0.7, neb2));
	float neb_mask = smoothstep(0.45, 0.8, neb) * (0.4 + 0.6 * neb2);
	col += nebula * neb_mask * nebula_strength * (0.15 + 0.85 * night_factor) * above;

	// --- gas giant + ring (gnomonic projection around planet_direction)
	vec3 P = normalize(planet_direction);
	vec3 R = normalize(cross(P, vec3(0.0, 1.0, 0.0)));
	vec3 U = cross(R, P);
	float facing = dot(d, P);
	float planet_cover = 0.0;
	float vis = mix(planet_day_visibility, 1.0, night_factor);
	if (facing > 0.0) {
		vec2 q = vec2(dot(d, R), dot(d, U)) / facing / planet_radius;
		float ca = cos(ring_angle);
		float sa = sin(ring_angle);
		vec2 rq = vec2(ca * q.x - sa * q.y, sa * q.x + ca * q.y);
		float re = length(vec2(rq.x, rq.y / ring_tilt));
		float ring_band = smoothstep(1.32, 1.40, re) * (1.0 - smoothstep(2.20, 2.30, re));
		ring_band *= 0.55 + 0.45 * smoothstep(-0.2, 0.6, sin(re * 26.0));
		ring_band *= 1.0 - 0.75 * smoothstep(1.78, 1.80, re) * (1.0 - smoothstep(1.86, 1.88, re)); // Cassini-style gap
		float ring_lit = 0.45 + 0.55 * clamp(dot(sd, U) * 0.5 + 0.6, 0.0, 1.0);
		vec3 ring_rgb = ring_color * ring_lit;
		bool front = rq.y < 0.0;
		float r2 = dot(q, q);
		// back half of the ring (behind the planet)
		if (!front && r2 > 1.0) {
			col = mix(col, ring_rgb, ring_band * 0.85 * vis);
			planet_cover = max(planet_cover, ring_band);
		}
		// planet disc
		if (r2 <= 1.0) {
			float z = sqrt(1.0 - r2);
			vec3 N = normalize(q.x * R + q.y * U - z * P);
			float lit = clamp(dot(N, sd) * 0.9 + 0.1, 0.0, 1.0);
			lit = max(lit, 0.06);
			vec2 axis = vec2(-sin(ring_angle), cos(ring_angle));
			float lat = dot(q, axis);
			float bands = sin(lat * 13.0 + fbm(vec3(q * 3.0, 1.0)) * 2.5);
			vec3 surf = mix(planet_color_a, planet_color_b, smoothstep(-0.4, 0.6, bands));
			surf *= 1.0 - 0.25 * pow(r2, 2.0);                        // limb darkening
			float edge = smoothstep(1.0, 0.97, r2);
			col = mix(col, surf * lit, edge * vis);
			planet_cover = 1.0;
		}
		// front half of the ring
		if (front) {
			col = mix(col, ring_rgb, ring_band * 0.9 * vis);
			planet_cover = max(planet_cover, ring_band);
		}
	}

	// --- stars (hidden behind the planet / ring)
	col += vec3(stars(d)) * star_brightness * night_factor * above * (1.0 - planet_cover);

	// --- sun disc + halo
	float sdot = dot(d, sd);
	float sun_up = smoothstep(-0.06, 0.02, sd.y);
	float disc = smoothstep(cos(sun_size), cos(sun_size * 0.8), sdot);
	col += sun_color * (disc * 18.0 + pow(max(sdot, 0.0), 350.0) * 1.6 + pow(max(sdot, 0.0), 12.0) * 0.18) * sun_up * above;

	COLOR = col;
}
