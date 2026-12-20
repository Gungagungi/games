// Le Siège — simulateur de trébuchet pour enfants.
//
// Toute la simulation se fait en mètres, en kilogrammes et en secondes, avec
// l'axe y vers le haut ; le rendu convertit en pixels au dernier moment.
// Même patron que pong/ : état dans des objets simples, une seule boucle
// requestAnimationFrame qui enchaîne update() puis draw().

const canvas = document.getElementById("gameCanvas");
const ctx = canvas.getContext("2d");
const W = canvas.width;
const H = canvas.height;
const GROUND_PX = H - 46; // hauteur écran du sol « zéro »

// ---------------------------------------------------------------------------
// Données
// ---------------------------------------------------------------------------

const SACK_KG = 200;        // un sac de pierres du contrepoids
const SHORT_ARM = 1.5;      // côté court du bras (où pend le contrepoids), m
const BEAM_KG_PER_M = 10;   // masse du bras par mètre de longueur
const BLOCK = 2;            // côté d'un bloc du château, m
const START_ANGLE = 215;    // angle de repos du grand bras (vers l'arrière, en bas), degrés

const AMMO = {
  stone:  { name: "Pierre",  mass: 10, area: 0.016, radius: 0.35, color: "#8d8a84", article: "une pierre" },
  ball:   { name: "Boulet",  mass: 25, area: 0.012, radius: 0.32, color: "#2f3236", article: "un boulet" },
  barrel: { name: "Tonneau", mass: 40, area: 0.2, radius: 0.55, color: "#8a5a2b", article: "un tonneau", splash: true },
};

// windFactor : la force du vent dépend de l'air. Sur la Lune il n'y en a pas.
const WORLDS = {
  earth: { name: "Terre", g: 9.81, windFactor: 1,   sky: ["#7ec4ef", "#d4eefb"], grass: "#6fb04a" },
  mars:  { name: "Mars",  g: 3.71, windFactor: 0.016, sky: ["#d98a5f", "#f3c9a3"], grass: "#b5643a" },
  moon:  { name: "Lune",  g: 1.62, windFactor: 0,   sky: ["#0d1026", "#2a2f55"], grass: "#9b9b9b" },
};

// Matériaux des blocs : résistance en joules (énergie qu'il faut pour les casser).
const MATERIALS = {
  w: { name: "bois",   hp: 1200, fill: "#b07a43", line: "#6e4520" },
  s: { name: "pierre", hp: 3000, fill: "#a7a39a", line: "#615d55" },
  t: { name: "granit", hp: 5000, fill: "#7f7f8c", line: "#45454f" },
};

// Plan des châteaux : une ligne par rangée, du haut vers le bas.
// Minuscule = bloc simple, majuscule = bloc qui porte un drapeau, « . » = vide.
const LEVELS = [
  {
    name: "Le fortin de bois",
    desc: "Une palissade toute proche. Parfait pour apprendre à viser.",
    distance: 40, wind: 0, par: 3,
    map: [
      ".W..W",
      ".w..w",
      "wwwww",
      "wwwww",
    ],
    guards: [2, 3],
    intro: "Défi du levier ! Tire une première fois, puis ajoute un seul sac. La pierre partira-t-elle plus vite ? Compare les deux traces et fais tomber les deux drapeaux.",
  },
  {
    name: "Le château du Baron",
    desc: "Des murs de pierre, des douves et un peu de vent dans le dos.",
    distance: 75, wind: 1.5, par: 4,
    moat: [-9, -2],
    map: [
      "S.....S",
      "s.....s",
      "s.s.s.s",
      "sssssss",
      "sssssss",
      "sssssss",
    ],
    guards: [2, 4],
    intro: "Ce château est plus loin et en pierre, plus solide que le bois. Le vent souffle dans ton dos : il réduit le freinage de l’air.",
  },
  {
    name: "La forteresse de la colline",
    desc: "En granit, perchée sur une colline, avec le vent de face.",
    distance: 110, wind: -2, par: 5,
    hill: { foot: -22, top: -8, height: 8, end: 40 },
    map: [
      "...T...",
      "...t...",
      "T.ttt.T",
      "t.sss.t",
      "tssssst",
      "tssssst",
    ],
    guards: [1, 5],
    intro: "La forteresse est loin, en hauteur, et le vent souffle de face. Il va falloir un trébuchet très puissant… et réfléchir au projectile : le tonneau est large et l’air le freine beaucoup.",
  },
];

const SANDBOX = {
  name: "Bac à sable",
  desc: "Tous les réglages sont libres : vent, distance, et même la gravité de la Lune ou de Mars.",
  sandbox: true,
  distance: 80, wind: 0, par: 0,
  map: LEVELS[1].map,
  guards: [2, 4],
  intro: "Ici, tout est permis ! Change la distance du château, le vent, ou emporte ton trébuchet sur la Lune. Essaie d'abord de deviner ce qui va se passer, puis tire pour vérifier.",
};

const STORAGE_KEY = "siege-trebuchet-stars";

// ---------------------------------------------------------------------------
// État
// ---------------------------------------------------------------------------

const params = { weight: 5, arm: 8, angle: 45, ammo: "stone" };

const game = {
  screen: "menu",
  levelIndex: 0,
  level: null,
  world: "earth",
  wind: 0,
  phase: "aim",      // aim | swing | fail | flight | settle | won
  phaseTime: 0,
  time: 0,
  shots: 0,
  history: [],       // tirs terminés : { params, world, wind, result }
  shotParams: null,  // copie des réglages au moment du tir
  shotResult: null,
  castleX: 0,
  baseY: 0,
  view: { minX: -10, maxX: 60, scale: 10 },
  previewOn: true,
  fireRequested: false,
  winShown: false,
};

const trebuchet = { armAngle: START_ANGLE, swingDelta: 0, omega: 0, released: false };
let projectile = null;
let blocks = [];
let grid = new Map();
let flags = [];
let guards = [];
let particles = [];
let trails = [];         // trajectoires des tirs précédents (3 dernières)
let currentTrail = [];
let landings = [];       // points d'impact affichés au sol
let clouds = [];

// ---------------------------------------------------------------------------
// Physique du trébuchet
// ---------------------------------------------------------------------------

function pivotHeight(arm) { return 0.58 * arm + 0.65; }

// Levier rigide, contrepoids ponctuel et poutre uniforme des deux côtés.
// Le moment statique détermine le sens du départ. Le moment d'inertie
// détermine ensuite l'accélération angulaire.
const rad = Math.PI / 180;
function moments(p) {
  const M = p.weight * SACK_KG, m = AMMO[p.ammo].mass;
  const L = p.arm, l = SHORT_ARM;
  return { drive: M*l, load: m*L + BEAM_KG_PER_M*(L*L-l*l)/2 };
}

function lever(p) {
  const { drive, load } = moments(p);
  const M = p.weight * SACK_KG, m = AMMO[p.ammo].mass;
  const L = p.arm, l = SHORT_ARM;
  const inertia = M*l*l + m*L*L + BEAM_KG_PER_M*(L**3+l**3)/3;
  return (drive - load) / inertia;
}

function canSwing(p) { return lever(p) > 0; }

// Perte nette d'énergie potentielle = énergie de rotation au lâcher.
function launchSpeed(p, g) {
  const rise = Math.cos(p.angle * rad) - Math.sin(START_ANGLE * rad);
  return p.arm * Math.sqrt(2 * g * rise * Math.max(0, lever(p)));
}

function releaseState(p, g) {
  const a = p.angle * Math.PI / 180;
  const phi = a + Math.PI / 2;  // le bout du bras va perpendiculairement au bras
  const v = launchSpeed(p, g);
  return {
    x: p.arm * Math.cos(phi),
    y: pivotHeight(p.arm) + p.arm * Math.sin(phi),
    vx: v * Math.cos(a),
    vy: v * Math.sin(a),
    v,
  };
}

// Traînée quadratique dans l'air en mouvement. Cd × surface en m².
// Les projectiles dessinés sont grossis pour rester visibles.
function advance(p, h) {
  const world = WORLDS[game.world];
  const u = p.vx - game.wind;
  const drag = 0.5 * 1.225 * world.windFactor * p.ammo.area *
    Math.hypot(u, p.vy) / p.ammo.mass;
  const ax = -drag * u, ay = -world.g - drag * p.vy;
  p.x += h * (p.vx + ax*h/2);
  p.y += h * (p.vy + ay*h/2);
  p.vx += ax*h;
  p.vy += ay*h;
}

// ---------------------------------------------------------------------------
// Terrain
// ---------------------------------------------------------------------------

function groundAt(x) {
  const lv = game.level;
  if (!lv) return 0;
  const cx = game.castleX;
  if (lv.moat && x > cx + lv.moat[0] && x < cx + lv.moat[1]) return -2.5;
  if (lv.hill) {
    const h = lv.hill;
    const foot = cx + h.foot, top = cx + h.top, end = cx + h.end;
    if (x <= foot || x >= end + 14) return 0;
    if (x < top) return h.height * (x - foot) / (top - foot);
    if (x <= end) return h.height;
    return h.height * (1 - (x - end) / 14);
  }
  return 0;
}

function inMoat(x) {
  const lv = game.level;
  return lv && lv.moat && x > game.castleX + lv.moat[0] && x < game.castleX + lv.moat[1];
}

// ---------------------------------------------------------------------------
// Château
// ---------------------------------------------------------------------------

const key = (c, r) => c + "," + r;

function buildCastle() {
  const lv = game.level;
  game.castleX = lv.distance;
  game.baseY = groundAt(game.castleX + 0.01);
  blocks = [];
  grid = new Map();
  flags = [];
  const rows = lv.map.length;
  lv.map.forEach((line, i) => {
    const r = rows - 1 - i;
    [...line].forEach((ch, c) => {
      if (ch === ".") return;
      const mat = ch.toLowerCase();
      const b = {
        c, r, mat,
        hp: MATERIALS[mat].hp, maxHp: MATERIALS[mat].hp,
        y: game.baseY + r * BLOCK, vy: 0, falling: false, fallStart: 0,
      };
      blocks.push(b);
      grid.set(key(c, r), b);
      if (ch !== mat) flags.push({ block: b, down: false });
    });
  });
  guards = lv.guards.map(c => ({
    x: game.castleX + c * BLOCK + BLOCK / 2, y: columnTop(c), vy: 0,
    fleeing: false, bubble: 0, gone: false, phase: Math.random() * 6,
  }));
  particles = [];
  const width = lv.map[0].length * BLOCK;
  const minX = -12;
  const maxX = game.castleX + width + 14;
  game.view = { minX, maxX, scale: W / (maxX - minX) };
}

function columnTop(c) {
  let r = 0;
  while (grid.has(key(c, r))) r++;
  return game.baseY + r * BLOCK;
}

function blockX(b) { return game.castleX + b.c * BLOCK; }

function knockFlag(b) {
  for (const f of flags) {
    if (f.block === b && !f.down) {
      f.down = true;
      const x = blockX(b) + BLOCK / 2;
      particles.push({ kind: "flag", x, y: b.y + BLOCK + 1.5, vx: 2 + Math.random() * 2, vy: 4, rot: 0, vr: 3, life: 3 });
    }
  }
}

function destroyBlock(b) {
  const i = blocks.indexOf(b);
  if (i < 0) return;
  blocks.splice(i, 1);
  if (!b.falling) grid.delete(key(b.c, b.r));
  knockFlag(b);
  const m = MATERIALS[b.mat];
  for (let k = 0; k < 9; k++) {
    particles.push({
      kind: "chunk", x: blockX(b) + Math.random() * BLOCK, y: b.y + Math.random() * BLOCK,
      vx: (Math.random() - 0.3) * 9, vy: Math.random() * 8 + 1,
      size: 0.3 + Math.random() * 0.5, color: m.fill, rot: Math.random() * 6, vr: (Math.random() - 0.5) * 10,
      life: 2.5,
    });
  }
  dust(blockX(b) + BLOCK / 2, b.y + BLOCK / 2, 5);
  scareGuards(blockX(b) + BLOCK / 2);
  if (game.shotResult) game.shotResult.destroyed++;
  checkSupport();
}

function damageBlock(b, energy) {
  if (energy >= b.hp) { destroyBlock(b); return true; }
  b.hp -= energy;
  return false;
}

// Tout bloc qui n'a plus rien sous lui se met à tomber.
function checkSupport() {
  let changed = true;
  while (changed) {
    changed = false;
    for (const b of blocks) {
      if (b.falling || b.r === 0) continue;
      if (!grid.has(key(b.c, b.r - 1))) {
        grid.delete(key(b.c, b.r));
        b.falling = true;
        b.vy = 0;
        b.fallStart = b.y;
        knockFlag(b);
        changed = true;
      }
    }
  }
}

function updateFallingBlocks(dt) {
  const g = WORLDS[game.world].g;
  const falling = blocks.filter(b => b.falling).sort((a, b) => a.y - b.y);
  for (const b of falling) {
    b.vy -= g * dt;
    b.y += b.vy * dt;
    let floorRow = 0;
    while (grid.has(key(b.c, floorRow))) floorRow++;
    const floorY = game.baseY + floorRow * BLOCK;
    if (b.y <= floorY) {
      const drop = (b.fallStart - floorY) / BLOCK;
      b.y = floorY;
      b.r = floorRow;
      b.falling = false;
      b.vy = 0;
      grid.set(key(b.c, b.r), b);
      dust(blockX(b) + BLOCK / 2, floorY, 4);
      // une chute de plus d'un étage abîme le bloc, et peut le casser
      if (drop > 1.2) damageBlock(b, b.maxHp * 0.3 * drop);
    }
  }
}

// ---------------------------------------------------------------------------
// Gardes : ils ne se battent pas, ils s'enfuient quand ça tombe près d'eux
// ---------------------------------------------------------------------------

function scareGuards(x) {
  for (const gd of guards) {
    if (!gd.fleeing && Math.abs(gd.x - x) < 14) {
      gd.fleeing = true;
      gd.bubble = 1.6;
    }
  }
}

function supportUnder(x) {
  const c = Math.floor((x - game.castleX) / BLOCK);
  const ground = groundAt(x);
  if (c < 0 || c >= game.level.map[0].length) return ground;
  return Math.max(ground, columnTop(c));
}

function updateGuards(dt) {
  const g = WORLDS[game.world].g;
  for (const gd of guards) {
    if (gd.gone) continue;
    gd.phase += dt * (gd.fleeing ? 14 : 2);
    if (gd.bubble > 0) gd.bubble -= dt;
    if (gd.fleeing) gd.x += 5 * dt;
    const support = supportUnder(gd.x);
    if (gd.y > support + 0.01) {
      gd.vy -= g * dt;
      gd.y = Math.max(support, gd.y + gd.vy * dt);
      if (gd.y === support) gd.vy = 0;
    } else {
      gd.y = support;
      gd.vy = 0;
    }
    if (gd.x > game.view.maxX + 2) gd.gone = true;
  }
}

// ---------------------------------------------------------------------------
// Particules
// ---------------------------------------------------------------------------

function dust(x, y, n) {
  for (let k = 0; k < n; k++) {
    particles.push({
      kind: "dust", x: x + (Math.random() - 0.5) * 2, y: y + Math.random(),
      vx: (Math.random() - 0.5) * 3, vy: Math.random() * 1.5, size: 0.8 + Math.random() * 1.2, life: 1.2, max: 1.2,
    });
  }
}

function splash(x, y) {
  for (let k = 0; k < 18; k++) {
    particles.push({
      kind: "drop", x, y, vx: (Math.random() - 0.5) * 6, vy: 4 + Math.random() * 7, size: 0.25, life: 1.5,
    });
  }
}

function updateParticles(dt) {
  const g = WORLDS[game.world].g;
  for (const p of particles) {
    p.life -= dt;
    if (p.kind === "dust") {
      p.x += p.vx * dt; p.y += p.vy * dt; p.size += dt * 1.5;
      continue;
    }
    p.vy -= g * dt;
    p.x += p.vx * dt;
    p.y += p.vy * dt;
    if (p.rot !== undefined) p.rot += p.vr * dt;
    const gy = groundAt(p.x);
    if (p.y < gy) {
      if (p.kind === "drop") { p.life = 0; continue; }
      p.y = gy;
      p.vy *= -0.3;
      p.vx *= 0.6;
      p.vr = (p.vr || 0) * 0.5;
    }
  }
  particles = particles.filter(p => p.life > 0);
}

// ---------------------------------------------------------------------------
// Tir
// ---------------------------------------------------------------------------

function fire() {
  if (game.phase !== "aim" || game.screen !== "game") return;
  game.shotParams = { ...params };
  game.shots++;
  game.shotResult = { swung: true, distance: null, hit: false, destroyed: 0, speed: 0, flightTime: 0, water: false, tooFar: false };
  setFireEnabled(false);
  if (!canSwing(game.shotParams)) {
    game.shotResult.swung = false;
    game.phase = "fail";
    game.phaseTime = 0;
    return;
  }
  const g = WORLDS[game.world].g;
  const v = launchSpeed(game.shotParams, g);
  const releaseAngle = game.shotParams.angle + 90;
  trebuchet.swingDelta = START_ANGLE - releaseAngle;
  trebuchet.omega = 0;
  trebuchet.acceleration = g * lever(game.shotParams);
  trebuchet.released = false;
  game.shotResult.speed = v;
  game.phase = "swing";
  game.phaseTime = 0;
}

function releaseProjectile() {
  const g = WORLDS[game.world].g;
  const s = releaseState(game.shotParams, g);
  const ammo = AMMO[game.shotParams.ammo];
  projectile = { x: s.x, y: s.y, vx: s.vx, vy: s.vy, ammo, alive: true, t: 0, rot: 0, hits: 0 };
  currentTrail = [{ x: s.x, y: s.y }];
  trebuchet.released = true;
}

function updateProjectile(dt) {
  if (!projectile || !projectile.alive) return;
  const g = WORLDS[game.world].g;
  const steps = 6;
  const h = dt / steps;
  for (let i = 0; i < steps && projectile.alive; i++) {
    const p = projectile;
    advance(p, h);
    p.t += h;
    p.rot += h * 6;
    collideBlocks(p);
    if (!p.alive) break;
    if (inMoat(p.x) && p.y < -0.5) {
      land(p, true);
    } else if (p.y - p.ammo.radius < groundAt(p.x)) {
      p.y = groundAt(p.x) + p.ammo.radius;
      land(p, false);
    } else if (p.x > game.view.maxX + 60 || p.x < game.view.minX - 30) {
      game.shotResult.tooFar = true;
      land(p, false);
    }
  }
  if (currentTrail.length === 0 || Math.hypot(projectile.x - currentTrail[currentTrail.length - 1].x,
      projectile.y - currentTrail[currentTrail.length - 1].y) > 1.2) {
    currentTrail.push({ x: projectile.x, y: projectile.y });
  }
}

function collideBlocks(p) {
  for (const b of blocks.slice()) {
    if (!p.alive) return;
    const bx = blockX(b);
    const nx = Math.max(bx, Math.min(p.x, bx + BLOCK));
    const ny = Math.max(b.y, Math.min(p.y, b.y + BLOCK));
    if (Math.hypot(p.x - nx, p.y - ny) > p.ammo.radius) continue;

    const res = game.shotResult;
    res.hit = true;
    const speed = Math.hypot(p.vx, p.vy);
    let energy = 0.5 * p.ammo.mass * speed * speed;

    if (p.ammo.splash && p.hits === 0) {
      // le tonneau éclate et abîme aussi les blocs autour
      for (const nb of blocks.slice()) {
        if (nb === b) continue;
        if (Math.abs(nb.c - b.c) <= 1 && Math.abs(nb.r - b.r) <= 1) damageBlock(nb, energy * 0.35);
      }
    }
    p.hits++;
    const hp = b.hp;
    const broke = damageBlock(b, energy);
    if (broke && !p.ammo.splash) {
      // le projectile traverse en perdant l'énergie qu'il a fallu pour casser
      energy -= hp;
      const k = Math.sqrt(Math.max(0, 2 * energy / p.ammo.mass)) / speed * 0.85;
      p.vx *= k;
      p.vy *= k;
      if (Math.hypot(p.vx, p.vy) < 3) stopProjectile(p);
    } else {
      stopProjectile(p);
    }
  }
}

function stopProjectile(p) {
  p.alive = false;
  game.shotResult.flightTime = p.t;
  game.shotResult.distance = p.x;
  landings.push({ x: p.x, y: p.y, hit: true });
  scareGuards(p.x);
  const color = p.ammo.splash ? "#8a5a2b" : p.ammo.color;
  for (let k = 0; k < 6; k++) {
    particles.push({
      kind: "chunk", x: p.x, y: p.y, vx: -Math.random() * 4, vy: Math.random() * 5,
      size: p.ammo.splash ? 0.5 : 0.25, color, rot: 0, vr: 5, life: 2,
    });
  }
  endFlight();
}

function land(p, water) {
  p.alive = false;
  const res = game.shotResult;
  res.flightTime = p.t;
  res.distance = p.x;
  res.water = water;
  if (water) splash(p.x, -0.5);
  else dust(p.x, groundAt(p.x), 8);
  if (!res.tooFar) landings.push({ x: p.x, y: water ? -0.5 : groundAt(p.x), hit: false });
  scareGuards(p.x);
  endFlight();
}

function endFlight() {
  game.phase = "settle";
  game.phaseTime = 0;
  trails.push(currentTrail);
  if (trails.length > 3) trails.shift();
  currentTrail = [];
  if (landings.length > 3) landings.shift();
}

function finishShot() {
  const record = { params: game.shotParams, world: game.world, wind: game.wind, result: game.shotResult };
  const prev = game.history[game.history.length - 1];
  game.history.push(record);
  showShotInfo(record);
  setTip(explain(record, prev));
  projectile = null;
  updateHud();
  if (flagsLeft() === 0) {
    if (game.level.sandbox) {
      setTip("Tous les drapeaux sont tombés ! Appuie sur « Reconstruire le château » pour recommencer, ou change la distance.");
      game.phase = "aim";
      setFireEnabled(true);
    } else {
      game.phase = "won";
      game.phaseTime = 0;
    }
  } else {
    game.phase = "aim";
    setFireEnabled(true);
  }
}

function flagsLeft() { return flags.filter(f => !f.down).length; }

// ---------------------------------------------------------------------------
// Explications « Pourquoi ? »
// ---------------------------------------------------------------------------

function fmt(n, d = 0) {
  return n.toLocaleString("fr-FR", { maximumFractionDigits: d, minimumFractionDigits: d });
}

function explain(rec, prev) {
  const p = rec.params;
  const res = rec.result;
  const ammo = AMMO[p.ammo];

  if (!res.swung) {
    return `Le bras n'a pas basculé ! ${fmt(p.weight * SACK_KG)} kg de contrepoids, ce n'est pas assez pour soulever un bras de ${fmt(p.arm, 1)} m avec ${ammo.article} au bout. C'est le principe du levier : plus le bras est long, plus il est dur à soulever. Ajoute des sacs, raccourcis le bras ou prends un projectile plus léger.`;
  }

  const outcome = outcomeText(res);
  if (!prev || !prev.result.swung) return outcome + " " + firstAdvice(res);

  const changes = [];
  const pp = prev.params;
  if (p.weight !== pp.weight) changes.push(p.weight > pp.weight
    ? "Tu as ajouté du contrepoids : il tombe avec plus de force, le bras tourne plus vite, et le projectile part plus vite."
    : "Tu as enlevé du contrepoids : moins de force qui tombe, donc le projectile part moins vite.");
  if (p.arm !== pp.arm) changes.push("Un bras long parcourt plus de chemin à chaque tour, mais il est aussi plus difficile à accélérer. Compare les vitesses de départ !");
  if (p.angle !== pp.angle) changes.push("À 45°, on va le plus loin si on part et arrive à la même hauteur, à vitesse fixe et sans air. Ici, le lâcher change aussi la hauteur et la vitesse !");
  if (p.ammo !== pp.ammo) changes.push("Une charge lourde ralentit le bras. En vol, un objet large comme le tonneau freine beaucoup dans l’air.");
  if (rec.world !== prev.world) changes.push(worldText(rec, prev));
  if (rec.wind !== prev.wind && rec.world !== "moon") changes.push("Avec le vent de face, l’air freine davantage le projectile. Essaie avec le tonneau, qui présente une grande surface.");
  let text;
  if (changes.length === 0) {
    text = "Mêmes réglages qu'avant : le projectile suit exactement le même chemin. Une simulation, c'est prévisible !";
  } else if (changes.length > 1) {
    text = "Tu as changé plusieurs réglages à la fois : difficile de savoir lequel a fait la différence ! Les savants n'en changent qu'un seul à la fois.";
  } else {
    text = changes[0];
  }

  const speedLine = Math.abs(res.speed - prev.result.speed) >= 0.5
    ? ` Vitesse : ${fmt(prev.result.speed)} → ${fmt(res.speed)} m/s.` : "";
  let distLine = "";
  if (res.distance !== null && prev.result.distance !== null && !res.tooFar && !prev.result.tooFar) {
    const d = res.distance - prev.result.distance;
    if (Math.abs(d) >= 1) distLine = ` Le projectile est allé ${fmt(Math.abs(d))} m ${d > 0 ? "plus loin" : "moins loin"}.`;
  }
  return outcome + " " + text + speedLine + distLine;
}

function worldText(rec, prev) {
  const g = WORLDS[rec.world].g, pg = WORLDS[prev.world].g;
  const name = WORLDS[rec.world].name;
  const more = g < pg ? "moins" : "plus";
  let t = `Sur ${name === "Terre" ? "la Terre" : name === "Lune" ? "la Lune" : "Mars"}, la gravité tire ${more} fort. Le contrepoids tombe ${more} fort, donc le projectile part ${g < pg ? "moins" : "plus"} vite… mais il retombe aussi ${more} vite ! Sans air, ces deux effets se compensent pour la portée. Dans l’air, il faut aussi compter le freinage. Le projectile vole généralement ${g < pg ? "plus" : "moins"} longtemps.`;
  if (rec.world === "moon") t += " Et sur la Lune, il n'y a pas d'air, donc pas de vent !";
  return t;
}

function outcomeText(res) {
  if (res.hit) return res.destroyed > 0
    ? `Touché ! ${res.destroyed} bloc${res.destroyed > 1 ? "s" : ""} détruit${res.destroyed > 1 ? "s" : ""}.`
    : "Touché, mais le mur a tenu : il faut frapper plus fort !";
  if (res.water) return "Plouf, dans les douves !";
  if (res.tooFar) return "Beaucoup trop loin, par-dessus tout !";
  return res.distance < game.castleX ? "Trop court !" : "Trop loin !";
}

function firstAdvice(res) {
  if (res.hit) return "Garde ces réglages ou change-en un seul pour voir ce qu'il fait.";
  if (res.distance !== null && res.distance < game.castleX)
    return "Pour aller plus loin : essaie un sac de plus et observe la vitesse.";
  return "Pour aller moins loin : essaie un sac de moins.";
}

// ---------------------------------------------------------------------------
// Mise à jour
// ---------------------------------------------------------------------------

function update(dt) {
  game.time += dt;
  game.phaseTime += dt;

  if (game.fireRequested) { game.fireRequested = false; fire(); }

  for (const c of clouds) {
    c.x += (0.6 + game.wind * 0.8 * WORLDS[game.world].windFactor) * dt * 8;
    if (c.x > W + 120) c.x = -120;
    if (c.x < -120) c.x = W + 120;
  }

  if (game.phase === "swing") {
    const end = START_ANGLE - trebuchet.swingDelta;
    for (let i = 0; i < 12; i++) {
      const h = dt / 12;
      trebuchet.omega -= h * trebuchet.acceleration * Math.cos(trebuchet.armAngle * rad);
      trebuchet.armAngle -= h * trebuchet.omega / rad;
    }
    if (trebuchet.armAngle <= end) {
      trebuchet.armAngle = end;
      releaseProjectile();
      game.phase = "flight";
      game.phaseTime = 0;
    }
  } else if (game.phase === "fail") {
    // le bras frémit sans réussir à se lever
    trebuchet.armAngle = START_ANGLE - Math.abs(Math.sin(game.phaseTime * 14)) * 4 * Math.max(0, 1 - game.phaseTime);
    if (game.phaseTime > 1.1) { trebuchet.armAngle = START_ANGLE; finishShot(); }
  } else if (game.phase === "flight" || game.phase === "settle") {
    // le bras finit son mouvement puis revient doucement en position
    const target = game.phase === "settle" && game.phaseTime > 0.3 ? START_ANGLE : START_ANGLE - trebuchet.swingDelta - 70;
    trebuchet.armAngle += (target - trebuchet.armAngle) * Math.min(1, dt * (target === START_ANGLE ? 2.5 : 8));
  }

  updateProjectile(dt);
  updateFallingBlocks(dt);
  updateGuards(dt);
  updateParticles(dt);

  if (game.phase === "settle" && game.phaseTime > 1 && !blocks.some(b => b.falling)) finishShot();

  if (game.phase === "won" && !game.winShown && game.phaseTime > 0.8) showWin();
}

// ---------------------------------------------------------------------------
// Rendu
// ---------------------------------------------------------------------------

const sx = x => (x - game.view.minX) * game.view.scale;
const sy = y => GROUND_PX - y * game.view.scale;

const valley = new Image();
valley.src = "vallee.webp";
canvas.width = W * 2;
canvas.height = H * 2;
ctx.scale(2, 2);

function draw() {
  // Dézoomer ensemble les deux axes pour garder le sommet du vol à l’écran.
  const shot = releaseState(params, WORLDS[game.world].g);
  const apex = shot.y + shot.vy**2 / (2 * WORLDS[game.world].g);
  const width = game.castleX + game.level.map[0].length * BLOCK + 26;
  game.view.scale = Math.min(W / width, (GROUND_PX - 40) / apex);
  game.view.maxX = game.view.minX + W / game.view.scale;
  const world = WORLDS[game.world];
  const sky = ctx.createLinearGradient(0, 0, 0, H);
  sky.addColorStop(0, world.sky[0]);
  sky.addColorStop(1, world.sky[1]);
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, W, H);

  if (game.world === "earth" && valley.naturalWidth) {
    ctx.drawImage(valley, 0, 0, W, H);
    ctx.fillStyle = "#fff6ce28";
    ctx.fillRect(0, 0, W, H);
  } else drawBackdrop(world);
  drawTerrain(world);
  drawRuler();
  drawPreview();
  drawTrails();
  drawCastle();
  drawGuards();
  drawTrebuchet();
  drawProjectile();
  drawParticles();
  drawWind();
}

function drawBackdrop(world) {
  if (game.world === "moon") {
    ctx.fillStyle = "#fff";
    for (let i = 0; i < 60; i++) {
      const x = (i * 157) % W, y = (i * 89) % (H * 0.6);
      ctx.fillRect(x, y, 2, 2);
    }
    ctx.fillStyle = "#3d7bd9";
    ctx.beginPath(); ctx.arc(W - 120, 90, 34, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = "#58a84a";
    ctx.beginPath(); ctx.arc(W - 128, 82, 14, 0, Math.PI * 2); ctx.fill();
  } else {
    ctx.fillStyle = game.world === "mars" ? "#fbe7c2" : "#fff3b0";
    ctx.beginPath(); ctx.arc(W - 110, 80, 30, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = "rgba(255,255,255,0.85)";
    for (const c of clouds) {
      ctx.beginPath();
      ctx.arc(c.x, c.y, 22 * c.s, 0, Math.PI * 2);
      ctx.arc(c.x + 24 * c.s, c.y - 8 * c.s, 26 * c.s, 0, Math.PI * 2);
      ctx.arc(c.x + 50 * c.s, c.y, 20 * c.s, 0, Math.PI * 2);
      ctx.fill();
    }
  }
  // collines lointaines
  ctx.fillStyle = game.world === "earth" ? "rgba(90,150,90,0.45)" : "rgba(0,0,0,0.15)";
  ctx.beginPath();
  ctx.moveTo(0, GROUND_PX);
  for (let x = 0; x <= W; x += 20) ctx.lineTo(x, GROUND_PX - 60 - Math.sin(x / 140) * 30 - Math.sin(x / 47) * 8);
  ctx.lineTo(W, GROUND_PX);
  ctx.fill();
}

function drawTerrain(world) {
  const lv = game.level;
  if (lv.moat) {
    ctx.fillStyle = "#3b7fc4";
    const x0 = sx(game.castleX + lv.moat[0]), x1 = sx(game.castleX + lv.moat[1]);
    ctx.fillRect(x0, sy(-0.5), x1 - x0, sy(-2.5) - sy(-0.5));
  }
  ctx.fillStyle = world.grass;
  ctx.beginPath();
  ctx.moveTo(0, H);
  for (let px = 0; px <= W; px += 2) {
    const x = game.view.minX + px / game.view.scale;
    ctx.lineTo(px, sy(groundAt(x)));
  }
  ctx.lineTo(W, H);
  ctx.fill();
  ctx.fillStyle = "#183836dd";
  ctx.fillRect(0, GROUND_PX + 14, W, H);
  ctx.fillStyle = "#ffe6ac";
  ctx.fillRect(0, GROUND_PX + 14, W, 1);
}

function drawRuler() {
  ctx.font = "bold 12px Trebuchet MS, sans-serif";
  ctx.textAlign = "center";
  for (let m = 0; m <= game.view.maxX; m += 10) {
    const x = sx(m);
    ctx.fillStyle = "#fff8";
    ctx.fillRect(x - 1, GROUND_PX + 16, 2, m % 20 === 0 ? 8 : 5);
    if (m % 20 === 0) {
      ctx.fillStyle = "rgba(255,255,255,0.9)";
      ctx.fillText(m + " m", x, GROUND_PX + 37);
    }
  }
  for (const l of landings) {
    ctx.fillStyle = l.hit ? "#c0392b" : "#fff";
    ctx.strokeStyle = "#000";
    ctx.lineWidth = 1;
    ctx.beginPath();
    const x = sx(l.x);
    ctx.moveTo(x, GROUND_PX + 16); ctx.lineTo(x - 6, GROUND_PX + 26); ctx.lineTo(x + 6, GROUND_PX + 26);
    ctx.closePath(); ctx.fill(); ctx.stroke();
  }
}

function drawPath(points, style, width, dash) {
  if (points.length < 2) return;
  ctx.strokeStyle = style;
  ctx.lineWidth = width;
  ctx.setLineDash(dash);
  ctx.beginPath();
  ctx.moveTo(sx(points[0].x), sy(points[0].y));
  for (const p of points) ctx.lineTo(sx(p.x), sy(p.y));
  ctx.stroke();
  ctx.setLineDash([]);
}

function drawTrails() {
  trails.forEach((t, i) => {
    const alpha = 0.25 + 0.25 * (i + 1) / trails.length;
    drawPath(t, `rgba(255,255,255,${alpha})`, 2, [4, 6]);
  });
  drawPath(currentTrail.concat(projectile && projectile.alive ? [projectile] : []), "rgba(255,255,255,0.95)", 2.5, [6, 5]);
}

function drawPreview() {
  if (!game.previewOn || game.phase !== "aim" || !canSwing(params)) return;
  const g = WORLDS[game.world].g;
  const s = releaseState(params, g);
  const pts = [{ x: s.x, y: s.y }];
  s.ammo = AMMO[params.ammo];
  for (let i = 0; i < 3000; i++) {
    advance(s, 0.01);
    if (i % 4 === 0) pts.push({ x:s.x, y:s.y });
    if (s.y - s.ammo.radius <= groundAt(s.x) || s.x > game.view.maxX) break;
  }
  drawPath(pts, "#163952aa", 5, []);
  drawPath(pts, "#ffef91", 3, [5, 6]);
}

function drawCastle() {
  const s = game.view.scale;
  for (const b of blocks) {
    const m = MATERIALS[b.mat];
    const x = sx(blockX(b)), y = sy(b.y + BLOCK);
    const size = BLOCK * s;
    const shade = ctx.createLinearGradient(x,y,x+size,y+size);
    shade.addColorStop(0, b.mat === "w" ? "#ffcd77" : "#fff3d4");
    shade.addColorStop(.38, m.fill);
    shade.addColorStop(1, m.line);
    ctx.fillStyle = shade;
    ctx.fillRect(x, y, size, size);
    ctx.strokeStyle = m.line;
    ctx.lineWidth = 1.5;
    ctx.strokeRect(x + 0.75, y + 0.75, size - 1.5, size - 1.5);
    // joints : planches pour le bois, briques pour la pierre
    ctx.lineWidth = 1;
    ctx.beginPath();
    if (b.mat === "w") {
      for (let k = 1; k < 3; k++) { ctx.moveTo(x + size * k / 3, y); ctx.lineTo(x + size * k / 3, y + size); }
    } else {
      ctx.moveTo(x, y + size / 2); ctx.lineTo(x + size, y + size / 2);
      ctx.moveTo(x + size / 2, y); ctx.lineTo(x + size / 2, y + size / 2);
      ctx.moveTo(x + size / 4, y + size / 2); ctx.lineTo(x + size / 4, y + size);
    }
    ctx.stroke();
    // fissures quand le bloc est abîmé
    const dmg = 1 - b.hp / b.maxHp;
    if (dmg > 0.05) {
      ctx.strokeStyle = "rgba(20,10,0,0.75)";
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.moveTo(x + size * 0.2, y + size * 0.1);
      ctx.lineTo(x + size * 0.45, y + size * 0.45);
      ctx.lineTo(x + size * 0.3, y + size * 0.8);
      if (dmg > 0.4) { ctx.moveTo(x + size * 0.45, y + size * 0.45); ctx.lineTo(x + size * 0.85, y + size * 0.6); }
      ctx.stroke();
    }
  }
  for (const f of flags) {
    if (f.down) continue;
    const b = f.block;
    const px = sx(blockX(b) + BLOCK / 2), base = sy(b.y + BLOCK);
    const pole = Math.max(26, 3 * s);
    ctx.strokeStyle = "#3a2a1a"; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(px, base); ctx.lineTo(px, base - pole); ctx.stroke();
    drawFlagCloth(px, base - pole, Math.max(18, 2 * s), game.time);
  }
}

function drawFlagCloth(x, y, w, t) {
  ctx.fillStyle = "#d63a2a";
  ctx.beginPath();
  ctx.moveTo(x, y);
  const wave = Math.sin(t * 5) * 3;
  ctx.quadraticCurveTo(x + w / 2, y - 3 + wave, x + w, y + 2);
  ctx.lineTo(x + w, y + w * 0.6 + 2);
  ctx.quadraticCurveTo(x + w / 2, y + w * 0.6 - 3 + wave, x, y + w * 0.6);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = "#ffd24a";
  ctx.beginPath(); ctx.arc(x + w * 0.45, y + w * 0.3, w * 0.13, 0, Math.PI * 2); ctx.fill();
}

function drawGuards() {
  const unit = Math.max(9, game.view.scale * 0.9);
  for (const gd of guards) {
    if (gd.gone) continue;
    const x = sx(gd.x), y = sy(gd.y);
    const bob = gd.fleeing ? Math.abs(Math.sin(gd.phase)) * 3 : Math.sin(gd.phase) * 0.8;
    // jambes
    ctx.strokeStyle = "#3a2a1a"; ctx.lineWidth = 2;
    const leg = gd.fleeing ? Math.sin(gd.phase) * unit * 0.4 : 0;
    ctx.beginPath();
    ctx.moveTo(x, y - unit * 0.7 - bob); ctx.lineTo(x - unit * 0.2 + leg, y);
    ctx.moveTo(x, y - unit * 0.7 - bob); ctx.lineTo(x + unit * 0.2 - leg, y);
    ctx.stroke();
    // corps et tête
    ctx.fillStyle = "#2f5fa8";
    ctx.fillRect(x - unit * 0.3, y - unit * 1.5 - bob, unit * 0.6, unit * 0.85);
    ctx.fillStyle = "#f2c9a0";
    ctx.beginPath(); ctx.arc(x, y - unit * 1.8 - bob, unit * 0.28, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = "#9aa0a8";
    ctx.beginPath(); ctx.arc(x, y - unit * 1.88 - bob, unit * 0.3, Math.PI, 0); ctx.fill();
    if (gd.bubble > 0) {
      ctx.font = "bold 14px Trebuchet MS, sans-serif";
      ctx.textAlign = "center";
      const tx = x, ty = y - unit * 2.6 - bob;
      const label = "Sauve qui peut !";
      const tw = ctx.measureText(label).width + 12;
      ctx.fillStyle = "#fff";
      ctx.fillRect(tx - tw / 2, ty - 16, tw, 22);
      ctx.fillStyle = "#3a2a1a";
      ctx.fillText(label, tx, ty);
    }
  }
}

function drawTrebuchet() {
  const p = game.phase === "aim" ? params : (game.shotParams || params);
  const s = game.view.scale;
  const L = p.arm;
  const hp = pivotHeight(L);
  const px = sx(0), py = sy(hp);
  const baseHalf = hp * 0.55;

  ctx.save();
  ctx.fillStyle = "#18251570";
  ctx.beginPath();
  ctx.ellipse(px, sy(0), (baseHalf + 1.4)*s, 4, 0, 0, 2*Math.PI);
  ctx.fill();
  ctx.shadowColor = "#211610";
  ctx.shadowBlur = 3;
  ctx.shadowOffsetY = 2;
  // socle et roues
  ctx.fillStyle = "#6e4520";
  ctx.fillRect(sx(-baseHalf - 0.6), sy(1.1), (baseHalf * 2 + 1.2) * s, 0.5 * s);
  for (const wx of [-baseHalf, baseHalf]) {
    for (const [radius, color] of [[.55,"#35241c"],[.42,"#c18a4d"],[.29,"#654126"],[.13,"#ffdf84"]]) {
      ctx.fillStyle = color;
      ctx.beginPath(); ctx.arc(sx(wx), sy(.55), radius*s, 0, Math.PI*2); ctx.fill();
    }
  }
  // chevalet en A
  ctx.strokeStyle = "#8a5a2b";
  ctx.lineWidth = Math.max(3, 0.35 * s);
  ctx.beginPath();
  ctx.moveTo(sx(-baseHalf), sy(1.1)); ctx.lineTo(px, py); ctx.lineTo(sx(baseHalf), sy(1.1));
  ctx.stroke();

  // bras
  const a = trebuchet.armAngle * Math.PI / 180;
  const tipX = L * Math.cos(a), tipY = hp + L * Math.sin(a);
  const shortX = -SHORT_ARM * Math.cos(a), shortY = hp - SHORT_ARM * Math.sin(a);
  ctx.strokeStyle = "#b07a43";
  ctx.lineWidth = Math.max(4, 0.4 * s);
  ctx.lineCap = "round";
  ctx.beginPath();
  ctx.moveTo(sx(shortX), sy(shortY)); ctx.lineTo(sx(tipX), sy(tipY));
  ctx.stroke();
  ctx.strokeStyle = "#efb667";
  ctx.lineWidth *= .3;
  ctx.stroke();
  ctx.lineCap = "butt";

  // contrepoids : une caisse qui pend, d'autant plus grosse qu'il y a de sacs
  const box = Math.min(1.95, 0.7 + Math.sqrt(p.weight) * 0.24);
  ctx.strokeStyle = "#3a2a1a"; ctx.lineWidth = 2;
  ctx.beginPath(); ctx.moveTo(sx(shortX), sy(shortY)); ctx.lineTo(sx(shortX), sy(shortY - 0.6)); ctx.stroke();
  ctx.fillStyle = "#5b4a3a";
  ctx.fillRect(sx(shortX - box / 2), sy(shortY - 0.6), box * s, box * s);
  ctx.fillStyle = "#cbb894";
  ctx.font = `bold ${Math.max(10, box * s * 0.45)}px Trebuchet MS, sans-serif`;
  ctx.textAlign = "center";
  ctx.fillText(p.weight, sx(shortX), sy(shortY - 0.6 - box * 0.65));

  // pivot
  ctx.fillStyle = "#3a2a1a";
  ctx.beginPath(); ctx.arc(px, py, Math.max(3, 0.25 * s), 0, Math.PI * 2); ctx.fill();

  ctx.restore();
  // Projectile chargé au bout du levier
  if (!trebuchet.released || game.phase === "aim" || game.phase === "fail") {
    const ammo = AMMO[p.ammo];
    drawAmmo(sx(tipX), sy(tipY), ammo, 0);
  }

  // flèche d'angle en mode visée
  if (game.phase === "aim") {
    const ang = p.angle * Math.PI / 180;
    const len = Math.max(40, 5 * s);
    const release = releaseState(p, WORLDS[game.world].g);
    const ox = sx(release.x), oy = sy(release.y);
    ctx.save();
    ctx.shadowColor = "#102535";
    ctx.shadowBlur = 4;
    ctx.beginPath();
    ctx.moveTo(px,py);
    ctx.lineTo(ox,oy);
    ctx.strokeStyle = "#fff9";
    ctx.stroke();
    ctx.strokeStyle = "rgba(255,255,255,0.9)";
    ctx.lineWidth = 2;
    ctx.setLineDash([5, 4]);
    ctx.beginPath(); ctx.moveTo(ox, oy); ctx.lineTo(ox + Math.cos(ang) * len, oy - Math.sin(ang) * len); ctx.stroke();
    ctx.setLineDash([]);
    ctx.beginPath(); ctx.arc(ox, oy, len * 0.45, -ang, 0); ctx.stroke();
    ctx.fillStyle = "#fff";
    ctx.font = "bold 13px Trebuchet MS, sans-serif";
    ctx.textAlign = "left";
    ctx.fillText(p.angle + "°", ox + len * 0.5, oy - 4);
    ctx.restore();
  }
}

function drawAmmo(x, y, ammo, rot) {
  const r = Math.max(4, ammo.radius * game.view.scale);
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(rot);
  if (ammo.splash) {
    ctx.fillStyle = ammo.color;
    ctx.fillRect(-r * 0.85, -r, r * 1.7, r * 2);
    ctx.strokeStyle = "#3a2a1a"; ctx.lineWidth = 1.5;
    ctx.beginPath(); ctx.moveTo(-r * 0.85, -r * 0.5); ctx.lineTo(r * 0.85, -r * 0.5);
    ctx.moveTo(-r * 0.85, r * 0.5); ctx.lineTo(r * 0.85, r * 0.5); ctx.stroke();
  } else {
    ctx.fillStyle = ammo.color;
    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.fill();
    ctx.strokeStyle = "#271e18"; ctx.lineWidth = 1.5; ctx.stroke();
    ctx.fillStyle = "rgba(255,255,255,0.35)";
    ctx.beginPath(); ctx.arc(-r * 0.35, -r * 0.35, r * 0.35, 0, Math.PI * 2); ctx.fill();
  }
  ctx.restore();
}

function drawProjectile() {
  if (!projectile || !projectile.alive) return;
  const x = sx(projectile.x), y = sy(projectile.y);
  if (y < -8) {
    // hors de l'écran par le haut : une flèche indique où il est
    ctx.fillStyle = "#fff";
    ctx.beginPath(); ctx.moveTo(x, 6); ctx.lineTo(x - 8, 20); ctx.lineTo(x + 8, 20); ctx.closePath(); ctx.fill();
    ctx.font = "bold 12px Trebuchet MS, sans-serif";
    ctx.textAlign = "center";
    ctx.fillText(fmt(projectile.y) + " m", x, 34);
    return;
  }
  drawAmmo(x, y, projectile.ammo, projectile.rot);
}

function drawParticles() {
  const s = game.view.scale;
  for (const p of particles) {
    if (p.kind === "dust") {
      ctx.fillStyle = `rgba(210,190,160,${Math.max(0, p.life / p.max) * 0.6})`;
      ctx.beginPath(); ctx.arc(sx(p.x), sy(p.y), p.size * s * 0.5, 0, Math.PI * 2); ctx.fill();
    } else if (p.kind === "drop") {
      ctx.fillStyle = "#cfe8ff";
      ctx.fillRect(sx(p.x), sy(p.y), 3, 3);
    } else if (p.kind === "flag") {
      ctx.save();
      ctx.translate(sx(p.x), sy(p.y));
      ctx.rotate(p.rot);
      drawFlagCloth(0, 0, Math.max(18, 2 * s), game.time);
      ctx.restore();
    } else {
      ctx.save();
      ctx.translate(sx(p.x), sy(p.y));
      ctx.rotate(p.rot);
      ctx.globalAlpha = Math.min(1, p.life);
      ctx.fillStyle = p.color;
      const z = Math.max(2, p.size * s);
      ctx.fillRect(-z / 2, -z / 2, z, z);
      ctx.restore();
    }
  }
}

function drawWind() {
  const wf = WORLDS[game.world].windFactor;
  ctx.fillStyle = "rgba(255,255,255,0.85)";
  ctx.fillRect(12, 12, 150, 44);
  ctx.fillStyle = "#3a2a1a";
  ctx.font = "bold 14px Trebuchet MS, sans-serif";
  ctx.textAlign = "left";
  if (wf === 0) {
    ctx.fillText("Pas d'air, pas de vent", 20, 39);
    return;
  }
  const w = game.wind;
  ctx.fillText(w === 0 ? "Pas de vent" : `${fmt(Math.abs(w), 1)} m/s`, 20, 39);
  if (w !== 0) {
    const cx = 128, cy = 34, len = 8 + Math.abs(w) * 4, dir = Math.sign(w);
    ctx.strokeStyle = "#2f5fa8"; ctx.lineWidth = 3;
    ctx.beginPath(); ctx.moveTo(cx - dir * len, cy); ctx.lineTo(cx + dir * len, cy); ctx.stroke();
    ctx.fillStyle = "#2f5fa8";
    ctx.beginPath();
    ctx.moveTo(cx + dir * (len + 6), cy); ctx.lineTo(cx + dir * len, cy - 6); ctx.lineTo(cx + dir * len, cy + 6);
    ctx.closePath(); ctx.fill();
  }
}

// ---------------------------------------------------------------------------
// Interface (DOM)
// ---------------------------------------------------------------------------

const $ = id => document.getElementById(id);

function readStars() {
  try { return JSON.parse(localStorage.getItem(STORAGE_KEY)) || {}; } catch (e) { return {}; }
}
function saveStars(index, n) {
  const all = readStars();
  if ((all[index] || 0) >= n) return;
  all[index] = n;
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(all)); } catch (e) { /* stockage indisponible : tant pis */ }
}
const starText = n => "★".repeat(n) + "☆".repeat(3 - n);

function buildMenu() {
  const list = $("levelList");
  list.innerHTML = "";
  const stars = readStars();
  LEVELS.forEach((lv, i) => {
    const btn = document.createElement("button");
    btn.className = "level-card";
    btn.type = "button";
    btn.innerHTML = `<div class="lc-num">Château ${i + 1}</div><div class="lc-name"></div><div class="lc-desc"></div><div class="lc-stars">${starText(stars[i] || 0)}</div>`;
    btn.querySelector(".lc-name").textContent = lv.name;
    btn.querySelector(".lc-desc").textContent = lv.desc;
    btn.addEventListener("click", () => startLevel(i));
    list.appendChild(btn);
  });
  const sb = document.createElement("button");
  sb.className = "level-card sandbox";
  sb.type = "button";
  sb.innerHTML = `<div class="lc-num">Expériences</div><div class="lc-name"></div><div class="lc-desc"></div>`;
  sb.querySelector(".lc-name").textContent = SANDBOX.name;
  sb.querySelector(".lc-desc").textContent = SANDBOX.desc;
  sb.addEventListener("click", () => startLevel(-1));
  list.appendChild(sb);
  // Blasons des missions
  [...list.children].forEach((card, i) => {
    const color = ["#ae4227","#255780","#65468a","#157569"][i];
    const tower = '<path d="M25 57V26h6v5h6v-5h6v5h6v-5h6v31Z" fill="#fff1bc"/><path d="M36 57V46a4 4 0 0 1 8 0v11" fill="#453128"/>';
    const icon = [
      '<path d="M20 53h40M23 45h34" stroke="#382b23" stroke-width="6"/>' +
        [22,31,40,49,58].map(x => `<path d="M${x-4} 55V34l4 -8 4 8v21Z" fill="#ffcc75"/>`).join(""),
      tower,
      '<g transform="translate(-1 17) scale(.7)">'+tower+'</g><g transform="translate(25 17) scale(.7)">'+tower+'</g><g transform="translate(6 1) scale(.85)">'+tower+'</g>',
      '<path d="M33 21h14m-12 0v15L23 53q-2 5 4 5h26q6 0 4-5L45 36V21" fill="none" stroke="#fff5c9" stroke-width="4"/><path d="M33 43h14l8 13H25Z" fill="#81f6cb"/><circle cx="40" cy="33" r="2" fill="white"/>'
    ][i];
    card.insertAdjacentHTML("afterbegin", `<svg aria-hidden="true" viewBox="0 0 80 80"><path d="M7 13L40 4l33 9v25Q72 61 40 76Q8 61 7 38Z" fill="${color}" stroke="#ffd779" stroke-width="4"/>${icon}</svg>`);
  });
}

function showMenu() {
  game.screen = "menu";
  buildMenu();
  $("menu").classList.remove("hidden");
  $("game").classList.add("hidden");
}

function startLevel(index) {
  game.levelIndex = index;
  game.level = index < 0 ? { ...SANDBOX, distance: +$("distance").value, wind: +$("wind").value } : LEVELS[index];
  if (index >= 0) game.world = "earth";
  game.wind = game.level.wind;
  game.screen = "game";
  resetLevel();
  $("menu").classList.add("hidden");
  $("game").classList.remove("hidden");
  $("sandboxCtrls").classList.toggle("hidden", index >= 0);
  $("levelName").textContent = index < 0 ? SANDBOX.name : `Château ${index + 1} · ${game.level.name}`;
  refreshWorldButtons();
}

function resetLevel() {
  buildCastle();
  game.phase = "aim";
  game.fireRequested = false;
  game.shots = 0;
  game.history = [];
  game.winShown = false;
  projectile = null;
  trails = [];
  currentTrail = [];
  landings = [];
  trebuchet.armAngle = START_ANGLE;
  trebuchet.released = false;
  $("winBox").classList.add("hidden");
  $("lastShot").textContent = "Pas encore de tir.";
  setTip(game.level.intro);
  setFireEnabled(true);
  updateHud();
}

function updateHud() {
  if (!game.level) return;
  const left = flagsLeft();
  $("flagsLeft").textContent = `Drapeaux : ${left} / ${flags.length}`;
  $("shotCount").textContent = `Tirs : ${game.shots}`;
}

function setTip(text) { $("tipText").textContent = text; }
function setFireEnabled(on) {
  $("fireBtn").disabled = !on;
  document.querySelectorAll(".controls input, .controls button").forEach(el => el.disabled = !on);
  if (on) {
    trebuchet.armAngle = START_ANGLE;
    refreshWorldButtons();
  }
}

function showShotInfo(rec) {
  const r = rec.result;
  const el = $("lastShot");
  if (!r.swung) { el.textContent = `Tir n° ${game.shots} : le bras n'a pas bougé.`; return; }
  const where = r.tooFar ? "hors de vue" : `${fmt(Math.max(0, r.distance))} m`;
  el.innerHTML = "";
  const line1 = document.createElement("div");
  line1.innerHTML = `<b>Tir n° ${game.shots}</b> · vitesse ${fmt(r.speed)} m/s`;
  const line2 = document.createElement("div");
  line2.textContent = `Arrivé à ${where} · ${fmt(r.flightTime, 1)} s en l'air`;
  el.append(line1, line2);
}

function showWin() {
  game.winShown = true;
  const lv = game.level;
  const n = game.shots <= lv.par ? 3 : game.shots <= lv.par + 3 ? 2 : 1;
  saveStars(game.levelIndex, n);
  $("winStars").textContent = starText(n);
  $("winText").textContent = n === 3
    ? `En ${game.shots} tir${game.shots > 1 ? "s" : ""} seulement : un vrai maître ingénieur !`
    : `En ${game.shots} tirs. Réussis en ${lv.par} tirs ou moins pour avoir 3 étoiles.`;
  const last = game.levelIndex === LEVELS.length - 1;
  $("nextBtn").textContent = last ? "Retour aux châteaux" : "Château suivant →";
  $("winBox").classList.remove("hidden");
}

function updateLabels() {
  const { drive, load } = moments(params);
  $("effort").style.width = 100 * drive / (drive + load) + "%";
  $("leverTip").textContent = drive > load && params.arm === 12
    ? "Le contrepoids gagne ! Essaie un projectile plus lourd ou retire un sac."
    : drive > load
      ? "Le contrepoids gagne ! Allonge le bras pour voir la charge gagner du terrain."
      : "La charge l’emporte. Rapproche-la du pivot en raccourcissant le bras.";
  const speed = launchSpeed(params, WORLDS[game.world].g);
  $("prediction").textContent = speed
    ? `Au lâcher  ·  ${fmt(speed,1)} m/s  ·  ${fmt(.5 * AMMO[params.ammo].mass * speed**2)} J`
    : "Bras bloqué ! Ajoute du contrepoids.";
  $("weightVal").textContent = `${params.weight} sac${params.weight > 1 ? "s" : ""} de pierres (${fmt(params.weight * SACK_KG)} kg)`;
  $("armVal").textContent = `${fmt(params.arm, 1)} m`;
  $("angleVal").textContent = `${params.angle}° ${params.angle > 60 ? "(très haut)" : params.angle < 25 ? "(très à plat)" : ""}`;
  $("distanceVal").textContent = `${$("distance").value} m`;
  const w = +$("wind").value;
  $("windVal").textContent = game.world === "moon" ? "Pas d’air sur la Lune" : w === 0 ? "Pas de vent" : w > 0 ? `${fmt(w, 1)} m/s dans le dos →` : `← ${fmt(-w, 1)} m/s de face`;
  for (const btn of document.querySelectorAll("#ammoList .ammo-btn")) {
    btn.classList.toggle("active", btn.dataset.ammo === params.ammo);
  }
}

function refreshWorldButtons() {
  for (const btn of document.querySelectorAll("#worldList .ammo-btn")) {
    btn.classList.toggle("active", btn.dataset.world === game.world);
  }
  updateLabels();
  $("wind").disabled = WORLDS[game.world].windFactor === 0;
}

function bindControls() {
  for (const id of ["weight", "arm", "angle"]) {
    $(id).addEventListener("input", e => { params[id] = +e.target.value; updateLabels(); });
    params[id] = +$(id).value;
  }
  const ammoList = $("ammoList");
  for (const [k, a] of Object.entries(AMMO)) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "ammo-btn";
    btn.dataset.ammo = k;
    btn.textContent = `${a.name} (${a.mass} kg)`;
    btn.addEventListener("click", () => { params.ammo = k; updateLabels(); });
    ammoList.appendChild(btn);
  }
  const worldList = $("worldList");
  for (const [k, w] of Object.entries(WORLDS)) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "ammo-btn";
    btn.dataset.world = k;
    btn.textContent = w.name;
    btn.addEventListener("click", () => { game.world = k; refreshWorldButtons(); });
    worldList.appendChild(btn);
  }
  $("distance").addEventListener("input", () => {
    updateLabels();
    if (game.level && game.level.sandbox && game.phase === "aim") {
      game.level.distance = +$("distance").value;
      buildCastle();
      trails = []; landings = [];
      updateHud();
    }
  });
  $("wind").addEventListener("input", () => {
    updateLabels();
    if (game.level && game.level.sandbox) game.wind = +$("wind").value;
  });
  $("preview").addEventListener("change", e => { game.previewOn = e.target.checked; });
  $("rebuildBtn").addEventListener("click", () => { if (game.phase === "aim") resetLevel(); });
  $("fireBtn").addEventListener("click", () => { game.fireRequested = true; });
  $("backBtn").addEventListener("click", showMenu);
  $("retryBtn").addEventListener("click", resetLevel);
  $("nextBtn").addEventListener("click", () => {
    if (game.levelIndex >= 0 && game.levelIndex < LEVELS.length - 1) startLevel(game.levelIndex + 1);
    else showMenu();
  });
  document.addEventListener("keydown", e => {
    if (e.code === "Space" && game.screen === "game" && !e.target.matches("button,input")) {
      e.preventDefault();
      game.fireRequested = true;
    }
  });
  updateLabels();
}

// ---------------------------------------------------------------------------
// Boucle
// ---------------------------------------------------------------------------

let last = null;
function loop(t) {
  const dt = last === null ? 1 / 60 : Math.min(1 / 20, Math.max(0, (t - last) / 1000));
  last = t;
  if (game.screen === "game") {
    update($("slow").checked ? dt / 3 : dt);
    draw();
  }
  requestAnimationFrame(loop);
}

for (let i = 0; i < 6; i++) clouds.push({ x: Math.random() * W, y: 40 + Math.random() * 120, s: 0.6 + Math.random() * 0.6 });
bindControls();
showMenu();
requestAnimationFrame(loop);
