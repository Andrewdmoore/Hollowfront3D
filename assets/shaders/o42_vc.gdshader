// Outpost-42's POLYGON Sci-Fi Worlds pieces: the pack's own atlas (tools/blender/outpost42_uv_restore.py put the UVs
// back), one of its twelve colour variants per district (T_O42_PackAtlas.png, a 4 x 3 texture array), tinted per district
// (Outpost42City sets the instance uniforms per chunk). The pack's emissive faces (O42_PackGlow) glow with their colour.
// `use_vc`: surfaces with no UVs keep the old per-face colour (COLOR, sRGB-encoded by the importer).
shader_type spatial;
render_mode cull_back;

uniform sampler2DArray atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float glow = 0.0;
uniform bool use_vc = false;
uniform float roughness_v : hint_range(0.0, 1.0) = 0.55;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.15;
instance uniform int variant = 0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float grime = 0.0;

varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 c;
	if (use_vc) {
		c = pow(COLOR.rgb, vec3(2.2));
	} else {
		c = texture(atlas, vec3(UV, float(variant))).rgb;
	}
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c *= mix(1.0, 0.7, smoothstep(0.35, 0.8, lum));        // (the pack's pale panels: steel, not white, under ACES)
	c = max(c, vec3(0.05));                                // (and its black swatches charcoal: a big black piece read as a hole)
	if (glow <= 0.0) {
		c *= tint.rgb;
		// grime: darker and browner, most near each level's floor (the Underdecks)
		float low = 1.0 - smoothstep(0.0, 2.5, mod(wy, 12.0));
		c = mix(c, c * vec3(0.55, 0.5, 0.42) * (1.0 - 0.3 * low), grime);
	}
	ALBEDO = c;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	EMISSION = c * glow;
}
