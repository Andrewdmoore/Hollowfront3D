class_name CombatFX
extends RefCounted
## Small one-off combat visuals: shot tracers with a muzzle flash, glowing darts, spell energy bolts and nanite
## streams, hit sparks, and the drone death burst (sparks + smoke). Everything frees itself.

static var _spark_tex: GradientTexture2D


static func tracer(parent: Node, from: Vector3, to: Vector3, color: Color, width := 0.035, life := 0.09) -> void:
	var len := from.distance_to(to)
	if len < 0.05 or parent == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Tracer"
	var box := BoxMesh.new()
	box.size = Vector3(width, width, len)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 4.0
	box.material = m
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at_from_position(mi.global_position, to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	var flash := OmniLight3D.new()
	flash.light_color = color
	flash.light_energy = 2.5
	flash.omni_range = 2.5
	parent.add_child(flash)
	flash.global_position = from
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_delay(life * 0.3)
	tw.parallel().tween_property(flash, "light_energy", 0.0, life)
	tw.tween_callback(func() -> void:
		mi.queue_free()
		flash.queue_free())
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


## A small glowing dart ("Dart") flying from `from` (the weapon's muzzle) to `to` at `speed` m/s, with a muzzle puff
## of light, a fading glow trail and a burst of sparks where it lands. `size` scales it (abilities fire bigger ones).
static func dart(parent: Node, from: Vector3, to: Vector3, color: Color, size := 1.0, speed := 32.0) -> Node3D:
	var dist := from.distance_to(to)
	if dist < 0.05 or parent == null:
		return null
	var root := Node3D.new()
	root.name = "Dart"
	root.set_meta(&"from", from)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lightened(0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 5.0
	var body := MeshInstance3D.new()                  # needle + glowing vial body, along -Z (look_at forward)
	var cap := CapsuleMesh.new()
	cap.radius = 0.014 * size
	cap.height = 0.11 * size
	cap.radial_segments = 6
	cap.rings = 1
	cap.material = m
	body.mesh = cap
	body.rotation_degrees.x = 90.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	var trail := MeshInstance3D.new()
	var tm := m.duplicate() as StandardMaterial3D
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.albedo_color = Color(color, 0.45)
	var tb := BoxMesh.new()
	tb.size = Vector3(0.012, 0.012, 0.35) * size
	tb.material = tm
	trail.mesh = tb
	trail.position.z = 0.2 * size
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trail)
	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 1.2 * size
	glow.omni_range = 1.4
	root.add_child(glow)
	parent.add_child(root)
	root.global_position = from
	root.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	var puff := OmniLight3D.new()
	puff.light_color = color
	puff.light_energy = 2.0
	puff.omni_range = 1.8
	parent.add_child(puff)
	puff.global_position = from
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", to, dist / speed)
	tw.parallel().tween_property(puff, "light_energy", 0.0, 0.12)
	tw.tween_callback(func() -> void:
		sparks(parent, to, int(10 * size), color, 2.5, 0.35)
		puff.queue_free()
		root.queue_free())
	return root


## A spell's energy bolt ("Bolt"): a glowing orb with a light and a fading tail, flying from `from` (the caster's hand
## emitter) to `to` at `speed` m/s, bursting into sparks there.
static func bolt(parent: Node, from: Vector3, to: Vector3, color: Color, size := 1.0, speed := 22.0) -> Node3D:
	var dist := from.distance_to(to)
	if dist < 0.05 or parent == null:
		return null
	var root := Node3D.new()
	root.name = "Bolt"
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lightened(0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 6.0
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07 * size
	sm.height = 0.14 * size
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = m
	orb.mesh = sm
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(orb)
	var tail := MeshInstance3D.new()
	var tm := m.duplicate() as StandardMaterial3D
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.albedo_color = Color(color, 0.4)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.05 * size
	cone.height = 0.5 * size
	cone.radial_segments = 6
	cone.material = tm
	tail.mesh = cone
	tail.rotation_degrees.x = 90.0             # its tip trails behind (+Z, away from look_at's -Z)
	tail.position.z = 0.27 * size
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tail)
	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 2.0 * size
	glow.omni_range = 2.2
	root.add_child(glow)
	parent.add_child(root)
	root.global_position = from
	root.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", to, dist / speed)
	tw.tween_callback(func() -> void:
		sparks(parent, to, int(18 * size), color, 3.5, 0.45)
		root.queue_free())
	return root


## A healing nanite stream ("NaniteStream"): a thin glowing beam from `from` (the caster's hand emitter) to `to`, with
## a swarm of motes running along it, for `life` seconds; a soft burst of motes where it lands.
static func nanite_stream(parent: Node, from: Vector3, to: Vector3, color: Color, life := 0.6) -> Node3D:
	var dist := from.distance_to(to)
	if dist < 0.05 or parent == null:
		return null
	var root := Node3D.new()
	root.name = "NaniteStream"
	parent.add_child(root)
	root.global_position = from
	root.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color, 0.55)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 3.0
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, dist)
	box.material = m
	beam.mesh = box
	beam.position.z = -dist * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var p := GPUParticles3D.new()               # motes streaming down -Z (towards the target)
	var travel := 0.35
	p.amount = clampi(int(dist * 14.0), 12, 160)
	p.lifetime = travel
	p.local_coords = true
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 2.0
	pm.initial_velocity_min = dist / travel
	pm.initial_velocity_max = dist / travel
	pm.gravity = Vector3.ZERO
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.03
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.12
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(color, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _quad(0.05, BaseMaterial3D.BLEND_MODE_ADD)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.5
	light.omni_range = 2.0
	root.add_child(light)
	sparks(parent, to, 16, color, 1.5, 0.6)
	var tw := root.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(func() -> void: p.emitting = false)
	tw.tween_property(m, "albedo_color:a", 0.0, travel)
	tw.parallel().tween_property(light, "light_energy", 0.0, travel)
	tw.tween_callback(root.queue_free)
	return root


## Frees a one-shot effect after `seconds` whatever happens: GPUParticles3D.finished never comes for one that didn't
## draw (off screen, culled), and those piled up over a session.
static func _expire(n: Node, seconds: float) -> void:
	var id := n.get_instance_id()                  # (by id: the node may go first with its parent -- a closed dungeon)
	n.get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		var o := instance_from_id(id) as Node
		if o:
			o.queue_free())


## Pooled (combat juice: a fight makes no new particle nodes): SPARK_POOL emitters of SPARK_MAX particles under a
## node that outlives scenes; `amount` is the share of them that fires (amount_ratio), the oldest emitter is reused
## when all are busy. The returned emitter is the pool's: don't keep or free it.
const SPARK_POOL := 32
const SPARK_MAX := 48
static var _spark_root: Node3D
static var _sparks: Array[GPUParticles3D] = []
static var _spark_next := 0
## Bursts fired since start (verify_combat_juice) and emitters ever made (stays SPARK_POOL).
static var sparks_fired := 0


static func spark_pool_size() -> int:
	return _sparks.size()


## `size` scales the particles (ability bursts: CombatJuice). They start as `color` lightened and burn out into it.
static func sparks(parent: Node, at: Vector3, amount := 14, color := Color(1.0, 0.75, 0.3), speed := 4.0, life := 0.5, size := 1.0) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if _spark_root == null or not is_instance_valid(_spark_root):
		_spark_root = Node3D.new()
		_spark_root.name = "SparkPool"
		_sparks.clear()
		parent.get_tree().root.add_child(_spark_root)
		for i in SPARK_POOL:
			_sparks.append(_make_spark_emitter())
			_spark_root.add_child(_sparks[i])
	var p := _sparks[_spark_next]
	_spark_next = (_spark_next + 1) % _sparks.size()
	var pm := p.process_material as ParticleProcessMaterial
	p.emitting = false
	p.amount_ratio = clampf(float(amount) / SPARK_MAX, 0.05, 1.0)
	p.lifetime = life
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.scale_min = 0.5 * size
	pm.scale_max = 1.2 * size
	var g := (pm.color_ramp as GradientTexture1D).gradient
	g.set_color(0, Color(color.lerp(Color(1, 1, 0.9), 0.12), 1.0))
	g.set_color(1, Color(color, 0.0))
	p.global_position = at
	p.visible = true
	p.restart()
	sparks_fired += 1
	return p


static func _make_spark_emitter() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = SPARK_MAX
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.8, 1))
	g.set_color(1, Color(1.0, 0.75, 0.3, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 32
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _spark_quad()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static var _spark_mesh: QuadMesh
static func _spark_quad() -> QuadMesh:
	if _spark_mesh == null:
		_spark_mesh = _quad(0.07, BaseMaterial3D.BLEND_MODE_MIX)     # (mixed, not added: colours hold on the bright sand)
	return _spark_mesh


static func smoke(parent: Node, at: Vector3, amount := 10, life := 2.2) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.8
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	var g := Gradient.new()
	g.set_color(0, Color(0.15, 0.13, 0.12, 0.7))
	g.set_color(1, Color(0.3, 0.28, 0.26, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _quad(1.2, BaseMaterial3D.BLEND_MODE_MIX)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
	_expire(p, p.lifetime + 0.5)
	return p


## Holo-Decoy: a flickering translucent figure where the caster stood, fading over `life` seconds.
static func hologram(parent: Node, at: Vector3, color: Color, life := 4.0) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloDecoy"
	parent.add_child(root)
	root.global_position = at
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color, 0.35)
	for part in [[CapsuleMesh.new(), Vector3(0, 0.95, 0), Vector3(0.62, 1.0, 0.62)], [SphereMesh.new(), Vector3(0, 1.72, 0), Vector3(0.22, 0.24, 0.22)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.position = part[1]
		mi.scale = part[2]
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	sparks(parent, at + Vector3.UP * 1.0, 24, color, 3.0, 0.6)
	var tw := root.create_tween()
	for i in int(life / 0.25):         # flicker
		tw.tween_property(m, "albedo_color:a", 0.2 + 0.2 * float(i % 2), 0.25)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.tween_callback(root.queue_free)
	return root


## Shockwave / area hit: a flat ring racing out to `radius` on the ground at `at`, fading as it goes.
static func shockwave(parent: Node, at: Vector3, radius: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Shockwave"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 4
	mi.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color, 0.8)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * 0.15
	mi.scale = Vector3(0.5, 0.3, 0.5)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)
	sparks(parent, at + Vector3.UP * 0.3, 30, color, 6.0, 0.5)


## Absorb shield: a translucent bubble around `owner` (child of it, centred `height` m up). AbsorbShield shows / hides it.
static func shield_bubble(owner: Node3D, height := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "ShieldBubble"
	var sphere := SphereMesh.new()
	sphere.radius = 0.95
	sphere.height = 2.1
	mi.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.35, 0.7, 1.0, 0.16)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3.UP * height
	owner.add_child(mi)
	return mi


## Looping gold glints rising over a lootable corpse (LootCorpse); the caller frees it.
static func sparkle(parent: Node, at: Vector3, radius := 0.6) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Sparkle"
	p.amount = 16
	p.lifetime = 1.4
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, 0.2, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.7, 0.0))
	g.add_point(0.25, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(g.get_point_count() - 1, Color(1.0, 0.6, 0.15, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _quad(0.11, BaseMaterial3D.BLEND_MODE_ADD)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	return p


static func _quad(size: float, blend: BaseMaterial3D.BlendMode) -> QuadMesh:
	if _spark_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_spark_tex = GradientTexture2D.new()
		_spark_tex.gradient = g
		_spark_tex.fill = GradientTexture2D.FILL_RADIAL
		_spark_tex.fill_from = Vector2(0.5, 0.5)
		_spark_tex.fill_to = Vector2(1.0, 0.5)
		_spark_tex.width = 32
		_spark_tex.height = 32
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = blend
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _spark_tex
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q
