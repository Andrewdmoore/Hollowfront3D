shader_type spatial;
// Weathering for props and buildings anywhere (scripts/fx/weathering.gd builds it from a StandardMaterial3D): the
// surface's own albedo / metal-roughness, then, in world space so a prop ties into the ground it stands on:
//   grime     darker and browner toward the ground (ground_height), blotchy
//   sandblast vertical faces near the ground lose their paint colour to sand, and get rougher
//   dust      sand settles on everything facing up
//   rust      runs down metal (noise stretched vertically) and patches low down
//   peel      paint flakes off painted (non-metal) walls to primer
//   edge wear corners and rims chip to bare metal / lighter paint (edge_mode: where the face edges are, see below)
// One noise texture (weathering_noise.png, four tiling channels), sampled on the face's dominant world plane: the
// station is flat-shaded, so no triplanar blending is needed.

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
// glTF metallic-roughness: G roughness, B metal
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap;
uniform float roughness = 1.0;
uniform float metallic = 1.0;
uniform sampler2D noise_texture : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float ground_height = 0.0;
uniform float grime_height = 1.3;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.45;
uniform vec4 grime_color : source_color = vec4(0.42, 0.34, 0.26, 1.0);
uniform float sandblast_height = 1.1;
uniform float sandblast_strength : hint_range(0.0, 1.0) = 0.4;
uniform vec4 sand_color : source_color = vec4(0.80, 0.70, 0.54, 1.0);
uniform float dust_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec4 dust_color : source_color = vec4(0.78, 0.69, 0.55, 1.0);
uniform float rust_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec4 rust_color : source_color = vec4(0.42, 0.21, 0.10, 1.0);
uniform float peel_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec4 primer_color : source_color = vec4(0.52, 0.51, 0.48, 1.0);
uniform float edge_wear : hint_range(0.0, 1.0) = 0.7;
// how far in from an edge (m) the chipping reaches
uniform float edge_width = 0.05;
// 0: none; 1: the outpost atlas (atlas_tiles x atlas_tiles tiles, atlas_pad of each tile padding): a face mapped
// across its tile has its edges at the tile's; 2: plain 0..1 UVs per face
uniform int edge_mode = 1;
uniform float atlas_tiles = 16.0;
uniform float atlas_pad = 0.0625;
// metres per noise tile (big blotches / fine detail)
uniform float noise_scale = 4.0;
// atlas tones painted on as decals / cloth (the outpost atlas: canvas, decal, spray, paintover): no peeling, no chipped
// edges -- they would ring every stain and patch with a light rim
const int PLAIN_TONES[4] = int[](26, 27, 28, 31);

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 plane_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.y >= a.x && a.y >= a.z) {
		return p.xz;
	}
	return a.x > a.z ? vec2(p.z, p.y) : vec2(p.x, p.y);
}

// distance (m) to the nearest face edge, or a large number where it can't be told
float edge_distance(vec2 uv, bool vertical) {
	vec2 t;
	if (edge_mode == 1) {
		t = (fract(uv * atlas_tiles) - atlas_pad) / (1.0 - 2.0 * atlas_pad);
	} else if (edge_mode == 2) {
		t = fract(uv);
	} else {
		return 1e3;
	}
	vec2 dt = fwidth(t);
	float mpp = length(fwidth(world_pos));                // metres per pixel
	float d = 1e3;
	// along u: a face's sides (on walls, the vertical corners)
	if (dt.x > 1e-5 && dt.x < 0.25) {
		d = min(d, min(t.x, 1.0 - t.x) / dt.x * mpp);
	}
	// along v only on faces that look up or down: on walls v is the height (station atlas "height" mode)
	if (!vertical && dt.y > 1e-5 && dt.y < 0.25) {
		d = min(d, min(t.y, 1.0 - t.y) / dt.y * mpp);
	}
	return d;
}

void fragment() {
	vec4 base = texture(albedo_texture, UV) * albedo_color;
	vec4 mr = texture(orm_texture, UV);
	float rough = mr.g * roughness;
	float metal = mr.b * metallic;
	vec3 col = base.rgb;

	vec3 n = normalize(world_nrm);
	vec2 puv = plane_uv(world_pos, n);
	vec4 big = texture(noise_texture, puv / noise_scale);
	vec4 fine = texture(noise_texture, puv / noise_scale * 7.3 + vec2(0.37, 0.71));
	float h = world_pos.y - ground_height;
	float vertical = 1.0 - smoothstep(0.3, 0.6, abs(n.y));
	float up = smoothstep(0.55, 0.95, n.y);
	float painted = 1.0 - smoothstep(0.25, 0.5, metal);
	float plain = 0.0;
	if (edge_mode == 1) {
		ivec2 cell = ivec2(floor(UV * atlas_tiles));
		int tone = cell.y * 2 + (cell.x >= 8 ? 1 : 0);
		for (int i = 0; i < 4; i++) {
			plain = tone == PLAIN_TONES[i] ? 1.0 : plain;
		}
	}

	// paint peeling to primer (painted walls)
	float peel = smoothstep(0.74, 0.78, big.g * 0.75 + fine.r * 0.4) * peel_strength * vertical * painted * (1.0 - plain);
	col = mix(col, primer_color.rgb * (0.8 + 0.4 * fine.g), peel);

	// rust: runs down metal faces, patches low down
	float runs = texture(noise_texture, vec2(puv.x * 3.1 / noise_scale, puv.y * 0.22 / noise_scale)).b;
	float rust = (smoothstep(0.58, 0.82, runs) * 0.85 + (1.0 - smoothstep(0.0, 0.9, h)) * smoothstep(0.5, 0.75, big.b) * 0.5) * vertical
			+ smoothstep(0.68, 0.85, big.r) * 0.35;
	rust *= rust_strength * (1.0 - painted * 0.85);
	rust = clamp(rust, 0.0, 1.0);
	col = mix(col, rust_color.rgb * (0.75 + 0.5 * fine.a), rust);

	// edge wear: chipped to bare metal (metal) or to lighter paint / primer (painted)
	float d = edge_distance(UV, vertical > 0.5);
	float wear = edge_wear * (1.0 - smoothstep(edge_width * 0.35, edge_width, d * (0.55 + 0.9 * fine.r))) * (1.0 - plain);
	vec3 bare = mix(primer_color.rgb * 1.1, vec3(0.62, 0.62, 0.60), 1.0 - painted);
	col = mix(col, bare, wear * 0.85);

	// sand-blasted lower walls
	float blast = vertical * (1.0 - smoothstep(0.0, sandblast_height, h)) * sandblast_strength * (0.55 + 0.45 * fine.b);
	vec3 grey = vec3(dot(col, vec3(0.3, 0.59, 0.11)));
	col = mix(col, mix(grey, sand_color.rgb, 0.55), blast);

	// grime toward the ground
	float grime = (1.0 - smoothstep(0.0, grime_height, h)) * grime_strength * (0.5 + 0.5 * big.b);
	col = mix(col, col * grime_color.rgb * 1.4, grime);

	// dust on top surfaces (thicker in the hollows of the noise)
	float dust = up * dust_strength * (0.35 + 0.65 * smoothstep(0.3, 0.8, big.a * 0.8 + fine.b * 0.25));
	col = mix(col, dust_color.rgb * (0.9 + 0.2 * fine.r), dust);

	ALBEDO = col;
	ROUGHNESS = clamp(mix(rough, 1.0, max(max(dust, blast), max(rust, peel))) - wear * (1.0 - painted) * 0.3, 0.05, 1.0);
	METALLIC = clamp(metal * (1.0 - rust) * (1.0 - dust) * (1.0 - peel) + wear * (1.0 - painted) * 0.2, 0.0, 1.0);
}
