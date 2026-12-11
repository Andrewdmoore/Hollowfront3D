// Outpost-42's neon signs and holograms (tools/blender/o42_lib.py NEON_MATS, o42_anim): the atlas cell's colour glows,
// its alpha cuts the tube out. mode 0 steady, 1 flicker (a dying tube: mostly on, now and then a stutter -- each sign on
// its own clock from where it hangs), 2 pulse (a slow breathing glow: the holo logos).
shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float energy = 4.0;
uniform int mode = 0;
uniform vec3 tint = vec3(1.0);
// The brightest channel is held to `cap` (hue kept): over it ACES turned every colour to white and the glow pass
// smeared the letters -- a sign must read as its words in its colour.
uniform float cap = 1.5;

varying vec3 anchor;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void vertex() {
	anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(tex, UV);
	float k = 1.0;
	if (mode == 1) {
		// one clock per sign: its atlas cell and roughly where it hangs
		float seed = floor(UV.x * 4.0) * 7.0 + floor(UV.y * 16.0) * 13.0 + floor(anchor.x * 0.25) * 3.1 + floor(anchor.z * 0.25) * 1.7;
		float t0 = TIME * (0.6 + hash(seed) * 0.8) + hash(seed + 1.0) * 50.0;
		float slot = floor(t0 * 6.0);
		float stutter = step(0.93, hash(slot + seed)) * step(0.5, hash(floor(t0 * 40.0) + seed));
		float dim = step(0.985, hash(floor(t0 * 0.7) + seed * 3.0));
		k = 1.0 - 0.85 * stutter - 0.6 * dim;
		k *= 0.92 + 0.08 * sin(TIME * 120.0 + seed);
	} else if (mode == 2) {
		k = 0.75 + 0.25 * sin(TIME * 1.6 + anchor.x * 0.05);
	}
	vec3 c = t.rgb * tint * energy * k;
	ALBEDO = c * min(1.0, cap / max(max(c.r, max(c.g, c.b)), 1e-4));
	ALPHA = t.a;
}
