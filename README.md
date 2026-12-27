# games

Collection de petits jeux navigateur — un dossier par jeu. Les jeux HTML/CSS/JS s’ouvrent directement dans un navigateur. Les jeux Godot, dont God Survival, sont exportés en WebAssembly.

**Jouer en ligne : https://jeux.lambertdeharosanchez.com/**

| Jeu | Lancer | Description |
| --- | --- | --- |
| **God Survival** | [en ligne](https://jeux.lambertdeharosanchez.com/god-survival/) | Action 3D à l’épée, 50 arènes et 10 boss. Les points gagnés se dépensent pour faire évoluer l’ange sur le podium. [Projet Godot 4](god-survival/). |
| **Gilla** | [Jouer](gilla/index.html) | Horreur 3D dans des salles de béton, une mine et les Backrooms. Explorez en solo ou affrontez le Griner en jeu désigné avec des bots. |
| **Arcade Lab** | [Démos](arcade-lab/index.html) | Course 2D (PixiJS), rebonds (Matter.js) et vol 3D (Three.js). |
| **Pong** | [`pong/index.html`](pong/index.html) | Le classique, en solo contre l'ordinateur ou à deux en local. |
| **Le Siège** | [`siege-trebuchet/index.html`](siege-trebuchet/index.html) | Simulateur de trébuchet pour enfants (9 ans et plus) : contrepoids, bras, angle et projectile à régler pour faire tomber les drapeaux de trois châteaux. Après chaque tir, une explication relie le réglage changé au résultat. Bac à sable avec distance, vent et gravité (Terre, Mars, Lune). Étoiles conservées en `localStorage`. |
| **Mecha Survivant** | [`mecha-survivant/index.html`](mecha-survivant/index.html) | Survie/roguelite en Canvas 2D : vagues d'ennemis (morts-vivants, créatures de l'ombre, mobs de feu), un pouvoir à choisir entre chaque vague, un boss toutes les 5 vagues. |
| **Mecha Survivant 2** | [en ligne](https://jeux.lambertdeharosanchez.com/mecha-survivant-2/) | Les mêmes mécaniques, refondues sous Godot 4 : rendu pixel art et bande-son en fichiers. Ne s'ouvre pas en `file://` — voir [`mecha-survivant-2/`](mecha-survivant-2/). |
| **Mecha Survivant 3** | [en ligne](https://jeux.lambertdeharosanchez.com/mecha-survivant-3/) | Le jeu de la v2 (même code de départ), avec le mech et les monstres redessinés d'après le pack libre Dungeon Crawl Stone Soup et davantage de retours d'impact. Même outillage Godot que la v2 — voir [`mecha-survivant-3/`](mecha-survivant-3/). |
| **Mecha Survivant 3D** (prototype) | [en ligne](https://jeux.lambertdeharosanchez.com/mecha-survivant-3d/) | Essai de vue à la troisième personne pour Mecha Survivant 2 : arène 3D, mech qui vise à la souris, trois sortes de morts-vivants, radar pour ce qui arrive dans le dos. Godot 4, même outillage que la v2 — voir [`mecha-survivant-3d/`](mecha-survivant-3d/). |
| **Mecha Survivant 2 · 3D** | [en ligne](https://jeux.lambertdeharosanchez.com/mecha-survivant-2-3d/) | Mecha Survivant 2 en 3D, caméra à l'épaule du mech : le village en ruine régénéré à chaque partie, les trente vagues, les six sortes d'ennemis et les huit pouvoirs de la v2, un radar pour ce qui arrive dans le dos. Les neuf boss de la v2, jusqu'au Destructeur d'univers et au Cristal, et vingt skins de mech à débloquer avec les points gagnés en détruisant des ennemis. Tout est modélisé en code. Godot 4, même outillage que la v2 — voir [`mecha-survivant-2-3d/`](mecha-survivant-2-3d/). |
| **Mecha Survivant 2 · 3D Éclipse** | [en ligne](https://jeux.lambertdeharosanchez.com/mecha-survivant-2-3d_codex/) | [Édition Éclipse](mecha-survivant-2-3d_codex/) avec un village au crépuscule, des méchas redessinés et les mêmes règles. |
| **Hell's Survivant** | [`hells-survivant/index.html`](hells-survivant/index.html) | Roguelite en Canvas 2D contre des vagues démoniaques avec boss élémentaires ; boutique entre les parties (épée, armure) dont la progression est conservée en `localStorage`. |
| **Hell's Survivant 2** | [en ligne](https://jeux.lambertdeharosanchez.com/hells-survivant-2/) | Les mêmes mécaniques, refondues sous Godot 4 dans un style pixel art façon Heroes of Might and Magic 2 : sprites Dungeon Crawl (CC0), éclairage, auras d'éléments, héros dont l'équipement se voit. Ne s'ouvre pas en `file://` — voir [`hells-survivant-2/`](hells-survivant-2/). |
| **Hell's Survivant 2 · Citadelle** | [en ligne](https://jeux.lambertdeharosanchez.com/hells-survivant-2_codex/) | Variante visuelle avec une forteresse au crépuscule, des braises animées et une arène gravée. [Sources](hells-survivant-2_codex/). |

Chaque jeu s'ouvre directement dans un navigateur. Si `file://` pose problème (selon le navigateur), servir le dossier en local, par exemple avec `python3 -m http.server`.

> Mecha Survivant est un fichier HTML unique et autoportant. Les itérations qui l'ont précédé sont figées dans [`mecha-survivant/archives/`](mecha-survivant/archives/). La v1 reste en place : la v2 est un jeu à part, pas un remplacement.
>
> Mecha Survivant 2 fait exception à tout ce qui précède : ses sources Godot sont dans [`mecha-survivant-2/godot/`](mecha-survivant-2/godot/), le jeu jouable est produit par `mecha-survivant-2/scripts/build.sh` et n'est pas versionné. Le plus simple pour y jouer est `mecha-survivant-2/scripts/install-godot.sh` puis `mecha-survivant-2/scripts/play.sh`, qui le lance directement dans Godot. Pour tester la version web, `scripts/build.sh` puis `scripts/serve.sh` et <http://localhost:8123> : un export Godot charge son `.pck` et son `.wasm` par requête réseau, il ne s'ouvre donc pas en `file://`.
>
> Mecha Survivant 3, les deux Mecha Survivant 3D et Hell's Survivant 2 suivent exactement le même modèle, dans [`mecha-survivant-3/`](mecha-survivant-3/), [`mecha-survivant-3d/`](mecha-survivant-3d/) et [`mecha-survivant-2-3d/`](mecha-survivant-2-3d/) pour les Mecha. Hell's Survivant 2 est dans [`hells-survivant-2/`](hells-survivant-2/) : `scripts/play.sh` pour jouer dans Godot, `scripts/build.sh` puis `scripts/serve.sh` pour la version web (Godot s'installe via `mecha-survivant-2/scripts/install-godot.sh`, la version est commune).

## Développement

Les jeux n'ont besoin de rien : ouvrir le fichier HTML suffit. Pour les inspecter sur une machine sans écran, [`tools/`](tools/) capture un jeu dans un Chromium headless, image par image si besoin — voir [`tools/README.md`](tools/README.md).

## Mise en ligne

Le site est publié sur GitHub Pages par [`.github/workflows/deploy-pages.yml`](.github/workflows/deploy-pages.yml), à chaque poussée sur `main`. Le dépôt est publié tel quel — `index.html` à la racine sert de portail vers les jeux — après une seule étape de construction : les exports web des jeux Godot, dont God Survival, produits par la CI. Il est servi sur le domaine personnalisé `jeux.lambertdeharosanchez.com`, déclaré dans les réglages Pages du dépôt.
