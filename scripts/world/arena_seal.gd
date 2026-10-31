class_name ArenaSeal
extends Node3D
## A door that seals an arena behind the party while its boss fight is on (BossEncounter), or a corridor until a boss
## falls (The Underdeep's quarantine shutter): a wall across the way (an ArenaDoor_* / QuarantineShutter marker's
## `width` x `height`, its -Z facing the way in) that blocks bodies when closed. "energy": a humming red field
## (Kessler's quarantine); "resin": a membrane of Brood resin that grows shut and peels back.
## While closed it says why: "SEALED" and its lock_text ("Defeat Containment Warden K-7 to open it") over it once you're
## within LABEL_RANGE, the same as a tooltip when the mouse is over it (SealTooltip), and in chat when you walk into
## it. Opening, it unlocks first (the field / membrane turns green, a chime) and then drops / peels away with a
## power-down groan / a wet tear (sounds made here: no audio files), and the label says "UNSEALED" for a moment.

signal opened

const LABEL_RANGE := 22.0
const BUMP_RANGE := 2.6
const BUMP_EVERY := 8.0
const UNLOCK_TIME := 0.25
const OPEN_TIME := 0.55
const FLASH_TIME := 2.5
const SEALED_COLOR := Color(1.0, 0.36, 0.28)
const OPEN_COLOR := Color(0.4, 1.0, 0.5)

@export_enum("energy", "resin") var look := "energy"
var width := 5.0
var height := 4.4
var closed := false
## Why it's shut, after "SEALED" ("Defeat Containment Warden K-7 to open it").
var lock_text := ""
## The same, short, for the map ("Opens when K-7 falls").
var map_text := ""
## Is the mouse over it now (the tooltip shows).
var hovered := false
## How many times it has opened (tests).
var unlocks := 0
var label: Label3D
var _body: StaticBody3D
var _shape: CollisionShape3D
var _wall: MeshInstance3D
var _mat: StandardMaterial3D
var _t := 0.0
var _tween: Tween
var _bump_cd := 0.0
var _flash := 0.0
static var _sounds := {}


func _ready() -> void:
	add_to_group(&"arena_seal")
	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 0.6)
	_shape.shape = box
	_shape.position.y = height * 0.5
	_body.add_child(_shape)
	add_child(_body)
	_wall = MeshInstance3D.new()
	_wall.name = "Wall"
	var q := BoxMesh.new()
	q.size = Vector3(width, height, 0.12 if look == "energy" else 0.5)
	_wall.mesh = q
	_wall.position.y = height * 0.5
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if look == "energy":
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(1.0, 0.22, 0.15, 0.32)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.25, 0.15)
	else:
		_mat.albedo_color = Color(0.32, 0.36, 0.16, 0.94)
		_mat.roughness = 0.35
		_mat.emission_enabled = true
		_mat.emission = Color(0.25, 0.75, 0.6) * 0.25
	_wall.material_override = _mat
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	label = Label3D.new()
	label.name = "SealLabel"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.outline_size = 12
	label.pixel_size = 0.0075
	label.width = 560.0
	label.outline_modulate = Color(0.12, 0.02, 0.0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position.y = minf(height * 0.62, 2.7)       # (in the doorway: over it would be in the rock)
	label.visible = false
	add_child(label)
	_apply(false)


func close() -> void:
	if closed:
		return
	_stop_tween()
	_apply(true)                                    # the whole wall at once: it blocks exactly what it shows
	_paint(Color(1.0, 0.25, 0.15) if look == "energy" else Color(0.25, 0.75, 0.6) * 0.25)
	_flash_on()
	if is_inside_tree():
		CombatFX.sparks(get_parent(), global_position + Vector3.UP * 1.2, 20, _mat.emission, 3.0, 0.6)
	_play("close")


## Unlocks and opens: passable at once; the wall turns green, then drops into the floor (energy) / peels back to the
## sides (resin), with its sound.
func open() -> void:
	if not closed:
		return
	_stop_tween()
	closed = false
	unlocks += 1
	_shape.disabled = true
	_flash = FLASH_TIME
	_play("open")
	_tween = _wall.create_tween()
	_tween.tween_method(_paint, _mat.emission, OPEN_COLOR, UNLOCK_TIME)
	if look == "energy":
		_tween.tween_property(_wall, "scale", Vector3(1.0, 0.02, 1.0), OPEN_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.parallel().tween_property(_wall, "position:y", 0.02, OPEN_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_tween.tween_property(_wall, "scale", Vector3(0.02, 1.0, 1.0), OPEN_TIME * 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func() -> void:
		_wall.visible = false
		_wall.scale = Vector3.ONE
		_wall.position.y = height * 0.5)
	if is_inside_tree():
		CombatFX.sparks(get_parent(), global_position + Vector3.UP * 1.4, 34, OPEN_COLOR, 4.0, 0.8)
	opened.emit()


## Is its collision on (it blocks)? Always the same as `closed` (tests check it against the visuals).
func blocking() -> bool:
	return not _shape.disabled


## Is the wall showing, at full size (closed), or on its way down (opening: green, passable)?
func wall_shown() -> bool:
	return _wall.visible


## Is `p` in its doorway: across its width (and a body), within `depth` of its plane, under its top?
func in_doorway(p: Vector3, depth := 0.8) -> bool:
	var l := to_local(p)
	return absf(l.x) <= width * 0.5 + 0.5 and absf(l.z) <= depth and l.y > -1.5 and l.y < height


## Closing flash: the field brightens and settles (no growing: the collision is there the moment it shows).
func _flash_on() -> void:
	var base := _mat.emission
	_tween = _wall.create_tween()
	_tween.tween_method(_paint, base.lightened(0.6), base, 0.35)


## Is it on its way open (unlocked, the wall still going)?
func opening() -> bool:
	return not closed and _wall.visible


## Is the wall gone (open and the animation done)?
func wall_gone() -> bool:
	return not closed and not _wall.visible


func _stop_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
	_wall.scale = Vector3.ONE
	_wall.position.y = height * 0.5


func _paint(c: Color) -> void:
	_mat.emission = c
	if look == "energy":
		_mat.albedo_color = Color(c, _mat.albedo_color.a)


func _apply(on: bool) -> void:
	closed = on
	_wall.visible = on
	_shape.disabled = not on


## What the label and the tooltip say.
func describe() -> String:
	if closed:
		return "SEALED" + ("\n" + lock_text if lock_text != "" else "")
	return "UNSEALED"


func _process(delta: float) -> void:
	_bump_cd = maxf(_bump_cd - delta, 0.0)
	_flash = maxf(_flash - delta, 0.0)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var near := player != null and player.global_position.distance_to(global_position) < LABEL_RANGE
	label.visible = near and (closed or _flash > 0.0)
	if label.visible:
		label.text = describe()
		label.modulate = SEALED_COLOR.lerp(Color.WHITE, 0.75) if closed else OPEN_COLOR      # (pale: over the red field)
		label.position.z = 0.6 * signf(to_local(player.global_position).z + 0.001)     # on your side of the wall
	var was := hovered
	hovered = closed and near and _mouse_over()
	if hovered or was:
		SealTooltip.instance(get_tree()).point(self, hovered)
	if not closed:
		return
	_t += delta
	if look == "energy":
		_mat.albedo_color.a = 0.26 + 0.1 * sin(_t * 6.0)
	if player and _bump_cd <= 0.0 and touching(player.global_position):
		_bump_cd = BUMP_EVERY
		Chat.instance().notify("Sealed. %s." % (lock_text if lock_text != "" else "It won't open"), "system")


## Is `p` right up against the wall (within BUMP_RANGE of it, anywhere along its width)?
func touching(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.y) < height + 1.0 and Vector2(maxf(absf(l.x) - width * 0.5, 0.0), l.z).length() < BUMP_RANGE


## Is the mouse pointing at the wall (a ray from the camera through the cursor that hits it first)?
func _mouse_over() -> bool:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam == null or DisplayServer.get_name() == "headless":
		return false
	var mp := vp.get_mouse_position()
	var from := cam.project_ray_origin(mp)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(mp) * (LABEL_RANGE + 20.0), 1)
	var player := get_tree().get_first_node_in_group(&"player")
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit.collider == _body


# ------------------------------------------------------------------ sound

func _play(kind: String) -> void:
	if not is_inside_tree():
		return
	var key := look + "_" + kind
	if not _sounds.has(key):
		_sounds[key] = make_sound(look, kind)
	var p := AudioStreamPlayer3D.new()
	p.name = "SealSound_" + kind.capitalize()
	p.stream = _sounds[key]
	p.unit_size = 7.0
	p.max_distance = 70.0
	p.volume_db = -2.0
	add_child(p)
	p.position.y = height * 0.5
	p.play()
	p.finished.connect(p.queue_free)


## The seal's sounds, synthesised: "open" -- energy: a two-note chime (unlocked), a falling power-down groan and a
## clunk as it hits the floor; resin: a squelch, then a long wet tear. "close": a rising hum / a quick wet slap.
static func make_sound(look_kind: String, kind: String) -> AudioStreamWAV:
	var rate := 22050
	var secs := 1.7 if kind == "open" else 0.7
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(look_kind + kind)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		if look_kind == "energy" and kind == "open":
			if t < 0.4:                                      # the chime: unlocked
				var f := 880.0 if t < 0.18 else 1320.0
				v += sin(TAU * f * t) * 0.35 * exp(-fmod(t, 0.18) * 9.0)
			if t > 0.35:                                     # the power-down: 240 Hz falling to 40, buzzing
				var k := clampf((t - 0.35) / 1.2, 0.0, 1.0)
				phase += TAU * lerpf(240.0, 40.0, k) / rate
				v += (sin(phase) + 0.35 * signf(sin(phase * 2.0))) * 0.32 * (1.0 - k)
			if absf(t - 1.5) < 0.12:                         # the clunk
				v += sin(TAU * 70.0 * t) * 0.6 * (1.0 - absf(t - 1.5) / 0.12) + rng.randf_range(-0.2, 0.2)
		elif look_kind == "energy":
			phase += TAU * lerpf(60.0, 220.0, t / secs) / rate
			v = (sin(phase) + 0.3 * signf(sin(phase * 3.0))) * 0.35 * minf(t * 8.0, 1.0) * (1.0 - t / secs)
		else:
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18 if kind == "open" else 0.3)
			var env := (1.0 - t / secs) * minf(t * 20.0, 1.0)
			v = lp * 1.6 * env * (0.6 + 0.4 * sin(TAU * 7.0 * t + sin(TAU * 2.0 * t)))
			if kind == "open" and t < 0.15:
				v += sin(TAU * 140.0 * t) * 0.4 * (1.0 - t / 0.15)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
