"use strict";

const TILE = 3;
const HITS_TO_KILL = 3;
const CRYSTAL_HITS = 5;
const DRY_TUNNEL_RADIUS = TILE/2;
const DRY_TUNNEL_MIDDLE = 1.33;
const DECK = 2.2;
const STAIR_STEPS = 10;
const WATER_SURFACE = 0;
const WATER_FLOOR = -6.2;
const TUNNEL_ROOF = -1.65;
// Les galeries occupent deux rangées contiguës et suivent l’axe X.
const tunnelRadius = (TUNNEL_ROOF-WATER_FLOOR)/2;
const tunnelMiddle = WATER_FLOOR+tunnelRadius;
function tunnelAxis(level,col,row) {
  return (level.cells[row-1]?.[col] === "u" ? row : row+1)*TILE;
}
function tunnelSpan(offset) {
  return Math.sqrt(Math.max(0,tunnelRadius**2-offset**2));
}
function tunnelBounds(level,x,z,radius=0) {
  let bottom = -Infinity, top = Infinity;
  for (const dx of [-radius,radius]) for (const dz of [-radius,radius]) {
    const sx = x+dx, sz = z+dz;
    const tile = tileAt(level,sx,sz);
    if (tile === "t") {
      const offset = sz-center(Math.floor(sz/TILE));
      const span = Math.sqrt(Math.max(0,DRY_TUNNEL_RADIUS**2-offset**2));
      bottom = Math.max(bottom,DRY_TUNNEL_MIDDLE-span);
      top = Math.min(top,DRY_TUNNEL_MIDDLE+span);
    } else if (tile === "u") {
      const axis = tunnelAxis(level,Math.floor(sx/TILE),Math.floor(sz/TILE));
      const span = tunnelSpan(sz-axis);
      bottom = Math.max(bottom,tunnelMiddle-span);
      top = Math.min(top,tunnelMiddle+span);
    }
  }
  return {bottom,top};
}
const isWater = tile => tile === "~" || tile === "u";
const waterAt = (level,x,z) => isWater(tileAt(level,x,z));
function floorAt(level, x, z) {
  if (level.id === "mine") return waterAt(level,x,z) ? WATER_FLOOR : 0;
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
  mine: {name: "La mine", number: "02", height: 19, fog: [.055, .092, .105], range: 80},
  maze: {name: "Les Backrooms", number: "03", height: 5.4, fog: [.41, .40, .34], range: 63}
};

const CREATURES = {
  griner: {name: "Le Griner", speed: 3.6, scale: 1.34},
  baby: {name: "Le bébé singe", speed: 5.25, scale: .54},
  angel: {name: "L’ange pleureur", speed: 4.1, scale: 2.05},
  ape: {name: "Le singe à quatre pattes", speed: 3.85, scale: 1.51},
  miner: {name: "Le singe de la mine", speed: 4.2, scale: 1.29},
  mannequin: {name: "Le mannequin blanc", speed: 3.5, scale: 2.15},
  spider: {name: "Le singe-araignée", speed: 4.7, scale: 1.63},
  bot: {name: "Survivant", speed: 3.8, scale: .78}
};

const PALETTE = [
  ["Cuivre", "#cd704e"], ["Sauge", "#8ba98b"], ["Ardoise", "#7594be"],
  ["Ivoire", "#d9cbb3"], ["Prune", "#a778bd"], ["Safran", "#d2a44d"],
  ["Rouge", "#e32d32"]
];

function makeLevel(id, versus = false, mimic = false) {
  const size = id === "prison" ? [29, 19] : id === "mine" ? [67, 25] : [57, 49];
  const [width, depth] = size;
  const cells = Array.from({length: depth}, (_, row) => Array.from({length: width}, (_, col) =>
    row === 0 || col === 0 || row === depth - 1 || col === width - 1 ? "#" : "."));
  const level = {...LEVELS[id], id, versus, mimic, width, depth, cells, objects: [], actors: [], lights: []};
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
    level.actors.push({type, y:floorAt(level,center(col),center(row)), active: true, health: HITS_TO_KILL, angle: -Math.PI / 2, home: point(col, row),
      ...point(col, row), ...CREATURES[type], ...detail});
  };
  const survivors = positions => {
    const names = ["Lina","Noé","Sam","Jade","Milo","Zoé","Axel","Inès","Sacha","Nina","Léo","Emma","Hugo","Maya","Tom","Aya","Adam","Iris","Lou","Romy","Eli","Nora"];
    positions.forEach(({startX,endX,z},i) => {
      actor("bot",Math.floor(endX/TILE),Math.floor(z/TILE),{
        armWalk:mimic, knuckleWalk:versus, nickname:mimic ? undefined : names[i], color:PALETTE[i%PALETTE.length][1], stamina:1, jump:0, vy:0, x:startX, z, y:floorAt(level,startX,z),
        angle:Math.PI/2, startX, endX
      });
    });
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
    // Trois portes au choix depuis le hall, et deux ailes divisées en salles.
    for (const row of [1,14]) {
      paint(14,row,1,4);
      paint(14,row+1,1,1,".");
      paint(24,row,1,4);
    }
    for (const row of [5,13]) {
      paint(20,row,8,1);
      paint(22,row,1,1,".");
      paint(26,row,1,1,".");
    }
    paint(23,6,1,7);
    paint(23,8,1,2,".");
    const doors = [[15,13,1],[19,9,0],[15,5,-1],[19,7,0],[19,11,0],[24,3,0],[24,15,0]];
    for (const [index,[col,row,side]] of doors.entries()) {
      paint(col,row,1,1,".");
      const number = index+1;
      object("door",col,row,{number,side});
      for (const face of [-1,1]) {
        object("button",col,row,{door:number,side,
          x:center(col)-(side ? 1.19 : face*.42),
          z:center(row)-(side ? side*face*.42 : 1.19)});
      }
    }
    if (!versus) {
      object("palette", 4, 9, {z: center(9) + 2.05});
      object("shop", 7, 9);
      object("shop", 13, 11);
      object("shop", 12, 3);
      object("shop", 12, 15);
      object("shop", 21, 14);
    }
    level.mirror = {z:7*TILE+.024, x0:5*TILE, x1:8*TILE, bottom:DECK, height:3.1};
    paint(5,6,3,1);
    object("lift", 27, 9, {x: center(27) + .98});
    if (versus) {
      for (const item of level.objects) {
        if (item.type === "glass" || item.type === "button") item.open = true;
        if (item.type === "door") Object.assign(item,{open:true,lift:3.46});
      }
      survivors([7,8,9,10,11].flatMap(row => [4,5,6,7].map(col => [col,row]))
        .concat([[8,8],[8,10]]).map(([col,row]) =>
          ({startX:center(col)-1.1,endX:center(col),z:center(row)})));
    } else {
      actor("griner", 17, 7);
      actor("baby", 16, 15);
      actor("angel", 17, 3);
      actor("ape", 21, 11);
    }
    lights([3, 7, 12, 16, 21, 26], [3, 9, 15]);
  }

  if (id === "mine") {
    level.spawn = {...point(3, 12), yaw: Math.PI / 2};
    paint(1,1,width-2,depth-2);
    paint(2,5,8,15,".");
    paint(3,3,5,19,".");
    for (const [col,length,bank] of [[12,5,3],[28,6,2]]) {
      paint(col-bank,6,bank,14,"~");
      paint(col+length,6,2,14,"~");
      for (const row of [6,9,12,15,18]) paint(col,row,length,2,"u");
    }
    paint(19,5,7,15,".");
    paint(36,3,14,19,".");
    paint(39,1,9,23,".");
    paint(50,9,2,7,".");
    for (const [col,row,length,turn] of [[30,4,6,1],[29,20,7,-1]]) {
      paint(col,row,length,1,".");
      paint(col,row+turn,1,1,".");
    }
    // La grande grotte s’ouvre sur deux salles creusées au-delà de sa paroi est.
    for (const [row,start] of [[6,3],[18,15]]) {
      paint(50,row,6,1,"t");
      paint(56,start,10,8,".");
    }
    paint(5,1,2,7);
    paint(5,4,2,1,"t");
    level.waterSurface = cells.flatMap((row,z) => row.flatMap((tile,x) => tile === "~" ? [point(x,z)] : []));
    level.basinLights = [[9,12,-.35],[18,12,-.35],[26,12,-.35],[35,12,-.35],
      [10,10,-3],[17,14,-3],[27,8,-3],[34,15,-3]].map(([col,row,y]) => ({...point(col,row),y}));
    level.mineStages = [19*TILE,36*TILE];
    object("shop", 5, 11);
    object("shop", 23, 12);
    object("shop", 37, 13);
    if (!mimic) {
      paint(51, 12, 1, 1, "O");
      object("hole", 51, 12);
    }
    const crystalColors = [[.24,.90,1],[.77,.35,1],[1,.40,.65],[.42,1,.65],[1,.71,.22],[.40,.53,1]];
    const deposit = (col,row,index,mount,direction) => object("crystal",col,row,{
      scale:2.6+(index%4)*.52, color:crystalColors[index%crystalColors.length], mount, direction
    });
    let cluster = 0;
    for (let col=37; col<=49; col+=2) {
      deposit(col,col >= 39 && col <= 47 ? 1 : 3,cluster++,"wall",[0,1]);
      deposit(col,col >= 39 && col <= 47 ? 23 : 21,cluster++,"wall",[0,-1]);
      deposit(col,8+col%4,cluster++,"ceiling");
      deposit(col,15+col%3,cluster++,"ceiling");
    }
    for (const row of [3,8,15,20]) {
      deposit(49,row,cluster++,"wall",[-1,0]);
      if (row === 3 || row === 20) deposit(36,row,cluster++,"wall",[1,0]);
    }
    for (const [col,row] of [[37,5],[41,19],[45,6],[47,18],[48,14]]) deposit(col,row,cluster++,"ground");
    for (const [col,row] of [[30,5],[31,4],[33,4],[35,4],[29,19],[30,20],[32,20],[35,20],
      [57,4],[62,4],[57,6],[57,20],[62,21],[57,18]]) {
      deposit(col,row,cluster++,"ground").scale = 1.65;
    }
    // De petits gisements au sol jalonnent les salles sèches et les traversées.
    for (const [col,row] of [[4,7],[7,8],[6,14],[8,17],[4,20],
      [20,7],[24,8],[21,11],[25,14],[22,16],[24,18],
      [37,8],[38,16],[40,9],[41,14],[43,17],[46,10],[46,15],[49,8],[49,17]]) {
      const item = deposit(col,row,cluster++,"ground");
      item.scale = 1.65+(cluster%3)*.35;
    }
    for (const row of [6,18]) {
      deposit(59,row-1,cluster++,"ground");
      deposit(63,row+2,cluster++,"ground");
      deposit(65,row-2,cluster++,"wall",[-1,0]);
      deposit(61,row,cluster++,"ceiling");
    }
    if (mimic) {
      level.spawn = {...point(38,12), yaw:Math.PI/2};
      survivors(Array.from({length:22},(_,i) => {
        const col = 39+i%4*2, row = 6+Math.floor(i/4)*2+(i>=8 && i<12 ? 1 : 0);
        return {startX:center(col),endX:center(col),z:center(row)};
      }));
    } else {
      actor("miner", 50, 12, {angle:-Math.PI/2});
    }
    lights([4,7], [7,12,17]);
    lights([21,24], [8,12,16]);
    lights([38,44,49], [6,12,18]);
    lights([58,64], [6,18]);
  }

  if (id === "maze") {
    level.spawn = {...point(1, 12), yaw: Math.PI / 2};
    makeBackrooms(level, paint, versus);
    if (versus) {
      survivors(Array.from({length:22},(_,i) => {
        const endX = center(2+i%4);
        return {startX:endX-.85,endX,z:center(10+Math.floor(i/4))};
      }));
    } else {
      object("shop", 3, 14);
      object("shop", 11, 12);
      object("shop", 27, 20);
      const starts = level.roomStops.filter(stop => distance(stop,level.spawn) > 24);
      const pickStart = () => starts.splice(Math.floor(Math.random()*starts.length),1)[0];
      const mannequin = pickStart();
      const spider = pickStart();
      actor("mannequin", mannequin.col, mannequin.row);
      actor("spider", spider.col, spider.row, {climbStart: "ceiling", y:level.height-.10});
    }
    const decorRooms = level.roomStops.filter(stop => !level.actors.some(actor => distance(actor,stop)<3));
    const preferred = level.roomStops.filter((_,index) => index%3 === 1);
    const ordered = [...decorRooms.filter(stop => preferred.includes(stop)),
      ...decorRooms.filter(stop => !preferred.includes(stop))];
    for (const {col,row} of ordered.slice(0,13)) {
      object("displayDummy",col,row,{angle:(col+row)*.42,scale:1.28});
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
  level.roomStops = [];
  level.floatingFurniture = [];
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
    level.roomStops.push({col:x+1,row:z+1,...point(x+1,z+1)});
    for (const [dx,dz,kind,y] of [[2.3,2.1,"ladder",2.4],[5.7,2.2,"chair",2.9],[5.7,5.7,"desk",2.5]]) {
      level.floatingFurniture.push({x:(x+dx)*TILE,z:(z+dz)*TILE,kind,y,turned:index%2===0,style:index%4});
    }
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
    if (tile === "t" && tunnelBounds(level,x+dx,z+dz).bottom > .001) return true;
    if (tile === "#" || (avoidPits && (tile === "!" || tile === "O" || (!level.mimic && isWater(tile)) ||
        (!level.versus && floorAt(level,x+dx,z+dz) > 0)))) return true;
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
      if (level.id === "prison" && level.versus) {
        // Tester le ressaut au bord de la case, entre les deux centres.
        const fromX = center(col), fromZ = center(Math.floor(cell/width));
        const dx = (center(x)-fromX)/TILE, dz = (center(z)-fromZ)/TILE;
        const edgeX = fromX+dx*TILE/2, edgeZ = fromZ+dz*TILE/2;
        if (floorAt(level,edgeX+dx*.01,edgeZ+dz*.01)-floorAt(level,edgeX-dx*.01,edgeZ-dz*.01) > .23) continue;
      }
      previous[next] = cell;
      if (next === goal) {
        const path = [];
        for (let step = goal; step !== start; step = previous[step]) {
          const x = step % width, z = Math.floor(step / width);
          const waypoint = point(x,z);
          if (level.cells[z][x] === "u") waypoint.z = tunnelAxis(level,x,z);
          path.push(waypoint);
        }
        return path.reverse();
      }
      queue.push(next);
    }
  }
  return null;
}
