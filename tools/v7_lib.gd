extends RefCounted
## Shared by the v7 tools (POLYGON Sci-Fi Worlds): the work folder, the pack's characters, atlas sampling, and where a
## prefab hangs an attachment (bone + offset) in skeleton space.
##   const V7 := preload("res://tools/v7_lib.gd")

const RAW := "res://assets/packs/synty/scifi-worlds/extracted/Assets/PolygonSciFiWorlds"
const WORK := "res://assets/packs/synty/v7_work"
const PREFABS := WORK + "/prefabs.json"

## The pack's characters on the standard rig: prefab -> [mesh, body type, display name]. (Soldier_Female_01's prefab
## shows the mesh named Soldier_Female_02.) Body type: the frame its proportions and face are, Frame A / Frame B.
const CHARACTERS := {
	"SM_Chr_ScifiWorlds_Male_01": ["SM_Chr_ScifiWorlds_Male_01", "masculine", "Civilian"],
	"SM_Chr_ScifiWorlds_Female_01": ["SM_Chr_ScifiWorlds_Female_01", "feminine", "Civilian"],
	"SM_Chr_ScifiWorlds_Scavenger_01": ["SM_Chr_ScifiWorlds_Scavenger_01", "masculine", "Scavenger"],
	"SM_Chr_ScifiWorlds_Scavenger_02": ["SM_Chr_ScifiWorlds_Scavenger_02", "feminine", "Scavenger II"],
	"SM_Chr_ScifiWorlds_Scavenger_03": ["SM_Chr_ScifiWorlds_Scavenger_03", "feminine", "Scavenger"],
	"SM_Chr_ScifiWorlds_Soldier_Male_01": ["SM_Chr_ScifiWorlds_Soldier_Male_01", "masculine", "Trooper"],
	"SM_Chr_ScifiWorlds_Soldier_Male_02": ["SM_Chr_ScifiWorlds_Soldier_Male_02", "masculine", "Rifleman"],
	"SM_Chr_ScifiWorlds_Soldier_Female_01": ["SM_Chr_ScifiWorlds_Soldier_Female_02", "feminine", "Trooper"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Male_01": ["SM_Chr_ScifiWorlds_SpaceSuit_Male_01", "masculine", "Spacer"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Male_02": ["SM_Chr_ScifiWorlds_SpaceSuit_Male_02", "masculine", "Spacer II"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Female_01": ["SM_Chr_ScifiWorlds_SpaceSuit_Female_01", "feminine", "Spacer"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Female_02": ["SM_Chr_ScifiWorlds_SpaceSuit_Female_02", "feminine", "Spacer II"],
	"SM_Chr_ScifiWorlds_Strider_Male_01": ["SM_Chr_ScifiWorlds_Strider_Male_01", "masculine", "Strider"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Male_01": ["SM_Chr_ScifiWorlds_SpaceSuit_Alien_Male_01", "masculine", "Alien Spacer"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Female_01": ["SM_Chr_ScifiWorlds_SpaceSuit_Alien_Female_01", "feminine", "Alien Spacer"],
}
## The big-rig aliens (BR_Characters.fbx: wider, taller, one more bone): lineup only
const BIG := ["SM_Chr_ScifiWorlds_AlienArmor_01", "SM_Chr_ScifiWorlds_AlienChef_01", "SM_Chr_ScifiWorlds_AlienCombat_01",
	"SM_Chr_ScifiWorlds_AlienRock_01", "SM_Chr_ScifiWorlds_AlienSpikes_01"]
## Pack bone -> profile bone (tools/v7_import.gd's map, the other way), for attachments
const BONES := {"Root": "Root", "Hips": "Hips", "Spine_01": "Spine", "Spine_02": "Chest", "Spine_03": "UpperChest",
	"Neck": "Neck", "Head": "Head", "Jaw": "Jaw", "Clavicle_L": "LeftShoulder", "Shoulder_L": "LeftUpperArm",
	"Elbow_L": "LeftLowerArm", "Hand_L": "LeftHand", "Clavicle_R": "RightShoulder", "Shoulder_R": "RightUpperArm",
	"Elbow_R": "RightLowerArm", "Hand_R": "RightHand", "UpperLeg_L": "LeftUpperLeg", "LowerLeg_L": "LeftLowerLeg",
	"Ankle_L": "LeftFoot", "UpperLeg_R": "RightUpperLeg", "LowerLeg_R": "RightLowerLeg", "Ankle_R": "RightFoot"}

static var _raw_sk: Skeleton3D
static var _images := {}


static func prefabs() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PREFABS))


## The atlas a prefab's renderer names ("PolygonScifiWorlds_Mat_02_C.mat" -> "02_C"; default 01_A).
static func atlas_of(materials: Array) -> String:
	for m: String in materials:
		var i := m.find("_Mat_")
		if i >= 0:
			return m.substr(i + 5, 4)
	return "01_A"


static func image(path: String) -> Image:
	if not _images.has(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img and img.is_compressed():
			img.decompress()
		_images[path] = img
	return _images[path]


static func atlas_image(variant: String, skin_alt := false) -> Image:
	return image(RAW + "/Textures/Alts/%sPolygonScifiWorlds_Texture_%s.png" % ["Skin_Alt/" if skin_alt else "", variant])


## The texel under a UV (nearest: the atlas is flat swatches).
static func sample(img: Image, uv: Vector2) -> Color:
	var x := clampi(int(fposmod(uv.x, 1.0) * img.get_width()), 0, img.get_width() - 1)
	var y := clampi(int(fposmod(uv.y, 1.0) * img.get_height()), 0, img.get_height() - 1)
	return img.get_pixel(x, y)


## The FBX's own skeleton (not retargeted: raw/Characters.fbx): the bone frames prefab offsets are relative to.
static func raw_skeleton() -> Skeleton3D:
	if _raw_sk == null:
		var root := (load(WORK + "/raw/Characters.fbx") as PackedScene).instantiate()
		_raw_sk = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	return _raw_sk


## A prefab node's placement in skeleton space (rest pose): [profile bone, Transform3D] -- the pack bone's rest frame
## times the prefab's local offset, Unity's left-handed values mirrored in X (position x negated, rotation y / z).
## [] when the node hangs on no bone of the rig.
static func placement(node: Dictionary) -> Array:
	var bone := String(node.get("bone", ""))
	if not BONES.has(bone):
		return []
	var sk := raw_skeleton()
	var b := sk.find_bone(bone)
	if b < 0:
		return []
	var p: Dictionary = node.pos
	var q: Dictionary = node.rot
	var s: Dictionary = node.scale
	var local := Transform3D(Basis(Quaternion(q.x, -q.y, -q.z, q.w)).scaled(Vector3(s.x, s.y, s.z)), Vector3(-p.x, p.y, p.z))
	return [BONES[bone], sk.get_bone_global_rest(b) * local]


## Every mesh of an attachment FBX: [[mesh, transform in the FBX's scene, node name]] (a space helmet's glass is
## its second mesh).
static func attachment_meshes(fbx_name: String) -> Array:
	var path := WORK + "/attach/" + fbx_name
	if not ResourceLoader.exists(path):
		return []
	var root := (load(path) as PackedScene).instantiate() as Node3D
	var out := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		out.append([mi.mesh, xf, String(mi.name)])
	root.free()
	return out


## An attachment FBX's mesh and its transform in the FBX's scene.
static func attachment_mesh(fbx_name: String) -> Array:
	var path := WORK + "/attach/" + fbx_name
	if not ResourceLoader.exists(path):
		return []
	var root := (load(path) as PackedScene).instantiate() as Node3D
	var mis := root.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty():
		root.free()
		return []
	var mi := mis[0] as MeshInstance3D
	var xf := Transform3D.IDENTITY
	var n: Node = mi
	while n != null and n != root:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var out := [mi.mesh, xf]
	root.free()
	return out
