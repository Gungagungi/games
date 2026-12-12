class_name Shapes
extends RefCounted
## Petites fabriques de primitives : tout le jeu est construit en code, sans
## modèle 3D ni scène éditée à la main.

static func mat(color: Color, metallic := 0.0, roughness := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

## Matériau lumineux, insensible à l'éclairage : yeux, flammes, réacteurs.
## `energy` > 1 le fait déborder dans le glow de l'environnement.
static func glow_mat(color: Color, energy := 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	return m

## Matériau translucide (ombres, bouclier) : alpha réglable après coup.
static func ghost_mat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _instance(parent, mesh, pos, material)

static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material,
		sides := 12, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _instance(parent, mesh, pos, material)

static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material, segments := 12) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(4, segments >> 1)
	return _instance(parent, mesh, pos, material)

static func _instance(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi

static func pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

## Maillages et matériaux des gerbes, partagés d'une gerbe à l'autre : une
## gerbe part à chaque coup au but, en créer de neufs à chaque fois pesait.
static var _burst_meshes: Dictionary = {}
static var _burst_mats: Dictionary = {}

static func _burst_mesh(size: float) -> BoxMesh:
	var key := snappedf(size, 0.01)
	if not _burst_meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * key
		_burst_meshes[key] = mesh
	return _burst_meshes[key]

static func _burst_mat(color: Color, glow: bool) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), glow]
	if not _burst_mats.has(key):
		_burst_mats[key] = glow_mat(color, 2.5) if glow else mat(color, 0.2, 0.6)
	return _burst_mats[key]

## Gerbe d'éclats à usage unique, libérée d'elle-même.
static func burst(parent: Node, at: Vector3, color: Color, amount := 18, speed := 7.0,
		size := 0.18, glow := false) -> void:
	if GameState.smoke_test:
		return
	var p := CPUParticles3D.new()
	p.mesh = _burst_mesh(size)
	p.material_override = _burst_mat(color, glow)
	p.amount = amount
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)

## Flammes continues accrochées à un nœud (squelette de feu, flameling,
## mech embrasé). `emitting` se coupe et se rallume à volonté.
static func flames(parent: Node3D, pos: Vector3, radius := 0.25, amount := 12,
		color := Color(1.0, 0.45, 0.12)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.14
	p.mesh = mesh
	p.material_override = glow_mat(color, 3.0)
	p.amount = amount
	p.lifetime = 0.55
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, 1.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p

## Pose une boîte (taille unité) entre `a` et `b`, d'épaisseur `thickness` :
## rayons, chaînes, éclairs. Le maillage doit être une `BoxMesh` 1×1×1.
static func stretch(mi: Node3D, a: Vector3, b: Vector3, thickness: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		mi.visible = false
		return
	mi.visible = true
	var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT
	var basis := Basis.looking_at(d / length, up)
	mi.global_transform = Transform3D(basis.scaled_local(Vector3(thickness, thickness, length)),
		(a + b) * 0.5)

static var _unit_box: BoxMesh

## Boîte unité partagée, à étirer avec `stretch()`.
static func unit_box(parent: Node3D, material: Material) -> MeshInstance3D:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Disque plat posé au sol (télégraphes, flaques) : un cylindre très mince.
static func disc(parent: Node3D, radius: float, material: Material, y := 0.05) -> MeshInstance3D:
	var mi := cylinder(parent, radius, 0.04, Vector3(0, y, 0), material, 36)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Anneau plat au sol, rayon extérieur 1 (à mettre à l'échelle).
static func ring(parent: Node3D, inner_ratio: float, material: Material, y := 0.08) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner_ratio
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 4
	var mi := _instance(parent, t, Vector3(0, y, 0), material)
	mi.scale = Vector3(1, 0.05, 1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
