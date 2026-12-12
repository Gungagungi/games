class_name Skins
extends RefCounted
## Les 20 skins du mech, débloqués par les points gagnés en détruisant des
## ennemis (`Progress`). Les points s'additionnent d'une partie à l'autre et
## ne se dépensent pas : un skin est débloqué dès que le total atteint son
## seuil (`cost`).
##
## Deux séries :
##   - les 10 premiers : le mech de base, puis des variantes un peu plus
##     solides à chaque rang (+3 % de blindage et de dégâts par rang) ;
##   - les 10 suivants, l'élite : nettement plus de blindage, d'efficacité des
##     armes et des compétences (recharges, onde de choc, endurance), plus un
##     **trait propre** à chacun (`trait`).
##
## Le skin 1 est le mech de la v2, chiffre pour chiffre : c'est le seul que
## le mode smoke utilise par défaut (`--skin=N` pour en essayer un autre).
##
## Rythme (une partie complète rapporte environ 8 000 points) : le plus cher
## coûte 10 000, les 10 premiers tombent dans la première partie, les 20 en
## un peu plus d'une partie complète.

## Points par ennemi détruit. Le robot du Destructeur et le flameling, que le
## barème demandé ne citait pas, valent comme les plus petits.
const POINTS := {
	"zombie": 5,
	"skeleton": 5,
	"flameling": 5,
	"robot": 5,
	"fire_skeleton": 10,
	"shade": 10,
	"risen": 15,
}
const BOSS_POINTS := 20

## Rang à partir duquel commence l'élite (index 0-based).
const ELITE_FROM := 10

## `parts` : pièces ajoutées au modèle du mech (`Mech._build_parts`).
## `trait` : bonus propre (élite seulement), lu par `Mech.apply_skin_stats`.
const LIST: Array[Dictionary] = [
	{"name": "Éclaireur", "cost": 0,
		"hull": Color(0.42, 0.47, 0.52), "dark": Color(0.16, 0.17, 0.2),
		"accent": Color(0.85, 0.55, 0.12), "glow": Color(0.25, 0.9, 1.0),
		"parts": [], "desc": "Le mech de série. Rien de plus, rien de moins."},
	{"name": "Éclaireur renforcé", "cost": 100,
		"hull": Color(0.5, 0.52, 0.5), "dark": Color(0.18, 0.2, 0.18),
		"accent": Color(0.55, 0.75, 0.3), "glow": Color(0.5, 1.0, 0.55),
		"parts": ["knee"], "desc": "Un peu plus fort : genouillères et blindage revus."},
	{"name": "Métal renforcé", "cost": 200,
		"hull": Color(0.62, 0.64, 0.68), "dark": Color(0.25, 0.26, 0.3),
		"accent": Color(0.45, 0.5, 0.58), "glow": Color(0.6, 0.85, 1.0),
		"parts": ["plates", "knee"], "desc": "Plaques d'acier rivetées sur les épaules et le torse."},
	{"name": "Mitrailleur", "cost": 350,
		"hull": Color(0.36, 0.4, 0.3), "dark": Color(0.14, 0.15, 0.12),
		"accent": Color(0.8, 0.7, 0.25), "glow": Color(1.0, 0.85, 0.3),
		"parts": ["gatling"], "desc": "Canons rotatifs à trois tubes."},
	{"name": "Destructeur", "cost": 550,
		"hull": Color(0.22, 0.22, 0.25), "dark": Color(0.08, 0.08, 0.1),
		"accent": Color(0.8, 0.15, 0.12), "glow": Color(1.0, 0.25, 0.15),
		"parts": ["pods", "plates"], "desc": "Lance-missiles d'épaule et blindage noir."},
	{"name": "Sentinelle", "cost": 750,
		"hull": Color(0.85, 0.85, 0.8), "dark": Color(0.3, 0.32, 0.35),
		"accent": Color(0.2, 0.45, 0.85), "glow": Color(0.35, 0.65, 1.0),
		"parts": ["crest", "knee"], "desc": "Blanc de garde, crête de commandement."},
	{"name": "Rempart", "cost": 950,
		"hull": Color(0.55, 0.42, 0.3), "dark": Color(0.22, 0.16, 0.12),
		"accent": Color(0.9, 0.75, 0.4), "glow": Color(1.0, 0.7, 0.35),
		"parts": ["plates", "tank"], "desc": "Jambes de char et plaques de bronze."},
	{"name": "Faucheur", "cost": 1150,
		"hull": Color(0.3, 0.3, 0.36), "dark": Color(0.1, 0.1, 0.13),
		"accent": Color(0.55, 0.15, 0.6), "glow": Color(0.8, 0.35, 1.0),
		"parts": ["spikes", "crest"], "desc": "Pointes d'épaule et lueur violette."},
	{"name": "Vulcain", "cost": 1350,
		"hull": Color(0.45, 0.2, 0.14), "dark": Color(0.16, 0.08, 0.06),
		"accent": Color(1.0, 0.5, 0.1), "glow": Color(1.0, 0.55, 0.15),
		"parts": ["gatling", "vents"], "desc": "Forgé dans la lave, il fume en permanence."},
	{"name": "Titan d'acier", "cost": 1600,
		"hull": Color(0.7, 0.72, 0.76), "dark": Color(0.2, 0.22, 0.26),
		"accent": Color(0.95, 0.8, 0.3), "glow": Color(1.0, 0.9, 0.5),
		"parts": ["plates", "pods", "tank"], "desc": "Le sommet de la série : tout le blindage à la fois."},
	# --- Élite ---------------------------------------------------------------
	{"name": "Spectre", "cost": 2100,
		"hull": Color(0.2, 0.26, 0.32), "dark": Color(0.06, 0.08, 0.1),
		"accent": Color(0.3, 0.9, 0.85), "glow": Color(0.35, 1.0, 0.9),
		"parts": ["fins", "core"], "trait": "phase",
		"desc": "Dash : invulnérabilité doublée."},
	{"name": "Ouragan", "cost": 2650,
		"hull": Color(0.3, 0.45, 0.6), "dark": Color(0.1, 0.15, 0.22),
		"accent": Color(0.9, 0.95, 1.0), "glow": Color(0.7, 0.9, 1.0),
		"parts": ["gatling", "fins"], "trait": "firerate",
		"desc": "Cadence de tir +15 %."},
	{"name": "Bastion", "cost": 3300,
		"hull": Color(0.4, 0.45, 0.4), "dark": Color(0.14, 0.16, 0.14),
		"accent": Color(0.35, 0.7, 1.0), "glow": Color(0.4, 0.75, 1.0),
		"parts": ["plates", "tank", "core"], "trait": "shield",
		"desc": "Part avec 40 de bouclier régénérant."},
	{"name": "Tempête", "cost": 4000,
		"hull": Color(0.25, 0.25, 0.45), "dark": Color(0.08, 0.08, 0.18),
		"accent": Color(0.55, 0.55, 1.0), "glow": Color(0.6, 0.7, 1.0),
		"parts": ["halo", "spikes"], "trait": "wide_wave",
		"desc": "Onde de choc : rayon +30 %, débloquée d'office."},
	{"name": "Phénix", "cost": 4800,
		"hull": Color(0.75, 0.35, 0.12), "dark": Color(0.25, 0.1, 0.05),
		"accent": Color(1.0, 0.85, 0.3), "glow": Color(1.0, 0.6, 0.2),
		"parts": ["fins", "vents", "crest"], "trait": "regen",
		"desc": "Régénère 1,5 PV par seconde ; les brûlures durent moitié moins."},
	{"name": "Colosse", "cost": 5700,
		"hull": Color(0.5, 0.5, 0.45), "dark": Color(0.18, 0.18, 0.16),
		"accent": Color(0.85, 0.3, 0.2), "glow": Color(1.0, 0.4, 0.3),
		"parts": ["gatling", "plates", "tank"], "trait": "multishot",
		"desc": "Un projectile de plus par salve."},
	{"name": "Foudre", "cost": 6650,
		"hull": Color(0.85, 0.8, 0.3), "dark": Color(0.25, 0.22, 0.08),
		"accent": Color(0.3, 0.6, 1.0), "glow": Color(0.6, 0.85, 1.0),
		"parts": ["fins", "spikes", "core"], "trait": "light_dash",
		"desc": "Dash : coûte moitié moins d'endurance."},
	{"name": "Nova", "cost": 7700,
		"hull": Color(0.9, 0.9, 0.95), "dark": Color(0.35, 0.3, 0.45),
		"accent": Color(1.0, 0.4, 0.8), "glow": Color(1.0, 0.55, 0.9),
		"parts": ["halo", "core", "crest"], "trait": "fast_wave",
		"desc": "Onde de choc : recharge de 3 s au lieu de 5, débloquée d'office."},
	{"name": "Léviathan", "cost": 8800,
		"hull": Color(0.12, 0.3, 0.32), "dark": Color(0.04, 0.1, 0.12),
		"accent": Color(0.3, 1.0, 0.6), "glow": Color(0.3, 1.0, 0.7),
		"parts": ["plates", "spikes", "pods", "core"], "trait": "shield_regen",
		"desc": "Part avec 30 de bouclier, qui se régénère deux fois plus vite."},
	{"name": "Oméga", "cost": 10000,
		"hull": Color(0.12, 0.12, 0.14), "dark": Color(0.04, 0.04, 0.05),
		"accent": Color(1.0, 0.82, 0.2), "glow": Color(1.0, 0.85, 0.25),
		"parts": ["plates", "gatling", "pods", "halo", "core", "crest"], "trait": "omega",
		"desc": "Le dernier : un projectile de plus et cadence +15 %."},
]

static func count() -> int:
	return LIST.size()

static func get_skin(i: int) -> Dictionary:
	return LIST[clampi(i, 0, LIST.size() - 1)]

static func is_elite(i: int) -> bool:
	return i >= ELITE_FROM

static func points_for(type_id: String, is_boss: bool) -> int:
	if is_boss:
		return BOSS_POINTS
	return int(POINTS.get(type_id, 5))

## Nombre de skins débloqués avec ce total de points.
static func unlocked_count(points: int) -> int:
	var n := 0
	for s in LIST:
		if points >= int(s["cost"]):
			n += 1
	return n

static func is_unlocked(i: int, points: int) -> bool:
	return points >= int(get_skin(i)["cost"])

## Multiplicateurs du skin, appliqués à la remise à zéro du mech :
##   hp, damage : blindage max et dégâts des obus ;
##   cooldown   : recharges du dash et de l'onde (plus bas = plus court) ;
##   wave       : dégâts de l'onde de choc ;
##   stamina    : régénération de l'endurance.
## Rangs 1 à 10 : +3 % de blindage et de dégâts par rang, compétences
## intactes. Élite (rangs 11 à 20) : +40 % à +130 % de blindage, +37 % à
## +100 % de dégâts, recharges −3 % à −30 %, onde +10 % à +100 %.
static func bonuses(i: int) -> Dictionary:
	if not is_elite(i):
		var k := 0.03 * i
		return {"hp": 1.0 + k, "damage": 1.0 + k, "cooldown": 1.0, "wave": 1.0, "stamina": 1.0}
	var e := i - ELITE_FROM + 1   # 1..10
	return {
		"hp": 1.3 + 0.1 * e,
		"damage": 1.3 + 0.07 * e,
		"cooldown": 1.0 - 0.03 * e,
		"wave": 1.0 + 0.1 * e,
		"stamina": 1.0 + 0.05 * e,
	}

## Résumé des bonus pour le garage, sur quelques lignes.
static func describe_bonuses(i: int) -> String:
	var b := bonuses(i)
	if i == 0:
		return "Blindage 100 · dégâts 12 · le mech de la v2"
	var lines := PackedStringArray()
	lines.append("Blindage %d (+%d %%)  ·  dégâts %.1f (+%d %%)" % [
		roundi(100.0 * b["hp"]), roundi((b["hp"] - 1.0) * 100.0),
		12.0 * b["damage"], roundi((b["damage"] - 1.0) * 100.0)])
	if is_elite(i):
		lines.append("Recharges −%d %%  ·  onde +%d %%  ·  endurance +%d %%" % [
			roundi((1.0 - b["cooldown"]) * 100.0), roundi((b["wave"] - 1.0) * 100.0),
			roundi((b["stamina"] - 1.0) * 100.0)])
	return "\n".join(lines)
