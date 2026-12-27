class_name WorldOptimizer
extends RefCounted
## Runtime-only optimization pass over the built world subtree.
##
## apply(world) is called once at the end of HospitalMap.build() with the
## active quality level from Settings (falling back to "alta" = 2).
## apply_quality(world, level) is idempotent and can be called again whenever
## the player changes the quality preset:
##   level 0 = baixa, level 1 = media, level 2 = alta.
##
## What it does:
##  - gi_mode = DISABLED on every world GeometryInstance3D. The project has no
##    lightmap or SDFGI data, so static GI mode only adds bookkeeping.
##  - Tiered visibility ranges (with a 2 m SELF fade band) per category:
##    large props, tiny clutter, items/pickups, lockers and locker interiors.
##    MapRoot walls/ceilings are never range-culled. Ranges shrink on lower
##    presets; alta keeps the original 30 m prop/item/locker reach.
##  - Shadow budget: tiny meshes never cast flashlight shadows. Lower presets
##    also drop shadows on small/medium props. Locker inner shells never cast.
##  - MapRoot LOD bias per preset (imported GLB has generated LODs).
##  - Light budget: every light under World (31 flicker lights + pickup halos)
##    gets Light3D distance fade. begin = 12 / 18 / 26 m for baixa / media /
##    alta, fade length 3 / 3 / 4 m. The engine culls lights and their shadow
##    updates past begin+length, so far-away lights cost no cluster work.
##  - PostFX: drives the `cheap` uniform on the post-process ShaderMaterial
##    (1.0 on baixa skips extra chromatic samples + grain; 0.0 on media/alta
##    keeps the high-quality look identical).

const META_INIT := "_world_opt_init"
const META_CAT := "_world_opt_cat"
const META_EXTENT := "_world_opt_extent"
const META_ORIG_SHADOW := "_world_opt_orig_shadow"

const CAT_PROPS := "props"
const CAT_TINY := "tiny"
const CAT_ITEMS := "items"
const CAT_LOCKERS := "lockers"
const CAT_LOCKER_INTERIOR := "locker_interior"
const CAT_MAP := "map"

const TINY_EXTENT := 0.45
const FADE_MARGIN := 2.0

## [baixa, media, alta] — metres. 0 disables distance culling.
const RANGE_BY_CAT: Dictionary = {
	CAT_PROPS: [14.0, 21.0, 30.0],
	CAT_TINY: [7.0, 12.0, 30.0],
	CAT_ITEMS: [10.0, 16.0, 30.0],
	CAT_LOCKERS: [16.0, 23.0, 30.0],
	CAT_LOCKER_INTERIOR: [2.0, 3.5, 6.0],
}

## Meshes whose world max extent is <= this lose flashlight shadow casting.
const SHADOW_CUTOFF: Array = [1.0, 0.45, 0.45]

## Light3D distance fade begin distance and fade length per preset.
const LIGHT_FADE_BEGIN: Array = [12.0, 18.0, 26.0]
const LIGHT_FADE_LENGTH: Array = [3.0, 3.0, 4.0]

## MapRoot GeometryInstance3D.lod_bias per preset (1.0 = default).
const MAP_LOD_BIAS: Array = [2.0, 1.4, 1.0]


## Reads current quality from the Settings autoload without hard dependency.
## Falls back to 2 ("alta") if Settings is unavailable or lacks the API.
static func current_quality_level() -> int:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return 2
	var settings := (ml as SceneTree).root.get_node_or_null("Settings")
	if settings == null:
		return 2
	if settings.has_method("quality_level"):
		return clampi(int(settings.call("quality_level")), 0, 2)
	if settings.has_method("quality_settings"):
		var qs: Variant = settings.call("quality_settings")
		if qs is Dictionary and (qs as Dictionary).has("quality_level"):
			return clampi(int((qs as Dictionary)["quality_level"]), 0, 2)
	var preset: Variant = settings.get("quality_preset")
	if preset is String:
		var lvl := _preset_to_level(str(preset))
		if lvl >= 0:
			return lvl
	# Legacy Settings builds only exposed texture_quality.
	var legacy: Variant = settings.get("texture_quality")
	if legacy is String:
		var lvl2 := _preset_to_level(str(legacy))
		if lvl2 >= 0:
			return lvl2
	return 2


static func _preset_to_level(preset: String) -> int:
	match preset:
		"baixa", "low":
			return 0
		"media", "medium":
			return 1
		"alta", "high":
			return 2
	return -1


static func apply(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		return
	apply_quality(world, current_quality_level())


## Applies (or re-applies) all level-dependent settings. Safe to call
## repeatedly at runtime when the quality preset changes.
static func apply_quality(world: Node3D, level: int) -> void:
	if world == null or not is_instance_valid(world):
		return
	level = clampi(level, 0, 2)
	_ensure_init(world)
	for child in world.get_children():
		var stack: Array[Node] = [child]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is MeshInstance3D and node.has_meta(META_CAT):
				_apply_geometry(node as MeshInstance3D, level)
			elif node is Light3D:
				_apply_light(node as Light3D, level)
			for ch in node.get_children():
				stack.append(ch)
	_apply_postfx_cheap(world, level)


static func _ensure_init(world: Node3D) -> void:
	if world.has_meta(META_INIT):
		return
	world.set_meta(META_INIT, true)
	for child in world.get_children():
		var gname := str(child.name)
		var cat := ""
		match gname:
			"Props":
				cat = CAT_PROPS
			"Items":
				cat = CAT_ITEMS
			"Lockers":
				cat = CAT_LOCKERS
			"MapRoot":
				cat = CAT_MAP
		var stack: Array[Node] = [child]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is GeometryInstance3D:
				var gi := node as GeometryInstance3D
				gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				if gi is MeshInstance3D and cat != "":
					var mi := gi as MeshInstance3D
					if not mi.has_meta(META_CAT):
						var ext := _extent(mi)
						var node_cat := cat
						if mi.has_meta("locker_interior"):
							node_cat = CAT_LOCKER_INTERIOR
						elif cat == CAT_PROPS and ext <= TINY_EXTENT:
							node_cat = CAT_TINY
						mi.set_meta(META_CAT, node_cat)
						mi.set_meta(META_EXTENT, ext)
						mi.set_meta(META_ORIG_SHADOW, mi.cast_shadow)
			for ch in node.get_children():
				stack.append(ch)


static func _extent(mi: MeshInstance3D) -> float:
	var box: AABB = mi.get_aabb()
	var wb: AABB
	if mi.is_inside_tree():
		wb = mi.global_transform * box
	else:
		wb = mi.transform * box
	return maxf(wb.size.x, maxf(wb.size.y, wb.size.z))


static func _apply_geometry(mi: MeshInstance3D, level: int) -> void:
	var cat := str(mi.get_meta(META_CAT))
	if cat == CAT_MAP:
		mi.lod_bias = float(MAP_LOD_BIAS[level])
		return
	var ranges: Array = RANGE_BY_CAT.get(cat, [])
	if not ranges.is_empty():
		var range_end := float(ranges[level])
		mi.visibility_range_end = range_end
		if range_end > 0.0:
			mi.visibility_range_end_margin = FADE_MARGIN
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var orig_shadow := int(mi.get_meta(META_ORIG_SHADOW, GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	if cat == CAT_LOCKER_INTERIOR or orig_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var ext := float(mi.get_meta(META_EXTENT, 0.0))
	if ext <= float(SHADOW_CUTOFF[level]):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _apply_light(light: Light3D, level: int) -> void:
	var begin := float(LIGHT_FADE_BEGIN[level])
	light.distance_fade_enabled = true
	light.distance_fade_begin = begin
	light.distance_fade_shadow = begin
	light.distance_fade_length = float(LIGHT_FADE_LENGTH[level])


static func _apply_postfx_cheap(world: Node3D, level: int) -> void:
	if not world.is_inside_tree():
		return
	var parent := world.get_parent()
	if parent == null:
		return
	var layer := parent.get_node_or_null("PostFX")
	if layer == null:
		return
	for c in layer.get_children():
		if c is ColorRect:
			var mat := (c as ColorRect).material as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("cheap", 1.0 if level == 0 else 0.0)
			return
