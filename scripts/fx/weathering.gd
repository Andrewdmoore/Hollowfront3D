@tool
class_name Weathering
extends RefCounted
## The reusable weathering material (assets/shaders/weathering.gdshader): grime toward the ground, sand-blasted lower
## walls, dust on top surfaces, rust runs on metal, peeling paint, worn edges. Builds a ShaderMaterial from any
## StandardMaterial3D (its albedo and metal-roughness carry over) and applies it to whole scenes.
##   Weathering.material_from(std)                    one material (cached per source material and preset)
##   Weathering.apply(node)                           every StandardMaterial3D surface under node, emissive ones left alone
##   Weathering.apply(node, Weathering.PROP)          lighter wear for small props
## The outpost / terrain import (scenes/test/outpost_import.gd) applies it to the station's atlas surfaces.

const SHADER := preload("res://assets/shaders/weathering.gdshader")
const NOISE := preload("res://assets/shaders/weathering_noise.png")

## Presets: shader parameter overrides.
const BUILDING := {}
const PROP := {"grime_height": 0.6, "sandblast_strength": 0.2, "peel_strength": 0.3, "rust_strength": 0.45,
	"dust_strength": 0.45}
## For meshes whose UVs run 0..1 per face (not the outpost atlas)
const UNWRAPPED := {"edge_mode": 2}

static var _cache := {}


## A weathering ShaderMaterial for `std` (null if it can't be weathered: emissive or transparent).
static func material_from(std: StandardMaterial3D, preset: Dictionary = BUILDING) -> ShaderMaterial:
	if std == null or std.emission_enabled or std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	var key := [std, preset]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.resource_name = std.resource_name + "_Weathered"
	m.shader = SHADER
	m.set_shader_parameter(&"albedo_texture", std.albedo_texture)
	m.set_shader_parameter(&"albedo_color", std.albedo_color)
	m.set_shader_parameter(&"noise_texture", NOISE)
	if std.metallic_texture:
		m.set_shader_parameter(&"orm_texture", std.metallic_texture)
		m.set_shader_parameter(&"metallic", std.metallic)
		m.set_shader_parameter(&"roughness", std.roughness)
	else:
		# no metal-roughness map: the white default times the material's own values
		m.set_shader_parameter(&"metallic", std.metallic)
		m.set_shader_parameter(&"roughness", std.roughness)
	if std.albedo_texture == null:
		m.set_shader_parameter(&"edge_mode", 0)
	for k: String in preset:
		m.set_shader_parameter(StringName(k), preset[k])
	_cache[key] = m
	return m


## Swaps every weatherable surface material under `node` (MeshInstance3D surfaces and overrides). Returns the count.
static func apply(node: Node, preset: Dictionary = BUILDING) -> int:
	var n := 0
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var std := mi.get_active_material(s) as StandardMaterial3D
			var w := material_from(std, preset)
			if w:
				mi.set_surface_override_material(s, w)
				n += 1
	return n
