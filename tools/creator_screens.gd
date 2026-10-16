extends SceneTree
## Screenshots of the character screens (windowed), with their own character store (nothing of the player's touched):
##   godot --path . --resolution 1920x1080 -s res://tools/creator_screens.gd -- <shot_dir>
## Writes <shot_dir>/creator.png (the creator: a Corpsman, a set look) and character_select.png (two characters).

const STORE := "user://creator_screens_characters"


func _initialize() -> void:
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
	for slot in ["head", "torso", "legs", "feet"]:      # the SciFi outfit
		for i in 20:
			if String(creator.appearance.get(slot)).contains("scifi"):
				break
			creator.cycle_part(slot, 1)
	creator.set_color("hair_color", CharacterAppearance.HAIR_COLORS[6])
	creator.set_color("skin_tone", CharacterAppearance.SKIN_TONES[3])
	creator.set_color("outfit_primary", Color(CharacterAppearance.OUTFIT_COLORS[4], 0.85))
	creator.set_char_name("Vesna")
	creator.set_class("corpsman")
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("creator.png"))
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
