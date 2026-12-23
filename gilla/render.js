"use strict";

const vertexSource = `
precision mediump float;
attribute vec3 aPosition;
attribute vec3 aColor;
attribute vec3 aNormal;
attribute float aMaterial;
uniform vec3 uCamera;
uniform vec4 uAngles;
uniform vec2 uProjection;
varying vec3 vWorld;
varying vec3 vColor;
varying vec3 vNormal;
varying vec3 vView;
varying float vMaterial;
void main() {
  vec3 p = aPosition - uCamera;
  float right = uAngles.x * p.x - uAngles.y * p.z;
  float forward = uAngles.y * p.x + uAngles.x * p.z;
  float up = p.y * uAngles.z - forward * uAngles.w;
  float depth = forward * uAngles.z + p.y * uAngles.w;
  gl_Position = vec4(right * uProjection.x, up * uProjection.y, 1.001 * depth - .13, depth);
  vWorld = aPosition;
  vColor = aColor;
  vNormal = aNormal;
  vView = vec3(right, up, depth);
  vMaterial = aMaterial;
}`;

const fragmentSource = `
precision mediump float;
uniform vec3 uFog;
uniform vec3 uAmbient;
uniform float uRange;
uniform float uTime;
uniform vec3 uBurst;
uniform float uPower;
varying vec3 vWorld;
varying vec3 vColor;
varying vec3 vNormal;
varying vec3 vView;
varying float vMaterial;
float noise(vec3 p) {
  return fract(sin(dot(mod(p, 127.0), vec3(13.13, 61.17, 91.37))) * 1597.3);
}
void main() {
  vec3 p = vWorld;
  float d = length(vView);
  float texture = .97 + .08 * noise(floor(p * 94.0));
  vec3 color = vColor * texture;
  float alpha = 1.0;
  if (vMaterial > .5 && vMaterial < 1.5) {
    vec3 grain = p + .12*sin(p.zxy*3.2+p.yzx);
    color *= .94 + .05*sin(dot(grain,vec3(3.1,1.2,1.4))) + .06*noise(floor(grain*19.1));
    color *= .76 + .24*smoothstep(.0,1.4,p.y);
  }
  if (vMaterial > 1.5 && vMaterial < 2.5) {
    float wave = sin(5.5 * p.z + sin(p.x * 2.6 + uTime * 2.0)) + sin(9.0 * p.x + p.z * 3.0 - uTime * 3.0);
    float ripple = sin(p.x*12.0+wave+uTime*2.0);
    color += vec3(.14,.26,.29)*smoothstep(.88,1.0,ripple)*smoothstep(.2,1.7,wave);
    color += vec3(.035, .066, .078) * pow(max(0.0, wave * .5), 4.0);
  }
  if (vMaterial > 3.5 && vMaterial < 4.5) {
    float stain = noise(floor(p * vec3(6.0, 1.1, 6.0)));
    vec2 printUV = vec2((p.x+p.z)*2.0,p.y*1.6);
    vec2 leaf = abs(fract(printUV)-.5);
    float motif = abs(leaf.x + leaf.y*.68 - .30);
    color *= .93 + .14 * stain - .22*(1.0-smoothstep(.01,.055,motif));
    color *= .73 + .27*smoothstep(.2,1.35,p.y);
    color *= 1.0-.17*step(.987,fract(p.x+p.z));
  }
  if (vMaterial > 5.5) {
    color *= .22 + .78*smoothstep(-6.0,0.0,p.y);
  }
  if (vMaterial > 4.5 && vMaterial < 5.5) {
    float line = abs(fract((p.z + p.y * .67) * 1.41) - .5);
    color += vec3(.08, .11, .13) * step(.465, line);
    alpha = .31 + .21 * step(.465, line);
  }
  vec3 direction = normalize(vView);
  float beam = smoothstep(.58, .98, direction.z) / (1.0 + d * d * .0049);
  float facing = .76 + .24 * max(0.0, dot(vNormal, normalize(vec3(-.2, .8, -.5))));
  color *= facing * (uAmbient + beam * vec3(.78, .68, .58));
  color += vec3(.95, .51, .20) * uPower / (1.0 + .35 * pow(distance(p, uBurst), 2.0));
  if (vMaterial > 2.5 && vMaterial < 3.5) color = max(color, vColor * .92);
  float f = clamp(d / uRange, 0.0, 1.0);
  vec3 lit = mix(color, uFog * .52, f * f);
  gl_FragColor = vec4(lit, alpha);
}`;

function makeRenderer(canvas) {
  const gl = canvas.getContext("webgl", {alpha: false, antialias: true});
  if (!gl) return null;
  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, vertexSource], [gl.FRAGMENT_SHADER, fragmentSource]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program, shader);
    gl.deleteShader(shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const fields = [["aPosition", 3, 0], ["aColor", 3, 3], ["aNormal", 3, 6], ["aMaterial", 1, 9]]
    .map(([name, count, offset]) => [gl.getAttribLocation(program, name), count, offset]);
  const uniforms = Object.fromEntries(["Camera", "Angles", "Projection", "Fog", "Ambient", "Range", "Time", "Burst", "Power"]
    .map(name => [name, gl.getUniformLocation(program, "u" + name)]));
  const mapBuffer = gl.createBuffer();
  const liveBuffer = gl.createBuffer();
  const glassBuffer = gl.createBuffer();
  gl.enable(gl.DEPTH_TEST);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  let mapCount = 0;
  let ambient;
  let fog;
  let range;
  const upload = (buffer, vertices, usage) => {
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(vertices), usage);
    return vertices.length / 10;
  };
  const paint = (buffer, count) => {
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    for (const [location, size, offset] of fields) {
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, size, gl.FLOAT, false, 40, offset * 4);
    }
    gl.drawArrays(gl.TRIANGLES, 0, count);
  };

  return {
    load(level) {
      mapCount = upload(mapBuffer, mapGeometry(level), gl.STATIC_DRAW);
      ambient = level.id === "maze" ? [.78, .72, .53] : level.id === "mine" ? [.34, .44, .48] : [.51, .47, .44];
      fog = level.fog;
      range = level.range;
    },
    draw(camera, time, vertices, glass, burst, attacker) {
      const ratio = Math.min(window.devicePixelRatio || 1, 1.5, 1440 / Math.max(1, canvas.clientWidth));
      const width = Math.max(1, Math.round(canvas.clientWidth * ratio));
      const height = Math.max(1, Math.round(canvas.clientHeight * ratio));
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
        gl.viewport(0, 0, width, height);
      }
      gl.clearColor(fog[0] * .52, fog[1] * .52, fog[2] * .52, 1);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      gl.uniform3f(uniforms.Camera, camera.x, camera.y, camera.z);
      gl.uniform4f(uniforms.Angles, Math.cos(camera.yaw), Math.sin(camera.yaw), Math.cos(camera.pitch), Math.sin(camera.pitch));
      const focal = Math.max(1.3, .92 * height / width);
      gl.uniform2f(uniforms.Projection, focal * height / width, focal);
      gl.uniform3fv(uniforms.Fog, fog);
      gl.uniform3fv(uniforms.Ambient, ambient);
      gl.uniform1f(uniforms.Range, range);
      gl.uniform1f(uniforms.Time, time % 120);
      gl.uniform3f(uniforms.Burst, burst?.x ?? 0, burst?.y ?? 0, burst?.z ?? 0);
      gl.uniform1f(uniforms.Power, burst ? burst.life * 1.1 : 0);
      paint(mapBuffer, mapCount);
      paint(liveBuffer, upload(liveBuffer, vertices, gl.DYNAMIC_DRAW));
      if (glass.length) {
        gl.enable(gl.BLEND);
        gl.depthMask(false);
        paint(glassBuffer, upload(glassBuffer, glass, gl.DYNAMIC_DRAW));
        gl.depthMask(true);
        gl.disable(gl.BLEND);
      }
      // Le gros plan reste visible même si le joueur est acculé contre un mur.
      if (attacker?.length) {
        gl.clear(gl.DEPTH_BUFFER_BIT);
        paint(liveBuffer, upload(liveBuffer, attacker, gl.DYNAMIC_DRAW));
      }
    }
  };
}

const hex = color => [1, 3, 5].map(i => parseInt(color.slice(i, i + 2), 16) / 255);
const tone = (color, amount) => color.map(channel => channel * amount);

function mesh(out) {
  function face(points, color, normal, material = 0) {
    const vertex = i => out.push(...points[i], ...color, ...normal, material);
    for (let i = 1; i < points.length - 1; i++) {
      vertex(0);
      vertex(i);
      vertex(i + 1);
    }
  }
  function box(x, y, z, width, height, depth, color, material = 0) {
    const a = x - width / 2, b = x + width / 2;
    const c = y - height / 2, d = y + height / 2;
    const e = z - depth / 2, f = z + depth / 2;
    face([[a,c,e],[a,c,f],[a,d,f],[a,d,e]], tone(color,.83), [-1,0,0], material);
    face([[b,c,e],[b,c,f],[b,d,f],[b,d,e]], tone(color,.87), [1,0,0], material);
    face([[a,c,e],[b,c,e],[b,c,f],[a,c,f]], tone(color,.63), [0,-1,0], material);
    face([[a,d,e],[b,d,e],[b,d,f],[a,d,f]], color, [0,1,0], material);
    face([[a,c,e],[b,c,e],[b,d,e],[a,d,e]], tone(color,.93), [0,0,-1], material);
    face([[a,c,f],[b,c,f],[b,d,f],[a,d,f]], tone(color,.94), [0,0,1], material);
  }
  function plane(x, y, z, width, depth, color, material) {
    face([[x-width/2,y,z-depth/2],[x+width/2,y,z-depth/2],[x+width/2,y,z+depth/2],[x-width/2,y,z+depth/2]],
      color, [0,1,0], material);
  }
  function gem(x, y, z, width, height, depth, color, angle = 0, material = 0) {
    for (let i = 0; i < 6; i++) {
      const a = angle + i * Math.PI / 3;
      const b = a + Math.PI / 3;
      const u = [x + Math.cos(a) * width, y, z + Math.sin(a) * depth];
      const v = [x + Math.cos(b) * width, y, z + Math.sin(b) * depth];
      const normal = [Math.cos((a+b)/2), .35, Math.sin((a+b)/2)];
      face([[x,y+height,z],u,v], tone(color, .75 + i*.047), normal, material);
      face([[x,y-height,z],u,v], tone(color, .55 + i*.052), normal, material);
    }
  }
  // Segment articulé entre deux points, avec une extrémité effilée.
  function limb(a,b,r,color,end=r*.7) {
    const [dx,dy,dz] = b.map((n,i) => n-a[i]);
    const length = Math.hypot(dx,dy,dz);
    const horizontal = Math.hypot(dx,dz);
    const u = horizontal ? [dz/horizontal,0,-dx/horizontal] : [1,0,0];
    const v = [dy*u[2],dz*u[0]-dx*u[2],-dy*u[0]].map(n=>n/length);
    const ring = Array.from({length:8},(_,i) => u.map((c,j) =>
      c*Math.cos(i*Math.PI/4)+v[j]*Math.sin(i*Math.PI/4)));
    const shift = (p,n,k) => p.map((c,i)=>c+n[i]*k);
    for (let i=0;i<8;i++) {
      const n = ring[i], m = ring[(i+1)%8];
      face([shift(a,n,r),shift(a,m,r),shift(b,m,end),shift(b,n,end)],color,n);
    }
  }
  function oval(x,y,z,rx,ry,rz,color,material=0) {
    const start = out.length;
    const ring = angle => Array.from({length:12},(_,i) => [
      x+rx*Math.cos(angle)*Math.cos(i*Math.PI/6), y+ry*Math.sin(angle),
      z+rz*Math.cos(angle)*Math.sin(i*Math.PI/6)]);
    let low = ring(-Math.PI/2);
    for (let j=1;j<=6;j++) {
      const high = ring((j-3)*Math.PI/6);
      for (let i=0;i<12;i++) {
        const k = (i+1)%12;
        face([low[i],low[k],high[k],high[i]],color,[0,0,0],material);
      }
      low = high;
    }
    for (let i=start;i<out.length;i+=10) {
      const nx = (out[i]-x)/(rx*rx), ny = (out[i+1]-y)/(ry*ry), nz = (out[i+2]-z)/(rz*rz);
      const length = Math.hypot(nx,ny,nz);
      out[i+6]=nx/length;
      out[i+7]=ny/length;
      out[i+8]=nz/length;
    }
  }
  return {face, box, plane, gem, limb, oval};
}

function mapGeometry(level) {
  const out = [];
  const {box, plane, face, gem} = mesh(out);
  const mine = level.id === "mine";
  const maze = level.id === "maze";
  const wall = mine ? [.29,.31,.32] : maze ? [.61,.48,.235] : [.40,.365,.327];
  const floor = mine ? [.19,.197,.20] : maze ? [.35,.26,.136] : [.245,.23,.213];
  for (let row = 0; row < level.depth; row++) for (let col = 0; col < level.width; col++) {
    const {x,z} = point(col, row);
    const tile = level.cells[row][col];
    const variation = .87 + ((row * 73 + col * 37) % 17) / 75;
    if (tile === "#") {
      const adjacent = [[-1,0],[1,0],[0,-1],[0,1]].filter(([dx,dz]) => {
        const neighbor = level.cells[row+dz]?.[col+dx];
        return neighbor && neighbor !== "#";
      });
      if (!adjacent.length) continue;
      const color = tone(wall, variation);
      box(x, level.height / 2, z, TILE, level.height, TILE, color, maze ? 4 : 1);
      if (mine && (col + row) % 2 === 0) {
        for (const [dx,dz] of adjacent) {
          gem(x + dx * 1.38, 2.4 + (row % 3) * .65, z + dz * 1.38, 1.0, 2.4, 1.0, tone(color,.72), col);
        }
      }
      if (!mine) box(x,.15,z,TILE+.014,.3,TILE+.014,tone(wall,.45));
      if (!mine && !maze && (col + row) % 3 === 0) {
        for (const [dx,dz] of adjacent) {
          box(x + dx*1.52,level.height*.49,z + dz*1.52,dx ? .08 : .22,level.height*.98,dz ? .08 : .22,tone(wall,.61));
        }
      }
      continue;
    }
    if (tile === "=") {
      // Caillebotis ajouré, longerons et bordure de chantier.
      for (let i=0;i<12;i++) {
        const d = (i+.5)*.25-1.5;
        box(x+d,DECK-.055,z,.078,.11,3,[.45,.49,.5]);
        box(x,DECK-.065,z+d,3,.09,.062,iron);
      }
      for (const side of [-1,1]) box(x+side*1.43,DECK-.13,z,.14,.26,3,iron);
      if (level.cells[row][col+1] !== "=") {
        for (let i=0;i<10;i++) box(x+1.36,DECK-.09,z-1.35+i*.3,.28,.2,.3,i%2 ? brass : [.06,.05,.04]);
      }
    } else if (floorAt(level,x,z)) {
      box(x,DECK/2,z,TILE,DECK,TILE,wall,1);
    }
    const shaft = tile === "O";
    const floorY = shaft ? -10 : tile === "!" ? -2.9 : 0;
    if (shaft) {
      for (const side of [-1,1]) {
        box(x+side*1.5,-5,z,.04,10,3,iron,6);
        box(x,-5,z+side*1.5,3,10,.04,iron,6);
      }
      for (let n=1;n<10;n++) box(x+1.36,-n*.55,z,.15,.07,1.3,brass,6);
    }
    plane(x,floorY,z,TILE,TILE,tone(floor,variation),1);
    if (tile === "!") {
      const pit = [.073,.075,.08];
      for (const [dx,dz] of [[-1,0],[1,0],[0,-1],[0,1]]) {
        if (level.cells[row+dz]?.[col+dx] !== "!") box(x+dx*1.49,-1.45,z+dz*1.49,dx?.024:3,2.9,dz?.024:3,pit);
      }
    }
    if (tile === "~") plane(x,.035,z,TILE,TILE,[.10,.28,.32],2);
    if (mine && col > 10) {
      const roof = (vx, vz) => Math.min(level.height, level.height - .32 - .37 * Math.sin(vx * .52 + vz * .43)
        - .42 * Math.cos(vz * .65 - vx * .31));
      const a = [x-1.5,roof(x-1.5,z-1.5),z-1.5];
      const b = [x+1.5,roof(x+1.5,z-1.5),z-1.5];
      const c = [x+1.5,roof(x+1.5,z+1.5),z+1.5];
      const d = [x-1.5,roof(x-1.5,z+1.5),z+1.5];
      const peak = [x,roof(x,z)-.39,z];
      for (const [i, edge] of [[a,b],[b,c],[c,d],[d,a]].entries()) {
        face([...edge,peak],tone(wall,(.59+i*.068)*variation),[0,-1,0]);
      }
    } else {
      const top = level.height;
      face([[x-1.5,top,z-1.5],[x+1.5,top,z-1.5],[x+1.5,top,z+1.5],[x-1.5,top,z+1.5]],
        tone(wall, .68 * variation), [0,-1,0], 1);
    }
  }
  if (maze) {
    for (const {x,z} of level.chairs.values()) {
      const wood = [.68,.32,.115];
      box(x,.52,z,.58,.09,.65,wood);
      box(x-.27,.98,z,.08,.36,.66,wood);
      for (const side of [-1,1]) {
        box(x-.25,.53,z+side*.26,.045,1.06,.045,iron);
        box(x+.23,.26,z+side*.26,.045,.52,.045,iron);
        box(x,.43,z+side*.26,.53,.055,.05,iron);
        box(x-.315,.96,z+side*.26,.016,.034,.034,brass);
      }
    }
    const x = 6*TILE, z = center(10);
    box(x-.08,1.77,z,.16,2.1,6.6,brass);
    box(x-.18,1.77,z,.06,1.93,6.42,[.037,.18,.13]);
    box(x-.25,.75,z,.39,.07,6.6,iron);
    const chalk = [.98,.94,.79];
    box(x-.36,.82,z-2,.11,.08,.29,[.32,.19,.12]);
    box(x-.36,.81,z-1.6,.04,.04,.15,chalk);
    // Décompte à la craie, par groupes de cinq.
    const {limb} = mesh(out);
    for (let group=0;group<4;group++) {
      const start = z+2.65-group*1.48;
      for (let i=0;i<4;i++) {
        const a = start-i*.26;
        limb([x-.23,1.34,a],[x-.23,2.19+.08*Math.sin(i+group),a-.08],.024,chalk,.018);
      }
      limb([x-.24,1.43,start+.13],[x-.24,2.09,start-1],.022,chalk,.022);
    }
  }
  for (const {x,z} of level.lights) {
    const warm = maze ? [1,.93,.58] : mine ? [.45,.78,.85] : [1,.79,.55];
    const height = maze ? level.height : mine && x > center(10) ? 8.3 : 5.1;
    if (!maze) box(x,(level.height+height)/2,z,.05,level.height-height,.05,iron);

    box(x,height-.12,z,maze ? 1.26 : .29,.24,mine ? .65 : 2.06,[.23,.20,.16],1);
    box(x,height-.25,z,maze ? 1.12 : .15,.045,mine ? .55 : 1.9,warm,3);
  }
  if (mine) {
    for (const row of [6, 10]) {
      for (const column of [4, 6, 8, 10]) {
        const {x,z} = point(column, row);
        box(x,6.43,z,.27,.54,2.9,[.27,.18,.11],1);
        box(x,3.35,z + (row === 6 ? -1.3 : 1.3),.28,6.7,.29,[.29,.19,.12],1);
      }
    }
  }
  return out;
}

const iron = [.22,.24,.25];
const red = [.93,.08,.04];
const green = [.28,.78,.43];
const brass = [.77,.49,.18];

function objectModel(vertices, glassVertices, item, time) {
  const {box, gem, plane, oval, limb} = mesh(vertices);
  const {x,z,type} = item;
  const start = vertices.length, glassStart = glassVertices.length;
  if (type === "glass") {
    for (const side of [-1,1]) box(x,1.66,z+side*1.46,.22,3.32,.10,iron);
    box(x,3.3,z,.22,.11,3.0,iron);
    box(x,5.77-DECK/2,z,3.0,4.86-DECK,3.0,[.40,.365,.327],1);
    if (!item.open) {
      mesh(glassVertices).face([[x,.03,z-1.42],[x,.03,z+1.42],[x,3.26,z+1.42],[x,3.26,z-1.42]],
        [.28,.61,.72], [1,0,0], 5);
      for (const h of [1.46,1.60]) box(x,h,z,.04,.034,2.86,[.52,.75,.79],3);
      for (const side of [-1,1]) box(x,2.93,z+side*.96,.05,.045,.58,[.76,.97,1],3);
    } else {
      for (let i = 0; i < 9; i++) gem(x + Math.sin(i*12)*.35,.025,z + Math.cos(i*14)*1.3,.12,.021,.095,[.33,.67,.75],i);
    }
  }
  if (type === "door" || type === "lift") {
    const passage = type === "door";
    for (const side of [-1,1]) box(x,1.68,z+side*1.42,.45,3.36,.18,iron);
    box(x,3.32,z,.45,.22,3.0,iron);
    if (passage) box(x,5.77,z,3.0,4.86,3.0,[.40,.365,.327],1);
    const elevation = item.lift ?? 0;
    box(x,1.62+elevation,z,.17,3.23,2.68,iron,1);
    for (let n = -2; n <= 2; n++) box(x,1.62+elevation,z+n*.44,.2,3.18,.05,[.27,.29,.30]);
    box(x-.126,3.0+elevation,z,.09,.12,.83,passage && !item.open ? red : green,3);
    if (!passage) {
      for (const side of [-1,1]) box(x-.45,1.52,z+side*1.34,.1,.76,.13,brass,3);
      plane(x-.6,.013,z,1.02,2.65,[.25,.25,.20],1);
    }
  }
  if (type === "button") {
    box(x,1.27,z,.24,2.54,.29,iron);
    box(x-.1,1.55,z,.22,.48,.44,[.28,.235,.19]);
    box(x-.23,1.55,z,.09,.25,.26,item.open ? green : red,3);
  }
  if (type === "palette") {
    box(x+.20,.69,z,.28,1.38,.46,iron);
    box(x,1.79,z,.2,1.33,2.32,[.29,.21,.16],1);
    PALETTE.forEach(([,color], i) => box(x-.113,1.99-Math.floor(i/3)*.43,z-(i%3-1)*.54,.064,.30,.40,hex(color),3));
  }
  if (type === "shop") {
    const enamel = [.55,.135,.08], screen = [.035,.12,.13];
    oval(x,.09,z,.59,.105,.87,iron);
    limb([x,.07,z],[x,1.08,z],.41,enamel,.27);
    oval(x,1.04,z,.53,.108,1.02,brass);
    box(x,1.74,z,.47,1.33,1.81,enamel);
    oval(x,2.38,z,.28,.138,.93,enamel);
    for (const side of [-1,1]) {
      const front = d => x+side*d;
      box(front(.25),1.81,z,.05,.96,1.64,screen,3);
      box(front(.285),2.16,z-side*.26,.03,.034,.81,[.42,.97,.85],3);
      for (let i=-1;i<=1;i++) {
        const col = z+i*.51;
        oval(front(.29),1.51,col,.055,.052,.13,green,3);
        if (!i) {
          oval(front(.29),1.79,col,.05,.075,.19,brass,3);
          for (let j=-1;j<=1;j++) gem(front(.29),1.87,col+j*.12,.04,.109,.066,brass,0,3);
        } else if (i===-side) {
          for (let j=-1;j<=1;j++) oval(front(.29),1.81,col+j*.093,.043,.15,.057,red,3);
          box(front(.34),1.81,col,.02,.061,.31,brass,3);
        } else {
          limb([front(.3),1.68,col-.1],[front(.3),1.98,col+.08],.031,brass);
          for (const s of [-1,1]) limb([front(.3),1.95,col+.06],[front(.3),1.95-s*.092,col+s*.18],.049,[.8,.93,1],.008);
        }
      }
      box(front(.29),2.23,z+side*.61,.17,.14,.33,iron);
      for (const j of [-1,1]) oval(front(.38),2.16,z+side*.61+j*.076,.04,.078,.073,brass);
    }
  }
  if (type === "crystal") {
    for (let i = 0; i < 4; i++) {
      const h = item.scale * (.63 + i*.26);
      const angle = i * 2.4;
      gem(x+Math.cos(angle)*.54,h*.84,z+Math.sin(angle)*.54,.28+i*.08,h,.32,[.19,.58+i*.066,.65+i*.067],angle,3);
    }
  }
  if (type === "hole") {

    for (const side of [-1,1]) {
      box(x+side*1.34,.1,z,.16,.22,2.77,brass);
      box(x,.1,z+side*1.34,2.78,.22,.16,brass);
    }
    box(x+1.15,.84,z,.18,1.7,.18,iron);
    box(x+1.15,1.72,z,.27,.17,.27,[1,.65,.25],3);
  }
  if (item.y) {
    for (let i=start+1;i<vertices.length;i+=10) vertices[i] += item.y;
    for (let i=glassStart+1;i<glassVertices.length;i+=10) glassVertices[i] += item.y;
  }
  if (item.side) for (let i=start;i<vertices.length;i+=10) {
    const dx = vertices[i]-x, nx = vertices[i+6];
    vertices[i] = x-item.side*(vertices[i+2]-z);
    vertices[i+2] = z+item.side*dx;
    vertices[i+6] = -item.side*vertices[i+8];
    vertices[i+8] = item.side*nx;
  }
}

function headHeight(type) {
  return type === "ape" ? 1.24 : type === "spider" ? 2.01 : 1.81;
}

function characterModel(out, actor, time) {
  const offset = out.length;
  const {box, gem, face, oval, limb} = mesh(out);
  const type = actor.type;
  const pale = type === "angel" || type === "mannequin";
  const simian = ["baby","ape","miner","spider"].includes(type);
  const dark = [.037,.021,.022];
  const ivory = [.78,.71,.58];
  const rust = [.36,.043,.039];
  const phase = actor.phase ?? 0;
  const body = type === "griner" && actor.attack === "scream" && actor.color
    ? hex(actor.color).map(c=>c+(.48-c)*phase)
    : type === "bot" ? hex(actor.color) : pale ? [.76,.74,.71] :
    type === "baby" ? [.42,.21,.56] : simian ? [.29,.22,.21] : [.47,.48,.48];
  const headY = headHeight(type);
  const reach = actor.attack ? Math.min(1,phase/.34) : 0;
  const open = actor.attack === "scream" ? Math.min(1,Math.max(0,(phase-.28)*9)) :
    actor.attack === "bite" ? Math.max(0,Math.min(1,(phase-.23)*5,(.77-phase)*14)) : 0;
  const torsoY = type === "ape" ? .79 : type === "spider" ? 1.38 : 1.13;
  const bob = Math.sin(time * (simian ? 9 : 4) + actor.home.x) * (simian ? .045 : .085);
  oval(0,torsoY,0,.34,.57,.25,body);
  oval(0,torsoY+.23,0,.4,.22,.24,body);
  if (type === "spider") {
    oval(0,.94,-.63,.63,.61,.89,body);
    for (let i=0;i<4;i++) gem(0,1.32,-.35-i*.19,.41,.13,.08,rust);
  }
  if (type === "griner") {
    oval(0,headY+.095,.07,.399,.43,.34,body);
    // Éclats du masque autour du point d’impact, avec des arêtes dédoublées.
    const impact = [-.096,.195,.437];
    const rim = [[-.31,.10,.316],[-.34,.23,.26],[-.24,.39,.255],[-.08,.49,.20],
      [.07,.48,.21],[.23,.38,.269],[.34,.21,.267],[.30,.074,.34],[.14,.063,.409],
      [-.038,.066,.425],[-.19,.065,.396]];
    const inner = rim.map((v,i)=>v.map((n,j)=>impact[j]+(n-impact[j])*(.23+.14*(i%3))));
    const point = v => [v[0],headY+v[1],v[2]];
    const crack = (a,b) => {
      limb(point(a),point(b),.009,[.04,.063,.08],.004);
      const glint = v => point([v[0]+.005,v[1]+.005,v[2]+.006]);
      limb(glint(a),glint(b),.004,[1,1,1],.001);
    };
    rim.forEach((v,i)=>{
      const k=(i+1)%rim.length;
      const tint = tone([.59,.78,.85],.54+((i*7)%11)*.057);
      face([impact,inner[i],inner[k]].map(point),tint,[0,.2,1]);
      face([inner[i],v,rim[k],inner[k]].map(point),tone(tint,i%2 ? 1.15 : .76),[0,.4,1]);
      crack(impact,inner[i]);
      crack(inner[i],v);
      if (i%3) crack(inner[i],inner[k]);
    });
  } else oval(0,headY,.072,.297,.346,.277,body);
  if (actor.hat) {
    const y = headY+.24;
    if (actor.hat === "crown") {
      limb([0,y-.06,.07],[0,y+.04,.07],.29,brass,.3);
      for (let i=0;i<8;i++) {
        const a = i*Math.PI/4;
        gem(.26*Math.cos(a),y+.056,.07+.26*Math.sin(a),.085,.14,.085,brass);
      }
    } else if (actor.hat === "helmet") {
      oval(0,y-.03,.07,.34,.19,.37,brass);
      oval(0,y,.42,.085,.085,.043,[1,1,.75],3);
    } else {
      const velvet = [.34,.21,.42];
      oval(0,y-.04,.07,.41,.045,.41,velvet);
      limb([0,y,.07],[0,y+.31,.07],.26,velvet,.29);
      oval(0,y+.31,.07,.29,.03,.29,velvet);
      limb([0,y,.07],[0,y+.07,.07],.275,rust,.28);
    }
  }
  if (type !== "mannequin" && type !== "griner") {
    for (const side of [-1,1]) {
      const pupil = type === "bot" ? [.67,.84,.9] : type === "baby" ? (side === 1 ? [.85,.61,.8] : [.55,.19,.3]) : dark;
      const eyeZ = type === "baby" ? .374+side*.045 : .34;
      if (type === "baby") box(side*.106,headY+.077,eyeZ-.05,.15,.14,.092,dark);
      oval(side*.106,headY+.077,eyeZ-.018,.061,.055,.039,pupil,type === "bot" ? 3 : 0);
      if (type === "angel") box(side*.112,headY-.018,.319,.026,.13,.018,rust);
      if (simian) gem(side*.265,headY,.075,.11,.14,.09,body);
    }
  }
  if (type === "griner") {
    const gape = .23+.026*Math.sin(time*5)+.31*open;
    box(0,headY-.057,.38,.55,gape,.09,dark);
    box(0,headY-.083-gape/2,.27,.53,.09,.33,rust);
    for (let i=-5;i<=5;i++) {
      const x = i*.049;
      const fang = .067+.028*Math.cos(i*3);
      for (const s of [-1,1]) {
        const y = headY-.057+s*gape/2;
        limb([x,y,.433],[x+.013*s,y-s*fang,.449],.032,ivory,0);
      }
    }
    for (const s of [-1,1]) {
      box(s*.269,headY-.027,.426,.025,.27,.02,rust);
      box(s*.175,headY-.24,.442,.033,.15,.013,rust);
    }
  } else if (simian || open) {
    const gape = .12+.32*open;
    oval(0,headY-.078,.34,.2,gape*.58,.052,dark);
    for (let i=0; i<7; i++) {
      const x = (i-3)*.053;
      gem(x,headY-.06+gape/2,.397,.022,.047,.021,ivory,i);
      if (type === "miner" || open) gem(x+.009,headY-.09-gape/2,.397,.019,.04,.019,ivory,i);
    }
  }
  if (type !== "bot") {
    for (let i=0;i<5;i++) {
      const y = torsoY+.25-i*.036;
      box(-.12+i*.048,y,.235,.047,.09+(i%3)*.07,.03,rust);
    }
    face([[-.17,torsoY+.17,.257],[.06,torsoY+.24,.257],[.11,torsoY-.18,.13],[-.045,torsoY-.13,.19]],rust,[0,0,1]);
  }
  for (const side of [-1,1]) {
    const stride = Math.sin(time*8 + side*1.6 + actor.home.z) * .17;
    if (type === "mannequin" || type === "bot" || type === "griner") {
      const knee = [side*.18,.46,.05+stride*.6];
      limb([side*.15,.83,0],knee,.154,body,.102);
      oval(...knee,.106,.106,.106,body);
      limb(knee,[side*.19,.095,stride],.116,body,.073);
      oval(side*.19,.084,stride+.063,.098,.087,.17,body);
      if (type === "mannequin") continue;
    }
    const shoulder = [side*.29,torsoY+.21,0];
    const elbow = [side*.51,torsoY-.06,stride];
    if (type === "miner" && side === 1) {
      const strike = actor.attack === "pick" ? Math.min(1,Math.max(0,(phase-.5)/.22)) : 0;
      const raise = actor.attack === "pick" ? reach : 0;
      const hand = [.47-.35*strike,1.04+.76*raise-.36*strike,.37+.31*reach];
      const angle = .5-.83*raise+1.6*strike;
      const tip = [hand[0],hand[1]+.72*Math.cos(angle),hand[2]+.72*Math.sin(angle)];
      limb(shoulder,hand,.16,body,.1);
      oval(...hand,.13,.14,.12,body);
      limb([hand[0],hand[1]-.22*Math.cos(angle),hand[2]-.22*Math.sin(angle)],tip,.052,brass);
      for (const s of [-1,1]) limb(tip,[tip[0]+s*.41,tip[1]-.14,tip[2]],.115,[.61,.64,.65],0);
    } else {
      const rest = type === "ape" ? .13 : torsoY-.48;
      const hand = [side*(.49-.19*reach),rest+(headY-.19-rest)*reach,
        (.26+stride)*(1-reach)+.68*reach];
      elbow[1] += .35*reach;
      elbow[2] += .32*reach;
      limb(shoulder,elbow,.19,body,.126);
      limb(elbow,hand,.14,body,.094);
      oval(...hand,.123,.155,.132,body);
      if (type === "griner") for (let i=-1;i<=1;i++) {
        limb([hand[0]+i*.055,hand[1],hand[2]],[hand[0]+i*.08,hand[1]-.23,hand[2]+.08],.046,rust,.014);
      }
    }
    if (type === "angel") {
      face([[side*.23,1.6,-.19],[side*.91,1.96,-.49],[side*1.0,1.19,-.60],[side*.62,.78,-.44]],
        tone(body,.83),[0,.13,1]);
      face([[side*.31,1.47,-.20],[side*.78,1.57,-.41],[side*.57,.75,-.53],[side*.47,.88,-.43]],body,[0,.15,1]);
    }
    if (type === "spider") for (let leg = 0; leg < 4; leg++) {
      const z = .36-leg*.43;
      const step = Math.sin(time*9+leg*2+side*1.5);
      const knee = [side*(1.01+.12*Math.sin(leg)),1.02+.14*step,z];
      limb([side*.22,.83,z*.6],knee,.16,body);
      limb(knee,[side*1.33,.06+.19*Math.max(0,step),z*1.45+.16*step],.115,rust,.02);
    }
    if (type === "ape" || type === "miner") {
      const knee = [side*.24,.44,-.13-stride];
      limb([side*.16,torsoY,0],knee,.18,body);
      limb(knee,[side*.23,.1,-.26-stride],.14,body);
      box(side*.23,.11,-.21-stride,.19,.16,.3,body);
    }
    if (type === "ape") box(side*.43,.14,.27+stride,.21,.26,.27,body);
  }
  const sin = Math.sin(actor.angle), cos = Math.cos(actor.angle);
  const scale = actor.scale;
  for (let i=offset; i<out.length; i+=10) {
    const x = out[i], z = out[i+2], normalX = out[i+6], normalZ = out[i+8];
    out[i] = actor.x + (x * cos + z * sin) * scale;
    out[i+1] = (out[i+1] + bob) * scale;
    out[i+2] = actor.z + (z * cos - x * sin) * scale;
    out[i+6] = normalX*cos + normalZ*sin;
    out[i+8] = normalZ*cos - normalX*sin;
  }
}

// Décor du menu, dessiné avec le même modèle que dans les salles.
function drawTitle(renderer, canvas, time) {
  const vertices = [];
  const {box,plane} = mesh(vertices);
  const ratio = canvas.clientWidth / canvas.clientHeight;
  const x = Math.min(1.9,ratio*.84);
  const light = [1,.19,.09];
  plane(0,0,4,22,18,[.19,.15,.13],1);
  box(x,2,6,12,6,.25,[.3,.19,.16],1);
  for (const side of [-1,1]) {
    box(x+side*1.41,2,5.6,.27,4,.34,iron);
    box(x+side*1.24,2,5.4,.046,4,.05,light,3);
    for (let i=0;i<5;i++) {
      box(x+side*(1.9+i*.34),2,5.61,.12,4,.17,iron);
    }
  }
  for (let i=0;i<13;i++) box(x,.27*i,5.65,2.4,.04,.14,iron);
  box(x,3.3,5.13,2.48,.08,.2,light,3);
  characterModel(vertices,{type:"griner",x,z:2.55,home:{x:1,z:0},scale:1.04,angle:Math.PI+.34},time);
  const portrait = ratio < .85;
  renderer.draw({x:0,y:portrait ? .97 : 1.5,z:portrait ? -1.1 : 0,pitch:0,yaw:0},time,vertices,[],{x,y:1.64,z:4.85,life:.82});
}
