shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;
// Ashfall's dusty atmosphere: an additive shell round the planet (drawn on its inside faces). Each pixel's view ray is
// measured by how close it passes the planet's centre: just above the surface (the limb) the haze is thick and
// orange-brown, thinning out to nothing at the shell's edge -- strongest on the sunlit side, faint on the night side.
// Rays that hit the planet are the planet's (it hides them).

uniform vec3 sun_direction = vec3(0.55, 0.25, -0.8);
uniform vec3 haze_color : source_color = vec3(1.0, 0.55, 0.22);
uniform vec3 high_color : source_color = vec3(0.45, 0.32, 0.38);
uniform float planet_radius = 60000.0;
uniform float atmosphere_radius = 60800.0;
uniform float strength = 1.4;

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 c = NODE_POSITION_WORLD;
	vec3 rd = normalize(wpos - cam);
	vec3 oc = c - cam;
	float t = dot(oc, rd);
	vec3 closest = cam + rd * t;
	float d = length(closest - c);
	float alt = (d - planet_radius) / (atmosphere_radius - planet_radius);
	if (alt < 0.0) {
		discard;
	}
	float glow = exp(-alt * 3.5) * (1.0 - smoothstep(0.8, 1.0, alt));
	vec3 n = normalize(closest - c);
	float sun = clamp(dot(n, normalize(sun_direction)) * 0.9 + 0.3, 0.0, 1.0);
	ALBEDO = mix(high_color, haze_color, exp(-alt * 2.0)) * glow * sun * strength;
}
