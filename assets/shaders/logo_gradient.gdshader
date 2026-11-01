shader_type canvas_item;
// The title logo's lettering (scripts/ui/title_screen.gd): a vertical gradient over the glyphs, pale gold at the top
// to deep orange at the foot -- the 2D title art's HOLLOWFRONT -- with a slow sheen passing across.

uniform vec4 top_color : source_color = vec4(1.0, 0.86, 0.45, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.95, 0.38, 0.10, 1.0);
uniform float height = 120.0;     // the label's height (px): the gradient spans it
uniform float width = 1000.0;
uniform float sheen_speed = 0.12;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float a = texture(TEXTURE, UV).a * COLOR.a;
	float k = clamp(local.y / height, 0.0, 1.0);
	vec3 c = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.15, 0.9, k));
	float s = fract(TIME * sheen_speed) * 2.6 - 0.8;
	float sheen = exp(-pow((local.x / width - s - k * 0.25) * 9.0, 2.0));
	COLOR = vec4(c + vec3(1.0, 0.95, 0.85) * sheen * 0.35, a);
}
