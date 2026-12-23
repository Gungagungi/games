"use strict";

const $ = selector => document.querySelector(selector);
const canvas = $("#view");
const panel = $("#panel");
const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
const touchQuery = matchMedia("(pointer: coarse)");
const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const keys = new Set();
const taps = new Set();
const stick = {x: 0, z: 0};
let renderer;
try {
  renderer = makeRenderer(canvas);
} catch (error) {
  console.error(error);
}
let state = "menu";
let level;
let player;
let round;
let time = 0;
let message = "";
let messageUntil = 0;
let drag;
let hadLock = false;
let death;
let corpse;
let charges = [];
let bursts = [];
let particles = [];
let deathFrame;
let descent;
let colorIndex = 0;
let muted = false;
try {
  const saved = Number(localStorage.getItem("gilla-couleur"));
  if (Number.isInteger(saved) && PALETTE[saved]) colorIndex = saved;
  muted = localStorage.getItem("gilla-silence") === "1";
} catch {
  // Le jeu garde les réglages en mémoire si le navigateur bloque le stockage.
}

let audio;
let master;
let ambience;
function enableAudio() {
  if (muted) return;
  if (!audio && window.AudioContext) {
    audio = new AudioContext();
    master = audio.createGain();
    master.gain.value = .25;
    master.connect(audio.destination);
    ambience = audio.createGain();
    ambience.gain.value = 0;
    ambience.connect(master);
    for (const [frequency, pan] of [[48, -.45], [72.5, .45]]) {
      const oscillator = audio.createOscillator();
      const panner = audio.createStereoPanner();
      panner.pan.value = pan;
      oscillator.frequency.value = frequency;
      oscillator.connect(panner).connect(ambience);
      oscillator.start();
    }
  }
  audio?.resume().catch(() => {});
}
function effect(kind) {
  if (!audio || muted) return;
  const settings = {
    glass: [.27, .49, 1050, 130, 2700],
    boom: [.67, .85, 104, 35, 510],
    scream: [.57, .70, 260, 53, 2000],
    fall: [.49, .45, 70, 32, 235],
    button: [.18, .18, 188, 72, 320],
    splash: [.10, .15, 140, 50, 900],
    pickup: [.2, .14, 380, 625, 740],
    step: [.076, .075, 63, 35, 215]
  };
  if (!settings[kind]) return;
  const [duration, volume, start, end, cutoff] = settings[kind];
  const now = audio.currentTime;
  const gain = audio.createGain();
  gain.gain.setValueAtTime(volume, now);
  gain.gain.exponentialRampToValueAtTime(.001, now + duration);
  gain.connect(master);
  const oscillator = audio.createOscillator();
  oscillator.type = kind === "scream" ? "sawtooth" : "sine";
  oscillator.frequency.setValueAtTime(start, now);
  oscillator.frequency.exponentialRampToValueAtTime(end, now + duration);
  oscillator.connect(gain);
  oscillator.start();
  oscillator.stop(now + duration);
  const sample = audio.createBuffer(1, Math.ceil(duration * audio.sampleRate), audio.sampleRate);
  const data = sample.getChannelData(0);
  for (let i=0; i<data.length; i++) data[i] = Math.random() * 2 - 1;
  const noise = audio.createBufferSource();
  const filter = audio.createBiquadFilter();
  noise.buffer = sample;
  filter.frequency.value = cutoff;
  noise.connect(filter).connect(gain);
  noise.start();
}

const soundButton = $(".sound");
function syncSound() {
  soundButton.textContent = muted ? "Son coupé" : "Son activé";
  soundButton.setAttribute("aria-pressed", String(muted));
  if (master) master.gain.value = muted ? 0 : .25;
}
syncSound();
soundButton.addEventListener("click", () => {
  muted = !muted;
  try { localStorage.setItem("gilla-silence", muted ? "1" : "0"); } catch {}
  enableAudio();
  syncSound();
});

function releaseInput() {
  hadLock = false;
  if (document.pointerLockElement === canvas) document.exitPointerLock();
  clearControls();
}

function clearControls() {
  keys.clear();
  taps.clear();
  drag = null;
  stick.x = stick.z = 0;
  $("#stick div").style.transform = "";
}

function lockPointer() {
  if (state !== "playing" || touchQuery.matches || document.pointerLockElement === canvas) return;
  try {
    canvas.requestPointerLock()?.catch(() => {});
  } catch {
    // Le glisser horizontal et vertical reste disponible sans verrouillage.
  }
}

function showPanel(title, subtitle, content, buttons) {
  releaseInput();
  $("#panel-title").textContent = title;
  $("#panel-subtitle").textContent = subtitle;
  $("#panel-content").replaceChildren();
  if (typeof content === "string") $("#panel-content").innerHTML = content;
  else if (content) $("#panel-content").append(content);
  $("#panel-buttons").replaceChildren();
  for (const [label, action] of buttons) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = label;
    button.addEventListener("click", () => {
      panel.close();
      action?.();
    });
    $("#panel-buttons").append(button);
  }
  if (!panel.open) panel.showModal();
}

function controls() {
  showPanel("Commandes", "Gilla", `
    <dl><dt><kbd>ZQSD</kbd> <kbd>WASD</kbd></dt><dd>Se déplacer</dd>
    <dt>Souris</dt><dd>Regarder (cliquer dans le jeu ou glisser)</dd>
    <dt><kbd>⇧</kbd> <kbd>Espace</kbd></dt><dd>Courir et sauter</dd>
    <dt><kbd>E</kbd></dt><dd>Interagir</dd>
    <dt><kbd>X</kbd> ou clic gauche</dt><dd>Dévorer un bot à portée en Griner</dd>
    <dt><kbd>F</kbd></dt><dd>Lancer la dynamite ou hurler pour figer les bots</dd>
    <dt><kbd>Échap</kbd></dt><dd>Mettre en pause</dd></dl>
    <p>Sur écran tactile, utilisez le joystick à gauche et faites glisser la vue à droite.</p>`,
    [["Fermer"]]);
}
$("#controls-button").addEventListener("click", controls);

function viewState(next) {
  state = next;
  $("#menu").hidden = next !== "menu";
  $("#hud").hidden = !["playing", "pause"].includes(next);
  $("#touch").hidden = next !== "playing" || !touchQuery.matches;
}
touchQuery.addEventListener("change", () => viewState(state));

function toMenu() {
  releaseInput();
  death = null;
  $("#flash").style.opacity = 0;
  viewState("menu");
  titleFrame = -Infinity;
}

function spawn() {
  player = {...level.spawn, pitch: 0, height: 0, velocity: 0, stamina: 1, step: 0, safeUntil: time + 2.2};
  if (round.role === "griner") {
    const griner = level.actors.find(actor => actor.type === "griner");
    player.x = griner.x;
    player.z = griner.z;
    player.yaw = -Math.PI / 2;
    griner.active = false;
  }
}

function enterLevel(id) {
  level = makeLevel(id, round.mode === "versus", round.role);
  renderer.load(level);
  player = null;
  charges = [];
  bursts = [];
  particles = [];
  corpse = null;
  death = null;
  message = "";
  spawn();
  viewState("playing");
  updateHud(null);
  draw();
}

function descend(id, text) {
  descent = {id, text, started: performance.now(), x: player.x, z: player.z};
  clearControls();
  viewState("descending");
}

function updateDescent(now) {
  const {id, text, started, x, z} = descent;
  const t = clamp((now-started)/1250, 0, 1);
  const hole = level.objects.find(item => item.type === "hole");
  if (hole && !reducedMotion.matches) {
    player.x = x + (hole.x-x)*Math.min(1,t*3);
    player.z = z + (hole.z-z)*Math.min(1,t*3);
    player.pitch = -1.12*t;
    player.height = -13*Math.max(0,t-.25)**2;
  } else {
    if (!reducedMotion.matches) player.height = -1.5*t*t;
  }
  $("#flash").style.background = "#000";
  $("#flash").style.opacity = clamp(3*t-1.6,0,1);
  if (t < 1) return;
  $("#flash").style.opacity = 0;
  descent = null;
  enterLevel(id);
  const flash = $("#flash");
  flash.style.background = "#000";
  if (!reducedMotion.matches) {
    flash.animate([{opacity:1},{opacity:0}], {duration:640,easing:"ease-out"});
  }
  tell(text, 5);
}

function start(mode, role = "explorer") {
  enableAudio();
  if (!renderer) {
    showPanel("WebGL est indisponible", "Gilla", "<p>Le rendu 3D nécessite WebGL dans le navigateur.</p>", [["Retour"]]);
    return;
  }
  time = 0;
  round = {mode, role, dynamite: 0, left: 80, caught: 0, screamAt: 0, crossedWater: false};
  enterLevel(mode === "normal" ? "prison" : "maze");
  tell(mode === "normal" ? "Choisissez votre couleur au tableau. Seule la dynamite tue les monstres." :
    role === "griner" ? `F pour hurler et les figer. ${touchQuery.matches ? "E" : "X ou clic gauche"} pour les dévorer.` : "Tenez 80 secondes face au Griner.", 6);
  lockPointer();
}

document.querySelectorAll("[data-mode]").forEach(button => button.addEventListener("click", () => {
  if (button.dataset.mode === "normal") {
    start("normal");
  } else {
    showPanel("Jeu désigné", "Les Backrooms",
      "<p>Quatre participants entrent dans le labyrinthe. L’un devient le Griner. Les survivants ont 80 secondes pour lui échapper.</p>", [
        ["Tirer au sort", () => start("versus", Math.random() < .25 ? "griner" : "explorer")],
        ["Jouer survivant", () => start("versus")],
        ["Jouer le Griner", () => start("versus", "griner")],
        ["Retour"]
      ]);
  }
}));

function pause() {
  if (state !== "playing") return;
  viewState("pause");
  showPanel("En pause", level.name, null, [
    ["Reprendre", resume],
    ["Menu principal", toMenu]
  ]);
}
function resume() {
  viewState("playing");
  lockPointer();
}
$("#pause").addEventListener("click", pause);
panel.addEventListener("cancel", event => {
  if (state === "pause") {
    event.preventDefault();
    panel.close();
    resume();
  } else if (state === "ending") {
    event.preventDefault();
    panel.close();
    toMenu();
  }
});

const gameKeys = new Set(["KeyW","KeyA","KeyS","KeyD","KeyZ","KeyQ","ArrowUp","ArrowDown","ArrowLeft","ArrowRight",
  "ShiftLeft","ShiftRight","Space","KeyE","KeyF","KeyX"]);
window.addEventListener("keydown", event => {
  if (event.code === "Escape" && state === "playing" && document.pointerLockElement !== canvas) {
    event.preventDefault();
    if (!event.repeat) pause();
    return;
  }
  if (state !== "playing" || !gameKeys.has(event.code)) return;
  event.preventDefault();
  if (!event.repeat) taps.add(event.code);
  keys.add(event.code);
});
window.addEventListener("keyup", event => keys.delete(event.code));
window.addEventListener("blur", () => {
  if (state === "playing") pause();
});
document.addEventListener("pointerlockchange", () => {
  if (document.pointerLockElement === canvas) hadLock = true;
  else if (hadLock) pause();
  if (document.pointerLockElement !== canvas) hadLock = false;
});

function look(dx, dy) {
  if (state !== "playing") return;
  player.yaw = (player.yaw + dx*.0031) % (2 * Math.PI);
  player.pitch = clamp(player.pitch - dy*.0028, -.92, .92);
}
document.addEventListener("mousemove", event => {
  if (document.pointerLockElement === canvas) look(event.movementX, event.movementY);
});
canvas.addEventListener("pointerdown", event => {
  if (state !== "playing") return;
  if (event.pointerType === "mouse") {
    if (round.role === "griner" && event.button === 0) taps.add("KeyX");
    lockPointer();
  }
  drag = {id: event.pointerId, x: event.clientX, y: event.clientY};
  canvas.setPointerCapture(event.pointerId);
});
canvas.addEventListener("pointermove", event => {
  if (drag?.id !== event.pointerId || document.pointerLockElement === canvas) return;
  look(event.clientX - drag.x, event.clientY - drag.y);
  drag.x = event.clientX;
  drag.y = event.clientY;
});
canvas.addEventListener("lostpointercapture", () => { drag = null; });
const joystick = $("#stick");
function moveStick(event) {
  const rect = joystick.getBoundingClientRect();
  const dx = (event.clientX - rect.x - rect.width / 2) / 37;
  const dz = (rect.y + rect.height / 2 - event.clientY) / 37;
  const length = Math.max(1, Math.hypot(dx,dz));
  stick.x = dx / length;
  stick.z = dz / length;
  $("#stick div").style.transform = `translate(${stick.x*31}px,${-stick.z*31}px)`;
}
joystick.addEventListener("pointerdown", event => {
  joystick.setPointerCapture(event.pointerId);
  moveStick(event);
});
joystick.addEventListener("pointermove", event => {
  if (joystick.hasPointerCapture(event.pointerId)) moveStick(event);
});
joystick.addEventListener("lostpointercapture", () => {
  stick.x = stick.z = 0;
  $("#stick div").style.transform = "";
});
document.querySelectorAll("[data-key]").forEach(button => {
  button.addEventListener("pointerdown", event => {
    event.preventDefault();
    button.setPointerCapture(event.pointerId);
    keys.add(button.dataset.key);
    taps.add(button.dataset.key);
  });
  button.addEventListener("lostpointercapture", () => keys.delete(button.dataset.key));
});

function tell(text, seconds = 3) {
  message = text;
  messageUntil = time + seconds;
}

function palettePanel() {
  viewState("pause");
  const palette = document.createElement("div");
  palette.className = "palette";
  PALETTE.forEach(([name, color], index) => {
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-pressed", String(colorIndex === index));
    const swatch = document.createElement("i");
    swatch.style.setProperty("--swatch", color);
    button.append(swatch, name);
    button.addEventListener("click", () => {
      colorIndex = index;
      try { localStorage.setItem("gilla-couleur", String(index)); } catch {}
      palette.querySelectorAll("button").forEach((choice, i) => choice.setAttribute("aria-pressed", String(i === index)));
      $("#swatch").style.background = color;
      effect("button");
    });
    palette.append(button);
  });
  showPanel("Couleur du personnage", "Salle de départ", palette, [["Reprendre", resume]]);
}

function itemCount(type) {
  const items = level.objects.filter(item => item.type === type);
  return items.filter(item => item.open).length;
}

function facing(item) {
  const d = distance(player, item);
  if (d < .5) return true;
  return ((item.x-player.x)*Math.sin(player.yaw) + (item.z-player.z)*Math.cos(player.yaw)) / d > .36;
}

const interactText = {
  palette: "Choisir sa couleur", dynamite: "Prendre la dynamite", button: "Appuyer sur le bouton rouge",
  lift: "Prendre l’ascenseur", hole: "Sauter dans le trou", exit: "Ouvrir la sortie", bot: "Dévorer le survivant"
};

function nearby() {
  if (round.role === "griner") {
    return level.actors.filter(actor => actor.active && actor.type === "bot" && distance(player, actor) < 1.85 && facing(actor) && clearLine(player,actor))
      .sort((a,b) => distance(player,a) - distance(player,b))[0];
  }
  return level.objects.filter(item => interactText[item.type] && !item.open && !item.used &&
    distance(player,item) < (item.type === "button" ? 2.2 : 2.5) && facing(item))
    .sort((a,b) => distance(player,a) - distance(player,b))[0];
}

function interact(item) {
  if (!item) return;
  switch (item.type) {
  case "palette":
    palettePanel();
    break;
  case "dynamite":
    item.used = true;
    round.dynamite++;
    effect("pickup");
    tell("Dynamite récupérée. F pour la lancer.");
    break;
  case "button": {
    if (itemCount("glass") < 2) {
      tell("Il reste une vitre à briser avant d’ouvrir les portes.");
      break;
    }
    const door = level.objects.find(door => door.type === "door" && door.number === item.door);
    door.open = item.open = true;
    effect("button");
    tell(`Porte ${item.door} ouverte.`);
    break;
  }
  case "lift":
    if (itemCount("door") < 3) {
      tell("Ouvrez les trois portes pour réactiver l’ascenseur.");
      break;
    }
    effect("button");
    descend("mine", "Traversez l’eau pour gagner la grotte aux cristaux.");
    break;
  case "hole":
    effect("fall");
    descend("maze", "Le trou débouche sur les Backrooms. Cherchez une porte éclairée en vert.");
    break;
  case "exit":
    finish(true, "Vous êtes sorti des Backrooms.");
    break;
  case "bot":
    capture(item);
    break;
  }
}

function clearLine(from, to) {
  const steps = Math.ceil(distance(from,to) / .4);
  for (let i=1; i<steps; i++) {
    const t = i / steps;
    if (blocked(level, from.x+(to.x-from.x)*t, from.z+(to.z-from.z)*t, .12, true)) return false;
  }
  return true;
}

function addParticles(x,y,z, count, color) {
  for (let i=0; i<count; i++) {
    const angle = Math.random() * Math.PI * 2;
    const speed = 1 + Math.random() * 6;
    particles.push({x,y,z, vx:Math.cos(angle)*speed, vy:Math.random()*5+1, vz:Math.sin(angle)*speed,
      life:.35+Math.random()*.55, color});
  }
}

function breakGlass(item) {
  item.open = true;
  addParticles(item.x,1.55,item.z,27,[.48,.76,.85]);
  effect("glass");
  tell(itemCount("glass") === 2 ? "Les deux vitres sont brisées. Les boutons rouges sont actifs." : "Vitres brisées · 1 / 2");
}

function action() {
  if (round.role === "griner") {
    if (time < round.screamAt) return;
    round.screamAt = time + 7;
    effect("scream");
    let stunned = 0;
    for (const actor of level.actors) {
      if (actor.active && distance(actor, player) < 12 && clearLine(player, actor)) {
        actor.stunnedUntil = time + 2.4;
        stunned++;
      }
    }
    if (stunned) tell(stunned === 1 ? "Un survivant se fige." : "Les survivants proches se figent.");
    return;
  }
  if (round.mode === "versus") return;
  if (!round.dynamite) {
    tell("Il vous faut de la dynamite.");
    return;
  }
  round.dynamite--;
  charges.push({x: player.x, z: player.z, y: 1.14 + player.height, vx: Math.sin(player.yaw)*12,
    vz: Math.cos(player.yaw)*12, vy: 3 + player.pitch*6, timer: .94});
}

function updateEffects(dt) {
  for (const item of level.objects) {
    if (item.type === "door" && item.open) item.lift = Math.min(3.46, (item.lift || 0) + dt*4);
  }
  for (const charge of charges) {
    charge.timer -= dt;
    const x = charge.x + charge.vx*dt, z = charge.z + charge.vz*dt;
    if (!blocked(level,x,z,.14)) {
      charge.x = x;
      charge.z = z;
    } else {
      charge.vx *= -.24;
      charge.vz *= -.24;
    }
    charge.vy -= 9*dt;
    charge.y = Math.max(.12, charge.y + charge.vy*dt);
    if (charge.y === .12) {
      charge.vx *= .94;
      charge.vz *= .94;
    }
    if (charge.timer > 0) continue;
    bursts.push({x:charge.x, y:charge.y, z:charge.z, life:.59});
    addParticles(charge.x,.45,charge.z,26,[1,.43,.12]);
    effect("boom");
    let hits = 0;
    for (const actor of level.actors) {
      if (actor.active && actor.type !== "bot" && distance(actor,charge) < 5.2 && clearLine(charge,actor)) {
        actor.active = false;
        hits++;
      }
    }
    if (hits) tell(hits === 1 ? "Un monstre a été éliminé." : `${hits} monstres ont été éliminés.`);
    if (distance(player,charge) < 2.35 && clearLine(charge, player)) die(null);
  }
  charges = charges.filter(charge => charge.timer > 0);
  for (const burst of bursts) burst.life -= dt;
  bursts = bursts.filter(burst => burst.life > 0);
  for (const p of particles) {
    p.x += p.vx*dt;
    p.y = Math.max(.03,p.y+p.vy*dt);
    p.vy -= 11*dt;
    p.z += p.vz*dt;
    p.life -= dt;
  }
  particles = particles.filter(p => p.life > 0);
  if (corpse && time >= corpse.until) corpse = null;
}

function walk(dt) {
  const forward = Number(keys.has("KeyW") || keys.has("KeyZ") || keys.has("ArrowUp")) -
    Number(keys.has("KeyS") || keys.has("ArrowDown")) + stick.z;
  const lateral = Number(keys.has("KeyD")) - Number(keys.has("KeyA") || keys.has("KeyQ")) + stick.x;
  player.yaw += (Number(keys.has("ArrowRight")) - Number(keys.has("ArrowLeft"))) * 1.65 * dt;
  const length = Math.hypot(forward,lateral);
  const swimming = tileAt(level,player.x,player.z) === "~";
  if (level.id === "mine") round.crossedWater = player.x >= 10*TILE;
  const sprint = (keys.has("ShiftLeft") || keys.has("ShiftRight")) && player.stamina > .06 && length > .1 && !swimming;
  player.stamina = clamp(player.stamina + dt*(sprint ? -.22 : .32),0,1);
  if (taps.has("Space") && player.height === 0 && !swimming && round.role !== "griner") player.velocity = 4.65;
  if (player.height > 0 || player.velocity > 0) {
    player.velocity -= dt*12.7;
    player.height = Math.max(0,player.height+player.velocity*dt);
    if (!player.height) player.velocity = 0;
  }
  if (!blocked(level,player.x,player.z,.42,true)) player.lastGround = {x:player.x,z:player.z};
  if (length > .01) {
    const stride = (swimming ? 3.2 : round.role === "griner" ? (sprint ? 8.3 : 6.05) : (sprint ? 8.5 : 5.2)) * dt;
    const dx = (Math.sin(player.yaw)*forward + Math.cos(player.yaw)*lateral) / Math.max(1,length) * stride;
    const dz = (Math.cos(player.yaw)*forward - Math.sin(player.yaw)*lateral) / Math.max(1,length) * stride;
    if (sprint && forward > .35) {
      for (const item of level.objects) {
        if (item.type === "glass" && !item.open && Math.abs(player.x + dx - item.x) < .44 &&
            Math.abs(player.z + dz - item.z) < 1.47 && Math.abs(player.x + dx - item.x) < Math.abs(player.x - item.x)) {
          breakGlass(item);
        }
      }
    }
    const before = {x: player.x, z: player.z};
    if (!blocked(level,player.x+dx,player.z)) player.x += dx;
    if (!blocked(level,player.x,player.z+dz)) player.z += dz;
    player.step += distance(before,player);
    if (player.step >= 2.0 && player.height < .03) {
      player.step %= 2.0;
      effect(swimming ? "splash" : "step");
    }
  }
  const ground = tileAt(level,player.x,player.z);
  if (ground === "!" && player.height < .16) die(null);
  if (ground === "O" && player.height < .16) interact(level.objects.find(item => item.type === "hole"));
}

function patrol(actor) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const angle = Math.random() * Math.PI * 2;
    const radius = 3 + Math.random() * 8;
    const target = {x: actor.home.x+Math.cos(angle)*radius,z: actor.home.z+Math.sin(angle)*radius};
    if (!blocked(level,target.x,target.z,.4,true)) return target;
  }
  return actor.home;
}

function flee(actor, hunter) {
  let best;
  let highest = -Infinity;
  for (let i=0; i<10; i++) {
    const angle = Math.atan2(actor.z-hunter.z,actor.x-hunter.x) + (i-4.5)*.49;
    const node = {x: actor.x+Math.cos(angle)*6,z: actor.z+Math.sin(angle)*6};
    if (blocked(level,node.x,node.z,.4,true)) continue;
    const path = pathTo(level,actor,node);
    if (path === null) continue;
    const score = distance(node,hunter) - path.length*.72 + Math.random()*1.7;
    if (score > highest) {
      best = node;
      highest = score;
    }
  }
  return best ?? patrol(actor);
}

function moveActor(actor, target, speed, dt) {
  if (time >= (actor.planAt || 0)) {
    actor.path = pathTo(level, actor, target);
    actor.planAt = time + .43 + Math.random()*.24;
  }
  while (actor.path?.length && distance(actor,actor.path[0]) < .32) actor.path.shift();
  const next = clearLine(actor,target) ? target : actor.path?.[0];
  if (!next) return;
  const gap = distance(actor,next);
  if (gap < .08) return;
  const stride = Math.min(gap,speed*dt);
  const dx = (next.x-actor.x)/gap*stride, dz = (next.z-actor.z)/gap*stride;
  actor.angle = Math.atan2(dx,dz);
  if (!blocked(level,actor.x+dx,actor.z,.27,true)) actor.x += dx;
  if (!blocked(level,actor.x,actor.z+dz,.27,true)) actor.z += dz;
}

function capture(actor) {
  actor.active = false;
  round.caught++;
  addParticles(actor.x,1.3,actor.z,24,[.56,.025,.02]);
  if (round.role === "griner") round.biteUntil = time + .46;
  effect("scream");
  if (round.caught === 3) finish(round.role === "griner", "Le Griner a dévoré les trois survivants.");
  else tell(`Survivants dévorés · ${round.caught} / 3`);
}

function updateActors(dt) {
  if (round.mode === "versus") {
    round.left -= dt;
    if (round.left <= 0) {
      finish(round.role !== "griner", round.role === "griner" ? "Le temps est écoulé. Des survivants se sont échappés." : "Vous avez tenu jusqu’à la fin du temps.");
      return;
    }
  }
  const griner = round.mode === "versus" && level.actors.find(actor => actor.type === "griner");
  for (const actor of level.actors) {
    if (!actor.active || actor.stunnedUntil > time) continue;
    if (actor.type === "bot") {
      const hunter = round.role === "griner" ? player : griner;
      if (hunter.active === false || distance(actor,hunter) > 22) {
        if (!actor.target || distance(actor,actor.target)<.8) actor.target = patrol(actor);
      } else if (time >= (actor.fleeAt || 0)) {
        actor.target = flee(actor,hunter);
        actor.fleeAt = time + 1.0;
        actor.planAt = 0;
      }
      moveActor(actor,actor.target ?? actor.home,actor.speed,dt);
      continue;
    }
    const gap = distance(actor,player);
    if (actor.type === "angel" && gap < 18 && facing(actor) && clearLine(player,actor)) continue;
    let target = gap < (round.mode === "versus" ? 36 : 20) ? player : null;
    if (round.mode === "versus") {
      for (const bot of level.actors.filter(bot => bot.type === "bot" && bot.active)) {
        if (!target || distance(actor,bot)+1.5 < distance(actor,target)) target = bot;
      }
    }
    if (!target) {
      if (!actor.target || distance(actor,actor.target)<.65) actor.target = patrol(actor);
      target = actor.target;
    }
    moveActor(actor,target,actor.speed * (round.mode === "versus" ? 1.41 : 1),dt);
    if (gap < (actor.type === "baby" ? .75 : 1.02) && player.height < .6 && time > player.safeUntil && clearLine(actor,player)) {
      die(actor);
      return;
    }
    if (target.type === "bot" && target.active && distance(actor,target)<.89 && clearLine(actor,target)) {
      capture(target);
      if (state !== "playing") return;
    }
  }
}

function die(actor) {
  if (state !== "playing") return;
  death = {actor, x:player.x, z:player.z, started: performance.now(), color:PALETTE[colorIndex][1]};
  effect(actor ? "scream" : "fall");
  // En solo, garder la souris verrouillée pour reprendre dès la réapparition.
  clearControls();
  viewState("death");
}

function updateDeath(now) {
  const duration = death.actor ? 740 : 900;
  const elapsed = now - death.started;
  if (elapsed < duration) {
    const flash = $("#flash");
    const jolt = elapsed / duration;
    flash.style.background = death.actor ? "#570902" : "#000";
    flash.style.opacity = death.actor ? String(.56 * (1-jolt)) : String(clamp(2*jolt,.05,1));
    if (death.actor) deathFrame = jolt;
    return;
  }
  $("#flash").style.opacity = 0;
  deathFrame = undefined;
  if (round.mode === "versus") {
    finish(false, death.actor ? `${death.actor.name} vous a attrapé.` : "Vous avez été éliminé.");
  } else {
    corpse = {...death, until:time+27};
    if (tileAt(level,corpse.x,corpse.z) === "!") {
      // Le corps reste visible au bord du gouffre.
      Object.assign(corpse,player.lastGround);
    }
    for (const actor of level.actors) {
      Object.assign(actor,actor.home,{planAt:0,target:null,path:null});
    }
    charges = [];
    spawn();
    viewState("playing");
    tell(death.actor ? `${death.actor.name} vous a attrapé. Retour au début de la zone.` : "Retour au début de la zone.", 5);
  }
  death = null;
}

function finish(won, text) {
  viewState("ending");
  showPanel(won ? "Partie gagnée" : "Partie terminée", level.name, `<p>${text}</p>`, [
    ["Rejouer", () => start(round.mode,round.role)],
    ["Menu principal", toMenu]
  ]);
}

function setText(selector, value) {
  const node = $(selector);
  if (node.textContent !== value) node.textContent = value;
}

function objective() {
  if (round.mode === "versus") return round.role === "griner"
    ? `Dévorez les survivants · ${round.caught} / 3`
    : `Échappez au Griner · Alliés · ${2-round.caught} / 2`;
  if (level.id === "prison") {
    const glass = itemCount("glass"), doors = itemCount("door");
    if (glass < 2) return `Brisez les vitres en courant · ${glass} / 2`;
    if (doors < 3) return `Ouvrez les portes métalliques · ${doors} / 3`;
    return "Prenez l’ascenseur vers la mine";
  }
  if (level.id === "mine") return round.crossedWater ? "Repérez le trou au fond de la grotte" : "Nagez jusqu’à la grotte aux cristaux";
  return "Trouvez la sortie du labyrinthe";
}

function updateHud(target) {
  setText("#sector", round.mode === "versus" ? `Jeu désigné · ${level.name}` : `${level.number} / 03 · ${level.name}`);
  setText("#objective", objective());
  const seconds = Math.max(0,Math.ceil(round.left));
  const timer = `${Math.floor(seconds/60)}:${String(seconds%60).padStart(2,"0")}`;
  setText("#stock", round.mode === "versus" ? timer : `Dynamite × ${round.dynamite}`);
  setText("#notice", time < messageUntil ? message : "");
  const key = target?.type === "bot" && !touchQuery.matches ? "X" : "E";
  setText("#prompt", target ? `${key} · ${interactText[target.type]}` : "");
  const monster = round.role === "griner";
  $('[data-key="Space"]').hidden = monster;
  $('[data-key="KeyF"]').hidden = !monster && round.mode === "versus";
  $('[data-key="KeyE"]').hidden = !monster && round.mode === "versus";
  $("#swatch").style.background = monster ? "#97938f" : PALETTE[colorIndex][1];
  $("#stamina").style.transform = `scaleX(${monster ? 1-clamp((round.screamAt-time)/7,0,1) : player.stamina})`;
  setText("#meter-label", monster ? "CRI" : "ENDURANCE");
  const hint = monster ? "<kbd>F</kbd> Crier" : "<kbd>F</kbd> Dynamite";
  if ($("#action-hint").innerHTML !== hint) $("#action-hint").innerHTML = hint;
  $("#action-hint").hidden = !monster && round.mode === "versus";
}

function draw() {
  const vertices = [], glass = [];
  const swimming = tileAt(level,player.x,player.z) === "~";
  const camera = {...player, y:(swimming ? .72+.07*Math.sin(time*4) : 1.64) + player.height + Math.sin(player.step*Math.PI)*.036};
  if (deathFrame !== undefined && death?.actor) {
    const actor = death.actor;
    const angle = Math.atan2(actor.x-player.x,actor.z-player.z);
    const turn = Math.atan2(Math.sin(angle-player.yaw),Math.cos(angle-player.yaw));
    camera.yaw += turn;
    camera.pitch = 0;
    const zoom = actor.scale*(reducedMotion.matches ? 1.15 : .83+.58*(1-deathFrame)**3);
    camera.x = actor.x-Math.sin(angle)*zoom;
    camera.z = actor.z-Math.cos(angle)*zoom;
    camera.y = headHeight(actor.type)*actor.scale;
  }
  const mapDistance = level.range + 5;
  for (const item of level.objects) {
    if (distance(camera,item) < mapDistance) objectModel(vertices,glass,item,time);
  }
  for (const actor of level.actors) {
    if (actor.active && distance(camera,actor) < mapDistance) {
      if (death?.actor === actor && deathFrame !== undefined) {
        characterModel(vertices,{...actor,angle:camera.yaw+Math.PI},time);
      } else {
        characterModel(vertices,actor,time);
      }
    }
  }
  if (corpse) {
    const fade = clamp((corpse.until-time)/2,0,1);
    const ghost = {...corpse, type:"bot", home:corpse, angle:0, scale:.69*fade};
    const start = vertices.length;
    characterModel(vertices,ghost,time);
    for (let i=start; i<vertices.length; i+=10) {
      const y = vertices[i+1];
      vertices[i+1] = Math.max(.03,(vertices[i+2]-corpse.z)*.59+.20);
      vertices[i+2] = corpse.z+(y-.82*fade)*.65;
    }
  }
  const {box,gem} = mesh(vertices);
  for (const charge of charges) box(charge.x,charge.y,charge.z,.28,.14,.16,[.93,.11,.08],3);
  for (const p of particles) gem(p.x,p.y,p.z,.033+p.life*.063,.044+p.life*.063,.06,p.color,p.life,3);
  if (state === "playing") {
    const hunter = round.role === "griner";
    const color = hunter ? [.53,.51,.49] : hex(PALETTE[colorIndex][1]);
    const bite = Math.sin(Math.PI*clamp(((round.biteUntil ?? 0)-time)/.46,0,1));
    const sin = Math.sin(camera.yaw), cos = Math.cos(camera.yaw);
    const pitchSin = Math.sin(camera.pitch), pitchCos = Math.cos(camera.pitch);
    const start = vertices.length;
    if (bite > 0) {
      // Les deux rangées de dents se referment dans le champ de vision.
      for (const side of [-1,1]) for (let i=-7;i<=7;i++) {
        const y = side*(.62-.5*bite);
        gem(i*.087,y,.52,.057,.12+.03*Math.sin(i*3),.06,[.83,.72,.56],0,3);
      }
    }
    for (const side of [-1,1]) {
      const handY = swimming ? -.41+side*Math.sin(player.step*3.14)*.15 : -.51+side*Math.sin(player.step*3.14)*.034;
      if (hunter) {
        const x = side*(.48-.24*bite);
        gem(x,handY+.15*bite,.86,.14,.16,.29,color);
        for (let i=-1;i<=1;i++) gem(x+i*.059,handY+.15+.15*bite,.96,.04,.16,.05,[.45,.09,.07]);
        continue;
      }
      box(side*.48,handY,.84,.115,.115,.30,tone(color,.58),3);
      box(side*.48,handY+.017,1.005,.121,.113,.146,tone(color,.92),3);
    }
    for (let i=start; i<vertices.length; i+=10) {
      const x = vertices[i], y = vertices[i+1], z = vertices[i+2];
      const forward = z*pitchCos-y*pitchSin;
      vertices[i] = camera.x+x*cos+forward*sin;
      vertices[i+1] = camera.y+y*pitchCos+z*pitchSin;
      vertices[i+2] = camera.z+forward*cos-x*sin;
    }
  }
  renderer.draw(camera,time,vertices,glass,bursts.at(-1));
}

let titleFrame = -Infinity;
let previous = performance.now();
function loop(now) {
  const dt = clamp((now - previous) / 1000,0,.045);
  previous = now;
  if (state === "menu" && renderer && now-titleFrame > 65) {
    if (titleFrame === -Infinity) renderer.load({id:"title",depth:0,lights:[],fog:[.04,.02,.02],range:14});
    titleFrame = now;
    drawTitle(renderer,canvas,reducedMotion.matches ? 0 : now/1000);
  }
  if (state === "playing") {
    time += dt;
    walk(dt);
    if (state === "playing") {
      const target = nearby();
      if (taps.has("KeyE") || (round.role === "griner" && taps.has("KeyX"))) interact(target);
      if (state === "playing" && taps.has("KeyF")) action();
      if (state === "playing") updateEffects(dt);
      if (state === "playing") updateActors(dt);
      if (state === "playing") updateHud(nearby());
    }
    taps.clear();
    draw();
  } else if (state === "descending") {
    updateDescent(now);
    draw();
  } else if (state === "death") {
    updateDeath(now);
    draw();
  }
  if (ambience) {
    const near = state === "playing" ? level.actors.reduce((d,actor) =>
      actor.active && actor.type !== "bot" ? Math.min(d,distance(actor,player)) : d, 25) : 25;
    ambience.gain.setTargetAtTime(state === "playing" ? .11 + .16*(1-near/25) : 0,audio.currentTime,.2);
  }
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);
