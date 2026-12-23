"use strict";

const TILE = 3;
const DECK = 2.2;
function floorAt(level, x, z) {
  return level.id === "prison" && (x < 10*TILE || tileAt(level,x,z) === "=") ? DECK : 0;
}
const center = cell => (cell + .5) * TILE;
const distance = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);
const point = (column, row) => ({x: center(column), z: center(row)});

const LEVELS = {
  prison: {name: "Les salles de béton", number: "01", height: 8.2, fog: [.12, .095, .08], range: 52},
  mine: {name: "La mine", number: "02", height: 10.7, fog: [.055, .092, .105], range: 48},
  maze: {name: "Les Backrooms", number: "03", height: 3.5, fog: [.23, .169, .077], range: 39}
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
  ["Ivoire", "#d9cbb3"], ["Prune", "#a778bd"], ["Safran", "#d2a44d"]
];

function makeLevel(id, versus = false, role = "explorer") {
  const size = id === "prison" ? [29, 19] : id === "mine" ? [25, 17] : [25, 21];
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
    object("shop", 13, 9);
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
    level.spawn = {...point(2, 10), yaw: Math.PI / 2};
    paint(5, 1, 1, 5);
    paint(5, 8, 1, 5);
    paint(5, 15, 1, 5);
    paint(9, 4, 1, 5);
    paint(9, 11, 1, 6);
    paint(13, 1, 1, 6);
    paint(13, 10, 1, 5);
    paint(13, 17, 1, 3);
    paint(17, 3, 1, 6);
    paint(17, 11, 1, 6);
    paint(21, 1, 1, 4);
    paint(21, 7, 1, 7);
    paint(21, 16, 1, 4);
    paint(6, 13, 3, 1);
    paint(10, 6, 3, 1);
    paint(14, 14, 3, 1);
    paint(18, 8, 3, 1);
    lights([3, 7, 11, 15, 19, 23], [3, 7, 10, 14, 18]);
    if (versus) {
      if (role === "griner") actor("bot", 3, 8, {color: PALETTE[1][1]});
      actor("bot", 4, 11, {color: PALETTE[2][1]});
      actor("bot", 3, 13, {color: PALETTE[5][1]});
      actor("griner", 11, 10);
    } else {
      object("shop", 4, 10);
      object("shop", 11, 8);
      object("shop", 19, 16);
      actor("mannequin", 8, 9);
      actor("spider", 18, 15);
    }
  }
  return level;
}

function tileAt(level, x, z) {
  return level.cells[Math.floor(z / TILE)]?.[Math.floor(x / TILE)] ?? "#";
}

function blocked(level, x, z, radius = .28, avoidPits = false) {
  for (const dx of [-radius, radius]) for (const dz of [-radius, radius]) {
    const tile = tileAt(level, x + dx, z + dz);
    if (tile === "#" || (avoidPits && (tile === "!" || tile === "O" || floorAt(level,x+dx,z+dz) > 0))) return true;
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
      const node = point(next % width, Math.floor(next / width));
      if (blocked(level, node.x, node.z, .34, true)) continue;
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
