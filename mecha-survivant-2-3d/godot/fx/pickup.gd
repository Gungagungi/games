class_name Pickup
extends Node3D
## Objet à ramasser, attiré vers le mech à courte distance : la potion de soin
## et la gemme dorée du Destructeur (v2 : `health_potion.gd`,
## `golden_gem.gd`). En smoke, il se ramasse seul après `smoke_delay`.

const PX := Units.PX

var kind := "potion"   ## "potion" ou "gem"
var lifetime := 0.0    ## 0 = éternel
var pickup_radius := 26.0 * PX
var magnet_radius := 90.0 * PX
var magnet_speed := 200.0 * PX
var smoke_delay := 1.5
## Drapeau planté au-dessus de l'objet, plus haut que les murs : signale de
## loin la potion de vague (`WaveManager._drop_wave_potion`).
var flagged := false

const POTION_HEAL := 0.3
const POTION_LIFETIME := 22.0
const BLINK_TIME := 5.0
const GOLD := Color(1.0, 0.82, 0.25)
const LIQUID := Color(0.9, 0.12, 0.2)
## Les murs les plus hauts montent à 8,2 m : le drapeau flotte au-dessus.
const FLAG_BOTTOM := 2.2
const FLAG_TOP := 11.0
const FLAG_SIZE := Vector2(2.4, 1.5)

var _t := 0.0
var _taken := false
var _model: Node3D
var _flag: Node3D

static func potion() -> Pickup:
	var p := Pickup.new()
	p.kind = "potion"
	p.lifetime = POTION_LIFETIME
	return p

static func gem() -> Pickup:
	var p := Pickup.new()
	p.kind = "gem"
	p.pickup_radius = 34.0 * PX + Mech.RADIUS
	p.magnet_radius = 140.0 * PX + Mech.RADIUS
	p.magnet_speed = 260.0 * PX
	p.smoke_delay = 1.0
	return p

func _ready() -> void:
	_model = Shapes.pivot(self, Vector3(0, 1.0, 0))
	if kind == "potion":
		add_to_group("potions")
		Shapes.sphere(_model, 0.45, Vector3.ZERO, Shapes.glow_mat(LIQUID, 1.6), 12)
		Shapes.cylinder(_model, 0.16, 0.4, Vector3(0, 0.5, 0), Shapes.ghost_mat(Color(0.75, 0.9, 1.0, 0.5)), 8)
		Shapes.cylinder(_model, 0.18, 0.16, Vector3(0, 0.75, 0), Shapes.mat(Color(0.6, 0.4, 0.2)), 8)
	else:
		var gold := Shapes.glow_mat(GOLD, 2.2)
		Shapes.cylinder(_model, 0.7, 0.8, Vector3(0, 0.4, 0), gold, 6, 0.0).rotation.x = 0.0
		var bottom := Shapes.cylinder(_model, 0.7, 1.0, Vector3(0, -0.5, 0), gold, 6, 0.0)
		bottom.rotation.x = PI
		EventBus.float_text_requested.emit(position + Vector3(0, 3, 0), "GEMME DORÉE", GOLD)
	if flagged:
		_build_flag()
	if not GameState.smoke_test:
		var glow := Shapes.flames(self, Vector3(0, 0.6, 0), 0.5, 8, GOLD if kind == "gem" else LIQUID)
		glow.initial_velocity_max = 0.8

## Hampe lumineuse et fanion rouge à croix blanche, qui ondule : on le voit
## par-dessus les toits, de jour comme de nuit.
func _build_flag() -> void:
	var pole_h := FLAG_TOP - FLAG_BOTTOM
	var pole := Shapes.cylinder(self, 0.07, pole_h, Vector3(0, FLAG_BOTTOM + pole_h * 0.5, 0),
		Shapes.glow_mat(Color(0.95, 0.9, 0.8), 1.2), 6)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flag = Shapes.pivot(self, Vector3(0, FLAG_TOP - FLAG_SIZE.y * 0.5, 0))
	var cloth := Shapes.box(_flag, Vector3(FLAG_SIZE.x, FLAG_SIZE.y, 0.06),
		Vector3(FLAG_SIZE.x * 0.5, 0, 0), Shapes.glow_mat(LIQUID, 1.4))
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var white := Shapes.glow_mat(Color(1, 1, 1), 1.3)
	Shapes.box(_flag, Vector3(1.0, 0.26, 0.08), Vector3(FLAG_SIZE.x * 0.5, 0, 0), white)
	Shapes.box(_flag, Vector3(0.26, 1.0, 0.08), Vector3(FLAG_SIZE.x * 0.5, 0, 0), white)

func flat() -> Vector2:
	return Vector2(position.x, position.z)

func _process(delta: float) -> void:
	_t += delta
	_model.position.y = 1.0 + sin(_t * 3.0) * 0.25
	_model.rotation.y += delta * 1.8
	if _flag != null:
		_flag.rotation.y = _t * 0.6 + sin(_t * 4.0) * 0.25
	if _taken or not GameState.running:
		return
	if lifetime > 0.0:
		if _t >= lifetime:
			queue_free()
			return
		_model.visible = _t < lifetime - BLINK_TIME or fmod(_t * 8.0, 1.0) < 0.5
	var mech := Mech.find(get_tree())
	if mech == null or not mech.alive:
		return
	if GameState.smoke_test:
		if _t >= smoke_delay:
			_collect(mech)
		return
	var d := flat().distance_to(mech.flat())
	if d <= pickup_radius + Mech.RADIUS * 0.5:
		_collect(mech)
	elif d <= magnet_radius:
		var to := flat().move_toward(mech.flat(), magnet_speed * delta)
		position = Vector3(to.x, position.y, to.y)

func _collect(mech: Mech) -> void:
	_taken = true
	AudioManager.sfx("upgrade_pick")
	if kind == "potion":
		if GameState.smoke_test:
			print("[smoke] potion de soin ramassée")
		mech.heal(mech.max_hp * POTION_HEAL)
	else:
		EventBus.screen_shake_requested.emit(0.7)
		EventBus.golden_gem_collected.emit()
	queue_free()
