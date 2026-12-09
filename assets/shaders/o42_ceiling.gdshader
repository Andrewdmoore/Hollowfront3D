shader_type spatial;
// Outpost-42's ceiling decks (the decks over the districts' ceiling lattices, tools/blender/outpost42_edges.py): hull
// plating on a world-space grid, its seams recessed, and a recessed light panel in a regular pattern -- a lit ceiling,
// never a black sheet over the gaps. Set by Outpost42City._register on *_Ceiling_Deck_NoCol.
render_mode cull_disabled;

uniform vec3 plate : source_color = vec3(0.46, 0.48, 0.52);
uniform vec3 light_tint : source_color = vec3(1.0, 0.86, 0.66);
uniform float light_energy = 2.2;
uniform float cell = 4.0;
// every `every` cells (in x and z, offset by row) a light panel
uniform float every = 3.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float box(vec2 p, vec2 half_size, float soft) {
	vec2 d = abs(p) - half_size;
	return 1.0 - smoothstep(0.0, soft, max(d.x, d.y));
}

void fragment() {
	vec2 p = wpos.xz / cell;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	// plates: a slight per-plate shade, dark seams between them
	float shade = 0.9 + 0.1 * fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	float seam = 1.0 - box(f, vec2(0.47), 0.02);
	vec3 col = plate * shade * (1.0 - 0.55 * seam);
	// rivet lines a quarter in from each edge
	float rivet = box(abs(f) - vec2(0.36), vec2(0.012), 0.01);
	col *= 1.0 - 0.25 * rivet;
	// the light panels
	float row_shift = mod(id.y, 2.0) * floor(every * 0.5);
	float lit = step(mod(id.x + row_shift, every), 0.5) * step(mod(id.y, every - 1.0), 0.5);
	float panel = box(f, vec2(0.36, 0.12), 0.015) * lit;
	float rim = (box(f, vec2(0.40, 0.16), 0.01) - box(f, vec2(0.36, 0.12), 0.01)) * lit;
	col = mix(col, vec3(0.08, 0.085, 0.09), rim);
	ALBEDO = mix(col, light_tint, panel);
	EMISSION = light_tint * light_energy * panel + plate * 0.06;
	ROUGHNESS = 0.55;
	METALLIC = 0.15;
}
