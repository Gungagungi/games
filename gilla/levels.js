"use strict";

const TILE = 3;
const DECK = 2.2;
const STAIR_STEPS = 10;
function floorAt(level, x, z) {
  if (level.id !== "prison") return 0;
  const tile = tileAt(level,x,z);
  if (x < 10*TILE || tile === "=") return DECK;
  if (tile === ">") return DECK * (STAIR_STEPS - Math.floor((x % TILE) / TILE * STAIR_STEPS)) / STAIR_STEPS;
  return 0;
}
const center = cell => (cell + .5) * TILE;
const distance = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
const point = (column, row) => ({x: center(column), z: center(row)});

const LEVELS = {
  prison: {name: "Les salles de béton", number: "01", height: 8.2, fog: [.12, .095, .08], range: 52},
  mine: {name: "La mine", number: "02", height: 10.7, fog: [.055, .092, .105], range: 48},
  maze: {name: "Les Backrooms", number: "03", height: 5.4, fog: [.41, .40, .34], range: 63}
};

const CREATURES = {
  griner: {name: "Le Griner", speed: 3.6, scale: 1.34},
  baby: {name: "Le bébé singe", speed: 5.25, scale: .54},
  angel: {name: "L’ange pleureur", speed: 4.1, scale: 2.05},
  ape: {name: "Le singe à quatre pattes", speed: 3.85, scale: 1.51},
  miner: {name: "Le singe de la mine", speed: 4.2, scale: 1.29},
  mannequin: {name: "Le mannequin blanc", speed: 3.5, scale: 1.34},
  spider: {name: "Le singe-araignée", speed: 4.7, scale: 1.18},
  bot: {name: "Survivant", speed: 3.8, scale: .78}
};

const PALETTE = [
  ["Cuivre", "#cd704e"], ["Sauge", "#8ba98b"], ["Ardoise", "#7594be"],
  ["Ivoire", "#d9cbb3"], ["Prune", "#a778bd"], ["Safran", "#d2a44d"],
  ["Rouge", "#e32d32"]
];

function makeLevel(id, versus = false) {
  const size = id === "prison" ? [29, 19] : id === "mine" ? [25, 17] : [57, 49];
  const [width, depth] = size;
  const cells = Array.from({length: depth}, (_, row) => Array.from({length: width}, (_, col) =>
    row === 0 || col === 0 || row === depth - 1 || col === width - 1 ? "#" : "."));
  const level = {...LEVELS[id], id, width, depth, cells, objects: [], actors: [], lights: []};
  const paint = (x, z, width, depth, tile = "#") => {
    for (let row = z; row < z + depth; row++) {
      for (let col = x; col < x + width; col++) cells[row][col] = tile;
    }
  };
  const object = (type, col, row, detail = {}) => {
    const item = {type, col, row, ...point(col, row), ...detail};
    item.y = floorAt(level,item.x,item.z);
    level.objects.push(item);
    return item;
  };
  const actor = (type, col, row, detail = {}) => {
    level.actors.push({type, active: true, angle: -Math.PI / 2, home: point(col, row),
      ...point(col, row), ...CREATURES[type], ...detail});
  };
  const lights = (columns, rows) => {
    for (const row of rows) for (const col of columns) {
      if (cells[row][col] !== "#") level.lights.push(point(col, row));
    }
  };

  if (id === "prison") {
    level.spawn = {...point(3, 9), yaw: Math.PI / 2};
    paint(6, 1, 1, 6);
    paint(6, 12, 1, 6);
    paint(9, 1, 1, 17);
    for (const row of [7, 11]) {
      paint(9, row, 1, 1, ".");
      object("glass", 9, row);
    }
    // La passerelle relie les deux fenêtres au-dessus du hall.
    paint(10, 6, 2, 7, "=");
    paint(12, 9, 1, 1, ">");
    for (const row of [5,13]) {
      paint(10,row,10,1);
      paint(15,row,1,1,".");
    }
    paint(19,1,1,17);
    paint(19,9,1,1,".");
    for (const [index,[col,row,side]] of [[15,13,1],[19,9,0],[15,5,-1]].entries()) {
      object("door",col,row,{number:index+1,side});
      object("button",col,row,{door:index+1,side,
        x:center(col)-(side ? 1.19 : .42), z:center(row)-(side ? side*.42 : 1.19)});
    }
    // Deux ailes avec annexes, puis un sas et deux salles autour de l’ascenseur.
    for (const row of [1,14]) {
      paint(14,row,1,4);
      paint(14,row+1,1,1,".");
    }
    for (const row of [5,13]) {
      paint(20,row,8,1);
      paint(25,row,1,1,".");
    }
    paint(23,6,1,7);
    paint(23,8,1,2,".");
    object("palette", 4, 9, {z: center(9) + 2.05});
    object("shop", 7, 9);
    object("shop", 13, 11);
    object("shop", 12, 3);
    object("shop", 12, 15);
    object("shop", 21, 14);
    object("lift", 27, 9, {x: center(27) + .98});
    actor("griner", 17, 7);
    actor("baby", 16, 15);
    actor("angel", 17, 3);
    actor("ape", 21, 11);
    lights([3, 7, 12, 16, 21, 26], [3, 9, 15]);
  }

  if (id === "mine") {
    level.spawn = {...point(2, 8), yaw: Math.PI / 2};
    paint(4, 1, 6, 15);
    paint(4, 6, 6, 5, "~");
    paint(10, 4, 2, 1);
    paint(12, 12, 4, 1);
    paint(18, 3, 3, 1);
    paint(19, 13, 4, 1);
    paint(16, 6, 2, 2, "!");
    paint(20, 7, 2, 3, "!");
    object("shop", 3, 8);
    object("shop", 14, 11);
    paint(23, 8, 1, 1, "O");
    object("hole", 23, 8);
    for (const [col, row, scale] of [[12, 5, 1.1], [13, 13, 1.3], [16, 3, 1.1], [16, 9, 1.2],
      [20, 11, 1.5], [21, 5, 1.4], [22, 7, .8], [22, 14, 1.2], [15, 15, 1.6]]) {
      object("crystal", col, row, {scale});
    }
    actor("miner", 16, 10);
    lights([2, 11, 14, 19, 23], [5, 8, 12]);
  }

  if (id === "maze") {
    level.spawn = {...point(1, 12), yaw: Math.PI / 2};
    makeBackrooms(level, paint, versus);
    if (versus) {
      const names = ["Lina","Noé","Sam","Jade","Milo","Zoé","Axel"];
      names.forEach((nickname,i) => {
        const lane = [-2,-1,0,1,2,-1,1][i];
        const endX = i >= 5 ? center(3) : center(6) - Math.abs(lane)*2.1;
        const startX = endX - 2.5;
        actor("bot", 3, 12, {nickname, color: PALETTE[i%PALETTE.length][1],
          x:startX, z:center(12+lane), angle:Math.PI/2, startX, endX});
      });
    } else {
      object("shop", 3, 14);
      object("shop", 11, 12);
      object("shop", 27, 20);
      actor("mannequin", 13, 12);
      actor("spider", 30, 20);
    }
    level.navigation = cells.map((row,z) => row.map((tile,x) =>
      tile !== "#" && !blocked(level,center(x),center(z),.34,true)));
  }
  return level;
}

function makeBackrooms(level, paint, versus) {
  const spacing = 8;
  const columns = (level.width-1)/spacing;
  const rows = (level.depth-1)/spacing;
  let seed = 1987;
  const random = () => {
    seed = (Math.imul(seed,1664525) + 1013904223) >>> 0;
    return seed / 4294967296;
  };
  const links = [];
  level.furniture = new Map();
  const furnish = (col,row,kind,turned = false) => {
    const sizes = {chair:[.62,.68],desk:[2.24,1.54],cabinet:[1.24,.74]};
    const [width,depth] = sizes[kind];
    level.furniture.set(row*level.width+col,{
      x:col*TILE, z:row*TILE, kind, turned,
      width:turned ? depth : width, depth:turned ? width : depth, style:Math.floor(random()*4)
    });
  };
  for (let col=1; col<columns; col++) paint(col*spacing,1,1,level.depth-2);
  for (let row=1; row<rows; row++) paint(1,row*spacing,level.width-2,1);
  for (let row=0; row<rows; row++) for (let col=0; col<columns; col++) {
    const x = col*spacing, z = row*spacing;
    const index = row*columns+col;
    const classroom = versus && col === 0 && row === 1;
    if (col+1 < columns) links.push({index,next:index+1,x:x+spacing,z:z+1+Math.floor(random()*5),w:1,d:2});
    if (row+1 < rows) links.push({index,next:index+columns,x:x+1+Math.floor(random()*5),z:z+spacing,w:2,d:1});

    for (const dx of [2,6]) for (const dz of [2,6]) level.lights.push(point(x+dx,z+dz));
    if (classroom) {
      level.classroom = {x:x*TILE,z:z*TILE};
      for (let dx=3; dx<=7; dx++) for (let dz=2; dz<=7; dz++) furnish(x+dx,z+dz,"chair");
      continue;
    }

    // Les cloisons s’arrêtent avant les couloirs qui longent les ouvertures.
    const layout = Math.floor(random()*4);
    if (layout === 0) paint(x+4,z+3,1,3);
    if (layout === 1) paint(x+3,z+4,3,1);
    if (layout === 2) {
      paint(x+3,z+3,1,3);
      paint(x+4,z+5,2,1);
    }
    for (const [dx,dz] of [[2,3],[6,3],[2,6],[6,6]]) {
      if (random() < .15 || (index === columns && dx === 2 && dz === 6)) continue;
      furnish(x+dx,z+dz,random() < .23 ? "cabinet" : "desk",random() < .4);
    }
  }
  for (let i=links.length-1;i>0;i--) {
    const j = Math.floor(random()*(i+1));
    [links[i],links[j]] = [links[j],links[i]];
  }
  const parents = Array.from({length:rows*columns},(_,i) => i);
  const root = index => {
    while (parents[index] !== index) index = parents[index];
    return index;
  };
  // Relier toute la carte, puis conserver des boucles et des impasses.
  for (const {index,next,x,z,w,d} of links) {
    const a = root(index), b = root(next);
    if (a !== b || index === columns || next === columns || random() < .22) {
      paint(x,z,w,d,".");
      parents[a] = b;
    }
  }
}

function tileAt(level, x, z) {
  return level.cells[Math.floor(z / TILE)]?.[Math.floor(x / TILE)] ?? "#";
}

function blocked(level, x, z, radius = .28, avoidPits = false) {
  for (const dx of [-radius, radius]) for (const dz of [-radius, radius]) {
    const tile = tileAt(level, x + dx, z + dz);
    if (tile === "#" || (avoidPits && (tile === "!" || tile === "O" || floorAt(level,x+dx,z+dz) > 0))) return true;
  }
  if (level.furniture) {
    // Les meubles laissent le passage entre les centres des cases.
    const col = Math.round(x/TILE), row = Math.round(z/TILE);
    const furniture = level.furniture.get(row*level.width+col);
    if (furniture && Math.abs(x-furniture.x) < radius+furniture.width/2 &&
        Math.abs(z-furniture.z) < radius+furniture.depth/2) return true;
    return false;
  }
  return level.objects.some(item => {
    if (item.open || (item.type !== "glass" && item.type !== "door")) return false;
    return Math.abs(x - item.x) < radius + (item.side ? 1.5 : .125) && Math.abs(z - item.z) < radius + (item.side ? .125 : 1.5);
  });
}

function pathTo(level, from, to) {
  const {width, depth} = level;
  const index = p => Math.floor(p.z / TILE) * width + Math.floor(p.x / TILE);
  const start = index(from);
  const goal = index(to);
  if (start === goal) return [];
  const previous = new Int16Array(width * depth).fill(-1);
  previous[start] = start;
  const queue = [start];
  for (let cursor = 0; cursor < queue.length; cursor++) {
    const cell = queue[cursor];
    const col = cell % width;
    for (const next of [col > 0 ? cell - 1 : -1, col < width - 1 ? cell + 1 : -1, cell - width, cell + width]) {
      if (next < 0 || next >= previous.length || previous[next] !== -1) continue;
      const x = next % width, z = Math.floor(next / width);
      if (level.navigation ? !level.navigation[z][x] : blocked(level,center(x),center(z),.34,true)) continue;
      previous[next] = cell;
      if (next === goal) {
        const path = [];
        for (let step = goal; step !== start; step = previous[step]) {
          path.push(point(step % width, Math.floor(step / width)));
        }
        return path.reverse();
      }
      queue.push(next);
    }
  }
  return null;
}
