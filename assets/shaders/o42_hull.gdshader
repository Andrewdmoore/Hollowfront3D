// Outpost-42's hull walls (O42_Hull / HullWarm / HullMid / HullDark / White / MedWhite / GrimeWall): our hull texture
// in the material's colour, tinted per district, and on the outside walls (vertical, above the ground floor) the
// district's paint stripe and rows of lit window slots -- so no tower stays a blank slab. Outpost42City sets the
// instance uniforms per chunk (O42Materials.LOOKS).
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base : source_color = vec4(1.0);
uniform float roughness_v = 0.55;
uniform float metallic_v = 0.1;
uniform float windows = 1.0;          // (0 on pillars and trim: Hull / White -- only the building walls get window slots)
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 accent : source_color = vec4(1.0, 0.62, 0.22, 1.0);
instance uniform vec4 window : source_color = vec4(1.0, 0.72, 0.42, 1.0);
instance uniform float detail = 0.0;
instance uniform float hazard = 0.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb * base.rgb * tint.rgb;
	vec3 e = vec3(0.0);
	float vert = 1.0 - smoothstep(0.25, 0.5, abs(wn.y));
	if (detail > 0.0 && vert > 0.0) {
		vec2 side = normalize(vec2(-wn.z, wn.x) + vec2(1e-4));
		float along = dot(wp.xz, side);
		float y = wp.y;
		// the paint stripe: a band every 9.6 m (a level), hazard chevrons in the Docks
		float yy = mod(y, 9.6);
		float band = smoothstep(2.95, 3.0, yy) * (1.0 - smoothstep(3.4, 3.45, yy));
		float chev = step(0.5, fract((along + yy * 1.0) / 0.8));
		vec3 paint = mix(accent.rgb, mix(vec3(0.05), accent.rgb, chev), hazard);
		c = mix(c, paint * 0.85, band * vert * detail);
		// the trim under it: a dark panel line
		float trim = smoothstep(3.55, 3.6, yy) * (1.0 - smoothstep(3.68, 3.73, yy));
		c *= 1.0 - 0.6 * trim * vert * detail;
		// lit window slots: a row a storey (4.8 m) above the ground floor, broken into bays, some dark
		float yr = mod(y, 4.8);
		float slot = smoothstep(2.0, 2.05, yr) * (1.0 - smoothstep(2.55, 2.6, yr)) * step(6.0, y);
		float bay = fract(along / 2.4);
		float gap = smoothstep(0.12, 0.16, bay) * (1.0 - smoothstep(0.84, 0.88, bay));
		float lit = step(0.42, hash(vec2(floor(along / 2.4), floor(y / 4.8))));
		float w = slot * gap * vert * detail * windows;
		c = mix(c, vec3(0.02, 0.025, 0.03), w);
		e += window.rgb * w * lit * 1.4;
	}
	ALBEDO = c;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	EMISSION = e;
}
