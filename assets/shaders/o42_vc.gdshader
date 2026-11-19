// Outpost-42's POLYGON Sci-Fi Worlds pieces (tools/blender/o42_lib.py pack()): the colour is the per-face colour
// attribute (glTF COLOR_0; Godot's importer hands it over sRGB-encoded, so it's decoded here); the pack's emissive swatches (O42_PackGlow) glow with their own colour.
shader_type spatial;
render_mode cull_back;

uniform float glow = 0.0;
uniform float roughness_v : hint_range(0.0, 1.0) = 0.55;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.1;

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	EMISSION = c * glow;
}
