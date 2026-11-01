shader_type spatial;
render_mode unshaded, cull_back;
// Ashfall from orbit: an ashen, dusty world -- grey ash basins, ochre plains, pale salt flats, dark ridges and craters,
// drifting dust storms -- lit by the sun with a soft terminator, the dusty haze thickening towards the limb, and a few
// amber settlement lights on the night side. On a big sphere under the station (scripts/ui/title_screen.gd); the
// glow round its edge is ashfall_atmosphere.gdshader.

uniform vec3 sun_direction = vec3(0.55, 0.25, -0.8);   // world space, towards the sun
uniform vec3 color_plains : source_color = vec3(0.52, 0.40, 0.29);
uniform vec3 color_ash : source_color = vec3(0.24, 0.22, 0.21);
uniform vec3 color_salt : source_color = vec3(0.74, 0.68, 0.58);
uniform vec3 color_dust : source_color = vec3(0.82, 0.56, 0.32);
uniform vec3 haze_color : source_color = vec3(0.95, 0.55, 0.25);
uniform vec3 night_lights : source_color = vec3(1.0, 0.62, 0.28);
uniform float spin = 0.0;                              // turned slowly by the scene

varying vec3 world_normal;
varying vec3 world_pos;
varying vec3 local_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
	               mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
	               mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * noise3(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float c = cos(spin);
	float s = sin(spin);
	vec3 n = normalize(VERTEX);
	local_pos = vec3(c * n.x - s * n.z, n.y, s * n.x + c * n.z);
}

void fragment() {
	vec3 p = normalize(local_pos);
	float h = fbm(p * 4.0, 5);
	float detail = fbm(p * 40.0 + 4.0, 4);
	float fine = fbm(p * 160.0, 3);
	vec3 col = mix(color_ash, color_plains, smoothstep(0.40, 0.60, h));
	col = mix(col, color_salt, smoothstep(0.66, 0.76, h + detail * 0.12) * 0.65);
	float ridge = 1.0 - abs(fbm(p * 18.0 + 2.0, 4) * 2.0 - 1.0);            // dark ridgelines
	col *= 1.0 - smoothstep(0.86, 0.97, ridge) * 0.35;
	float crater = smoothstep(0.80, 0.86, noise3(p * 70.0));
	col *= 1.0 - crater * 0.3;
	col *= 0.8 + 0.35 * detail + 0.12 * fine;
	float storm = smoothstep(0.56, 0.78, fbm(p * 6.0 + vec3(9.0, 1.0, 3.0), 4));
	col = mix(col, color_dust, storm * 0.5);
	vec3 n = normalize(world_normal);
	float lit = dot(n, normalize(sun_direction));
	float day = smoothstep(-0.10, 0.30, lit);
	vec3 surf = col * (0.03 + 1.1 * day * (0.55 + 0.45 * max(lit, 0.0)));
	float cities = step(0.982, noise3(p * 600.0)) * smoothstep(0.45, 0.62, h) * (1.0 - smoothstep(-0.2, 0.02, lit));
	surf += night_lights * cities * 2.0;
	surf += color_dust * exp(-pow(lit * 7.0, 2.0)) * 0.06;                   // the terminator's dusky band
	// the haze thickens towards the limb (seen through more air)
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
	float rim = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float haze = pow(rim, 5.0) * (0.25 + 0.75 * day);
	surf = mix(surf, haze_color * (0.35 + 0.8 * day), haze * 0.85);
	ALBEDO = surf;
}
