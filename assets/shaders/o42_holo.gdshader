// Outpost-42's holo-ads and screens (o42_anim "scroll": tools/blender/o42_lib.py): the screens atlas cell, lit, with
// scanlines rolling up through it, a soft refresh band sweeping down and the odd glitch. alpha < 1: a hologram you see
// through; 1: a solid screen.
shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float energy = 2.0;
uniform float alpha = 0.6;
uniform bool scroll = true;
uniform vec3 tint = vec3(1.0);
// The brightest channel is held to `cap` (hue kept): the picture on a screen stays a picture, not a white glare.
uniform float cap = 1.15;

varying vec3 anchor;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void vertex() {
	anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	float seed = floor(anchor.x * 0.5) * 1.3 + floor(anchor.z * 0.5) * 2.1;
	float k = 1.0;
	if (scroll) {
		float g = step(0.97, hash(floor(TIME * 3.0) + seed));          // a glitch frame now and then
		uv.x += g * (hash(floor(uv.y * 60.0) + TIME) - 0.5) * 0.01;
		k = 0.82 + 0.18 * sin(uv.y * 900.0 - TIME * 9.0);              // scanlines rolling up
		k += 0.25 * smoothstep(0.03, 0.0, abs(fract(uv.y * 4.0 + TIME * 0.35 + hash(seed)) - 0.5));
	}
	vec4 t = texture(tex, uv);
	vec3 c = t.rgb * tint * energy * k;
	ALBEDO = c * min(1.0, cap / max(max(c.r, max(c.g, c.b)), 1e-4));
	ALPHA = alpha * clamp(0.35 + dot(t.rgb, vec3(0.6)), 0.0, 1.0);
}
