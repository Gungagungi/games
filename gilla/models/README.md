# Modèles des monstres

Modèles et textures de GILLA VR publiés par [gillaassetripper](https://sketchfab.com/gillaassetripper) sur Sketchfab sous [licence CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

- [Monster_ Mannequin Gilla](https://sketchfab.com/3d-models/monster--mannequin-gilla-23080cc7dad844039e13ed52394bee0b) dans `mannequin.js`
- [Monster_ Weaver Gilla](https://sketchfab.com/3d-models/monster--weaver-gilla-2c40a9639310446ea02d6bf9fe3dfe7b) dans `spider.js`
- [Monster_Skull](https://sketchfab.com/3d-models/monster-skull-3eac81982b284e1e8932810d95808ac0) dans `ape.js`
- [Monster_ Stare3 Gilla](https://sketchfab.com/3d-models/monster--stare3-gilla-bf7e527121004cc4a3cba19a75bbeee9) dans `baby.js`
- [Monster_ Angel Gilla](https://sketchfab.com/3d-models/monster--angel-gilla-c9b5ef231266485fa919a27196d510dd) dans `angel.js`
- [Monster_ Pickaxe Gilla](https://sketchfab.com/3d-models/monster--pickaxe-gilla-f9186ea0d73f412f90aa17d8632027a9) dans `miner.js`
- [Monster_ Grinner Gilla](https://sketchfab.com/3d-models/monster--grinner-gilla-fdbf82dd941e415daad73e9773e99071) dans `griner.js`

## Adaptations pour le jeu

Les fichiers JavaScript générés embarquent le maillage indexé, les coordonnées UV, les influences des os, les poses et la texture de couleur en WebP (1 024 pixels maximum). Le chargement fonctionne aussi en ouvrant directement `index.html`. Les normales proviennent du maillage. Les cartes de normales séparées ne sont pas utilisées.

Les animations Idle, Walk, Run et Kill sont échantillonnées à environ 18 poses par seconde et interpolées dans `monsters.js`. Les matrices affines sont enregistrées par lignes après les trois coordonnées de la tête. Les coordonnées et matrices sont codées en entiers signés de 16 bits avec 12 bits fractionnaires. Les indices des triangles sont des entiers non signés de 16 bits. Le rendu adapte la luminosité, la taille et le cadrage aux scènes du jeu.
