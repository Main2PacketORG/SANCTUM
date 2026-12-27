class_name MaterialLibrary
extends RefCounted
## PBR material cache (Poly Haven textures) + simple utility materials.

const TEX_ROOT := "res://assets/textures/"
static var _cache: Dictionary = {}


static func pbr(tex_id: String, tint: Color = Color(1, 1, 1, 1), uv_scale: float = 1.0, rough_mul: float = 1.0) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s" % [tex_id, tint.to_html(), uv_scale, rough_mul]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 1.0
	mat.metallic = 0.0
	var base := TEX_ROOT + tex_id + "/"
	var diff := base + "diffuse.jpg"
	if ResourceLoader.exists(diff):
		mat.albedo_texture = load(diff)
	var nor := base + "normal.jpg"
	if ResourceLoader.exists(nor):
		mat.normal_enabled = true
		mat.normal_texture = load(nor)
		mat.normal_scale = 1.0
	var rough := base + "rough.jpg"
	if ResourceLoader.exists(rough):
		mat.roughness_texture = load(rough)
		mat.roughness = rough_mul
	var ao := base + "ao.jpg"
	if ResourceLoader.exists(ao):
		mat.ao_enabled = true
		mat.ao_texture = load(ao)
		mat.ao_light_affect = 0.35
	_cache[key] = mat
	return mat


static func flat(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "flat_%s_%s_%s" % [color.to_html(), roughness, metallic]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_cache[key] = mat
	return mat


static func emissive(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var key := "emis_%s_%s" % [color.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = mat
	return mat


static func wood_dark() -> StandardMaterial3D:
	return pbr("corrugated_iron", Color(0.32, 0.24, 0.18), 1.0, 1.0)


static func metal_rust() -> StandardMaterial3D:
	return pbr("green_metal_rust", Color(0.75, 0.78, 0.72), 1.0, 1.0)


static func door_wood() -> StandardMaterial3D:
	if _cache.has("door_wood"):
		return _cache["door_wood"]
	var mat := pbr("decrepit_wallpaper", Color(0.55, 0.42, 0.30), 2.0, 1.1)
	mat.normal_enabled = false
	_cache["door_wood"] = mat
	return mat


static func door_metal() -> StandardMaterial3D:
	if _cache.has("door_metal"):
		return _cache["door_metal"]
	var mat := pbr("green_metal_rust", Color(0.62, 0.66, 0.64), 1.4, 1.0)
	_cache["door_metal"] = mat
	return mat


static func floor_material(tex_id: String) -> StandardMaterial3D:
	var tint := Color(0.82, 0.80, 0.76)
	match tex_id:
		"dirty_concrete", "concrete_floor_worn_001":
			tint = Color(0.72, 0.72, 0.70)
		"dirty_tiles":
			tint = Color(0.74, 0.76, 0.72)
		"corrugated_iron":
			tint = Color(0.55, 0.52, 0.5)
	var m := pbr(tex_id, tint, 0.5, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func wall_material(tex_id: String) -> StandardMaterial3D:
	var tint := Color(0.78, 0.76, 0.72)
	match tex_id:
		"dirty_concrete":
			tint = Color(0.65, 0.65, 0.63)
		"dirty_tiles":
			tint = Color(0.7, 0.74, 0.7)
		"decrepit_wallpaper":
			tint = Color(0.72, 0.68, 0.6)
	var m := pbr(tex_id, tint, 0.5, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func ceiling_material() -> StandardMaterial3D:
	var m := pbr("ceiling_interior", Color(0.42, 0.42, 0.4), 0.4, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
