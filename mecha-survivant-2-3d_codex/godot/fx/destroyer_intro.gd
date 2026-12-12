extends Node3D
## Décor temporaire dans le repère du boss. Aucun objet de combat.
const DURATION := 6.4
const GOLD := Color(1.8, 1.42, 0.025)
var elapsed := 0.0
var _disk: Node3D
var ground := ShaderMaterial.new()
var _spikes: Array[MeshInstance3D] = []
var _beams: Array[MeshInstance3D] = []
var _light := OmniLight3D.new()

func _ready() -> void:
	var black := Shapes.glow_mat(Color.BLACK, 1.0)
	black.disable_fog = true
	var gold := Shapes.glow_mat(GOLD, 1.0)
	gold.disable_fog = true
	# Un sol opaque masque le corps sous le disque, même si le point
	# d'apparition de la partie se trouve au milieu d'une ruine.
	ground.shader = preload("res://fx/destroyer_floor.gdshader")
	Shapes.cylinder(self, 135, 0.2, Vector3.DOWN*0.1, ground, 64)
	_disk = Shapes.pivot(self, Vector3.ZERO)
	Shapes.cylinder(_disk, 7.7, 0.22, Vector3.DOWN*0.11, gold, 96)
	Shapes.cylinder(_disk, 7.49, 0.22, Vector3.DOWN*0.093, black, 96)
	for x in [-1,1]:
		for z in [-1,1]:
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://fx/destroyer_spike.gdshader")
			var spike := Shapes.cylinder(self, 0.94, 1, Vector3(5.3*x,0,4.7*z), mat, 16, 0.008)
			(spike.mesh as CylinderMesh).rings = 32
			spike.extra_cull_margin = 8.0
			_spikes.append(spike)
			var beam := Shapes.cylinder(self, 0.105, 1, Vector3.ZERO, gold, 10)
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_beams.append(beam)
	_light.light_color = Color("ffce32")
	_light.omni_range = 14
	_light.position = Vector3(0,5,-2)
	add_child(_light)

func advance(delta: float, camera: Camera3D) -> bool:
	var previous := elapsed
	elapsed = minf(DURATION, elapsed + delta)
	if previous < 3.9 and elapsed >= 3.9:
		AudioManager.sfx("laser_charge", -5, 0)
	if previous < 4.85 and elapsed >= 4.85:
		AudioManager.sfx("titan_ultimate", -6, 0)
	_pose(elapsed)
	var pan := smoothstep(0.3,5.9,elapsed)
	camera.global_position = to_global(Vector3(4.5-6.0*pan,12.0-6.8*pan, -15.0+0.25*pan))
	camera.look_at(to_global(Vector3.UP*(0.55+3.7*smoothstep(0.65,3.8,elapsed))))
	return elapsed >= DURATION

func _pose(t: float) -> void:
	var boss := get_parent() as DestroyerBoss
	var rise := smoothstep(0.95,3.2,t)
	var bend := smoothstep(2.85,4.1,t)
	var reach := smoothstep(4.22,4.68,t)
	var charge := smoothstep(4.72,5.32,t)
	var fade := smoothstep(5.48,DURATION,t)
	var power := charge*(1.0-fade)
	var radius := smoothstep(0,0.72,t)
	ground.set_shader_parameter("radius",radius)
	_disk.position.y = lerpf(-0.06,0.09,smoothstep(0,0.4,t))
	_disk.scale = Vector3(maxf(0.001,radius),1,maxf(0.001,radius))
	boss._body.position.y = -9.5*(1.0-rise)
	for i in _spikes.size():
		var spike := _spikes[i]
		var base := Vector3(spike.position.x,0,spike.position.z)
		var height := (10.8 if base.z > 0 else 7.7)*smoothstep(0.58,1.95,t)
		height = maxf(0.001,height)
		spike.visible = t > 0.58
		spike.scale.y = height
		spike.position.y = height*0.5
		var offset := -base*0.53*bend
		(spike.material_override as ShaderMaterial).set_shader_parameter("offset",offset)
		var tip := base+Vector3.UP*height+offset
		var beam := _beams[i]
		beam.visible = reach > 0 and t < 5.58
		if beam.visible:
			var line := (DestroyerBoss.CORE-tip)*reach
			var width := 1.0+0.18*sin(38*t)
			beam.transform = Transform3D(Basis(Quaternion(Vector3.UP,line.normalized())) * Basis.from_scale(
				Vector3(width,line.length(),width)),tip+line*0.5)
	_light.light_energy = power*9.0
	for mat in boss._mats:
		mat.emission = Color(1.0,0.73,0.035)*power*1.52
	boss._visor_mat.albedo_color = DestroyerBoss.YELLOW*(0.1+charge*2.3)
	boss._core_mat.albedo_color = DestroyerBoss.YELLOW*(0.1+charge*2.3)
	boss._conduit_mat.albedo_color = DestroyerBoss.YELLOW*(0.08+charge*0.9+power*2.0)
