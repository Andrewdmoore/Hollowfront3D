shader_type spatial;
// Outpost-42's rolled shutters (the QOL pass's closed fronts: tools/blender/outpost42_qol.py): horizontal slats in
// world space -- a ridge every SLAT m, a dark groove between, scuffs that run down the slats -- on brushed steel.
uniform vec3 base : source_color = vec3(0.52, 0.54, 0.57);
uniform float slat = 0.11;
uniform float metal = 0.25;           // (low: in orbit a metal reflects black space)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float t = fract(wpos.y / slat);
	float ridge = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t));
	float groove = 1.0 - smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.94, 1.0, t));
	float along = wpos.x * 0.7 + wpos.z * 0.7;
	float scuff = 0.9 + 0.1 * hash(vec2(floor(along * 6.0), floor(wpos.y / slat)));
	vec3 c = base * (0.55 + 0.45 * ridge) * scuff;
	c *= 1.0 - 0.6 * groove;
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = 0.42 + 0.2 * (1.0 - ridge);
	// the slats' rounded profile: the normal tips up / down across each one
	float tilt = (t - 0.5) * 1.4 * ridge;
	NORMAL = normalize(NORMAL + VIEW_MATRIX[1].xyz * tilt * 0.35);
}
