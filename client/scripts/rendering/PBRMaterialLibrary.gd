extends RefCounted
class_name PBRMaterialLibrary
## Shared, GPU-cached Mobile PBR Material Library (12 Seamless 512x512 Albedo + 12 Tangent-Space Normal Maps).
## Eliminates flat untextured surfaces across Angler outfits, Spinning Rods/Reels, 50 GPU-instanced Lapak stalls,
## Pond concrete perimeter, Shelter roofs, Warung Kopi, Saung Bambu, Tropical Trees & Venue props with zero draw-call bloat.

const TEX_CONCRETE      := preload("res://assets/textures/pbr/concrete_weathered.png")
const NRM_CONCRETE      := preload("res://assets/textures/pbr/concrete_weathered_nrm.png")
const TEX_MOSS_CURB     := preload("res://assets/textures/pbr/mossy_curb.png")
const NRM_MOSS_CURB     := preload("res://assets/textures/pbr/mossy_curb_nrm.png")
const TEX_CARBON        := preload("res://assets/textures/pbr/carbon_weave.png")
const NRM_CARBON        := preload("res://assets/textures/pbr/carbon_weave_nrm.png")
const TEX_TOWEL         := preload("res://assets/textures/pbr/towel_terry.png")
const NRM_TOWEL         := preload("res://assets/textures/pbr/towel_terry_nrm.png")

const TEX_CARGO         := preload("res://assets/textures/pbr/cargo_ripstop.png")
const NRM_CARGO         := preload("res://assets/textures/pbr/cargo_ripstop_nrm.png")
const TEX_SNEAKER       := preload("res://assets/textures/pbr/sneaker_mesh.png")
const NRM_SNEAKER       := preload("res://assets/textures/pbr/sneaker_mesh_nrm.png")
const TEX_CANVAS        := preload("res://assets/textures/pbr/tackle_canvas.png")
const NRM_CANVAS        := preload("res://assets/textures/pbr/tackle_canvas_nrm.png")
const TEX_METAL         := preload("res://assets/textures/pbr/brushed_metal.png")
const NRM_METAL         := preload("res://assets/textures/pbr/brushed_metal_nrm.png")

const TEX_ROOF          := preload("res://assets/textures/pbr/corrugated_roof.png")
const NRM_ROOF          := preload("res://assets/textures/pbr/corrugated_roof_nrm.png")
const TEX_BAMBOO        := preload("res://assets/textures/pbr/bamboo_woven.png")
const NRM_BAMBOO        := preload("res://assets/textures/pbr/bamboo_woven_nrm.png")
const TEX_WOOD          := preload("res://assets/textures/pbr/wood_warung.png")
const NRM_WOOD          := preload("res://assets/textures/pbr/wood_warung_nrm.png")
const TEX_FOLIAGE       := preload("res://assets/textures/pbr/tropical_foliage.png")
const NRM_FOLIAGE       := preload("res://assets/textures/pbr/tropical_foliage_nrm.png")

static var _cache: Dictionary = {}


static func _tex_pair(kind: String) -> Array:
	match kind:
		"concrete": return [TEX_CONCRETE, NRM_CONCRETE]
		"moss_curb": return [TEX_MOSS_CURB, NRM_MOSS_CURB]
		"carbon": return [TEX_CARBON, NRM_CARBON]
		"towel": return [TEX_TOWEL, NRM_TOWEL]
		"cargo": return [TEX_CARGO, NRM_CARGO]
		"sneaker": return [TEX_SNEAKER, NRM_SNEAKER]
		"canvas": return [TEX_CANVAS, NRM_CANVAS]
		"metal": return [TEX_METAL, NRM_METAL]
		"roof": return [TEX_ROOF, NRM_ROOF]
		"bamboo": return [TEX_BAMBOO, NRM_BAMBOO]
		"wood": return [TEX_WOOD, NRM_WOOD]
		"foliage": return [TEX_FOLIAGE, NRM_FOLIAGE]
		_: return [null, null]


static func get_pbr_mat(
	kind: String,
	tint: Color = Color(1.0, 1.0, 1.0),
	uv_scale: Vector3 = Vector3.ONE,
	roughness: float = 0.78,
	metallic: float = 0.0,
	normal_scale: float = 0.85,
	triplanar: bool = false,
	world_triplanar: bool = false
) -> StandardMaterial3D:
	var key := "%s_%s_%.2f_%.2f_%.2f_%.2f_%d_%d" % [
		kind, tint.to_html(false), uv_scale.x, uv_scale.y, roughness, metallic,
		1 if triplanar else 0, 1 if world_triplanar else 0
	]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D
	var pair := _tex_pair(kind)
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	if pair[0] != null:
		m.albedo_texture = pair[0]
	if pair[1] != null:
		m.normal_enabled = true
		m.normal_texture = pair[1]
		m.normal_scale = normal_scale
	m.roughness = roughness
	m.metallic = metallic
	m.uv1_scale = uv_scale
	m.uv1_triplanar = triplanar
	m.uv1_world_triplanar = world_triplanar
	_cache[key] = m
	return m


static func _resolve_material_for_name(rname: String, base_mat: StandardMaterial3D) -> StandardMaterial3D:
	var low := rname.to_lower()
	var base_c := base_mat.albedo_color if base_mat != null else Color.WHITE
	var base_r := base_mat.roughness if base_mat != null else 0.72
	var base_m := base_mat.metallic if base_mat != null else 0.0

	# Preserve alpha/emissive special materials (water, net alpha, glass, glowing tips)
	if base_mat != null and (base_mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base_mat.emission_enabled):
		return null

	if "dampconcrete" in low or "moss" in low:
		return get_pbr_mat("moss_curb", Color(0.95, 0.98, 0.92), Vector3(1.1, 1.1, 1.1), 0.76, 0.0, 1.15, true, false)
	if "concrete" in low or "slab" in low:
		return get_pbr_mat("concrete", Color(0.92, 0.91, 0.88), Vector3(0.85, 0.85, 0.85), 0.88, 0.0, 1.05, true, false)
	if "towel" in low:
		return get_pbr_mat("towel", Color(0.96, 0.97, 0.99), Vector3(4.0, 4.0, 4.0), 0.92, 0.0, 1.10)
	if "stainless" in low or "chrome" in low or "aluminum" in low or "iron" in low or "steel" in low or "pole" in low or "tower" in low or "alloy" in low or "paddle" in low or "motorcover" in low or "goldtrim" in low:
		var m_tint := Color(0.96, 0.97, 0.99) if ("stainless" in low or "chrome" in low or "alu" in low) else base_c.lightened(0.35)
		return get_pbr_mat("metal", m_tint, Vector3(2.8, 2.8, 2.8), clampf(base_r, 0.20, 0.48), maxf(0.58, base_m), 0.55)
	if "tacklebag" in low or "canvas" in low or "umbrella" in low or "umb" in low:
		var t_col := base_c.lightened(0.45) if ("umb" in low) else Color(0.75, 0.80, 0.88)
		return get_pbr_mat("canvas", t_col, Vector3(3.2, 3.2, 3.2), 0.82, 0.0, 0.95)
	if "plasticchair" in low or "paintbucket" in low or "baitbowl" in low or "floatblue" in low:
		# Subtle micro-grain roughness on molded Galatama plastic chair/bucket/bowl/aerator float!
		return get_pbr_mat("metal", base_c.lightened(0.18), Vector3(3.5, 3.5, 3.5), clampf(base_r, 0.28, 0.46), 0.04, 0.24)
	if "scooterbody" in low:
		return get_pbr_mat("metal", base_c.lightened(0.12), Vector3(3.0, 3.0, 3.0), 0.24, 0.34, 0.16)
	if "scooterdarkplastic" in low:
		return get_pbr_mat("cargo", base_c.lightened(0.18), Vector3(4.0, 4.0, 4.0), 0.58, 0.06, 0.38)
	if "seatvinyl" in low:
		return get_pbr_mat("sneaker", Color(0.18, 0.19, 0.22), Vector3(5.0, 5.0, 5.0), 0.48, 0.04, 0.52)
	if "tire" in low:
		return get_pbr_mat("concrete", Color(0.16, 0.17, 0.18), Vector3(6.0, 6.0, 6.0), 0.88, 0.0, 0.95)
	if "sachet" in low:
		return get_pbr_mat("metal", base_c.lightened(0.28), Vector3(3.0, 3.0, 3.0), 0.26, 0.42, 0.32)
	if "coconut" in low:
		return get_pbr_mat("wood", Color(0.56, 0.44, 0.26), Vector3(2.5, 2.5, 2.5), 0.86, 0.0, 1.15, true, false)
	if "carbon" in low or "blank" in low:
		return get_pbr_mat("carbon", Color(0.88, 0.92, 0.96), Vector3(5.0, 5.0, 5.0), 0.28, 0.44, 1.10)
	if "roof" in low or "zinc" in low or "genteng" in low or "canopy" in low and "tree" not in low and "sunlit" not in low and "deep" not in low:
		return get_pbr_mat("roof", Color(0.96, 0.94, 0.92), Vector3(1.8, 1.8, 1.8), 0.66, 0.16, 1.25, true, false)
	if "bamboo" in low or "thatch" in low or "saung" in low or "woven" in low:
		var b_tint := Color(0.98, 0.94, 0.86) if ("thatch" in low or "saung" in low) else base_c.lightened(0.32)
		return get_pbr_mat("bamboo", b_tint, Vector3(1.8, 1.8, 1.8), 0.82, 0.0, 1.25, true, false)
	if "wood" in low or "timber" in low or "bench" in low or "table" in low or "warung" in low or "counter" in low or "bark" in low or "trunk" in low or "stem" in low:
		var w_tint := Color(0.68, 0.56, 0.44) if ("bark" in low or "trunk" in low) else Color(0.96, 0.92, 0.86)
		return get_pbr_mat("wood", w_tint, Vector3(1.6, 1.6, 1.6), 0.84, 0.0, 1.15, true, false)
	if "leaf" in low or "frond" in low or "banana" in low or "canopy" in low or "palm" in low or "foliage" in low:
		var f_tint := Color(1.05, 1.12, 0.94) if ("sunlit" in low or "banana" in low) else Color(0.84, 0.96, 0.82)
		return get_pbr_mat("foliage", f_tint, Vector3(1.4, 1.4, 1.4), 0.72, 0.0, 1.05, true, false)
	if "tank" in low or "toren" in low:
		return get_pbr_mat("metal", base_c.lightened(0.16), Vector3(2.2, 2.2, 2.2), 0.42, 0.08, 0.25)
	if "accent" in low or "dough" in low:
		return get_pbr_mat("concrete", Color(0.86, 0.64, 0.30), Vector3(4.5, 4.5, 4.5), 0.78, 0.0, 0.85)
	return null


static func apply_pbr_to_mesh(mesh: Mesh) -> void:
	if mesh == null:
		return
	for s in range(mesh.get_surface_count()):
		var bmat := mesh.surface_get_material(s) as StandardMaterial3D
		if bmat == null:
			continue
		var pbr := _resolve_material_for_name(bmat.resource_name, bmat)
		if pbr != null:
			mesh.surface_set_material(s, pbr)


static func apply_pbr_to_node(node: Node) -> void:
	if node == null:
		return
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			if mi.get_surface_override_material(s) != null:
				continue
			var bmat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if bmat == null:
				continue
			var pbr := _resolve_material_for_name(bmat.resource_name, bmat)
			if pbr != null:
				mi.set_surface_override_material(s, pbr)
