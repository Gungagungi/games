# Mecha Survivant 2 · 3D — Éclipse

![Le Destructeur sur la place centrale](apercus/destructeur.png)

La ville passe de la nuit au plein jour en cinq minutes puis revient à la nuit en cinq minutes.

![La ville de jour](apercus/jour.png)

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

## Piloter dans Éclipse

Au lancement, choisissez la vue extérieure ou le cockpit panoramique. Les deux conservent le même champ de vision. Dans le cockpit, **C** libère ou reprend le pointeur. Dans les deux vues, **Y** éjecte le pilote. Le bouton noir du cockpit fait de même. Le pilote de la cinématique finale continue à pied avec 20 PV et un pistolet laser. Les autres boutons sont décoratifs. Sur écran tactile, touchez directement le bouton noir pour l’activer.

![Cockpit dans Chromium](apercus/cockpit.png)

Chaque partie commence avec des bâtiments intacts. Seules la charge du Chevalier Géant et la ruée du Destructeur ouvrent des brèches. L’enceinte extérieure délimite la carte.

Lorsque le Destructeur perd sa dernière barre, suivez la flèche et la distance jusqu’au rayon doré. La fin se déclenche automatiquement. Le Cristal reste accessible depuis le menu après la victoire.

La réplique de victoire est générée localement avec [Piper et le modèle français Siwis medium](https://huggingface.co/rhasspy/piper-voices/blob/main/fr/fr_FR/siwis/medium/MODEL_CARD), à partir du [corpus SIWIS](https://datashare.is.ed.ac.uk/handle/10283/2353) sous [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Pour la fin du Destructeur, un vocodeur donne à cette réplique un timbre masculin robotique (`victoire_robot.wav`). Les succès du mode Robot conservent la voix originale (`victoire.wav`).

Sous Linux, `./scripts/check-eclipse.sh` vérifie les commandes, les collisions, les deux charges, les deux fins et la sauvegarde dans un dossier temporaire.

## Mode Robot

La ville mesure désormais 288 × 176 m. Après la victoire sur le Robot géant mutant de la vague 30, choisissez **Mode Robot** sur l’écran de victoire ou **Robot** au menu principal.

Les humanoïdes sortent des fenêtres sans fin. Ils frappent au contact et tirent au laser. Les trois succès sont indépendants et ne mettent pas fin au combat.

- **La guerre des robots** — Détruisez 100 robots dans la même partie.
- **La statue** — Utilisez E, F ou le bouton ONDE près de la statue pour faire descendre le rayon jaune.
- **10 robots dorés** — Détruisez 10 humanoïdes lumineux jaunes dans la même partie. Ils comptent aussi pour les 100 robots.

Les succès restent enregistrés.
