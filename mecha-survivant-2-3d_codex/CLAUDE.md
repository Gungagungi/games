# CLAUDE.md

Guidance pour Claude Code sur `mecha-survivant-2-3d/`.

## Ce que c'est

**Mecha Survivant 2 porté en 3D**, caméra à l'épaule du mech. Ce n'est plus un
essai : c'est le jeu de la v2 (`mecha-survivant-2/`), mêmes règles, mêmes
chiffres, rejoué en vue à la troisième personne. Il est parti d'une copie du
prototype `mecha-survivant-3d/` (caméra, visée, tactile, radar), qui reste en
ligne, figé, comme trace de l'essai. La v2 n'est pas touchée.

Le portage est complet :

- la boucle de jeu : le village procédural, les 30 vagues, les six ennemis
  ordinaires, les 8 pouvoirs et l'écran de choix, l'onde de choc, le
  bouclier, l'endurance, l'embrasement, le HUD complet ;
- les boss des vagues : faux Titan et sa réplique (1), Chevalier Géant (5),
  Monstre des Égouts (10), Zombie Titan (15), Boss Galaxie (20), Esclave du
  Destructeur (25), Robot géant mutant (30) ;
- le niveau spécial du Destructeur d'univers (et son raccourci PHASE 5), la
  gemme dorée, et le Cristal d'entraînement qu'elle débloque.

Il y ajoute ce que la v2 n'a pas : **vingt skins de mech** débloqués par des
points (voir « Skins » plus bas).

## Fidélité à la v2

Les règles sont reprises **chiffre pour chiffre** : quand un comportement
diffère, c'est un bug, sauf les écarts listés ici.

- **Échelle** : la v2 compte en pixels, ce jeu en mètres. 16 px = 1 m (une case
  de 32 px = 2 m), dans `Units.PX`. Les stats d'ennemis sont **recopiées en
  pixels** dans `systems/enemy_stats.gd` et converties par `scaled()`, pour
  rester comparables ligne à ligne avec la v2.
- **Obus du mech** : 60 m/s au lieu de 26 (420 px/s). Vu de l'épaule, un obus
  aussi lent ratait tout ce qui bouge. Voir `actors/bullet.gd`.
- **Tireurs** (squelettes, flameling) : ils ne s'arrêtent à portée que s'ils
  **voient** le mech (`Enemy.sees_mech()`). En vue de dessus ce n'était pas
  gênant ; en 3D, un squelette tirant dans un mur bloquait la vague.
- **Embrasement** : appliqué **avant** les dégâts du coup. Dans la v2, l'ordre
  inverse le rendait inopérant : le coup donne au mech une demi-seconde
  d'invulnérabilité, que `ignite()` interprète comme un refus.
- **Apparitions** : hors du champ de la caméra, entre 20 et 46 m (la v2 les
  faisait naître juste hors de l'écran), et 70 ennemis vivants au plus en même
  temps (`WaveManager.MAX_ALIVE`).
- **Revenant** : émergence de 0,6 s au lieu de 20 frames, pour qu'on la voie.
- **Dash** : Maj ou Espace ; à l'arrêt, il part droit devant (au clavier, la
  v2 ne dashait pas sans direction). Le tir est au clic gauche.
- **Boss** : leurs attaques se jouent dans le plan XZ, comme la v2 sur
  l'écran, avec ses chiffres convertis par `PX`. Ce que la v2 tirait au
  hasard « dans la zone visible » (météores du Boss Galaxie, pluie de membres
  du Zombie Titan) tombe dans un disque de 18 à 20 m autour du mech
  (`Boss._random_near_mech`). Le boss entre à 18 m devant le mech (v2 :
  140 px au-dessus). Les tirs de boss ignorent les murs pendant 0,6 s
  (`EnemyProjectile.wall_grace`) : les boss traversent les ruines, leurs
  tirs doivent pouvoir sortir du mur où ils se tiennent.
- **Invocations, robots, potions, gemme** : posés au **centre** de la case
  libre la plus proche (`Boss.free_spot`). `nearest_free()` rend la position
  telle quelle quand sa case est libre, et un ennemi posé au bord d'une case
  chevauche le mur voisin sans plus pouvoir en sortir.
- **Potion de vague** : une potion de soin par vague, posée sur une case
  accessible entre 20 et 46 m du mech, sans limite de durée, sous un drapeau
  qui dépasse des toits (`WaveManager._drop_wave_potion`, `Pickup.flagged`).
  Celle d'avant, si elle traîne, disparaît : une seule à la fois. La v2 n'en
  donnait qu'au niveau du Destructeur.
- **Squelette de feu** : flèche de rayon 3 px au lieu de 5, boule de feu de
  7 px au lieu de 12 (touche comprise). Vus de l'épaule, ces tirs cachaient
  l'écran ; la flèche a maintenant une forme de flèche (`fire_arrow` dans
  `EnemyProjectile`).
- **Skins** : seul le skin 1 a les stats de la v2 ; les autres les modulent
  (voir « Skins »).

## Commandes

- Souris : viser (pointeur verrouillé au premier clic), clic gauche maintenu :
  tirer. ZQSD / WASD / flèches : marcher (touches **physiques**). Maj ou
  Espace : dash. F (ou E) : onde de choc, une fois débloquée. Échap : pause.
  P : retour au menu principal (partie, pause ou écran de pouvoirs ; une
  réplique ouverte avale la touche pour se fermer).
- **Tir automatique**, bascule T ou clic droit (bouton TIR au doigt) : le
  mech tire seul sur l'ennemi sous le réticule, sinon le plus près du réticule
  dans un cône de 12°, sinon le plus proche à moins de 12 m dans n'importe
  quelle direction — toujours un ennemi visible (`main._aim_assist`). Le torse
  se tourne vers la cible. Éteint au départ à la souris (le clic gauche
  maintenu tire toujours, droit sur le réticule), allumé d'office au premier
  toucher.
- Entre deux vagues : clic sur une carte, ou touches 1 / 2 / 3.
- Tactile : glisser à gauche pour marcher, à droite pour tourner la caméra ;
  boutons TIR (bascule du tir automatique), DASH et ONDE en bas à droite.
- Écran-titre : des **boutons** (JOUER, GARAGE, LE DESTRUCTEUR D'UNIVERS,
  PHASE 5, puis ENTRAÎNEMENT : LE CRISTAL une fois débloqué) ; Entrée lance
  une partie. Au-dessus, la liste déroulante NIVEAU (`main._level_picker`)
  choisit la vague de départ de JOUER, de 1 à 30, avec les pouvoirs qu'on
  aurait eus ; une telle partie compte pour les skins, contrairement au
  raccourci de capture `?vague=N`. Un clic ailleurs ne fait rien, ni sur l'écran de fin, qui a
  ses propres boutons. Au doigt, ces boutons passent par l'émulation souris :
  `_touch_input` ignore les touchers sur le titre et la fin.
- Répliques des boss (`ui/dialogue_box.gd`) : le jeu est figé jusqu'au clic,
  au toucher ou à une touche (pas avant 0,4 s, pour qu'un tir en cours ne la
  referme pas). Sous le pilote de `?demo`, elle se referme seule après 2,5 s.

## Outillage

Même modèle que la v2 (voir `mecha-survivant-2/CLAUDE.md`) : Godot 4.7.2
installé par `mecha-survivant-2/scripts/install-godot.sh`, export web produit
par `scripts/build.sh` dans `export/`, non versionné, construit par la CI.

```sh
scripts/play.sh            # joue dans Godot (machine avec écran)
scripts/build.sh           # export HTML5 dans export/
scripts/serve.sh [port]    # sert export/ (8123 par défaut)
scripts/check.sh           # quatorze parties accélérées sans écran (≈ 2 à 3 min)
```

Mêmes règles de travail sans éditeur que la v2 : jamais d'`uid=` inventé, les
`.gd.uid` et `.import` générés par Godot sont versionnés, et le cache des
`class_name` se rafraîchit par `ensure_import()` (`scripts/godot-env.sh`).

## Vérification

`scripts/check.sh` lance quatorze parties en mode smoke (`-- --smoke`) : le
mech y est en pilote automatique (il vise l'ennemi visible le plus proche —
**un boss visible d'abord**, sans quoi il s'acharnait sur les invocations sans
fin —, tourne autour, va chercher par les rues ceux qu'il ne voit pas), les
pouvoirs se choisissent seuls, le temps est ×6, les répliques passent seules
(elles s'impriment).

1. vagues 1 à 4 (le faux Titan et sa réplique) ;
2. vagues 12 et 13 (avec les pouvoirs qu'on aurait eus) ;
3. vagues 29 et 30, Robot géant mutant jusqu'à la victoire ;
4. dès la vague 22 avec `--mortal` : le mech n'est plus immortel, la partie
   s'arrête à sa destruction. C'est la seule qui passe par les dégâts subis,
   l'embrasement jusqu'au bout et la mort ;
5. vagues 8 et 9 avec `--auto-fire` : le pilote marche et oriente la caméra
   mais ne tire plus, c'est le tir automatique du joueur qui tire ;
6. à 10. un boss par partie : vagues 5, 10, 15, 20 et 25 ;
11. `--destroyer` : le Destructeur d'univers complet, jusqu'à la gemme ;
12. `--destroyer --destroyer-final` : son raccourci PHASE 5 ;
13. `--crystal` : le Cristal ;
14. vagues 4 et 5 avec `--skin=20` : stats et trait du dernier skin.

Chaque partie finit par `[smoke] OK` ; `[smoke] ÉCHEC` signale une partie qui
ne se conclut pas dans le temps alloué (150 s de jeu par vague, 300 de plus
par vague de boss, 900 pour le niveau spécial), suivi de la liste des
ennemis restants (distance, visible ou caché, case accessible ou non) : c'est
ainsi qu'on a trouvé les revenants coincés dans les murs. Toutes les 10 s, la
sortie donne aussi l'état du boss. Le script sort alors en erreur. Options :
`--wave=N`, `--waves=K`, `--mortal`, `--auto-fire`, `--destroyer`,
`--destroyer-final`, `--crystal`, `--skin=N`. Le smoke n'écrit jamais la
progression.

Pour le rendu, `tools/` (racine du dépôt) pilote un Chromium headless, avec
`--no-step` obligatoire comme pour la v2 :

```sh
scripts/serve.sh 8137 &
node tools/capture.js "http://localhost:8137/index.html?demo&vague=12" tools/shots/3d.png --wait 45000 --no-step
node tools/capture.js "http://localhost:8137/index.html?galerie&vague=7" tools/shots/galerie.png --wait 15000 --no-step
```

- `?demo` : le pilote automatique, à l'écran, sans clic ;
- `?vague=N` : commence à la vague N, avec les pouvoirs correspondants ;
- `?galerie` : les six ennemis alignés et figés, mech caché — pour juger les
  silhouettes ; `?galerie&boss` : les neuf boss ;
- `?garage` : ouvre le garage sur l'écran-titre ; `?skin=N` équipe le skin N
  le temps de la page (aperçu, sans le débloquer ni l'enregistrer).

Chromium headless rend la 3D en logiciel, à quelques images par seconde : le
temps de jeu y avance lentement (« 0 détruits » après 45 s n'est pas un bug),
c'est le smoke qui juge le déroulement.

## Architecture

Tout est construit en code ; `scenes/main.tscn` ne contient que le nœud racine.
Le découpage suit celui de la v2.

- `autoload/` — `EventBus` (signaux transverses), `GameState` (vague, tier,
  `running`, smoke, tactile), `AudioManager`, `UpgradeManager` (les 8
  pouvoirs). `GameState.running` garde **tout** ce qui bouge : le passer à
  faux suffit à figer le jeu (pause, écran de pouvoirs).
- `scenes/main.gd` — états (titre, jeu, choix, pause, fin), entrées souris et
  tactiles, séparation de la horde, onde de choc, pilote automatique, smoke.
- `scenes/camera_rig.gd` — caméra à l'épaule droite, **recul anti-mur** (elle
  s'avance quand un mur se glisse entre elle et le mech) et rayon de visée.
- `world/village.gd` — le niveau. **Génération reprise case pour case de
  `mecha-survivant-2/godot/scenes/level.gd`** ; requêtes en mètres sur le plan
  XZ : `move_circle`, `flow_dir` (champ de distances BFS vers le mech),
  `seek_dir` (second champ, pour le pilote), `blocks_point` / `segment_hit`
  (la hauteur compte : une balle passe au-dessus d'une tombe, pas d'un mur),
  `spawn_point`, `line_clear`.
- `world/village_builder.gd` — le rendu du village : murs fusionnés en un
  maillage par tronçon de 16 × 16 cases (sans faces cachées), sol peint par
  `ground.gdshader` qui lit la nature des cases dans une petite texture,
  obstacles et décor en `MultiMesh`, lanternes et braseros.
- `actors/mech.gd` — le mech (`Mech`) : stats de la v2, dash, bouclier,
  embrasement, salve en éventail, et son modèle en primitives.
- `actors/enemy.gd` — base des ennemis : `_behaviour()` et `_build_body()` par
  variante, `is_damage_immune()` point de passage unique de l'immunité, corps
  touché comme une capsule verticale. Les six variantes sont dans
  `actors/enemies/`.
- `actors/boss.gd` — base des boss (`Boss`, qui étend `Enemy`) : phases (la
  barre repart à plein, les multiplicateurs montent), **ligne droite à
  travers les murs**, `_keep_range`, `_shoot_dir`, `_telegraph_strike`,
  `_summon`. Les points d'où partent les attaques (visière, symbole, main)
  sont des **ancrages** dans le repère du corps, placés dans le monde par
  `anchor_point()`. Les neuf boss sont dans `actors/bosses/`, le petit robot
  du Destructeur dans `actors/enemies/destroyer_robot.gd` (sans entrée dans
  `EnemyStats.DEFS`, sinon il apparaîtrait dans les vagues).
- `fx/` — attaques de boss : `telegraph.gd` (zone annoncée au sol),
  `laser_beam.gd`, `chain_flail.gd`, `lightning_arc.gd`, `homing_missile.gd`,
  `wrist_blade.gd`, `ground_hazard.gd`, `blast.gd` (explosion visuelle), et
  `pickup.gd` (potion de soin et gemme dorée). Comme dans la v2, ils
  **survivent au boss** : les closures des télégraphes ne capturent que des
  valeurs, jamais le boss ni le mech, et un boss mort retire ses attaques en
  cours (`Boss._clear_attacks`). Tous trouvent le mech par `Mech.find()`.
- `actors/bullet.gd`, `actors/enemy_projectile.gd` — projectiles, segments
  testés contre les corps puis contre le village.
- `systems/wave_manager.gd`, `systems/enemy_stats.gd`, `systems/units.gd`.
- `ui/hud.gd` (tout en `_draw()` : barres, compétences, radar, tactile, voiles,
  barre du boss en haut, points), `ui/upgrade_screen.gd`, `ui/dialogue_box.gd`
  (répliques), `ui/garage.gd` (skins). Les icônes viennent de `assets/ui/ui_upgrades.png`,
  copiée de la v2.

Pièges propres à la 3D en rendu **Compatibility** (celui du web) :

- un objet ne reçoit que quelques lumières : d'où les maillages découpés en
  tronçons, et **pas de lumière par ennemi** (une horde de flamelings
  multiplierait les passes d'éclairage) ;
- l'émulation souris des doigts est active (elle fait marcher les cartes de
  pouvoirs) : en jeu, `main.gd` ignore les clics émulés
  (`InputEvent.DEVICE_ID_EMULATION`), sinon chaque toucher tirerait.

Les actions clavier sont déclarées dans `main._setup_input()`, pas dans
`project.godot`.

## Les vagues de boss et la fin

`WaveManager.BOSS_BY_WAVE` donne le boss des vagues 1, 5, 10…, 30. Le boss y
vient seul (ses invocations mises à part) ; `_boss_alive` fait que seule sa
défaite (`EventBus.boss_defeated`) conclut la vague, puis la fin des renforts
restants. Les comportements sont ceux de la v2, attaque par attaque (voir
`mecha-survivant-2/CLAUDE.md`) ; trois cas à connaître :

- **le faux Titan** (vague 1) n'a qu'1 PV ; sa mort émet
  `titan_decoy_defeated`, relayé en réplique par `WaveManager`, et la vague
  se conclut ensuite normalement ;
- **le Robot géant mutant** (vague 30) : `boss_defeated` attend la fermeture
  de sa réplique d'adieu (`dialogue_finished`), sinon l'écran de victoire
  passerait dessous. La connexion précède l'émission : en smoke, la réplique
  se referme dans l'appel même ;
- **une réplique peut s'ouvrir par-dessus l'écran de pouvoirs** (l'Esclave
  meurt, sa vague se conclut, puis il parle) : `DialogueBox` rend à la
  fermeture l'état de `GameState.running` qu'il a trouvé à l'ouverture.

Après la vague 30, l'écran de victoire propose d'affronter le Destructeur.
Le niveau spécial (`_start_game("destroyer")`, aussi depuis le titre) se
joue avec les pouvoirs et le tier d'une partie menée à la vague 30 ;
`GameState.special_level` coupe la conclusion de vague. Sa gemme dorée
termine le jeu et débloque le Cristal (`Progress.unlock_crystal()`).

Après la cinquième phase, le Destructeur poursuit le mech dans un laboratoire
de six secteurs reliés par des sas alternés (`world/destroyer_lab.gd`). Il
suit les passages à 88 % de la vitesse de marche de base du mech, qui sert
aussi de limite dans le laboratoire pour garder le rythme de la poursuite.
Le dash reste disponible. L’extraction
s’ouvre après 60 s de jeu et se déclenche en atteignant la balise du dernier
secteur. Le mech revient alors sur la place de la ville pour la cinématique
du tir laser et de la gemme. Le raccourci PHASE 5 emprunte la même poursuite.

## Skins

`systems/skins.gd` (`Skins.LIST`) : vingt skins, chacun avec un seuil de
points (`cost`), ses couleurs, ses pièces de modèle (`parts` : plaques,
canons rotatifs, lance-missiles, crête, ailerons, halo…) et, pour les dix
derniers, un trait. Les points (`Skins.POINTS`) : boss 20, revenant 15,
squelette de feu et ombre 10, squelette, zombie, flameling et robot 5.

- Les points **s'additionnent et ne se dépensent pas** : un skin est débloqué
  dès que le total atteint son seuil. Une partie complète en rapporte
  environ 8 000 ; les seuils vont de 100 à 10 000 (le plus cher), soit les
  dix premiers dans la première partie, les vingt en un peu plus d'une.
- **Rangs 1 à 10** : +3 % de blindage et de dégâts par rang. **Élite (11 à
  20)** : +40 à +130 % de blindage, +37 à +100 % de dégâts, recharges du dash
  et de l'onde −3 à −30 %, onde +10 à +100 %, endurance +5 à +50 %, plus un
  trait propre (`Mech.apply_skin_stats`). Le skin 1 est le mech de la v2.
- Ne comptent ni le pilote automatique (smoke, `?demo`) ni un départ de
  capture `?vague=N` (`main.counts_points()`). Les robots retirés à la mort
  du Destructeur ne rapportent rien.
- `autoload/progress.gd` (`Progress`) garde points, skin équipé et Cristal
  dans `user://progression.cfg` (IndexedDB sur le web). Les points
  s'ajoutent en mémoire et ne s'écrivent qu'aux moments calmes (fin de
  vague, fin de partie, retour au titre, changement de skin, et toutes les
  20 s) : une écriture IndexedDB par mort de la horde coûterait cher.
- Le garage (`ui/garage.gd`) : panneau à gauche, et le mech du titre à
  droite (la caméra passe de l'épaule droite à la gauche,
  `CameraRig.lateral_target`), qui porte le skin sélectionné. Un skin
  verrouillé s'y montre en silhouette noire. `Mech.apply_skin()` reconstruit
  le modèle.
