# Mecha Survivant 2 · 3D — Éclipse

![Le Titan de la Mort dans le village au crépuscule](apercus/village.png)

## Jouer

Avec Godot 4.7, lancez `./scripts/play.sh` depuis ce dossier.

Pour jouer dans un navigateur, lancez `./scripts/serve.sh`, puis ouvrez [le jeu en local](http://localhost:8123). Après une modification des sources, relancez `./scripts/build.sh` pour actualiser la version web.

La version native conserve le nom du projet original et partage sa sauvegarde locale. Le navigateur conserve sa propre progression par origine.

## Commandes

- ZQSD ou WASD pour marcher, souris pour viser, clic gauche pour tirer.
- Maj ou Espace pour le dash, F pour l’onde de choc une fois débloquée.
- T ou clic droit pour le tir automatique, Échap pour la pause et P pour le menu.
- Sur écran tactile, faites glisser le doigt à gauche pour marcher et à droite pour viser.

## Décors et interface

Le ciel et les montagnes sont calculés dans `godot/world/eclipse.gdshader`. La palette des boutons se trouve dans `godot/ui/palette.gd`. Les couleurs des nouvelles pièces du mécha suivent le skin équipé.

Les scénarios de vérification se lancent avec `./scripts/check.sh`.

![Menu avec le skin Éclaireur](apercus/menu.png)
