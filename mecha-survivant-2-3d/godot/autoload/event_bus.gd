extends Node
## Signaux globaux, comme dans la v2 : chaque système émet ou écoute ici sans
## connaître les autres. Les positions sont des Vector3 du monde.

signal wave_started(wave: int)
signal wave_cleared(wave: int)
signal enemy_died(position: Vector3, color: Color, size: float)
signal player_stats_changed()
signal player_hurt()
signal player_died()
signal upgrade_taken(id: String)
signal screen_shake_requested(amount: float)
signal float_text_requested(position: Vector3, text: String, color: Color)

## Un ennemi vient de tomber, pour le compte des points de skin (`Progress`).
signal enemy_killed(type_id: String, is_boss: bool)
## Un boss vient de tomber : conclut sa vague (`WaveManager`).
signal boss_defeated()
## Le Titan de la Mort n'est qu'un leurre à 1 PV : sa mort ne compte pas comme
## `boss_defeated`, elle déclenche la réplique qui révèle le vrai combat.
signal titan_decoy_defeated()
## Réplique pausée (`DialogueBox`) et sa fermeture.
signal dialogue_requested(speaker: String, text: String)
signal dialogue_finished()
## Gemme lâchée par le Destructeur d'univers : la ramasser termine le jeu.
signal golden_gem_collected()
## Le Cristal, entraînement d'après-jeu, est détruit.
signal crystal_destroyed()
