class_name ChainFlail
extends Node3D
## Fléau de l'Esclave du Destructeur (v2 : `chain_flail.gd`) : la boule
## tournoie au bout de sa chaîne autour de la main (`windup`), part vers le
## point visé à sa naissance (`out_time`), puis revient (`back_time`). Elle
## blesse une fois au plus, dès qu'elle est lancée.

const PX := Units.PX
const BALL_RADIUS := 15.0 * PX
const SPIN_RADIUS := 34.0 * PX
const LINKS := 9
const STEEL := Color(0.5, 0.52, 0.58)
const STEEL_DARK := Color(0.22, 0.23, 0.27)
const BALL_HEIGHT := 1.2

var source: Boss
var anchor := Vector3.ZERO
var target := Vector2.ZERO
var damage := 20.0
var reach := 300.0 * PX
var windup := 0.6
var out_time := 0.4
var back_time := 0.45

var _t := 0.0
var _hit := false
var _ball := Vector3.ZERO
var _hand := Vector3.ZERO
var _thrown := false
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _ball_node: Node3D
var _links: Array[MeshInstance3D] = []

func _ready() -> void:
	var steel := Shapes.mat(STEEL, 0.8, 0.35)
	var dark := Shapes.mat(STEEL_DARK, 0.7, 0.5)
	_ball_node = Node3D.new()
	add_child(_ball_node)
	Shapes.sphere(_ball_node, BALL_RADIUS, Vector3.ZERO, steel, 12)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0.0, sin(a))
		if i % 2 == 0:
			d = Vector3(cos(a), sin(a), 0.0)
		var spike := Shapes.cylinder(_ball_node, 0.12, 0.5, d * (BALL_RADIUS + 0.15), dark, 5, 0.0)
		spike.quaternion = Quaternion(Vector3.UP, d.normalized())
	for i in LINKS:
		_links.append(Shapes.unit_box(self, dark))
	_follow_hand()
	_ball = _hand

func is_done() -> bool:
	return _t >= windup + out_time + back_time

func _follow_hand() -> void:
	if source != null and is_instance_valid(source):
		_hand = source.anchor_point(anchor)

func _process(delta: float) -> void:
	if not GameState.running:
		return
	if source == null or not is_instance_valid(source) or not source.alive:
		queue_free()
		return
	_follow_hand()
	_t += delta
	if _t < windup:
		var a := _t / windup * TAU * 2.0
		_ball = _hand + Vector3(cos(a) * SPIN_RADIUS, 0.4, sin(a) * SPIN_RADIUS)
	elif _t < windup + out_time:
		if not _thrown:
			_thrown = true
			_from = _ball
			var hand_flat := Vector2(_hand.x, _hand.z)
			var to := (target - hand_flat).limit_length(reach)
			_to = Vector3(hand_flat.x + to.x, BALL_HEIGHT, hand_flat.y + to.y)
			AudioManager.sfx("bone_sweep", -4.0)
		var f := (_t - windup) / out_time
		_ball = _from.lerp(_to, 1.0 - pow(1.0 - f, 2.0))
	elif not is_done():
		var f := (_t - windup - out_time) / back_time
		_ball = _to.lerp(_hand, f * f)
	else:
		queue_free()
		return
	if _t >= windup and not _hit:
		var mech := Mech.find(get_tree())
		if mech != null and mech.alive \
				and mech.flat().distance_to(Vector2(_ball.x, _ball.z)) <= BALL_RADIUS + 14.0 * PX + Mech.RADIUS * 0.5:
			_hit = true
			mech.take_damage(damage)
			EventBus.screen_shake_requested.emit(0.7)
	_ball_node.global_position = _ball
	_ball_node.rotation.y += delta * 9.0
	for i in LINKS:
		var a := _hand.lerp(_ball, float(i) / LINKS)
		var b := _hand.lerp(_ball, float(i + 1) / LINKS)
		Shapes.stretch(_links[i], a, a.lerp(b, 0.8), 0.12)
