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
const soundBuffers = new Map();
const roar = new Audio("sounds/roar.wav");
roar.preload = "auto";
roar.volume = .25;
const killRoar = new Audio("sounds/roar-kill.wav");
killRoar.preload = "auto";
killRoar.volume = .40;

function playRoar(clip = roar) {
  if (muted) return;
  if (clip === killRoar) roar.pause();
  clip.currentTime = 0;
  clip.play().catch(() => {});
}

const music = new Audio();
music.loop = true;
let musicTrack;
let musicEnabled = false;

function syncMusic() {
  if (!musicEnabled) return;
  const track = state === "menu" ? "menu" :
    state === "playing" || state === "descending" ? level.id : null;
  if (muted || document.hidden || !track) {
    music.pause();
    return;
  }
  if (track !== musicTrack) {
    musicTrack = track;
    music.src = `sounds/music-${track}.mp3`;
  }
  if (music.paused) music.play().catch(() => {});
}

function enableMusic(event) {
  if (!event.isTrusted || !music.paused) return;
  musicEnabled = true;
  syncMusic();
}
document.addEventListener("click", enableMusic);
document.addEventListener("keydown", enableMusic);
document.addEventListener("visibilitychange", syncMusic);

async function loadSound(kind) {
  const response = await fetch(`sounds/${kind}.wav`);
  if (!response.ok) throw new Error(`Son indisponible : ${kind}`);
  return audio.decodeAudioData(await response.arrayBuffer());
}

async function loadSoundBank(ambienceBed, oscillators) {
  const effects = Object.keys(sounds).map(async kind => {
    soundBuffers.set(kind, await loadSound(kind));
  });
  const background = loadSound("ambience").then(buffer => {
    const now = audio.currentTime;
    const source = audio.createBufferSource();
    const gain = audio.createGain();
    source.buffer = buffer;
    source.loop = true;
    source.connect(gain).connect(ambience);
    gain.gain.setValueAtTime(0, now);
    gain.gain.linearRampToValueAtTime(1, now + .15);
    source.start();
    ambienceBed.gain.setValueAtTime(1, now);
    ambienceBed.gain.linearRampToValueAtTime(0, now + .15);
    for (const oscillator of oscillators) oscillator.stop(now + .15);
  });
  await Promise.allSettled([...effects, background]);
}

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
    const ambienceBed = audio.createGain();
    ambienceBed.connect(ambience);
    const oscillators = [];
    for (const [frequency, pan] of [[48, -.45], [72.5, .45]]) {
      const oscillator = audio.createOscillator();
      const panner = audio.createStereoPanner();
      panner.pan.value = pan;
      oscillator.frequency.value = frequency;
      oscillator.connect(panner).connect(ambienceBed);
      oscillator.start();
      oscillators.push(oscillator);
    }
    if (location.protocol !== "file:") void loadSoundBank(ambienceBed, oscillators);
  }
  audio?.resume().catch(() => {});
}
const sounds = {
    glass: [.27, .49, 1050, 130, 2700],
    boom: [.67, .85, 104, 35, 510],
    scream: [.92, .70, 380, 72, 2000],
    bite: [.34, .82, 145, 30, 1200],
    pick: [.49, .85, 1540, 94, 4300],
    fall: [.49, .45, 70, 32, 235],
    button: [.18, .18, 188, 72, 320],
    splash: [.10, .15, 140, 50, 900],
    pickup: [.2, .14, 380, 625, 740],
    step: [.12, .23, 78, 42, 380],
    clack: [.098,.49,1570,430,3100],
    growl: [.53,.54,86,52,530],
    wings: [.40,.44,59,28,680],
    scrape:[.37,.68,237,157,1910]
};

function effect(kind, strength = 1, pan = 0) {
  if (!audio || muted || !sounds[kind]) return;
  const gain = audio.createGain();
  if (pan) {
    const panner = audio.createStereoPanner();
    panner.pan.value = pan;
    gain.connect(panner).connect(master);
  } else gain.connect(master);
  const buffer = soundBuffers.get(kind);
  if (buffer) {
    const source = audio.createBufferSource();
    gain.gain.value = strength;
    source.buffer = buffer;
    source.connect(gain);
    source.start();
    return;
  }
  const [duration, volume, start, end, cutoff] = sounds[kind];
  const now = audio.currentTime;
  gain.gain.setValueAtTime(Math.max(.001,volume*strength), now);
  gain.gain.exponentialRampToValueAtTime(.001, now + duration);
  const oscillator = audio.createOscillator();
  oscillator.type = kind === "scream" || kind === "growl" ? "sawtooth" :
    kind === "clack" || kind === "scrape" ? "triangle" : "sine";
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
  if (kind === "scrape" || kind === "clack") {
    filter.type = "bandpass";
    filter.Q.value = kind === "scrape" ? 1.15 : 3.8;
    filter.frequency.exponentialRampToValueAtTime(cutoff*.42,now+duration);
  }
  noise.connect(filter).connect(gain);
  noise.start();
}

const soundButton = $(".sound");
function syncSound() {
  soundButton.textContent = muted ? "Son coupé" : "Son activé";
  soundButton.setAttribute("aria-pressed", String(muted));
  if (master) master.gain.value = muted ? 0 : .25;
  roar.muted = muted;
  killRoar.muted = muted;
  syncMusic();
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
    <dt><kbd>Espace</kbd> <kbd>⇧</kbd></dt><dd>Dans l’eau, maintenez pour remonter ou plonger</dd>
    <dt><kbd>E</kbd></dt><dd>Interagir</dd>
    <dt><kbd>E</kbd> ou clic gauche</dt><dd>Miner le cristal devant vous avec une pioche équipée</dd>
    <dt><kbd>X</kbd> ou clic gauche</dt><dd>Dévorer un PNJ à portée en Griner</dd>
    <dt><kbd>F</kbd></dt><dd>Lancer la dynamite ou hurler pour figer les PNJ</dd>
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
  syncMusic();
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
  player = {...level.spawn, pitch: 0, height: floorAt(level,level.spawn.x,level.spawn.z), velocity: 0, stamina: 1, step: 0, swing: 0, safeUntil: time + 2.2, stepsAt:0};
}

function enterLevel(id) {
  level = makeLevel(id, round.mode === "versus", round.mode === "mimic");
  $("#names").replaceChildren();
  if (round.mode === "versus") {
    round.total = level.actors.length;
    for (const actor of level.actors) {
      actor.label = document.createElement("span");
      actor.label.textContent = "PNJ · " + actor.nickname;
      actor.label.style.setProperty("--tint", actor.color);
      $("#names").append(actor.label);
    }
  }
  if (round.mode === "mimic") {
    round.mimic = level.actors[Math.floor(Math.random()*level.actors.length)];
    round.revealAt = 12+Math.random()*12;
    round.mineStage = level.mineStages.length;
  }
  renderer.load(level);
  player = null;
  if (round.mode === "normal") {
    for (const actor of level.actors) actor.engageAt = time + (actor.type === "spider" ? 9 : 0);
  }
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

const DRAW_TIME = 10;
const TRANSFORMATION = 1.6;
const SURVIVAL = 180;

function start(mode, map = "prison") {
  enableAudio();
  if (!renderer) {
    showPanel("WebGL est indisponible", "Gilla", "<p>Le rendu 3D nécessite WebGL dans le navigateur.</p>", [["Retour"]]);
    return;
  }
  time = 0;
  $("#swatch").replaceChildren();
  round = {mode, role:mode === "versus" ? "waiting" : "explorer", tokens: 10, owned: new Set(), dynamite:mode === "normal" ? HITS_TO_KILL : 0, left: SURVIVAL, caught: 0, screamAt: 0, mineStage: 0};
  enterLevel(map);
  if (mode === "normal") tell("E au tableau pour la couleur, au stand pour la dynamite et les accessoires.",6);
  lockPointer();
}

function chooseVersusMap() {
  showPanel("Choisir une carte", "Mode décisif", null, [
    ...["prison","maze"].map(id => [LEVELS[id].name, () => start("versus",id)]),
    ["Retour au menu"]
  ]);
}

$('[data-mode="normal"]').addEventListener("click", () => start("normal"));
$('[data-mode="versus"]').addEventListener("click", chooseVersusMap);
$('[data-mode="mimic"]').addEventListener("click", () => start("mimic","mine"));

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
    if (event.button === 0) {
      if (round.role === "griner") taps.add("KeyX");
      else if (round.pick) taps.add("Mine");
    }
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

const goods = [
  ["charge","Dynamite",1,"stock",'<path d="M33 14Q33 3 46 7" fill="none" stroke="#fdc280" stroke-width="3"/><rect x="17" y="13" width="31" height="31" rx="6" fill="#db4236"/><path d="M26 14V43M38 14V43" stroke="#912425" stroke-width="3"/><path d="M16 24H49V33H16" fill="#ffcc88"/>'],
  ["crown","Couronne",3,"hat",'<path d="M10 12L23 24L32 6L41 24L54 12L48 40H16Z" fill="#fcb941"/><path d="M16 35H48" stroke="#ffe8a6" stroke-width="4"/><path d="M32 20L37 26L32 32L27 26Z" fill="#ce3031"/>'],
  ["top","Haut-de-forme",2,"hat",'<path d="M18 37L15 7Q32 3 49 7L46 37" fill="#867299"/><path d="M18 30H46" stroke="#d05246" stroke-width="7"/><ellipse cx="32" cy="37" rx="27" ry="5" fill="#b09cc6"/>'],
  ["helmet","Casque",2,"hat",'<path d="M10 36Q10 10 32 10T54 36" fill="#e58a31"/><rect x="6" y="33" width="52" height="7" rx="3" fill="#ffcb64"/><circle cx="32" cy="23" r="9" stroke="#664135" stroke-width="4" fill="#ffffcd"/>'],
  ["goggles","Lunettes de protection",4,"goggles",'<path d="M5 22H59" stroke="#71878c" stroke-width="7"/><rect x="12" y="13" width="40" height="23" rx="8" fill="#34616d" stroke="#bce2e6" stroke-width="3"/><path d="M32 14V35" stroke="#bce2e6" stroke-width="3"/>'],
  ["respirator","Masque antipoussière",5,"mask",'<path d="M13 16L32 10L51 16V31L32 42L13 31Z" fill="#849797"/><circle cx="23" cy="27" r="6" fill="#324449"/><circle cx="41" cy="27" r="6" fill="#324449"/>'],
  ["mining-lamp","Casque à lampe double",7,"hat",'<path d="M10 37Q10 10 32 10T54 37Z" fill="#dd9c32"/><rect x="6" y="34" width="52" height="6" rx="3" fill="#ffce72"/><circle cx="24" cy="24" r="6" fill="#ffffcd"/><circle cx="40" cy="24" r="6" fill="#ffffcd"/>'],
  ...[["iron","Pioche en fer",2,"#b5cad1"],["gold","Pioche en or",3,"#ffc453"],["steel","Pioche en acier",8,"#9ccef2"]].map(([id,name,cost,color]) =>
    [id,name,cost,"pick",`<g transform="rotate(36 32 24)"><rect x="29" y="3" width="6" height="45" rx="3" fill="#be7444"/><path d="M5 22Q29 -9 59 22Q32 10 5 22" fill="${color}"/></g>`])
];

function icon(id) {
  return `<svg viewBox="0 0 64 50" aria-hidden="true">${goods.find(g => g[0] === id)[4]}</svg>`;
}

function shopPanel(item) {
  viewState("pause");
  if (!item.visited) {
    item.visited = true;
    round.tokens += 4;
  }
  const shop = document.createElement("div");
  shop.className = "shop";
  shop.innerHTML = `<svg class="crusher" viewBox="0 0 60 50" aria-hidden="true">
    <path d="M3 3H57L46 23V42H14V23Z" fill="#916c51" stroke="#efb56f" stroke-width="3"/>
    <path d="M11 12H49" stroke="#39211d" stroke-width="6"/>
    <g fill="#382928" stroke="#efcd9b" stroke-width="5" stroke-dasharray="5 3">
    <circle cx="20" cy="30" r="10"/><circle cx="40" cy="30" r="10"/></g></svg>
    <div class="balance" aria-live="polite"></div><div class="shelf"></div>
    <small>+4 jetons par nouveau stand · Dynamite de secours disponible au comptoir · Équipez une pioche · 5 coups par cristal au sol</small>`;
  const shelf = shop.querySelector(".shelf");
  function refresh() {
    shop.querySelector(".balance").textContent = `${round.tokens} jetons · Dynamite × ${round.dynamite}`;
    goods.forEach(([id,name,price,slot],i) => {
      const button = shelf.children[i].querySelector("button");
      const owned = round.owned.has(id);
      const emergency = slot === "stock" && round.tokens < price && round.dynamite < HITS_TO_KILL;
      button.disabled = !owned && price > round.tokens && !emergency;
      button.textContent = owned ? round[slot] === id ? "Retirer" : "Équiper" : emergency ? "Recharger" : `Acheter · ${price}`;
      button.setAttribute("aria-label", button.textContent + " · " + name);
    });
  }
  for (const [id,name,price,slot] of goods) {
    const card = document.createElement("div");
    card.innerHTML = `${icon(id)}<strong>${name}</strong><button type="button"></button>`;
    card.querySelector("button").onclick = () => {
      if (!round.owned.has(id)) {
        if (round.tokens < price) {
          if (slot !== "stock" || round.dynamite >= HITS_TO_KILL) return;
          round.dynamite = HITS_TO_KILL;
        } else {
          round.tokens -= price;
          if (slot === "stock") round.dynamite++;
          else round.owned.add(id);
        }
      }
      if (slot !== "stock") round[slot] = round[slot] === id ? null : id;
      $("#swatch").innerHTML = round.hat ? icon(round.hat) : "";
      effect("pickup");
      refresh();
    };
    shelf.append(card);
  }
  refresh();
  showPanel("Le comptoir", "Distributeur de la mine", shop, [["Reprendre", resume]]);
}

function facing(item) {
  const d = distance(player, item);
  if (d < .5) return true;
  return ((item.x-player.x)*Math.sin(player.yaw) + (item.z-player.z)*Math.cos(player.yaw)) / d > .36;
}

const interactText = {
  palette: "Choisir sa couleur", shop: "Ouvrir le comptoir", button: "Appuyer sur le bouton rouge",
  crystal: "Miner le cristal", lift: "Prendre l’ascenseur", hole: "Sauter dans le trou", bot: "Dévorer le survivant"
};

function nearby() {
  if (time < round.chaseAt) return;
  if (round.role === "griner") {
    return level.actors.filter(actor => actor.active && actor.type === "bot" &&
      Math.abs(player.height-actor.y) < .6 && distance(player,actor) < 1.85 && facing(actor) && clearLine(player,actor))
      .sort((a,b) => distance(player,a) - distance(player,b))[0];
  }
  if (round.mode !== "normal") return;
  return level.objects.filter(item => item.type !== "crystal" && interactText[item.type] && !item.open && !item.used &&
    distance(player,item) < (item.type === "button" ? 2.2 : 2.5) && facing(item))
    .sort((a,b) => distance(player,a) - distance(player,b))[0] ?? nearbyCrystal();
}

function nearbyCrystal() {
  if (level.id !== "mine") return;
  return level.objects.filter(item => item.type === "crystal" && item.mount === "ground" && !item.open &&
    Math.hypot(distance(player,item),player.height) < 3.4 && facing(item) && clearLine(player,item))
    .sort((a,b) => distance(player,a) - distance(player,b))[0];
}

function interact(item) {
  if (!item) return;
  switch (item.type) {
  case "palette":
    palettePanel();
    break;
  case "crystal": {
    if (item.open) break;
    if (!round.pick) {
      tell("Achetez et équipez une pioche au comptoir.");
      break;
    }
    item.hits = (item.hits ?? 0)+1;
    round.minedAt = time;
    addParticles(item.x,item.y+item.scale*.38,item.z,item.hits === CRYSTAL_HITS ? 24 : 6,item.color);
    effect("pick");
    if (item.hits < CRYSTAL_HITS) {
      tell(`Cristal · ${item.hits} / ${CRYSTAL_HITS} coups`);
      break;
    }
    const reward = round.pick === "steel" ? 4 : round.pick === "gold" ? 3 : 2;
    item.open = true;
    round.tokens += reward;
    tell(`+${reward} jetons · ${round.tokens} au total`);
    break;
  }
  case "shop":
    shopPanel(item);
    break;
  case "button": {
    for (const control of level.objects) {
      if ((control.type === "door" && control.number === item.door) ||
          (control.type === "button" && control.door === item.door)) control.open = true;
    }
    effect("button");
    tell(`Porte ${item.door} ouverte.`);
    break;
  }
  case "lift":
    effect("button");
    descend("mine", touchQuery.matches ? "Maintenez ↓ pour plonger et ↑ pour remonter." :
      "Maintenez ⇧ pour plonger et Espace pour remonter.");
    break;
  case "hole":
    effect("fall");
    descend("maze", "Backrooms · Chassez le mannequin et le singe-araignée à la dynamite.");
    break;
  case "bot":
    capture(item);
    break;
  }
}

function clearLine(from, to, radius = .12) {
  const tiered = level.id === "prison" && level.versus;
  const steps = Math.ceil(distance(from,to) / (tiered ? .25 : .4));
  let height = tiered ? floorAt(level,from.x,from.z) : 0;
  for (let i=1; i<=steps; i++) {
    const t = i / steps;
    const x = from.x+(to.x-from.x)*t, z = from.z+(to.z-from.z)*t;
    if (i < steps && blocked(level,x,z,radius,true)) return false;
    if (tiered) {
      const next = floorAt(level,x,z);
      if (next-height > .23) return false;
      height = next;
    }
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
  addParticles(item.x,item.y+1.55,item.z,27,[.48,.76,.85]);
  effect("glass");
  tell("Traversez la passerelle puis descendez dans le hall.");
}

function action() {
  if (time < round.chaseAt) return;
  if (round.role === "griner") {
    if (time < round.screamAt) return;
    round.screamAt = time + 7;
    playRoar();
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
  if (round.mode !== "normal") return;
  if (!round.dynamite) {
    tell("Rechargez au comptoir le plus proche.");
    return;
  }
  round.dynamite--;
  const speed = waterAt(level,player.x,player.z) ? 7 : 12;
  charges.push({x: player.x, z: player.z, y: 1.14 + player.height, vx: Math.sin(player.yaw)*speed,
    vz: Math.cos(player.yaw)*speed, vy: 3 + player.pitch*6, yaw:player.yaw,
    spin:0, sparkAt:time, timer:1.55});
}

function blastLine(from,to) {
  const steps = Math.ceil(distance(from,to)/.25);
  for (let step=1; step<steps; step++) {
    const t = step/steps;
    const x = from.x+(to.x-from.x)*t, z = from.z+(to.z-from.z)*t;
    const y = from.y+(to.y-from.y)*t;
    const bore = tunnelBounds(level,x,z);
    if (blocked(level,x,z,.05) || y < floorAt(level,x,z)-.06 ||
        (y < bore.bottom || y > bore.top)) return false;
  }
  return true;
}

function updateEffects(dt) {
  for (const item of level.objects) {
    if (item.type === "door" && item.open) item.lift = Math.min(3.46, (item.lift || 0) + dt*4);
  }
  for (const charge of charges) {
    charge.timer -= dt;
    charge.spin += dt*Math.min(9,Math.hypot(charge.vx,charge.vz)*1.7);
    if (time >= charge.sparkAt) {
      charge.sparkAt = time+.035;
      const [x,y,z] = fusePoint(charge,.34,.037);
      particles.push({x,y,z,vx:(Math.random()-.5)*1.4,vy:1.2,vz:(Math.random()-.5)*1.4,
        life:.13,color:[1.45,.64,.12],gravity:8,glow:true});
    }
    const x = charge.x + charge.vx*dt, z = charge.z + charge.vz*dt;
    if (!blocked(level,x,z,.14)) {
      charge.x = x;
      charge.z = z;
    } else {
      charge.vx *= -.24;
      charge.vz *= -.24;
    }
    charge.vy -= 9*dt;
    const bore = tunnelBounds(level,charge.x,charge.z,.12);
    const ground = Math.max(bore.bottom,floorAt(level,charge.x,charge.z))+.12;
    const roof = Math.min(bore.top-.09,level.height-.12);
    charge.y = clamp(charge.y+charge.vy*dt,ground,roof);
    if (charge.y === roof && charge.vy > 0) charge.vy = 0;
    if (charge.y === ground) {
      const drag = Math.exp(-7*dt);
      charge.vx *= drag;
      charge.vz *= drag;
      const flat = Math.round(charge.spin/Math.PI)*Math.PI;
      charge.spin += (flat-charge.spin)*(1-drag);
    }
    if (charge.timer > 0) continue;
    bursts.push({x:charge.x, y:charge.y, z:charge.z, life:1.4});
    addParticles(charge.x,charge.y+.33,charge.z,42,[1.22,.44,.10]);
    for (let i=0;i<32;i++) {
      const angle = i*2.39996, speed = 1+Math.random()*5;
      particles.push({x:charge.x,y:charge.y+.12,z:charge.z,vx:Math.cos(angle)*speed,
        vy:1+Math.random()*2.2,vz:Math.sin(angle)*speed,life:.8+Math.random()*1.15,
        color:[.32,.29,.26],gravity:-.2,smoke:true});
    }
    effect("boom");
    let kills = 0, injured;
    for (const actor of level.actors) {
      if (!actor.active || actor.type === "bot") continue;
      const up = actor.surface?.up ?? [0,spiderOnCeiling(actor) ? -1 : 1,0];
      const body = {x:actor.x+up[0],y:(actor.y ?? 0)+up[1],z:actor.z+up[2]};
      const reach = Math.hypot(distance(actor,charge),(body.y-charge.y)*.78);
      if (reach >= 5.2 || !blastLine(charge,body)) continue;
      actor.health--;
      if (actor.health === 0) {
        actor.active = false;
        kills++;
      } else {
        injured = actor;
        actor.stunnedUntil = time+.75;
      }
    }
    if (kills) tell(kills === 1 ? "Un monstre a été éliminé." : `${kills} monstres ont été éliminés.`);
    else if (injured) tell(`${injured.name} · ${HITS_TO_KILL-injured.health} / ${HITS_TO_KILL} explosions`);
    if (Math.hypot(distance(player,charge),player.height+1-charge.y) < 2.35 &&
        blastLine(charge,{...player,y:player.height+1})) die(null);
  }
  charges = charges.filter(charge => charge.timer > 0);
  for (const burst of bursts) burst.life -= dt;
  bursts = bursts.filter(burst => burst.life > 0);
  for (const p of particles) {
    const x = p.x+p.vx*dt, z = p.z+p.vz*dt;
    if (!blocked(level,x,z,.02)) {
      p.x = x;
      p.z = z;
    }
    p.y = Math.max(floorAt(level,p.x,p.z)+.025,p.y+p.vy*dt);
    p.vy -= (p.gravity ?? 11)*dt;
    if (p.smoke) {
      p.vx *= 1-dt*2;
      p.vz *= 1-dt*2;
    }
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
  const swimming = waterAt(level,player.x,player.z);
  const dive = keys.has("ShiftLeft") || keys.has("ShiftRight");
  if (round.mode === "normal" && level.id === "mine" && player.x >= level.mineStages[round.mineStage]) {
    round.mineStage++;
    tell(round.mineStage === 1 ? "Un second bassin vous sépare de la grotte aux cristaux." :
      "La grotte aux cristaux. Cherchez le trou tout au fond.", 5);
  }
  const sprint = dive && player.stamina > .06 && length > .1 && !swimming;
  player.stamina = clamp(player.stamina + dt*(sprint ? -.22 : .32),0,1);
  const floor = floorAt(level,player.x,player.z);
  if (swimming) {
    const bore = tunnelBounds(level,player.x,player.z,.28);
    const ceiling = Math.min(bore.top-1.80,-.15);
    const rise = Number(keys.has("Space")) - Number(dive);
    const drift = player.height < -1.9 && forward > .01 ? Math.sin(player.pitch)*forward*1.6 : 0;
    player.height = clamp(player.height + (rise ? rise*3.1 : drift)*dt,Math.max(floor,bore.bottom),ceiling);
    player.velocity = 0;
  }
  if (taps.has("Space") && player.height === floor && !swimming && round.role !== "griner" &&
      tileAt(level,player.x,player.z) !== "t") {
    player.velocity = 4.65;
    player.jumpStartedAt = time;
  }
  if (!swimming && (player.height > floor || player.velocity > 0)) {
    player.velocity -= dt*12.7;
    player.height = Math.max(floor,player.height+player.velocity*dt);
    if (player.height === floor) player.velocity = 0;
  }
  if (!blocked(level,player.x,player.z,.42,true)) player.lastGround = {x:player.x,z:player.z};
  let moved = 0;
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
    const advance = (x,z) => {
      const current = floorAt(level,player.x,player.z);
      const next = floorAt(level,x,z);
      if (blocked(level,x,z) || level.objects.some(item =>
        item.type === "shop" && Math.abs(x-item.x)<.72 && Math.abs(z-item.z)<1.17)) return;
      const nextTile = tileAt(level,x,z);
      const inWater = waterAt(level,player.x,player.z);
      const entersWater = isWater(nextTile);
      if (level.id === "mine") {
        const bore = tunnelBounds(level,x,z,.28);
        if (player.height+1.80 > bore.top+.001 || player.height < bore.bottom-.001) return;
        if (inWater && !entersWater && player.height < -.42) return;
        if (inWater && !entersWater) player.height = next;
        if (!inWater && entersWater) {
          player.height = -.15;
          effect("splash");
        }
      }
      const onSteps = tileAt(level,player.x,player.z) === ">" || tileAt(level,x,z) === ">";
      const followsStep = onSteps && player.height === current && Math.abs(next-current) < .46;
      if (next > player.height && !followsStep) return;
      player.x = x;
      player.z = z;
      if (followsStep) player.height = next;
    };
    advance(player.x+dx,player.z);
    advance(player.x,player.z+dz);
    if (floor && !floorAt(level,player.x,player.z)) messageUntil = time;
    moved = distance(before,player);
    player.step += moved;
    const cadence = swimming ? 1.4 : 1.66;
    if (player.step >= player.stepsAt && (swimming || player.height === floor)) {
      player.stepsAt = player.step+cadence;
      effect(swimming ? "splash" : "step");
    }
  }
  player.moving = moved > .001;
  const amplitude = moved && (swimming || player.height === floor) && !reducedMotion.matches ?
    Math.sin(player.step*Math.PI*(swimming ? .63 : 1)) : 0;
  player.swing += (amplitude-player.swing)*Math.min(1,dt*14);
  const ground = tileAt(level,player.x,player.z);
  if (level.id === "mine") player.swimming = isWater(ground);
  if (player.jumpStartedAt !== undefined && (player.swimming || player.height === floorAt(level,player.x,player.z))) {
    player.jumpStartedAt = undefined;
  }
  if (ground === "!" && player.height < .16) die(null);
  if (ground === "O" && player.height < .16) interact(level.objects.find(item => item.type === "hole"));
}

function patrol(actor) {
  if (level.id === "maze") {
    if (!actor.unvisitedRooms?.length) actor.unvisitedRooms = [...level.roomStops];
    let nearest = actor.unvisitedRooms[0];
    let shortest = Infinity;
    for (const stop of actor.unvisitedRooms) {
      if (distance(actor,stop) > (shortest+1)*TILE) continue;
      const path = pathTo(level,actor,stop);
      if (path && path.length < shortest) {
        nearest = stop;
        shortest = path.length;
      }
    }
    return nearest;
  }

  for (let attempt = 0; attempt < 8; attempt++) {
    const angle = Math.random() * Math.PI * 2;
    const radius = 3 + Math.random() * 8;
    const target = {x: actor.home.x+Math.cos(angle)*radius,z: actor.home.z+Math.sin(angle)*radius};
    if (!blocked(level,target.x,target.z,.4,true)) return target;
  }
  return actor.home;
}

// Garder une destination lointaine tant que la menace ne coupe pas la route.
function escapeRoute(actor, hunter) {
  const candidates = [];
  for (let i=0; i<32; i++) {
    const node = point(1+Math.floor(Math.random()*(level.width-2)), 1+Math.floor(Math.random()*(level.depth-2)));
    if (blocked(level,node.x,node.z,.4,true)) continue;
    const gap = distance(node,actor);
    if (gap < 18) continue;
    const score = distance(node,hunter) - gap*.78 + Math.random()*14 -
      (actor.lastStop && distance(actor.lastStop,node)<24 ? 30 : 0);
    candidates.push({node,score});
  }
  actor.lastStop = {x:actor.x,z:actor.z};
  candidates.sort((a,b) => b.score-a.score);
  actor.target = candidates.slice(0,8).find(({node}) => pathTo(level,actor,node)?.length)?.node ?? patrol(actor);
  actor.fleeAt = time + 2;
}

function moveActor(actor, target, speed, dt) {
  const direct = actor.type !== "bot" && !level.mimic && clearLine(actor,target,.32);
  if (direct) {
    actor.path = null;
    actor.planAt = 0;
  }
  if (!direct && (time >= (actor.planAt || 0) || actor.destination !== target)) {
    actor.destination = target;
    actor.path = pathTo(level, actor, target);
    actor.planAt = actor.type === "bot" ? Infinity : time + .43 + Math.random()*.24;
  }
  while (actor.path?.length && distance(actor,actor.path[0]) < .32) actor.path.shift();
  // Ne pas reprendre un ancien chemin après avoir pris un raccourci.
  if (actor.type === "bot" && !level.mimic && actor.path?.length > 1 && clearLine(actor,actor.path[1],.38)) actor.path.shift();
  const next = actor.type === "bot" ? actor.path?.[0] ?? target :
    direct || (level.mimic && actor.path?.length === 0) ? target : actor.path?.[0];
  if (!next) return;
  const gap = distance(actor,next);
  if (gap < .08) return;
  const stride = Math.min(gap,speed*dt*(actor.swimming ? .74 : 1));
  const dx = (next.x-actor.x)/gap*stride, dz = (next.z-actor.z)/gap*stride;
  actor.angle = Math.atan2(dx,dz);
  const advance = (x,z) => {
    if (blocked(level,x,z,.27,true)) return;
    if (level.id === "mine") {
      const bore = tunnelBounds(level,x,z,.27);
      const height = actor.scale*(headHeight(actor.type)+.35);
      if (waterAt(level,x,z) ? bore.top-bore.bottom < actor.scale*1.95 :
          (actor.jump ?? 0)+height > bore.top) return;
    }
    if (!level.mimic && !actor.climbStart) {
      const height = floorAt(level,x,z);
      if (height-floorAt(level,actor.x,actor.z) > .23) return;
      actor.y = height+(actor.jump ?? 0);
    }
    actor.x = x;
    actor.z = z;
  };
  advance(actor.x+dx,actor.z);
  advance(actor.x,actor.z+dz);
  if (level.mimic) updateActorHeight(actor,0);
}

function findClimbingWall(actor, target) {
  const corner = {col:Math.floor(actor.x/TILE),row:Math.floor(actor.z/TILE)};
  const candidates = [];
  for (let row=corner.row-3; row<=corner.row+3; row++) for (let col=corner.col-3; col<=corner.col+3; col++) {
    if (!level.navigation[row]?.[col]) continue;
    const centerPoint = point(col,row);
    for (const [dx,dz] of cardinalDirections) {
      if (level.cells[row+dz]?.[col+dx] !== "#") continue;
      const wall = {x:centerPoint.x+dx*1.06,z:centerPoint.z+dz*1.06,nx:-dx,nz:-dz};
      if (!clearLine(centerPoint,wall,.30) || blocked(level,wall.x,wall.z,.30,true)) continue;
      candidates.push({wall,score:distance(actor,wall)+.62*distance(target,wall)});
    }
  }
  candidates.sort((a,b) => a.score-b.score);
  return candidates.find(({wall}) => pathTo(level,actor,wall) !== null)?.wall;
}

function moveSpider(actor, target, dt, chasing) {
  const top = level.height-.10;
  actor.climb ??= actor.climbStart;
  actor.switchAt ??= time+2;
  if (actor.climb === "ceiling" || actor.climb === "floor") {
    const onCeiling = actor.climb === "ceiling";
    if (chasing && time >= actor.switchAt) {
      actor.wall = findClimbingWall(actor,target);
      actor.switchAt = time+2;
      if (actor.wall) actor.climb = onCeiling ? "toDescent" : "toAscent";
    }
    if (!actor.wall) moveActor(actor,target,actor.speed*(onCeiling ? .87 : 1),dt);
  }
  if (actor.climb === "toDescent" || actor.climb === "toAscent") {
    if (!actor.wall) return;
    if (distance(actor,actor.wall) > .08) {
      moveActor(actor,actor.wall,actor.speed,dt);
      return;
    }
    actor.climb = actor.climb === "toDescent" ? "down" : "up";
  }
  if (actor.climb === "up" || actor.climb === "down") {
    const {nx,nz} = actor.wall;
    const ascending = actor.climb === "up";
    actor.y = clamp(actor.y+dt*(ascending ? 3.8 : -3.8),0,top);
    const cornerHeight = Math.min(2.5,top/2);
    const turnAtCorner = t => t*t*(3-2*t)*Math.PI/2;
    const lower = clamp(actor.y/cornerHeight,0,1);
    const upper = clamp((actor.y-top+cornerHeight)/cornerHeight,0,1);
    const bend = turnAtCorner(lower)+turnAtCorner(upper);
    const turn = ascending ? 1 : -1;
    // Au milieu de la paroi, l’origine est à dix centimètres du support.
    const inset = .34*Math.sin(bend);
    actor.x = actor.wall.x-nx*inset;
    actor.z = actor.wall.z-nz*inset;
    actor.surface = {
      up:[nx*Math.sin(bend),Math.cos(bend),nz*Math.sin(bend)],
      forward:[-turn*nx*Math.cos(bend),turn*Math.sin(bend),-turn*nz*Math.cos(bend)],
      gap:.10*lower
    };
    actor.angle = Math.atan2(-turn*nx*Math.cos(bend),-turn*nz*Math.cos(bend));
    if (actor.y === 0 || actor.y === top) {
      actor.climb = ascending ? "ceiling" : "floor";
      actor.switchAt = time+(ascending ? 4.5 : 6.8);
      actor.wall = null;
      actor.surface = null;
    }
  }
}

function creatureSound(actor, dt) {
  if (actor.type === "angel") {
    actor.wingPhase = (actor.wingPhase ?? 0) + dt;
    if (actor.wingPhase < ANGEL_FLAP_PERIOD) return;
    actor.wingPhase %= ANGEL_FLAP_PERIOD;
  }
  const gap = Math.hypot(distance(actor,player),(actor.y ?? 0)-player.height);
  const reaches = {spider:25,angel:20,miner:29,griner:23,mimic:23,baby:15,ape:19,mannequin:16};
  const reach = reaches[actor.type];
  if (gap >= reach || time < (actor.soundAt ?? 0)) return;
  const dx = actor.x-player.x, dz = actor.z-player.z;
  const pan = clamp((dx*Math.cos(player.yaw)-dz*Math.sin(player.yaw))/Math.max(1,gap),-1,1)*.84;
  const gain = (.13+.87*(1-gap/reach)**1.35)*(clearLine(actor,player) ? 1 : .47);
  if (actor.type === "spider") {
    effect("clack",gain*(actor.click ? .68 : 1),pan);
    actor.click = !actor.click;
    actor.soundAt = time+(actor.click ? .11 : .27);
  } else if (actor.type === "angel") {
    effect("wings",gain*2.4,pan);
  } else if (actor.type === "miner" && actor.moving && !actor.growled) {
    effect("scrape",gain,pan);
    actor.growled = Math.random() < .24;
    actor.soundAt = time+.51+Math.random()*.25;
  } else {
    effect("growl",gain,pan);
    actor.growled = false;
    actor.soundAt = time+1.6+Math.random()*1.7;
  }
}

function capture(actor) {
  actor.active = false;
  round.caught++;
  addParticles(actor.x,actor.y+1.3,actor.z,24,[.56,.025,.02]);
  if (round.role === "griner") round.biteUntil = time + .46;
  playRoar(killRoar);
  if (round.mode === "mimic") return;
  if (round.caught === round.total) finish(true, "Vous avez dévoré tous les survivants.");
  else tell(`Survivants dévorés · ${round.caught} / ${round.total}`);
}

function chooseMonster() {
  const chosen = [...level.actors,player][Math.floor(Math.random()*(round.total+1))];
  round.chaseAt = time + TRANSFORMATION;
  round.role = chosen !== player ? "explorer" : "griner";
  round.hunter = chosen;
  playRoar();
  if (chosen !== player) {
    Object.assign(chosen, CREATURES.griner, {type:"griner", scale:CREATURES.bot.scale});
    chosen.label.className = "griner";
    chosen.label.style.removeProperty("--tint");
    chosen.label.textContent = chosen.nickname + " · GRINER";
    chosen.labelSize = null;
    tell(chosen.nickname + " se transforme en Griner ! Survivez 3 minutes.",5);
  } else {
    tell("Vous êtes le Griner ! F pour rugir · " + (touchQuery.matches ? "E" : "X ou clic gauche") + " pour dévorer.",6);
  }
}

function prepareChase() {
  if (round.role === "waiting") {
    for (const actor of level.actors) {
      const x = actor.startX + (actor.endX-actor.startX)*Math.min(1,time/8);
      const moved = Math.abs(x-actor.x);
      actor.x = x;
      actor.moving = moved > 0;
      actor.stride = (actor.stride ?? 0)+moved;
      if (time >= 8) actor.angle = Math.atan2(player.x-actor.x,player.z-actor.z);
    }
    if (time < DRAW_TIME) return false;
    chooseMonster();
  }
  const hunter = round.hunter;
  const progress = clamp(1-(round.chaseAt-time)/TRANSFORMATION,0,1);
  if (hunter !== player) {
    hunter.scale = CREATURES.bot.scale + (CREATURES.griner.scale-CREATURES.bot.scale)*progress;
    hunter.angle = Math.atan2(player.x-hunter.x,player.z-hunter.z);
    hunter.phase = progress;
    hunter.attack = progress<1 ? "scream" : null;
    if (progress<1 && !reducedMotion.matches) addParticles(hunter.x,hunter.y+progress*2,hunter.z,2,[.87,.08,.03]);
  }
  return progress === 1;
}

function updateMimic() {
  const actor = round.mimic;
  if (time < round.revealAt) {
    if (actor.type === "mimic") {
      actor.phase = clamp(1-(actor.engageAt-time)/.55,0,1);
      actor.scale = CREATURES.bot.scale+(.40*actor.phase);
    }
    return;
  }
  if (actor.type === "bot") {
    Object.assign(actor,{type:"mimic",name:"Le Mimique",speed:6.25,phase:0,engageAt:time+.55});
    round.hunter = actor;
    round.revealAt = time+8+Math.random()*8;
    playRoar();
  } else {
    Object.assign(actor,{type:"bot",speed:CREATURES.bot.speed,scale:CREATURES.bot.scale,engageAt:0});
    round.hunter = null;
    round.revealAt = time+9+Math.random()*15;
  }
  Object.assign(actor,{target:null,planAt:0,path:null,prey:null});
}

function updateSurvivor(actor, dt) {
  const hunter = round.hunter;
  const threat = hunter && distance(actor,hunter);
  const next = actor.path?.[0] ?? actor.target;
  if (!actor.checkAt || time >= actor.checkAt) {
    if (actor.checkpoint && distance(actor,actor.checkpoint)<1) actor.target = null;
    actor.checkpoint = {x:actor.x,z:actor.z};
    actor.checkAt = time+3;
  }
  if (!actor.target || distance(actor,actor.target)<.8 ||
      (hunter && time >= (actor.fleeAt ?? 0) && threat<14 && distance(next,hunter)<threat)) {
    if (hunter) escapeRoute(actor,hunter);
    else actor.target = patrol(actor);
  }

  if (hunter && threat<16 && actor.stamina === 1) actor.sprinting = true;
  if (hunter && threat<5 && !actor.swimming && !actor.jump && time >= (actor.jumpAt ?? 0) &&
      tileAt(level,actor.x,actor.z) !== "t") {
    actor.vy = 4.65;
    actor.jumpAt = time+1.4+Math.random()*1.8;
  }
  const before = {x:actor.x,z:actor.z};
  moveActor(actor,actor.target,actor.speed*(actor.sprinting ? 1.94 : 1),dt);
  const moved = distance(actor,before);
  actor.moving = moved > .001;
  actor.stride = (actor.stride ?? 0)+moved;
  if (!actor.sprinting || actor.moving) {
    actor.stamina = clamp(actor.stamina+dt*(actor.sprinting ? -.23 : .28),0,1);
    if (actor.stamina === 0) actor.sprinting = false;
  }
}

function updateActorHeight(actor, dt) {
  if (actor.climbStart) return;
  if (level.mimic) {
    actor.swimming = waterAt(level,actor.x,actor.z);
    if (actor.swimming) {
      const bore = tunnelBounds(level,actor.x,actor.z,.27);
      const prey = actor.type === "mimic" ? actor.prey : null;
      const depth = prey && waterAt(level,prey.x,prey.z) ? (prey === player ? player.height : prey.y) : -.85;
      const rise = clamp(depth-actor.y,-dt*2.7,dt*2.7);
      actor.y = clamp(actor.y+rise,Math.max(WATER_FLOOR,bore.bottom),Math.min(-.15,bore.top-actor.scale*1.95));
      actor.jump = actor.vy = 0;
      return;
    }
  }
  if (actor.jump || actor.vy > 0) {
    actor.vy -= 12.7*dt;
    actor.jump = Math.max(0,actor.jump+actor.vy*dt);
    if (!actor.jump) actor.vy = 0;
  }
  actor.y = floorAt(level,actor.x,actor.z)+(actor.jump ?? 0);
}

function updateActors(dt, elapsed) {
  if (round.mode === "versus") {
    if (!round.chasing) {
      round.chasing = prepareChase();
      if (!round.chasing) return;
    }
    round.left = SURVIVAL - (time-round.chaseAt);
    if (round.left <= 0) {
      finish(round.role !== "griner", round.role === "griner" ? "Le temps est écoulé. Des survivants se sont échappés." : "Vous avez tenu jusqu’à la fin du temps.");
      return;
    }
  }

  if (round.mode === "mimic") {
    round.left = SURVIVAL-time;
    if (round.left <= 0) {
      finish(true,"Vous avez survécu au Mimique.");
      return;
    }
    updateMimic();
  }

  for (const actor of level.actors) {
    if (!actor.active) continue;
    updateActorHeight(actor,dt);
    if (actor.type === "angel") creatureSound(actor,elapsed);
    if (actor.stunnedUntil > time) continue;
    if (actor.type === "bot") {
      updateSurvivor(actor,dt);
      continue;
    }
    const gap = distance(actor,player);
    if (actor.type === "angel" && gap < 18 && facing(actor) && clearLine(player,actor)) {
      actor.moving = false;
      continue;
    }
    const before = {x:actor.x, y:actor.y, z:actor.z};
    const alerted = time >= (actor.engageAt ?? 0);
    let target = gap < 20 && alerted && (level.id !== "maze" || clearLine(actor,player,.32)) ? player : null;
    if (round.mode === "versus" || (round.mode === "mimic" && alerted)) {
      // Poursuivre la même cible sauf si une autre est nettement plus accessible.
      target = actor.prey?.active ? actor.prey : null;
      for (const survivor of [player,...level.actors]) {
        if (survivor !== player && (survivor.type !== "bot" || !survivor.active)) continue;
        if (survivor === player && player.swimming && !level.mimic) continue;
        if (!target || distance(actor,survivor)+2 < distance(actor,target) ||
            (distance(actor,survivor)<1.2 && clearLine(actor,survivor))) target = survivor;
      }
      actor.prey = target;
    }
    if (!target) {
      if (actor.target && distance(actor,actor.target)<.65) {
        if (actor.unvisitedRooms) {
          actor.unvisitedRooms = actor.unvisitedRooms.filter(stop => stop !== actor.target);
        }
        actor.target = null;
      }
      if (!actor.target) actor.target = patrol(actor);
      target = actor.target;
    }
    if (actor.climbStart) {
      if (alerted) moveSpider(actor,target,dt,target === player);
      else moveActor(actor,target,actor.speed*.46,dt);
      actor.stride = (actor.stride ?? 0)+Math.hypot(distance(actor,before),actor.y-before.y);
    } else {
      moveActor(actor,target,actor.speed * (round.mode === "versus" ? 1.41 : 1),dt);
    }
    if (!actor.climbStart) actor.stride = (actor.stride ?? 0)+distance(actor,before);
    actor.moving = distance(actor,before) > .001 || actor.y !== before.y;
    if (actor.type !== "angel") creatureSound(actor,dt);
    const withinHeight = Math.abs(actor.y-player.height)<.6;
    if (alerted && gap < (actor.type === "baby" ? .75 : 1.02) && withinHeight &&
        (!player.swimming || level.mimic) && time > player.safeUntil && clearLine(actor,player)) {
      die(actor);
      return;
    }
    if (alerted && target.type === "bot" && target.active && Math.abs(actor.y-target.y)<.6 &&
        distance(actor,target)<.89 && clearLine(actor,target)) {
      capture(target);
      if (state !== "playing") return;
    }
  }
}

function die(actor) {
  if (state !== "playing") return;
  death = {actor, hat:round.hat, x:player.x, z:player.z, started: performance.now(), color:PALETTE[colorIndex][1]};
  if (actor && actor.type !== "baby") {
    const attacks = actor.type === "miner" ? ["bite","scream","pick"] : ["bite","scream"];
    death.attack = actor.type === "spider" ? "cocoon" : attacks[Math.floor(Math.random()*attacks.length)];
    effect("step");
  } else effect(actor ? "scream" : "fall");
  deathFrame = actor ? 0 : undefined;
  // En solo, garder la souris verrouillée pour reprendre dès la réapparition.
  clearControls();
  viewState("death");
}

function updateDeath(now) {
  const duration = death.attack === "cocoon" ? 2800 : death.attack ? 1550 : death.actor ? 740 : 900;
  const elapsed = now - death.started;
  if (elapsed < duration) {
    const flash = $("#flash");
    const jolt = elapsed / duration;
    flash.style.background = death.actor ? "#570902" : "#000";
    flash.style.opacity = death.actor ? String(.56 * (1-jolt)) : String(clamp(2*jolt,.05,1));
    if (death.attack) {
      const impact = death.attack === "scream" ? .39 : death.attack === "cocoon" ? .84 : .72;
      if (!death.hit && jolt >= impact) {
        if (death.actor.type === "griner") playRoar(killRoar);
        else effect(death.attack === "cocoon" ? "bite" : death.attack);
        death.hit = true;
      }
      flash.style.background = ["bite","cocoon"].includes(death.attack) ? "#100000" : "#570902";
      flash.style.opacity = clamp((jolt-impact)*4,0,.92);
    }
    if (death.actor) deathFrame = jolt;
    return;
  }
  $("#flash").style.opacity = 0;
  deathFrame = undefined;
  if (round.mode !== "normal") {
    finish(false, death.actor ? `${death.actor.name} vous a attrapé.` : "Vous avez été éliminé.");
  } else {
    corpse = death.attack === "cocoon" ? null : {...death, until:time+27};
    if (corpse && tileAt(level,corpse.x,corpse.z) === "!") {
      // Le corps reste visible au bord du gouffre.
      Object.assign(corpse,player.lastGround);
    }
    for (const actor of level.actors) {
      Object.assign(actor,actor.home,{planAt:0,target:null,path:null,soundAt:0});
      if (actor.climbStart) {
        Object.assign(actor,{climb:null,wall:null,switchAt:null,y:level.height-.10,engageAt:time+9,surface:null,stride:0});
      }
    }
    charges = [];
    if (level.id === "mine") round.mineStage = 0;
    spawn();
    viewState("playing");
    const cause = {cocoon:"vous a enroulé dans un cocon et vous a dévoré",bite:"vous a dévoré",scream:death.actor?.type === "griner" ? "a rugi devant vous" : "vous a hurlé dessus",pick:"vous a donné un coup de pioche"};
    tell(death.actor ? `${death.actor.name} ${cause[death.attack] ?? "vous a attrapé"}. Retour au début de la zone.` : "Retour au début de la zone.", 5);
  }
  death = null;
}

function finish(won, text) {
  viewState("ending");
  showPanel(won ? "Partie gagnée" : "Partie terminée", level.name, `<p>${text}</p>`, [
    ["Rejouer", () => start(round.mode,round.mode === "normal" ? "prison" : level.id)],
    ["Menu principal", toMenu]
  ]);
}

function setText(selector, value) {
  const node = $(selector);
  if (node.textContent !== value) node.textContent = value;
}

function updateHud(target) {
  const seconds = Math.max(0,Math.ceil(round.left));
  const timer = `${Math.floor(seconds/60)}:${String(seconds%60).padStart(2,"0")}`;
  setText("#countdown", round.role === "waiting" ? String(Math.ceil(DRAW_TIME-time)) : time < round.chaseAt ? "0" : "");
  setText("#stock", round.mode !== "normal" ? timer : `Dynamite × ${round.dynamite}`);
  setText("#notice", time < messageUntil ? message : "");
  const key = target?.type === "bot" && !touchQuery.matches ? "X" : "E";
  const interaction = target?.type === "crystal" && !round.pick ? "Une pioche est nécessaire" : interactText[target?.type];
  setText("#prompt", target ? `${key} · ${interaction}` : "");
  const monster = round.role === "griner";
  const rise = $('[data-key="Space"]');
  const dive = $('[data-key="ShiftLeft"]');
  rise.hidden = monster;
  rise.setAttribute("aria-label", player.swimming ? "Remonter" : "Sauter");
  dive.setAttribute("aria-label", player.swimming ? "Plonger" : "Courir");
  if (dive.textContent !== (player.swimming ? "↓" : "⇧")) dive.textContent = player.swimming ? "↓" : "⇧";
  const moveHint = player.swimming ? "<kbd>⇧</kbd> Plonger · <kbd>Espace</kbd> Remonter" : "<kbd>⇧</kbd> Courir";
  if ($("#move-hint").innerHTML !== moveHint) $("#move-hint").innerHTML = moveHint;
  $('[data-key="KeyF"]').hidden = !monster && round.mode !== "normal";
  $('[data-key="KeyE"]').hidden = !monster && round.mode !== "normal";
  $("#swatch").style.background = monster ? "#97938f" : PALETTE[colorIndex][1];
  $("#stamina").style.transform = `scaleX(${monster ? 1-clamp((round.screamAt-time)/7,0,1) : player.stamina})`;
  setText("#meter-label", monster ? "RUGISSEMENT" : "ENDURANCE");
  const hint = monster ? "<kbd>F</kbd> Rugir" : "<kbd>F</kbd> Dynamite";
  if ($("#action-hint").innerHTML !== hint) $("#action-hint").innerHTML = hint;
  $("#action-hint").hidden = !monster && round.mode !== "normal";
}

function labelVisible(camera,actor) {
  const steps = Math.ceil(distance(camera,actor)/.3);
  for (let i=1;i<steps;i++) {
    const t = i/steps;
    const x = camera.x+(actor.x-camera.x)*t, z = camera.z+(actor.z-camera.z)*t;
    const y = camera.y+(actor.y+2.4*actor.scale-camera.y)*t;
    const bore = tunnelBounds(level,x,z);
    if (tileAt(level,x,z)==="#" || y < floorAt(level,x,z) || y < bore.bottom || y > bore.top) return false;
  }
  return true;
}

function positionLabel(actor,camera,placed) {
  const label = actor.label;
  const dx = actor.x-camera.x, dz = actor.z-camera.z;
  const dy = actor.y+2.4*actor.scale-camera.y;
  const forward = dx*Math.sin(camera.yaw)+dz*Math.cos(camera.yaw);
  const depth = forward*Math.cos(camera.pitch)+dy*Math.sin(camera.pitch);
  label.hidden = !actor.active || depth<.6 || distance(actor,camera)>26 || !labelVisible(camera,actor);
  if (label.hidden) return;
  const focal = Math.max(1.3*canvas.clientHeight,.92*canvas.clientHeight**2/canvas.clientWidth)/2;
  const right = dx*Math.cos(camera.yaw)-dz*Math.sin(camera.yaw);
  const up = dy*Math.cos(camera.pitch)-forward*Math.sin(camera.pitch);
  const x = canvas.clientWidth/2+right*focal/depth;
  const y = canvas.clientHeight/2-up*focal/depth;
  const {width,height} = actor.labelSize ??= {width:label.offsetWidth,height:label.offsetHeight};
  const bounds = {left:x-width/2, right:x+width/2, top:y-height, bottom:y};
  label.hidden = bounds.right < 0 || bounds.left > canvas.clientWidth ||
    bounds.bottom < 0 || bounds.top > canvas.clientHeight;
  if (label.hidden) return;
  let overlap;
  while ((overlap = placed.find(rect => bounds.left < rect.right+4 && bounds.right > rect.left-4 &&
      bounds.top < rect.bottom+4 && bounds.bottom > rect.top-4))) {
    bounds.bottom = overlap.top-4;
    bounds.top = bounds.bottom-height;
  }
  placed.push(bounds);
  label.style.left = x+"px";
  label.style.top = bounds.bottom+"px";
}

function draw() {
  const vertices = [], glass = [], attacker = [];
  const swimming = waterAt(level,player.x,player.z);
  const jump = state === "playing" && !reducedMotion.matches && player.jumpStartedAt !== undefined
    ? jumpArms(time-player.jumpStartedAt) : null;
  const bob = reducedMotion.matches ? 0 : Math.sin(player.step*Math.PI)*.036;
  const camera = {...player, y:1.64 + player.height + bob};
  camera.submerged = swimming && camera.y < WATER_SURFACE;
  if (deathFrame !== undefined && death?.actor) {
    const actor = death.actor;
    const angle = Math.atan2(actor.x-player.x,actor.z-player.z);
    const turn = Math.atan2(Math.sin(angle-player.yaw),Math.cos(angle-player.yaw));
    camera.yaw += turn;
    camera.pitch = 0;
    const t = deathFrame;
    const grab = clamp(t/.38,0,1);
    const cocoon = death.attack === "cocoon";
    const bite = death.attack === "bite" ? clamp((t-.48)/.26,0,1) :
      cocoon ? clamp((t-.72)/.18,0,1) : 0;
    const shake = death.attack === "scream" && t>.39 ? .026*Math.sin(t*92) : 0;
    if (!reducedMotion.matches) camera.pitch = shake;
    const zoom = actor.scale*(reducedMotion.matches ? 1.15 : death.attack === "pick"
      ? 2.26-.29*grab-.56*clamp((t-.53)/.19,0,1) : 1.62-.69*grab-.39*bite);
    camera.x = actor.x-Math.sin(angle)*zoom;
    camera.z = actor.z-Math.cos(angle)*zoom;
    const lift = death.attack === "pick" ? .32*grab*(1-clamp((t-.52)/.2,0,1)) : 0;
    camera.y = (actor.y ?? 0)+(headHeight(actor.type)-.1-.33*(1-grab)+lift)*actor.scale;
    if (cocoon) {
      if (!reducedMotion.matches) camera.roll = .48*Math.sin(clamp((t-.12)/.58,0,1)*2*Math.PI);
      cocoonModel(attacker,camera,clamp((t-.12)/.58,0,1));
    }
  }
  if (level.waterSurface) {
    const {plane} = mesh(glass);
    for (const tile of level.waterSurface) {
      if (distance(camera,tile) < 52) plane(tile.x,WATER_SURFACE,tile.z,TILE,TILE,[.09,.34,.41],8);
    }
  }
  const mapDistance = level.range + 5;
  for (const item of level.objects) {
    if (!(item.type === "crystal" && item.open) && distance(camera,item) < mapDistance) objectModel(vertices,glass,item,time);
  }
  if (round.mode === "versus") {
    const placed = [];
    const actors = [...level.actors].sort((a,b) => distance(a,camera)-distance(b,camera));
    for (const actor of actors) positionLabel(actor,camera,placed);
  }
  for (const actor of level.actors) {
    if (actor.active && distance(camera,actor) < mapDistance) {
      if (death?.actor === actor && deathFrame !== undefined) {
        characterModel(attacker,{...actor,angle:camera.yaw+Math.PI,closeup:true,attack:death.attack,phase:deathFrame},time+deathFrame);
      } else {
        characterModel(vertices,actor,time);
      }
    }
  }
  if (corpse) {
    const fade = clamp((corpse.until-time)/2,0,1);
    const ghost = {...corpse, type:"bot", legless:true, armWalk:level.mimic, home:corpse, angle:0, scale:.69*fade};
    const start = vertices.length;
    characterModel(vertices,ghost,time);
    for (let i=start; i<vertices.length; i+=10) {
      const y = vertices[i+1];
      vertices[i+1] = Math.max(.03,(vertices[i+2]-corpse.z)*.59+.20);
      vertices[i+2] = corpse.z+(y-.82*fade)*.65;
    }
  }
  const geometry = mesh(vertices);
  const {box,gem,limb,oval} = geometry;
  for (const charge of charges) chargeModel(vertices,charge,time);
  for (const p of particles) {
    if (!p.smoke) gem(p.x,p.y,p.z,.025+p.life*.063,.035+p.life*.063,.043,p.color,p.life,p.glow ? 3 : 1);
  }
  for (const burst of bursts) {
    const t = (1.4-burst.life)/.29;
    if (t >= 1) continue;
    for (let i=0;i<11;i++) {
      const angle = i*2.39996, spread = .25+t*(.7+i%3*.15);
      const x = burst.x+Math.cos(angle)*spread, z = burst.z+Math.sin(angle)*spread;
      if (blocked(level,x,z,.07)) continue;
      const r = (.24+t*.56)*(1-t*.58);
      oval(x,burst.y+.20+t*(i%4)*.36,z,r,r*1.22,r,[1.5-t*.6,.8-t*.59,.31-t*.26],3);
    }
  }
  const haze = mesh(glass);
  const smoke = particles.filter(p => p.smoke).sort((a,b) => distance(camera,b)-distance(camera,a));
  for (const p of smoke) {
    const r = .22+(2-p.life)*.30;
    haze.oval(p.x,p.y,p.z,r,r*.79,r,p.color,10+Math.min(1,p.life*.65));
  }
  let reflection;
  if (level.mirror && camera.z > level.mirror.z && Math.abs(camera.x-level.mirror.x0) < 30) {
    reflection = vertices.slice();
    reflection.monsters = vertices.monsters?.slice();
    characterModel(reflection,{legless:true,swimming,type:round.role === "griner" ? "griner" : "bot",
      x:player.x,y:player.height,z:player.z,home:player,angle:player.yaw,
      scale:.85,color:PALETTE[colorIndex][1],hat:round.hat,goggles:round.goggles,mask:round.mask,
      moving:Math.abs(player.swing)>.03,stride:player.step,jumpArms:jump},time);
  }
  if (state === "playing") {
    const hunter = round.role === "griner";
    const color = hunter ? [.53,.51,.49] : hex(PALETTE[colorIndex][1]);
    const skin = hunter ? null : survivorSkin(color);
    const bite = Math.sin(Math.PI*clamp(((round.biteUntil ?? 0)-time)/.46,0,1));
    const sin = Math.sin(camera.yaw), cos = Math.cos(camera.yaw);
    const pitchSin = Math.sin(camera.pitch), pitchCos = Math.cos(camera.pitch);
    const groundHands = !swimming && !bite;
    const aspect = Math.min(1,canvas.width/canvas.height);
    const bend = jump?.bend ?? 0;
    const extend = jump?.extend ?? 0;
    const start = vertices.length;
    if (bite > 0) {
      // Les deux rangées de dents se referment dans le champ de vision.
      for (const side of [-1,1]) for (let i=-7;i<=7;i++) {
        const y = side*(.62-.5*bite);
        gem(i*.087,y,.52,.057,.12+.03*Math.sin(i*3),.06,[.83,.72,.56],0,3);
      }
    }
    for (const side of [-1,1]) {
      if (groundHands && (side === -1 || !round.pick || hunter)) continue;
      const swing = side*player.swing;
      const x = side*(.645*aspect-.18*bite-(swimming ? .12 : .04)*swing-(.24*bend+.14*extend)*aspect);
      const mining = side === 1 && round.pick && !reducedMotion.matches
        ? Math.sin(Math.PI*clamp((time-(round.minedAt ?? -1))/.28,0,1)) : 0;
      const y = -.532*aspect+.18*mining+(swimming ? .096 : .045)*swing+.16*bite+(.34*bend+.29*extend)*aspect;
      const z = .79+.22*mining+(swimming ? .26 : .10)*swing-.12*bend+.48*extend;
      const shoulder = [side*.86*aspect,-.073*aspect,.42];
      const elbow = [side*(.715+.05*bend-.10*extend)*aspect,(-.235+.13*extend)*aspect,.59+.14*bend+.26*extend];
      if (hunter) {
        const wrist = [x,y+.084,z-.049];
        const sleeve = tone(color,.83);
        limb(shoulder,elbow,.121,sleeve,.11);
        oval(...elbow,.11,.11,.11,sleeve);
        limb(elbow,wrist,.108,sleeve,.076);
        oval(...wrist,.081,.079,.081,tone(color,.54));
        oval(x,y,z,.086,.102,.088,color);
        oval(x-side*.067,y+.009,z+.038,.039,.064,.043,color);
        for (let i=-1;i<=1;i++) limb([x+i*.042,y,z],[x+i*.054,y-.125+.24*bite,z+.11],.026,[.59,.08,.05],0);
        continue;
      }
      const holdingPick = side === 1 && Boolean(round.pick);
      survivorArm(geometry,skin,shoulder,elbow,[x,y,z],side,.102,holdingPick);
      if (holdingPick) {
        const metal = round.pick === "steel" ? [.59,.81,.95] : round.pick === "iron" ? [.72,.83,.88] : [1,.65,.16];
        const pivot = [x-.119,y+.281*aspect,z+.143];
        limb([x+.065,y-.15,z-.08],pivot,.026,brass,.022);
        for (const dir of [-1,1]) {
          const bend = [pivot[0]+dir*.11,pivot[1]+dir*.044-.019,pivot[2]];
          limb(pivot,bend,.047,metal,.032);
          limb(bend,[pivot[0]+dir*.216,pivot[1]+dir*.086-.09,pivot[2]],.032,metal,0);
        }
      }
    }
    const right = [cos,0,-sin];
    placeCharacter(vertices,start,[camera.x,camera.y,camera.z],right,
      [-sin*pitchSin,pitchCos,-cos*pitchSin],[sin*pitchCos,pitchSin,cos*pitchCos]);
    if (groundHands) {
      const start = vertices.length;
      for (const side of [-1,1]) {
        if (side === 1 && round.pick && !hunter) continue;
        const {swing,lift} = armStep(player.step,player.moving && !reducedMotion.matches,side);
        const shoulder = [side*.38,1.31,-.07];
        const elbow = [side*.52,.66+lift*.43,swing*.44];
        const hand = [side*.46,.105+lift,swing];
        if (jump) {
          poseJumpArm(elbow,hand,side,jump);
          const narrow = (1-aspect)*(bend+extend);
          elbow[0] *= 1-narrow;
          hand[0] *= 1-narrow;
          elbow[2] += .28*narrow;
          hand[2] += .62*narrow;
        }
        if (skin) {
          survivorArm(geometry,skin,shoulder,elbow,hand,side,.115);
          continue;
        }
        limb(shoulder,elbow,.14,tone(color,.83),.105);
        limb(elbow,hand,.105,tone(color,.83),.078);
        oval(...hand,.116,.105,.116,color);
        for (let i=-1;i<=1;i++) {
          oval(side*.46+i*.061,.058+lift,swing+.091,.038,.058,.042,tone(color,.79));
        }
      }
      placeCharacter(vertices,start,[player.x,player.height,player.z],right,[0,1,0],[sin,0,cos]);
    }
  }
  renderer.draw(camera,time,vertices,glass,bursts.at(-1),attacker,reflection);
}

let titleFrame = -Infinity;
let previous = performance.now();
function loop(now) {
  const elapsed = clamp((now - previous) / 1000,0,.25);
  const dt = Math.min(elapsed,.045);
  previous = now;
  if (state === "menu" && renderer && now-titleFrame > 65) {
    if (titleFrame === -Infinity) renderer.load({id:"title",depth:0,lights:[],fog:[.04,.02,.02],range:14});
    titleFrame = now;
    drawTitle(renderer,canvas,reducedMotion.matches ? 0 : now/1000);
  }
  if (state === "playing") {
    time += round.mode !== "normal" ? elapsed : dt;
    walk(dt);
    if (state === "playing") {
      const target = nearby();
      if (taps.has("KeyE") || (round.role === "griner" && taps.has("KeyX"))) interact(target);
      if (state === "playing" && round.pick && taps.has("Mine")) interact(nearbyCrystal());
      if (state === "playing" && taps.has("KeyF")) action();
      if (state === "playing") updateEffects(dt);
      if (state === "playing") updateActors(dt,elapsed);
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
