extends Node3D
## Décor temporaire dans le repère du boss. Aucun objet de combat.
const DURATION := 6.4
const GOLD := Color(1.8, 1.42, 0.025)
var elapsed := 0.0
var _disk: Node3D
var _return_view: Transform3D
var _spikes: Array[MeshInstance3D] = []
var _beams: Array[MeshInstance3D] = []
var _light := OmniLight3D.new()

var _wall: Node3D
var _blast: MeshInstance3D
var _blocks: Array[MeshInstance3D] = []

func _ready() -> void:
	var black := Shapes.glow_mat(Color.BLACK, 1.0)
	black.disable_fog = true
	var gold := Shapes.glow_mat(GOLD, 1.0)
	gold.disable_fog = true
	if (get_parent() as DestroyerBoss).pursuing:
		_wall = Shapes.pivot(self,Vector3(0,0,-16))
		var stone := Shapes.mat(Color("595868"))
		var trim := Shapes.mat(Color("8d8792"))
		for row in 8:
			for col in 9:
				_blocks.append(Shapes.box(_wall,Vector3(1.46,1.21,1.3),
					Vector3((col-4)*1.5,row*1.25+0.625,0),trim if row%4 == 3 else stone))
		_blast = Shapes.cylinder(self,0.8,1,Vector3.ZERO,gold,24)
		Shapes.cylinder(_blast,0.48,1.01,Vector3.ZERO,Shapes.glow_mat(Color.WHITE,3),20)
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
	var end := 8.5 if _wall else DURATION
	elapsed = minf(end, elapsed + delta)
	if previous < 3.9 and elapsed >= 3.9:
		AudioManager.sfx("laser_charge", -5, 0)
	if previous < 4.85 and elapsed >= 4.85:
		AudioManager.sfx("titan_ultimate", -6, 0)
	if previous == 0.0 and delta == 0.0:
		_return_view = camera.global_transform
	_pose(elapsed)
	var pan := smoothstep(0.3,5.9,elapsed)
	camera.global_position = to_global(Vector3(1.25-2.25*pan,9.0-3.8*pan, -14.75))
	camera.look_at(to_global(Vector3.UP*(1.15+3.1*smoothstep(0.65,3.8,elapsed))))
	if _wall:
		_breakthrough(camera,previous)
	var transition := smoothstep(end-0.88,end,elapsed)
	camera.global_transform = camera.global_transform.interpolate_with(_return_view,transition)
	return elapsed >= end

func _breakthrough(camera: Camera3D, previous: float) -> void:
	var boss := get_parent() as DestroyerBoss
	var growth := smoothstep(4.85,6.1,elapsed)
	boss._body.scale = Vector3.ONE*(1.0+1.65*growth)
	var close := smoothstep(1.2,4.7,elapsed)
	var wide := smoothstep(4.7,6.1,elapsed)
	camera.global_position = to_global(Vector3(-close,9-4*close,-14.75+6*close).lerp(
		Vector3(22,16,-22),wide))
	camera.look_at(to_global(Vector3(0,1.15+3.1*smoothstep(0.65,3.8,elapsed)+4*wide,-8*wide)))
	var t := elapsed-6.35
	_blast.visible = t > -0.25 and t < 0.68
	if _blast.visible:
		var origin := DestroyerBoss.CORE*boss._body.scale.x
		var line := (Vector3(0,5,-16)-origin)*clampf(1+t*4,0.001,1.3)
		var width := 1.0+0.12*sin(55*t)
		_blast.transform = Transform3D(Basis(Quaternion(Vector3.UP,line.normalized())) *
			Basis.from_scale(Vector3(width,line.length(),width)),origin+line*0.5)
	if t < 0:
		return
	if previous < 6.35:
		AudioManager.sfx("titan_ultimate")
	camera.global_position += Vector3.UP*sin(t*53)*0.32*exp(-4*t)
	for i in _blocks.size():
		var block := _blocks[i]
		var x := (i%9-4)*1.5
		var y := floorf(i/9.0)*1.25+0.625
		var dt := maxf(0,t-Vector2(x,y-5).length()*0.03)
		block.position = Vector3(x*(1+dt),y+(5+i%6)*dt-15*dt*dt,-(12-i%7)*dt)
		block.rotation = Vector3(dt*(i%5),dt*2,dt*x)
		block.visible = block.position.y > -1

func _pose(t: float) -> void:
	var boss := get_parent() as DestroyerBoss
	var rise := smoothstep(0.95,3.2,t)
	var bend := smoothstep(2.85,4.1,t)
	var reach := smoothstep(4.22,4.68,t)
	var charge := smoothstep(4.72,5.32,t)
	var fade := smoothstep(5.48,DURATION,t)
	var power := charge*(1.0-fade)
	var radius := smoothstep(0,0.72,t)*(1.0-fade)
	_disk.position.y = lerpf(-0.06,0.09,smoothstep(0,0.4,t))
	_disk.scale = Vector3(maxf(0.001,radius),1,maxf(0.001,radius))
	boss._body.position.y = -9.5*(1.0-rise)
	for i in _spikes.size():
		var spike := _spikes[i]
		var base := Vector3(spike.position.x,0,spike.position.z)
		var height := (10.8 if base.z > 0 else 7.7)*smoothstep(0.58,1.95,t)*(1.0-fade)
		height = maxf(0.001,height)
		spike.visible = height > 0.06
		spike.scale = Vector3(1.0-fade*0.999,height,1.0-fade*0.999)
		spike.position.y = height*0.5
		var offset := -base*0.53*bend*(1.0-fade)
		(spike.material_override as ShaderMaterial).set_shader_parameter("offset",offset)
		var tip := base+Vector3.UP*height+offset
		var beam := _beams[i]
		beam.visible = reach > 0 and t < 5.58
		if beam.visible:
			var line := (DestroyerBoss.CORE*boss._body.scale.x-tip)*reach
			var width := 1.0+0.18*sin(38*t)
			beam.transform = Transform3D(Basis(Quaternion(Vector3.UP,line.normalized())) * Basis.from_scale(
				Vector3(width,line.length(),width)),tip+line*0.5)
	_light.light_energy = power*9.0
	for mat in boss._mats:
		mat.emission = Color(1.0,0.73,0.035)*power*1.52
	boss._visor_mat.albedo_color = DestroyerBoss.YELLOW*(0.1+charge*2.3)
	boss._core_mat.albedo_color = DestroyerBoss.YELLOW*(0.1+charge*2.3)
	boss._conduit_mat.albedo_color = DestroyerBoss.YELLOW*(0.08+charge*0.9+power*2.0)
