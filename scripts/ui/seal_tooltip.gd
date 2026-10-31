class_name SealTooltip
extends CanvasLayer
## The tooltip by the mouse while it points at a sealed door (ArenaSeal: "Sealed" and why -- "Defeat Containment Warden
## K-7 to open it"). One per scene (instance()); the seal under the mouse calls point() every frame it's hovered.

const OFFSET := Vector2(22.0, 18.0)

var panel: PanelContainer
var title: Label
var body: Label
## The seal it's showing (null when hidden).
var seal: ArenaSeal


static func instance(tree: SceneTree) -> SealTooltip:
	var t := tree.get_first_node_in_group(&"seal_tooltip") as SealTooltip
	if t == null:
		t = SealTooltip.new()
		tree.current_scene.add_child(t)
	return t


func _ready() -> void:
	name = "SealTooltip"
	layer = 30
	add_to_group(&"seal_tooltip")
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UIKit.box(Color(0.05, 0.05, 0.055, 0.94), ArenaSeal.SEALED_COLOR.darkened(0.2), 2, 6.0, 10.0))
	panel.visible = false
	add_child(panel)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	title = UIKit.label("Sealed", 20, ArenaSeal.SEALED_COLOR, "head_bold")
	v.add_child(title)
	body = UIKit.label("", 16, UIKit.TEXT, "medium")
	v.add_child(body)


## Shows (`on`) or hides the tooltip for `s`.
func point(s: ArenaSeal, on: bool) -> void:
	if not on:
		if seal == s:
			seal = null
			panel.visible = false
		return
	seal = s
	var lines := s.describe().split("\n")
	title.text = "Sealed" if s.closed else "Unsealed"
	body.text = "\n".join(lines.slice(1)) if lines.size() > 1 else "It won't open."
	panel.visible = true
	panel.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var at := get_viewport().get_mouse_position() + OFFSET
	panel.position = at.min(vs - panel.size - Vector2(8.0, 8.0))
