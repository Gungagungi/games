extends RefCounted
## Habillage mécanique. Une surface par articulation pour les pièces fixes.
const RUBBER := Color("111923")
const STEEL := Color("889bac")
const EDGE := Color("ccd5de")
const IRON := Color("364453")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
static var _plates := {}
var _mesh := SurfaceTool.new()
static var _finish: ImageTexture
var paint: Color
var trim: Color

# Grain et rayures en coordonnées locales. Le générateur privé ne modifie
# ni le village ni les tirages de pouvoirs. Une seule texture pour les skins.
static func brushed(mat: StandardMaterial3D) -> void:
	if _finish == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 81263
		var img := Image.create(256,256,false,Image.FORMAT_L8)
		for y in 256:
			var grain := rng.randf_range(0.90,0.98)
			for x in 256:
				var c := grain + rng.randf_range(-0.06,0.06)
				img.set_pixel(x,y,Color(c,c,c))
		for i in 115:
			var start := Vector2(rng.randi_range(0,255),rng.randi_range(0,255))
			var angle := rng.randf_range(-0.7,0.7)
			for step in rng.randi_range(3,30):
				var pos := Vector2i(start+Vector2.from_angle(angle)*step)
				img.set_pixel(pos.x&255,pos.y&255,Color(0.60,0.60,0.60))
				img.set_pixel(pos.x&255,(pos.y+1)&255,Color.WHITE)
		img.generate_mipmaps()
		_finish = ImageTexture.create_from_image(img)
	mat.uv1_triplanar = true
	mat.albedo_texture = _finish
	mat.roughness_texture = _finish

func _init(hull: Color, accent: Color) -> void:
	paint = hull
	trim = accent
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

# Godot utilise l'ordre horaire pour les faces avant.
func _face(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	_mesh.set_normal(n)
	_mesh.add_vertex(a)
	if (b-a).cross(c-a).dot(n) > 0:
		_mesh.add_vertex(c)
		_mesh.add_vertex(b)
	else:
		_mesh.add_vertex(b)
		_mesh.add_vertex(c)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_face(a,b,c,n)
	_face(a,c,d,n)

# Six panneaux, douze chanfreins et huit coins triangulaires.
func _panel(size: Vector3, p: Vector3, color: Color, basis := Basis.IDENTITY, bevel := 0.0) -> void:
	_mesh.set_color(color)
	var half_size := size * 0.5
	var cut := minf(bevel, half_size[half_size.min_axis_index()] * 0.75)
	var inner := half_size - Vector3.ONE * cut
	for i in 3:
		var j := (i+1)%3
		var k := (i+2)%3
		var u := basis[j]*inner[j]
		var v := basis[k]*inner[k]
		for sign_i in [-1,1]:
			var n: Vector3 = basis[i]*sign_i
			var center := p+n*half_size[i]
			_quad(center-u-v,center+u-v,center+u+v,center-u+v,n)
			if cut == 0: continue
			for sign_j in [-1,1]:
				var m: Vector3 = basis[j]*sign_j
				var a := center+m*inner[j]
				var b := a+(m-n)*cut
				_quad(a-v,a+v,b+v,b-v,(n+m).normalized())
	if cut == 0: return
	for i in 8:
		var s := Vector3(1 if i&1 else -1,1 if i&2 else -1,1 if i&4 else -1)
		var corner := p+basis*(inner*s)
		_face(corner+basis.x*s.x*cut,corner+basis.y*s.y*cut,corner+basis.z*s.z*cut,basis*s.normalized())

func _disc(p: Vector3, axis: Vector3, radius: float, length: float, color: Color, sides := 10) -> void:
	_mesh.set_color(color)
	var u := X if axis.x == 0 else Y
	var v := axis.cross(u)
	var h := axis*length*0.5
	for i in sides:
		var a := TAU*i/sides
		var b := TAU*(i+1)/sides
		var r := (u*cos(a)+v*sin(a))*radius
		var t := (u*cos(b)+v*sin(b))*radius
		_quad(p+r-h,p+t-h,p+t+h,p+r+h,(t+r).normalized())
		_face(p+h,p+h+r,p+h+t,axis)
		_face(p-h,p-h+r,p-h+t,-axis)

func _attach(parent: Node3D) -> void:
	var mat := Shapes.mat(Color.WHITE,0.52,0.36)
	mat.vertex_color_use_as_albedo = true
	brushed(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh.commit()
	mi.material_override = mat
	parent.add_child(mi)
	_mesh.clear()
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

static func bevel_boxes(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			var size: Vector3 = child.mesh.size
			if not _plates.has(size):
				var builder := new(Color.WHITE,Color.WHITE)
				builder._panel(size,Vector3.ZERO,Color.WHITE,Basis.IDENTITY,minf(0.16,size[size.min_axis_index()]*0.21))
				_plates[size] = builder._mesh.commit()
			child.mesh = _plates[size]
		bevel_boxes(child)

func leg(hip: Node3D, s: float) -> void:
	# Tiges chromées, manchons et bagues de maintien.
	for z in [-0.16,0.16]:
		var x := 0.29*s
		_disc(Vector3(x,-0.48,z),Y,0.045,0.62,EDGE)
		_disc(Vector3(x,-0.34,z),Y,0.075,0.32,IRON)
		_disc(Vector3(x,-0.50,z),Y,0.08,0.052,trim)
	_disc(Vector3(0.30*s,-0.83,0),X,0.195,0.085,RUBBER,12)
	_disc(Vector3(0.35*s,-0.83,0),X,0.145,0.04,STEEL,12)
	_disc(Vector3(0.38*s,-0.83,0),X,0.075,0.04,IRON,6)
	_panel(Vector3(0.48,0.46,0.18),Vector3(0,-0.52,-0.32),paint,Basis(X,-0.23),0.065)
	for k in 3:
		_panel(Vector3(0.32,0.035,0.07),Vector3(0,-0.44-k*0.07,-0.412-k*0.014),RUBBER)
		_panel(Vector3(0.39,0.068,0.09),Vector3(0,-0.50-k*0.105,0.32),IRON,Basis(X,0.3),0.018)
	_panel(Vector3(0.52,0.45,0.15),Vector3(0,-1.23,-0.235),paint,Basis(X,0.18),0.055)
	_panel(Vector3(0.61,0.115,1.04),Vector3(0,-1.64,-0.12),RUBBER,Basis.IDENTITY,0.035)
	for k in 6:
		_panel(Vector3(0.65,0.105,0.114),Vector3(0,-1.636,-0.53+k*0.166),IRON,Basis.IDENTITY,0.02)
	for x in [-0.16,0.16]:
		_disc(Vector3(x,-1.18,-0.326),Z,0.036,0.045,STEEL,6)
		_panel(Vector3(0.095,0.16,0.28),Vector3(x,-1.48,-0.51),paint,Basis(X,-0.24),0.035)
		_disc(Vector3(x,-1.21,0.34),Y,0.056,0.46,STEEL)
		_disc(Vector3(x,-1.33,0.34),Y,0.083,0.24,IRON)
	_attach(hip)

func shoulder(arm: Node3D, s: float, plated: bool) -> void:
	var x := 0.45 if plated else 0.31
	_disc(X*x*s,X,0.30,0.09,RUBBER,16)
	_disc(X*(x+0.052)*s,X,0.247,0.05,STEEL,16)
	_disc(X*(x+0.08)*s,X,0.19,0.04,IRON,12)
	for k in 6:
		var a := TAU*k/6
		_disc(Vector3((x+0.09)*s,0.215*cos(a),0.215*sin(a)),X,0.025,0.026,RUBBER,6)
	_panel(Vector3(0.31,0.065,0.85),Y*(0.549 if plated else 0.36),IRON,Basis.IDENTITY,0.022)
	for k in 6:
		_panel(Vector3(0.24,0.046,0.056),Vector3(0,0.59 if plated else 0.40,k*0.113-0.28),STEEL,Basis(X,0.35))
	for k in 8:
		var a := TAU*k/8
		_disc(Vector3(0.25*cos(a),0.25*sin(a),0.465),Z,0.026,0.025,EDGE,6)
	_attach(arm)

func waist(legs: Node3D) -> void:
	_disc(Y*1.91,Y,0.59,0.23,IRON,16)
	_disc(Y*1.88,Y,0.60,0.046,STEEL,16)
	for s in [-1,1]:
		_panel(Vector3(0.59,0.27,0.20),Vector3(0,1.71,s*0.49),IRON,Basis.IDENTITY,0.06)
		for k in 5:
			_panel(Vector3(0.044,0.165,0.027),Vector3((k-2)*0.086,1.71,s*0.59),trim,Basis(Z,-0.41))
		for side in [-1,1]:
			_panel(Vector3(0.34,0.31,0.21),Vector3(side*0.49,1.7,s*0.42),paint,Basis(Z,side*0.18),0.065)
			_disc(Vector3(side*0.49,1.7,s*0.53),Z,0.055,0.045,RUBBER,6)
	_attach(legs)

func body(torso: Node3D, parts: Array) -> void:
	# Visière encastrée, prises d’air et capot supérieur.
	_panel(Vector3(1.24,0.57,0.32),Vector3(0,0.59,-0.77),IRON,Basis.IDENTITY,0.115)
	_panel(Vector3(1.09,0.36,0.1),Vector3(0,0.61,-0.915),RUBBER,Basis.IDENTITY,0.036)
	_panel(Vector3(1.21,0.16,0.38),Vector3(0,0.88,-0.87),paint,Basis(X,-0.18),0.056)
	_panel(Vector3(1.33,0.19,1.13),Vector3(0,1.25,0.06),paint,Basis.IDENTITY,0.066)
	for s in [-1,1]:
		for y in [0.46,0.76]:
			_disc(Vector3(0.49*s,y,-0.967),Z,0.028,0.024,STEEL,6)
		for j in 5:
			_panel(Vector3(0.32,0.04,0.067),Vector3(0.36*s,1.344,j*0.115-0.19),RUBBER)
		_panel(Vector3(0.13,0.49,0.32),Vector3(0.53*s,0.54,1.02),paint,Basis.IDENTITY,0.04)
		for y in [0.37,0.69]:
			_disc(Vector3(0.53*s,y,1.183),Z,0.038,0.024,EDGE,6)
		_panel(Vector3(0.3,0.19,0.75),Vector3(0.79*s,0.96,0.45),paint,Basis(X,0.16),0.055)
		for j in 4:
			_panel(Vector3(0.26,0.054,0.085),Vector3(0.77*s,0.82-j*0.22,1.105),IRON,Basis(X,0.36))
		if "core" not in parts:
			_panel(Vector3(0.58,0.26,0.25),Vector3(0.32*s,0.18,-0.82),paint,Basis(Z,s*0.18),0.065)
			for k in 3:
				_panel(Vector3(0.055,0.14,0.026),Vector3(s*(0.24+0.1*k),0.18+0.016*k,-0.951),RUBBER,Basis(Z,-s*0.42))
	for k in 4:
		_panel(Vector3(0.89,0.061,0.19),Vector3(0,0.306+k*0.15,1.115),STEEL,Basis(X,-0.22),0.018)
	for k in 7:
		_panel(Vector3(0.064,0.19,0.19),Vector3((k-3)*0.135,1.1,0.703),IRON,Basis(X,-0.19),0.019)
	_attach(torso)
