// Outpost-42's lit window facades (O42_FacadeA / B / C / Ice): the wall dark, the windows lit by the texture, their
// light tinted per district (Outpost42City via O42Materials.dress: warm and colourful in Commerce / Residential, cold in
// Civic / the Spire, violet in the Leisure Deck) -- not one white wash everywhere.
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base : source_color = vec4(1.0);
uniform float energy = 0.3;
uniform float roughness_v = 0.4;
instance uniform vec4 glow_tint : source_color = vec4(1.0);

void fragment() {
	vec3 t = texture(tex, UV).rgb;
	float lum = dot(t, vec3(0.3, 0.59, 0.11));
	ALBEDO = t * base.rgb * 0.18;
	ROUGHNESS = roughness_v;
	// the brightest parts (the panes) carry the light; the frames and walls stay dark
	float pane = smoothstep(0.35, 0.75, lum);
	EMISSION = t * base.rgb * glow_tint.rgb * energy * (0.25 + 0.75 * pane);
}
