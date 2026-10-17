// Character creator part material (CharacterBuilder): one per surface of a body part or head piece, from the part's
// original flat colour. The appearance tints it: skin, hair, facial hair, brow and eye surfaces take their colour,
// outfit surfaces blend towards the outfit's primary / secondary / accent tint (tint.a = how far, 0 = the part's own
// colour). Glowing surfaces (an ocular implant's lens) emit `emission`. `hidden` removes the surface.
// The vertex colour multiplies in: the bare base bodies' painted muscle shading (white on every other part).
shader_type spatial;

uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float shade = 1.0;          // darker variants of a role (Skin_Darker, eyebrows, shaved hair, stubble)
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float hidden = 0.0;

void fragment() {
	if (hidden > 0.5) {
		discard;
	}
	ALBEDO = mix(base_color.rgb, tint.rgb * shade, tint.a) * COLOR.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission.rgb * emission_energy;
}
