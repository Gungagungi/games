class_name VillageBuilder
extends RefCounted
## Monte en 3D la grille de `Village` : sol, murs, obstacles, décor, lumières.
## Tout est géométrie de code, sans modèle ni texture.
##
## Ce qui compte pour tenir dans un navigateur :
## - les murs sont **fusionnés** en un maillage par tronçon de carte
##   (`CHUNK` cases de côté), sans les faces cachées entre deux cases de mur ;
## - le sol est un plan par tronçon, peint par un seul shader qui lit la
##   nature des cases dans une petite texture ;
## - obstacles et décor passent par des `MultiMesh` : une pièce (tronc,
##   tonneau, tombe…) = un appel de dessin, quel que soit leur nombre ;
## - le découpage en tronçons sert aussi l'éclairage : en rendu Compatibility,
##   un objet ne reçoit que quelques lumières — un seul maillage pour toute la
##   carte n'en verrait que huit.

const CHUNK := 16
const GroundShader := preload("res://world/ground.gdshader")
const WallShader := preload("res://world/wall.gdshader")

const STONE := Color(0.36, 0.34, 0.33)
const RAMPART := Color(0.27, 0.26, 0.27)

static func build(v: Village) -> Node3D:
	var root := Node3D.new()
	root.name = "VillageVisual"
	_build_ground(v, root)
	_build_walls(v, root)
	var batch := Batch.new()
	_build_city(v,batch)
	_build_props(v, batch)
	_build_lights(v, root, batch)
	batch.flush(root)
	return root

# --- sol -------------------------------------------------------------------

static func _build_ground(v: Village, root: Node3D) -> void:
	var img := Image.create(Village.COLS, Village.ROWS, false, Image.FORMAT_RGBA8)
	for y in Village.ROWS:
		for x in Village.COLS:
			var c := Vector2i(x, y)
			var k := v.kind_at(c)
			img.set_pixel(x, y, Color8(k, (v.variant_at(c) % 5) * 60, 0, 255))
	var mat := ShaderMaterial.new()
	mat.shader = GroundShader
	mat.set_shader_parameter("cell_map", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("cell", Village.CELL)
	mat.set_shader_parameter("cols", Village.COLS)
	mat.set_shader_parameter("rows", Village.ROWS)
	var size := CHUNK * Village.CELL
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	for cy in ceili(float(Village.ROWS) / CHUNK):
		for cx in ceili(float(Village.COLS) / CHUNK):
			var mi := MeshInstance3D.new()
			mi.mesh = plane
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3((cx + 0.5) * size, 0.0, (cy + 0.5) * size)
			root.add_child(mi)
	# Au-delà du rempart : une lande sombre, pour que l'horizon ne soit pas vide.
	var outer := MeshInstance3D.new()
	var big := PlaneMesh.new()
	big.size = Vector2(700, 700)
	outer.mesh = big
	outer.material_override = Shapes.mat(Color(0.05, 0.06, 0.045), 0.0, 1.0)
	outer.position = Vector3(v.world_size().x * 0.5, -0.05, v.world_size().y * 0.5)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)

# --- murs ------------------------------------------------------------------

## Une case « mur » au sens du maillage : les vrais murs et les pans écroulés.
static func _wall_like(v: Village, c: Vector2i) -> bool:
	var k := v.kind_at(c)
	return k == Village.WALL or (k == Village.BLOCK and v.prop_at(c) == Village.Prop.STUB)

static func _build_walls(v: Village, root: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WallShader
	for cy in ceili(float(Village.ROWS) / CHUNK):
		for cx in ceili(float(Village.COLS) / CHUNK):
			_build_chunk(v,root,mat,cx,cy)

static func refresh_walls(v: Village, root: Node3D, dirty: Dictionary) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WallShader
	for key: Vector2i in dirty:
		var old := root.get_node_or_null("Walls_%d_%d" % [key.x,key.y])
		if old != null:
			root.remove_child(old)
			old.queue_free()
		_build_chunk(v,root,mat,key.x,key.y)
	var columns := root.get_node_or_null("Columns") as MultiMeshInstance3D
	if columns != null:
		var mm := columns.multimesh
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			if v.kind_at(v.cell_of(Vector2(t.origin.x,t.origin.z))) != Village.WALL:
				mm.set_instance_transform(i,Transform3D(Basis.IDENTITY, Vector3.DOWN*30))

static func _build_chunk(v: Village,root: Node3D,mat: Material,cx: int,cy: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var any := false
	for y in range(cy * CHUNK, mini((cy + 1) * CHUNK, Village.ROWS)):
		for x in range(cx * CHUNK, mini((cx + 1) * CHUNK, Village.COLS)):
			var c := Vector2i(x, y)
			if _wall_like(v, c):
				_wall_cell(v, st, c)
				any = true
	if not any:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Walls_%d_%d" % [cx,cy]
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)

## Un bloc de pierre par case : le dessus, et chaque face latérale là où la
## voisine est plus basse (de sa hauteur à la nôtre). Les faces entre deux
## murs de même hauteur ne sont jamais émises.
static func _wall_cell(v: Village, st: SurfaceTool, c: Vector2i) -> void:
	var h := v.height_at_cell(c)
	var x0 := c.x * Village.CELL
	var z0 := c.y * Village.CELL
	var x1 := x0 + Village.CELL
	var z1 := z0 + Village.CELL
	var border := c.x == 0 or c.y == 0 or c.x == Village.COLS - 1 or c.y == Village.ROWS - 1
	var tint := (RAMPART if border else STONE) * (0.85 + float(v.variant_at(c) % 13) * 0.025)
	tint.a = 1.0
	st.set_color(tint)
	# Dessus.
	_quad(st, Vector3(x0, h, z0), Vector3(x1, h, z0), Vector3(x1, h, z1), Vector3(x0, h, z1))
	var sides := [
		[Vector2i(0, -1), Vector3(x1, 0, z0), Vector3(x0, 0, z0)],
		[Vector2i(1, 0), Vector3(x1, 0, z1), Vector3(x1, 0, z0)],
		[Vector2i(0, 1), Vector3(x0, 0, z1), Vector3(x1, 0, z1)],
		[Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z1)],
	]
	for s in sides:
		var n: Vector2i = c + (s[0] as Vector2i)
		var nh := 0.0
		if not v.inside(n):
			continue
		if _wall_like(v, n):
			nh = v.height_at_cell(n)
		if nh >= h:
			continue
		var a: Vector3 = s[1]
		var b: Vector3 = s[2]
		_quad(st, Vector3(a.x, h, a.z), Vector3(b.x, h, b.z), Vector3(b.x, nh, b.z), Vector3(a.x, nh, a.z))

## Quadrilatère a-b-c-d, vu de face quand les sommets tournent dans le sens
## horaire (convention de Godot).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

# --- obstacles et décor ------------------------------------------------------

# Les étages restent au-dessus de la caméra et des passages du village.
# Ils partagent un MultiMesh, y compris les tours derrière le périmètre.
static func _build_city(v: Village, batch: Batch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 70931
	for r in v.buildings:
		var center := (Vector2(r.position)+Vector2(r.size)*0.5)*Village.CELL
		var size := Vector2(r.size)*Village.CELL
		var base := Vector3(center.x,0,center.y)
		_tower(batch,base,size,10.5,rng)
		# Bandeau du hall, continu au-dessus des passages.
		batch.add("tower",Basis.from_scale(Vector3(size.x+0.38,1.15,size.y+0.38)),
			base+Vector3.UP*9.94)
		for sx in [-1,1]:
			for sz in [-1,1]:
				var foot := base+Vector3(sx*(size.x*0.5-1),0,sz*(size.y*0.5-1))
				var cell := v.cell_of(Vector2(foot.x,foot.z))
				if v.kind_at(cell) == Village.WALL:
					var h := v.height_at_cell(cell)
					batch.add("column",Basis.from_scale(Vector3(1.95,10.5-h,1.95)),
						foot+Vector3.UP*(10.5+h)*0.5)
	var size := v.world_size()
	for s in [-1,1]:
		for i in range(-10,int(size.x)+15,17):
			_tower(batch,Vector3(i,0,-13 if s<0 else size.y+13),Vector2(14,15),0,rng)
		for i in range(6,int(size.y),17):
			_tower(batch,Vector3(-13 if s<0 else size.x+13,0,i),Vector2(15,14),0,rng)

static func _tower(batch: Batch, base: Vector3, size: Vector2, floor_y: float, rng: RandomNumberGenerator) -> void:
	var h := rng.randi_range(5,14)*2.55
	var inset := rng.randf_range(0.55,0.84)
	var crown := rng.randi_range(1,4)*2.55
	batch.add("tower",Basis.from_scale(Vector3(size.x,h,size.y)),base+Vector3.UP*(floor_y+h*0.5))
	batch.add("tower",Basis.from_scale(Vector3(size.x*inset,crown,size.y*inset)),
		base+Vector3.UP*(floor_y+h+crown*0.5))
	if rng.randf()<0.45:
		batch.add("mast",Basis.IDENTITY,base+Vector3.UP*(floor_y+h+crown+1.9))
		batch.add("beacon",Basis.IDENTITY,base+Vector3.UP*(floor_y+h+crown+3.8))

static func _build_props(v: Village, b: Batch) -> void:
	for y in Village.ROWS:
		for x in Village.COLS:
			var c := Vector2i(x,y)
			var p := v.cell_center(c)
			var at := Vector3(p.x,0,p.y)
			match v.prop_at(c):
				Village.Prop.TREE:
					b.add("mast",Basis.from_scale(Vector3(3,1.55,3)),at+Vector3.UP*2.95)
					for i in 3:
						b.add("terminal",Basis.IDENTITY,at+Vector3.UP*(4.75+i*0.36))
				Village.Prop.ROCK, Village.Prop.GRAVE, Village.Prop.BARREL, Village.Prop.FURNITURE:
					var h := v.height_at_cell(c)
					var w := 1.48 if v.prop_at(c)==Village.Prop.ROCK else 0.94
					b.add("cabinet",Basis.from_scale(Vector3(w,h,w)),at+Vector3.UP*h*0.5)
					b.add("terminal",Basis.from_scale(Vector3(w,1,w)),at+Vector3.UP*h*0.8)

# --- lumières ----------------------------------------------------------------

static func _build_lights(v: Village, root: Node3D, b: Batch) -> void:
	for i in v.light_spots.size():
		var p: Vector3 = v.light_spots[i]
		var brazier := i < 4
		var light := OmniLight3D.new()
		light.light_color = Color("37bdff")
		light.light_energy = 4.0 if brazier else 2.4
		light.omni_range = 15.0 if brazier else 12.0
		light.omni_attenuation = 0.95
		if brazier:
			b.add("brazier_bowl", Basis.IDENTITY, p + Vector3(0, 0.55, 0))
			b.add("ember", Basis.IDENTITY, p + Vector3(0, 1.15, 0))
			light.position = p + Vector3(0, 2.0, 0)

		else:
			b.add("pole", Basis.IDENTITY, p + Vector3(0, 1.6, 0))
			b.add("lamp_arm", Basis.IDENTITY, p + Vector3(0.35, 3.1, 0))
			b.add("lamp", Basis.IDENTITY, p + Vector3(0.7, 2.85, 0))
			light.position = p + Vector3(0.7, 2.6, 0)
		root.add_child(light)

## Regroupe les pièces de décor par maillage, puis en fait un MultiMesh chacun.
class Batch:
	var _xforms: Dictionary = {}

	func add(key: String, basis: Basis, origin: Vector3) -> void:
		if not _xforms.has(key):
			_xforms[key] = []
		(_xforms[key] as Array).append(Transform3D(basis, origin))

	func flush(root: Node3D) -> void:
		for key: String in _xforms:
			var list: Array = _xforms[key]
			var def := _piece(key)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = def[0]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
			var mmi := MultiMeshInstance3D.new()
			if key == "column":
				mmi.name = "Columns"
			mmi.multimesh = mm
			mmi.material_override = def[1]
			if def.size() > 2 and not def[2]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)

	## [maillage, matériau, ombre portée ?] de chaque pièce.
	static func _piece(key: String) -> Array:
		var stone := Shapes.mat(Color(0.34, 0.34, 0.35), 0.0, 0.9)
		var iron := Shapes.mat(Color(0.14, 0.14, 0.16), 0.7, 0.5)
		match key:
			"tower", "column":
				var facade := ShaderMaterial.new()
				facade.shader = WallShader
				return [_box(Vector3.ONE),facade,false]
			"cabinet":
				return [_box(Vector3.ONE),iron]
			"terminal":
				return [_box(Vector3(1.02,0.12,1.02)),Shapes.glow_mat(Color("33cfff"),1.45),false]
			"mast":
				return [_cyl(0.09,0.14,3.8,8),iron]
			"beacon":
				return [_box(Vector3.ONE*0.38),Shapes.glow_mat(Color("ff526a"),2),false]
			"brazier_bowl":
				return [_cyl(0.55, 0.3, 1.1, 10), iron]
			"ember":
				return [_box(Vector3(0.75, 0.2, 0.75)), Shapes.glow_mat(Color("37ccff"), 3.0), false]
			"pole":
				return [_cyl(0.07, 0.09, 3.2, 6), iron]
			"lamp_arm":
				return [_box(Vector3(0.8, 0.06, 0.06)), iron]
			"lamp":
				return [_box(Vector3(0.28, 0.4, 0.28)), Shapes.glow_mat(Color("66ddff"), 2.6), false]
		return [_box(Vector3.ONE), stone]

	static func _box(size: Vector3) -> BoxMesh:
		var m := BoxMesh.new()
		m.size = size
		return m

	static func _cyl(top: float, bottom: float, height: float, sides: int) -> CylinderMesh:
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		return m
