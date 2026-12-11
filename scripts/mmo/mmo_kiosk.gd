class_name MmoKiosk
extends Node3D
## A small interactable terminal for the MMO systems (MmoWorld places them): a low-poly pillar with a lit screen and a
## sign, in the Interaction contract (group "interactable": interact_range, interact(), interact_prompt()).
##   bank        Outpost-42's vault (the whole of it: Bank)
##   bank_small  Ashfall's strongbox (the vault's first Bank.ASHFALL_SLOTS)
##   speeder     Ashfall's speeder rental (Mount.rent_speeder)
##   hoverbike   the Docks' hoverbike dealer (Mount.buy_hoverbike)
##   med         a med-station (MedStation): a ghost's resurrection (GhostRun)

const COLORS := {"bank": Color(1.0, 0.78, 0.3), "bank_small": Color(1.0, 0.78, 0.3), "speeder": Color(1.0, 0.55, 0.2),
	"hoverbike": Color(1.0, 0.55, 0.2), "med": Color(0.35, 1.0, 0.55)}
const TITLES := {"bank": "Outpost-42 Vault", "bank_small": "Ashfall Strongbox", "speeder": "Speeder Rental",
	"hoverbike": "Hoverbike Dealer", "med": "Med-Station"}

var kind := "bank"
var display_name := ""
var npc_id := ""
var interact_range := 2.6
var conversation_range := 5.0
## Ghosts can use it (med-stations).
var ghost_ok := false
var _hint_label: Label3D


func setup(k: String, title := "") -> MmoKiosk:
	kind = k
	display_name = title if title != "" else String(TITLES.get(k, k))
	npc_id = "Kiosk_" + k
	name = "Kiosk_%s_%d" % [k, get_instance_id() % 100000]
	_build()
	add_to_group(&"interactable")
	add_to_group(&"mmo_kiosks")
	return self


func _build() -> void:
	var c: Color = COLORS.get(kind, Color.WHITE)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.22, 0.24, 0.27)
	metal.metallic = 0.6
	metal.roughness = 0.45
	var trim := StandardMaterial3D.new()
	trim.albedo_color = c.darkened(0.35)
	trim.emission_enabled = true
	trim.emission = c
	trim.emission_energy_multiplier = 0.6
	var screen := StandardMaterial3D.new()
	screen.albedo_color = Color(0.02, 0.05, 0.05)
	screen.emission_enabled = true
	screen.emission = c.lerp(Color.WHITE, 0.25)
	screen.emission_energy_multiplier = 1.6
	_box("Base", Vector3(0.9, 0.12, 0.7), Vector3(0, 0.06, 0), metal)
	_box("Pillar", Vector3(0.5, 1.25, 0.36), Vector3(0, 0.74, 0), metal)
	_box("Trim", Vector3(0.54, 0.05, 0.4), Vector3(0, 1.36, 0), trim)
	var scr := _box("Screen", Vector3(0.42, 0.3, 0.03), Vector3(0, 1.12, 0.185), screen)
	scr.rotation_degrees.x = -12.0
	if kind == "med":
		_box("CrossV", Vector3(0.1, 0.36, 0.1), Vector3(0, 1.62, 0), trim)
		_box("CrossH", Vector3(0.36, 0.1, 0.1), Vector3(0, 1.62, 0), trim)
	var light := OmniLight3D.new()
	light.light_color = c
	light.light_energy = 0.6
	light.omni_range = 3.0
	light.position = Vector3(0, 1.3, 0.5)
	light.shadow_enabled = false
	add_child(light)
	var col := StaticBody3D.new()
	col.name = "Body"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.6, 1.4, 0.45)
	cs.shape = bs
	cs.position.y = 0.7
	col.add_child(cs)
	add_child(col)
	_hint_label = Label3D.new()
	_hint_label.name = "Hint"
	_hint_label.text = display_name
	_hint_label.no_depth_test = true
	_hint_label.font_size = 30
	_hint_label.outline_size = 10
	_hint_label.pixel_size = 0.0045
	_hint_label.modulate = c.lerp(Color.WHITE, 0.3)
	_hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint_label.position.y = 2.0
	_hint_label.visible = false
	add_child(_hint_label)
	var pick := Area3D.new()
	pick.name = "Pick"
	pick.collision_layer = Targeting.PICK_LAYER
	pick.collision_mask = 0
	pick.monitoring = false
	var ps := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(0.9, 1.8, 0.8)
	ps.shape = pb
	ps.position.y = 0.9
	pick.add_child(ps)
	add_child(pick)


func _box(n: String, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	if player and _hint_label:
		_hint_label.visible = Interaction.flat_distance(self, player) <= interact_range * 3.0


func can_interact() -> bool:
	return GhostRun.is_ghost() == ghost_ok if kind == "med" else not GhostRun.is_ghost()


func interact_prompt() -> String:
	match kind:
		"bank", "bank_small":
			return "Open the vault (%s)" % display_name
		"speeder":
			return "Rent a speeder"
		"hoverbike":
			return "Hoverbike Dealer"
		"med":
			return "Ask the medic to resurrect you"
	return display_name


func interact() -> void:
	var tree := get_tree()
	match kind:
		"bank", "bank_small":
			var w := tree.get_first_node_in_group(&"bank_window")
			if w:
				Interaction.instance().open(self)
				w.open(self, Bank.ASHFALL_SLOTS if kind == "bank_small" else -1)
		"speeder":
			Mount.offer_rental(tree, self)
		"hoverbike":
			Mount.offer_hoverbike(tree, self)
		"med":
			var secs := GhostRun.sickness_seconds(QuestLog.instance().player_level())
			var line := ("Up you get. You'll feel rough for a while: Resurrection Sickness, %d min (-25%% health and attributes)." % ceili(secs / 60.0)) \
				if secs > 0.0 else "Up you get, no charge, no side effects at your level."
			ChoiceMenu.open(tree, display_name.to_upper(), line, ["Resurrect me here", "I'll run back to my body"],
				func(i: int) -> void:
					if i == 0:
						GhostRun.res_by_medic(tree), self)


func spawn_transform() -> Transform3D:
	var f := global_basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), global_position + f * 2.0)
