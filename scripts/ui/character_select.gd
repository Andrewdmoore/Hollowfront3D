extends Control
## Character select (res://scenes/ui/character_select.tscn, after the title screen: TitleScreen's Play): the saved
## characters (name, level, class) with a turning preview of the selected one; Create New (the character creator),
## Delete (asks first),
## Play (CharacterStore.play() switches QuestLog to the character's save, then the outpost loads -- a new character's
## first time, the intro cinematic first: IntroCinematic). On first run the
## pre-character test save becomes a character (CharacterStore.migrate_legacy()).

const CREATOR_SCENE := "res://scenes/ui/character_creator_3d.tscn"
const GAME_SCENE := "res://scenes/test/outpost_test.tscn"

var selected := ""
var _list: VBoxContainer
var _preview: CharacterPreview
var _info: Label
var _confirm: ConfirmationDialog
var _play: Button
var _delete: Button


func _ready() -> void:
	theme = load("res://assets/ui/ui_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CharacterStore.migrate_legacy()
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.045)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := UIKit.label("HOLLOWFRONT  ·  SELECT CHARACTER", 34, UIKit.AMBER, "head_bold")
	title.position = Vector2(60, 36)
	add_child(title)
	var left := Control.new()
	left.position = Vector2(60, 110)
	left.size = Vector2(560, 880)
	add_child(left)
	UIKit.decorate(left, UIKit.CYAN)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.position = Vector2(24, 24)
	_list.size = Vector2(512, 680)
	_list.add_theme_constant_override("separation", 8)
	left.add_child(_list)
	var buttons := HBoxContainer.new()
	buttons.position = Vector2(24, 800)
	buttons.add_theme_constant_override("separation", 12)
	left.add_child(buttons)
	buttons.add_child(_button("CREATE NEW", func() -> void: get_tree().change_scene_to_file(CREATOR_SCENE), 200))
	_delete = _button("DELETE", ask_delete, 130)
	buttons.add_child(_delete)
	_play = _button("PLAY", func() -> void: play(), 150)
	buttons.add_child(_play)
	_preview = CharacterPreview.new()
	_preview.position = Vector2(760, 90)
	_preview.size = Vector2(900, 860)
	add_child(_preview)
	_info = UIKit.label("", 22, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_info.position = Vector2(760, 960)
	_info.size = Vector2(900, 60)
	add_child(_info)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Delete character"
	_confirm.confirmed.connect(func() -> void: delete_selected())
	add_child(_confirm)
	var all := CharacterStore.list()
	selected = CharacterStore.last_created if CharacterStore.last_created != "" else (String(all[0].id) if not all.is_empty() else "")
	refresh()


func refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var all := CharacterStore.list()
	if all.is_empty():
		_list.add_child(UIKit.label("No characters yet: create one.", 20, UIKit.TEXT_DIM, "medium"))
	for r: Dictionary in all:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 56
		b.add_theme_font_size_override("font_size", 22)
		b.text = "  %s   ·   Level %d %s" % [r.name, level_of(r), String(PlayerStats.class_table().get(r["class"], {}).get("display_name", r["class"]))]
		b.button_pressed = r.id == selected
		var id := String(r.id)
		b.pressed.connect(func() -> void: select(id))
		_list.add_child(b)
	_play.disabled = selected == ""
	_delete.disabled = selected == ""
	var rec := CharacterStore.get_record(selected)
	if rec.is_empty():
		_preview.show_model(null)
		_info.text = ""
		return
	_preview.show_appearance(CharacterStore.appearance_of(rec), _saved_gear(rec), String(rec["class"]))
	_info.text = "%s  ·  %s" % [rec.name, CharacterParts.body_label(String(rec.appearance.get("body_type", "")))]


func select(id: String) -> void:
	selected = id
	refresh()


## The character's level, from its save (1 for a new character).
static func level_of(rec: Dictionary) -> int:
	var p := CharacterStore.save_path(String(rec.id))
	if not FileAccess.file_exists(p):
		return 1
	var save: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return PlayerStats.level_for_xp(float(save.get("xp", 0.0))) if save is Dictionary else 1


func ask_delete() -> void:
	var rec := CharacterStore.get_record(selected)
	if rec.is_empty():
		return
	_confirm.dialog_text = "Delete %s for good? This can't be undone." % rec.name
	_confirm.popup_centered()


func delete_selected() -> void:
	CharacterStore.delete(selected)
	CharacterStore.last_created = ""
	var all := CharacterStore.list()
	selected = String(all[0].id) if not all.is_empty() else ""
	refresh()


## Plays the selected character; returns the scene it goes to (the intro the first time, else the game).
func play(change_scene := true) -> String:
	if selected == "":
		return ""
	var first := not bool(CharacterStore.get_record(selected).get("intro_seen", true))
	CharacterStore.play(selected)
	if first:                                       # a new character: the intro first (once), landing them in the game
		CharacterStore.mark_intro_seen(selected)
		IntroCinematic.ending = "game"
	var next := IntroCinematic.SCENE if first else GAME_SCENE
	if change_scene:
		get_tree().change_scene_to_file(next)
	return next


## The equipped gear in the character's save (for the preview), with the class's starter set in the empty slots until
## the game has given it (a new character, or one made before clothing became gear).
func _saved_gear(rec: Dictionary) -> Dictionary:
	var p := CharacterStore.save_path(String(rec.id))
	var save: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	var out := {}
	var given := false
	if save is Dictionary:
		var eq: Dictionary = save.get("equipped", {})
		for slot in eq:
			if eq[slot] is Dictionary:
				out[slot] = Item.from_dict(eq[slot])
		given = bool(save.get("flags", {}).get("starter_outfit:" + String(rec["class"]), false))
	if not given:
		for it in PlayerStats.starter_outfit(String(rec["class"])):
			if not out.has(it.slot_type):
				out[it.slot_type] = it
	return out


func _button(text: String, cb: Callable, width: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 48)
	b.pressed.connect(cb)
	return b
