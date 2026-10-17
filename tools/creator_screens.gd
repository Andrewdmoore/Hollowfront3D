extends SceneTree
## Screenshots of the character screens (windowed), with their own character store (nothing of the player's touched):
##   godot --path . --resolution 1920x1080 -s res://tools/creator_screens.gd -- <shot_dir>
## Writes <shot_dir>/creator.png (the creator's Head tab, zoomed on the face: a Corpsman, a set look), creator_body.png
## (the Body tab, the whole figure) and character_select.png (two characters).

const STORE := "user://test_runs/creator_screens/characters"


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "creator_screens", ""):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "user://")


func _run(dir: String) -> void:
	CharacterStore.root = STORE
	for r: Dictionary in CharacterStore.list():
		CharacterStore.delete(String(r.id))
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.set_body("feminine")
	var want := {"head": "f_head_sharp", "hair": "f_hair_ponytail", "brows": "f_brows_arched_sharp", "scar": "f_scar_cheek_sharp",
		"piercing": "f_piercing_ear_studs_sharp", "torso": "f_scifi_torso", "legs": "f_scifi_legs", "feet": "f_scifi_feet"}
	for slot in want:                                   # through the pickers, like a player would
		for i in 40:
			if String(creator.appearance.get(slot)) == want[slot]:
				break
			creator.cycle_part(slot, 1)
	creator.set_color("hair_color", CharacterAppearance.HAIR_COLORS[6])
	creator.set_color("skin_tone", CharacterAppearance.SKIN_TONES[3])
	creator.set_color("eye_color", CharacterAppearance.EYE_COLORS[3])
	creator.set_color("outfit_primary", Color(CharacterAppearance.OUTFIT_COLORS[4], 0.85))
	creator.set_slider("height", 0.4)
	creator.set_char_name("Vesna")
	creator.set_class("corpsman")
	creator.show_tab("head")
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("creator.png"))
	creator.show_tab("body")
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("creator_body.png"))
	creator.create(true)
	creator.randomize_look()
	creator.set_char_name("Bram")
	creator.set_class("soldier")
	creator.create(true)
	root.remove_child(creator)
	creator.free()
	var select: Node = load("res://scenes/ui/character_select.tscn").instantiate()
	root.add_child(select)
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("character_select.png"))
	for r: Dictionary in CharacterStore.list():
		CharacterStore.delete(String(r.id))
	print("[screens] ", dir)
	quit()
