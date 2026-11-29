# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Aperçu du dépôt

Collection de petits jeux navigateur, chacun dans son propre dossier à la racine. Chaque jeu est autonome : HTML/CSS/JS pur, sans dépendance externe ni étape de build.

## Lancer un jeu

Chaque jeu s'ouvre directement dans un navigateur, sans build (ouvrir `index.html`, ou servir le dossier en local si `file://` pose problème).

Pas de commande de build, de lint ou de test — la vérification se fait manuellement dans le navigateur (interagir avec le jeu, vérifier `console --errors` s'il y a un outil de type chromium-cli disponible).

## Vérification visuelle

Il n'y a ni test ni lint, mais `tools/` permet de regarder un jeu tourner sans écran (Chromium headless piloté par puppeteer-core) :

```sh
sudo apt install chromium && (cd tools && npm install)   # une fois
node tools/capture.js <jeu.html> <sortie.png>
```

La sortie remonte aussi les erreurs de console de la page. Pour un effet qui ne dure que quelques frames (un projectile rapide), `--frames N` et les scénarios de `tools/scenarios/` pilotent la boucle **image par image**. Voir `tools/README.md`.

C'est de l'outillage de développement : les jeux n'en dépendent pas et restent sans dépendance.

Les jeux Godot ont en plus leur propre `scripts/check.sh`, qui joue plusieurs parties
accélérées sans écran (mode smoke). Il n'assert rien : c'est la sortie qui se lit. Voir
leur `CLAUDE.md`.

`TESTS.md` est un document d'analyse — état de la couverture et pistes pour transformer
`capture.js` et `check.sh` en vérifications qui échouent seules. **Rien de ce qu'il décrit
n'est implémenté** : ne pas le lire comme une description de l'existant.

## Publication

`.github/workflows/deploy-pages.yml` publie le dépôt sur GitHub Pages à chaque push sur
`main`. Les jeux purs partent tels quels ; les projets Godot sont **exportés dans le
workflow** plutôt que versionnés (39 Mo de wasm par build). La variable `GODOT_VERSION` du
workflow doit rester alignée sur la version fixée dans
`mecha-survivant-2/scripts/install-godot.sh` — sinon la CI construit avec un moteur autre
que celui du poste local.

Le site est servi sur le domaine personnalisé `jeux.lambertdeharosanchez.com` (l'ancienne
adresse `gungagungi.github.io/games/` y redirige). Le domaine est déclaré dans les
réglages Pages du dépôt, pas par un fichier `CNAME` : avec un déploiement par workflow,
GitHub ignore ce fichier. Côté DNS, un `CNAME jeux → gungagungi.github.io` chez
Cloudflare, en « DNS uniquement » pour que GitHub émette lui-même le certificat. Le
portfolio (`~/dev/pro/portfolio`) renvoie vers ce domaine depuis sa section « Jeux » : un
nouveau jeu doit aussi y être ajouté.

`mecha-survivant-2` et `hells-survivant-2` sont aussi joignables sur l'adresse IP nue du VPS
(`https://<ip>/<jeu>/`), relayés depuis Pages par le Caddy de Fretline
(`~/dev/pro/music-website`, variable `GAMES_IP_ADDRESS`) : renommer ou déplacer l'un de
ces dossiers casse ce relais, dont la liste des jeux est écrite en dur dans le `Caddyfile`.

## Architecture

- Exception assumée : `mecha-survivant-2/`, `mecha-survivant-3/`, `mecha-survivant-3d/`, `mecha-survivant-2-3d/` et `hells-survivant-2/` ne sont pas du HTML/JS pur mais des projets **Godot 4** exportés en WebAssembly. Ils ont une étape de build (`scripts/build.sh`), leur jeu jouable n'est pas versionné (la CI le construit), et ils ne s'ouvrent pas en `file://` — voir leur `CLAUDE.md`. Ce sont les seuls jeux du dépôt dans ce cas ; ils partagent la même version de Godot, installée par `mecha-survivant-2/scripts/install-godot.sh`.
- `mecha-survivant-3/` est parti d'une copie de `mecha-survivant-2/` (même code, mêmes mécaniques) pour une refonte visuelle du mech et des monstres. Les deux évoluent désormais séparément : un correctif de gameplay de la v2 n'atteint pas la v3 tout seul. Son `scripts/install-godot.sh` est une copie : garder sa version alignée elle aussi.
- `mecha-survivant-3d/` est un **prototype** de vue à la troisième personne pour la v2, écrit de zéro en 3D (il ne partage aucun code avec la v2, seulement quelques sons, la musique et la police). La v2 n'est pas touchée. Il reste figé : le jeu complet est `mecha-survivant-2-3d/`.
- `mecha-survivant-2-3d/` est **la v2 portée en 3D** : parti d'une copie du prototype, il reprend les règles et les chiffres de la v2 (génération du village comprise), boss compris, et y ajoute vingt skins de mech débloqués par des points (progression gardée dans `user://progression.cfg`). Un correctif de gameplay de la v2 ne l'atteint pas tout seul ; ses écarts assumés avec la v2 sont listés dans son `CLAUDE.md`.
- Exception assumée : `mecha-survivant/` tient dans un unique `index.html` monolithique (CSS, HTML et JS inline) ; les itérations antérieures dorment dans `mecha-survivant/archives/`. Voir son propre `CLAUDE.md` ; ne pas l'éclater en `style.css` + `game.js` sans demande explicite.
- Chaque nouveau jeu doit suivre la même convention que `pong/` : son propre dossier avec `index.html`, `style.css`, `game.js` (ou équivalent), sans dépendance sur d'autres jeux du dépôt.
- `hells-survivant/` suit cette convention standard (roguelite avec progression persistante en `localStorage`). Sa refonte visuelle `hells-survivant-2/` (Godot) le laisse intact et jouable : ce n'est pas un remplacement.
- Un nouveau jeu doit aussi être ajouté au tableau de `README.md`, au portail `index.html` et à la section « Jeux » du portfolio (`~/dev/pro/portfolio/site/index.html`) — sinon il reste jouable mais invisible depuis le site publié.
- `pong/game.js` illustre le patron à réutiliser pour un jeu basé sur Canvas 2D :
  - État du jeu dans des objets simples (`player`, `opponent`, `ball`) plutôt que des classes.
  - Contrôles clavier via une map `keysPressed` peuplée par les listeners `keydown`/`keyup`, lue à chaque frame (pas de logique dans les handlers eux-mêmes).
  - Boucle de jeu unique pilotée par `requestAnimationFrame` (`loop()`), qui enchaîne update (mouvement, collisions, score) puis rendu (`draw()`).
  - Le rendu redessine l'intégralité du canvas à chaque frame (pas de diffing).
