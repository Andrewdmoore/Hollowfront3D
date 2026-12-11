class_name GhostScreen
extends CanvasLayer
## The ghost's grey world (GhostRun): a full-screen pass that drains the colour, cools what's left and darkens the
## edges, under the HUD. One quad, one texture read: no cost when it's off (freed).

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount = 1.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 grey = mix(vec3(g), vec3(g * 0.85, g * 0.95, g * 1.12), 0.6);
	float v = smoothstep(0.95, 0.35, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(mix(c, grey * (0.65 + 0.35 * v) + vec3(0.02, 0.03, 0.05), amount), 1.0);
}
"""


static func set_on(tree: SceneTree, on: bool) -> void:
	var g := tree.get_first_node_in_group(&"ghost_screen")
	if on and g == null:
		var s := GhostScreen.new()
		s.name = "GhostScreen"
		tree.current_scene.add_child(s)
	elif not on and g:
		g.queue_free()


static func is_on(tree: SceneTree) -> bool:
	var g := tree.get_first_node_in_group(&"ghost_screen")
	return g != null and not g.is_queued_for_deletion()


func _ready() -> void:
	layer = 3                  # (under the HUD's layer 4)
	add_to_group(&"ghost_screen")
	var r := ColorRect.new()
	r.name = "Grey"
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	m.shader = sh
	r.material = m
	add_child(r)


## The pillar of light over your body.
class Marker extends Node3D:
	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 0.6
		cm.height = 14.0
		mi.mesh = cm
		mi.position.y = 7.0
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.55, 0.85, 1.0, 0.28)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var l := Label3D.new()
		l.text = "Your body"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0012
		l.font_size = 28
		l.outline_size = 8
		l.modulate = Color(0.7, 0.9, 1.0)
		l.position.y = 2.6
		add_child(l)
