#!/usr/bin/env bash
# Non-régression sans écran : parties accélérées en mode smoke (mech
# immortel qui vise, se déplace et tire tout seul, pouvoirs choisis seuls).
#   1. vagues 1 à 4 : le faux Titan et sa réplique, les premiers ennemis ;
#   2. vagues 12 et 13 : tous les types, une douzaine de pouvoirs ;
#   3. vagues 29 et 30 : la fin, Robot géant mutant jusqu'à la victoire ;
#   4. dès la vague 22, mech mortel : jusqu'à sa destruction (dégâts,
#      embrasement, bouclier et mort, que les parties immortelles ne voient
#      pas ; l'Esclave de la vague 25 s'il y arrive) ;
#   5. vagues 8 et 9 en tir automatique : le pilote ne tire plus, c'est la
#      bascule du joueur (assistance de visée) qui fait tout le travail ;
#   6. à 10. un boss chacune : Chevalier Géant (5), Monstre des Égouts (10),
#      Zombie Titan (15), Boss Galaxie (20), Esclave du Destructeur (25) ;
#   11. le niveau spécial, Destructeur d'univers complet, jusqu'à la gemme ;
#   12. son raccourci PHASE 5 ;
#   13. l'entraînement contre le Cristal ;
#   14. vagues 4 et 5 avec le dernier skin (Oméga) : stats et trait d'élite.
# Chaque partie se conclut par « [smoke] OK » ou « [smoke] ÉCHEC » (temps de
# jeu dépassé : un ennemi qu'on ne peut plus atteindre, une vague bloquée).
# Toute erreur GDScript apparaît dans la sortie. Code de sortie non nul si une
# partie échoue.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/godot-env.sh"
ensure_import
status=0
run() {
  echo "=== smoke $*"
  "$GODOT" --headless --path "$ROOT/godot" -- --smoke "$@" 2>&1 | grep -Ev '^Godot Engine|^$'
  [ "${PIPESTATUS[0]}" -eq 0 ] || status=1
}
run
run --wave=12 --waves=2
run --wave=29 --waves=2
run --wave=22 --waves=8 --mortal
run --wave=8 --waves=2 --auto-fire
for w in 5 10 15 20 25; do run --wave=$w --waves=1; done
run --destroyer
run --destroyer --destroyer-final
run --crystal
run --wave=4 --waves=2 --skin=20
exit "$status"
