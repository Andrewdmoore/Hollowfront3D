// Character creator part material (CharacterBuilder): one per surface of a body part, from the part's original flat
// colour. The appearance tints it: skin and hair surfaces take the skin tone / hair colour, outfit surfaces blend
// towards the outfit's primary / secondary / accent tint (tint.a = how far, 0 = the part's own colour). `hidden`
// removes the surface (gear hiding hair or a head).
shader_type spatial;

uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float shade = 1.0;          // darker variants of a role (Skin_Darker, eyebrows)
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform float hidden = 0.0;

void fragment() {
	if (hidden > 0.5) {
		discard;
	}
	ALBEDO = mix(base_color.rgb, tint.rgb * shade, tint.a);
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
