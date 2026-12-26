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
uniform vec2 uRoll;
uniform float uMirror;
varying vec3 vWorld;
varying vec3 vColor;
varying vec3 vNormal;
varying vec3 vView;
varying float vMaterial;
void main() {
  vec3 p = aPosition - uCamera;
  if (uMirror > 0.0) p.z = 2.0*uMirror-aPosition.z-uCamera.z;
  float right = uAngles.x * p.x - uAngles.y * p.z;
  float forward = uAngles.y * p.x + uAngles.x * p.z;
  float up = p.y * uAngles.z - forward * uAngles.w;
  float depth = forward * uAngles.z + p.y * uAngles.w;
  vec2 rolled = mat2(uRoll.x,uRoll.y,-uRoll.y,uRoll.x) * vec2(right,up);
  gl_Position = vec4(rolled * uProjection, 1.001 * depth - .13, depth);
  vWorld = aPosition;
  vColor = aColor;
  vNormal = aNormal;
  vView = vec3(right, up, depth);
  vMaterial = aMaterial;
}`;

const fragmentSource = `
precision mediump float;
uniform sampler2D uAlbedo;
uniform vec3 uFog;
uniform vec3 uAmbient;
uniform float uRange;
uniform float uTime;
uniform vec3 uBurst;
uniform float uPower;
uniform float uMaze;
uniform float uSubmerged;
uniform vec3 uBasins[8];
uniform float uMine;
uniform float uMirror;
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
  if (uMirror > 0.0 && p.z <= uMirror) discard;
  float d = length(vView);
  float texture = .97 + .08 * noise(floor(p * 94.0));
  vec3 albedo = vColor;
  if (vMaterial < -3.5) {
    // Compenser les ombres déjà présentes dans les textures des créatures.
    albedo = pow(texture2D(uAlbedo,vColor.xy).rgb,vec3(.58));
  }
  vec3 color = albedo * texture;
  float alpha = 1.0;
  if (vMaterial < -.5 && vMaterial > -3.5) {
    float grain = noise(floor(p * 76.0));
    float pores = noise(floor(p * 42.0 + vec3(9.0, 3.0, 4.0)));
    if (vMaterial > -1.5) {
      // Pierre et émail piqués de petites cavités.
      color *= .87 + .20*grain - .14*smoothstep(.72,.99,pores);
    } else if (vMaterial > -2.5) {
      // Pelage court et irrégulier.
      float fibers = noise(floor(p*vec3(121.0,39.0,96.0)));
      color *= .78 + .19*fibers + .16*pores;
    } else {
      // Peau et chitine avec un grain fin.
      color *= .85 + .21*grain + .07*pores;
    }
  }
  if (vMaterial > .5 && vMaterial < 1.5) {
    vec3 grain = p + .12*sin(p.zxy*3.2+p.yzx);
    color *= .94 + .05*sin(dot(grain,vec3(3.1,1.2,1.4))) + .06*noise(floor(grain*19.1));
    color *= .76 + .24*smoothstep(.0,1.4,p.y);
  }
  if (vMaterial > 7.5 && vMaterial < 8.5) {
    // Les reflets restent lisibles même loin de la lampe du joueur.
    float wave = sin(p.x*3.1 + p.z*1.6 + sin(p.z*2.7-uTime*1.5) + uTime*2.1);
    float crest = smoothstep(.70, .99, wave);
    float grazing = pow(1.0-abs(normalize(vView).y), 3.0);
    vec3 surface = mix(vColor, vec3(.38,.85,.89), crest*.60 + grazing*.22);
    float haze = smoothstep(12.0, uRange, d);
    gl_FragColor = vec4(mix(surface,uFog,haze), .28 + .16*crest + .13*grazing);
    return;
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
  if (vMaterial > 8.5) {
    vec3 fold = p+vec3(.39*sin(p.y+1.6*p.z),.49*cos(.83*p.x+p.z),.67*sin(p.y+.71*p.x));
    float stone = .72+.22*sin(dot(fold,vec3(1.7,-2.4,1.3)))+.12*noise(floor(fold*8.6));
    color *= stone;
  }
  if (vMaterial > 5.5 && vMaterial < 6.5) {
    color *= .22 + .78*smoothstep(-6.0,0.0,p.y);
  }
  if (vMaterial > 6.5 && vMaterial < 7.5) {
    vec2 grid = abs(fract(p.xz / 1.5) - .5);
    color *= 1.0 - .28 * smoothstep(.474, .5, max(grid.x, grid.y));
  }
  if (vMaterial > 4.5 && vMaterial < 5.5) {
    float line = abs(fract((p.z + p.y * .67) * 1.41) - .5);
    color += vec3(.08, .11, .13) * step(.465, line);
    alpha = .31 + .21 * step(.465, line);
  }
  vec3 direction = normalize(vView);
  float beam = smoothstep(.58, .98, direction.z) / (1.0 + d * d * .0049);
  float facing = .76 + .24 * max(0.0, dot(vNormal, normalize(vec3(-.2, .8, -.5))));
  if (uMaze > .5) {
    vec2 fixture = floor((p.xz-7.5)/12.0)*12.0+7.5;
    float illumination = 0.0;
    for (int i=0; i<4; i++) {
      vec3 delta = vec3(fixture.x+float(i/2)*12.0-p.x,5.08-p.y,
        fixture.y+float(i-(i/2)*2)*12.0-p.z);
      float depth = max(.38,abs(delta.y));
      float dist = length(delta);
      float incidence = abs(dot(vNormal,delta/max(dist,.01)));
      illumination += (1.0 + .6*incidence) * (1.0-smoothstep(3.0,13.8,dist))
        / (1.0 + .065*dist*dist) * (.54 + .46*depth/max(.6,dist));
    }
    color *= facing * (uAmbient + illumination*vec3(1.35,1.31,1.08) + beam*vec3(.29,.26,.23));
  } else {
    color *= facing * (uAmbient + beam * vec3(.78, .68, .58));
  }
  if (uMine > .5) {
    for (int i=0; i<8; i++) {
      vec3 delta = p-uBasins[i];
      float diffuse = (1.0-smoothstep(3.0,12.0,length(delta))) / (1.0+.12*dot(delta,delta));
      color += albedo*diffuse*vec3(.22,.91,.94);
    }
    if (p.x > 108.0) {
      vec2 crystal = vec2(112.0+floor((p.x-109.0)/13.0)*13.0, p.z<37.5 ? 26.0 : 50.0);
      vec3 flare = .60+.40*sin(vec3(0.0,2.1,4.2)+crystal.x*.17+crystal.y*.21);
      float shimmers = 1.0/(1.0+.065*pow(length(p-vec3(crystal.x,11.0,crystal.y)),2.0));
      color += albedo*flare*shimmers*.68;
    }
  }
  color += vec3(.95, .51, .20) * uPower / (1.0 + .35 * pow(distance(p, uBurst), 2.0));
  if (vMaterial > 2.5 && vMaterial < 3.5) color = max(color, vColor * .92);
  float f = clamp(d / uRange, 0.0, 1.0);
  vec3 lit = mix(color, uFog * .52, f * f);
  if (uSubmerged > .5) {
    float wave = sin(2.4*p.x+1.1*p.z+.9*p.y+sin(p.z*2.7+uTime*1.6));
    float waves = sin(p.z*2.5-p.y*1.3+.7*p.x+sin(p.x*1.2-uTime));
    float caustic = pow(max(0.0,(wave+waves)*.5),4.0);
    vec3 waterFog = vec3(.025,.19,.23);
    lit = mix(lit*vec3(.44,.94,1.08) + caustic*vec3(.025,.13,.16),waterFog,
      1.0-exp(-d*.045));
  }
  if (vMaterial > 10.0) {
    alpha = min(.43,(vMaterial-10.0)*.43);
    lit *= .88+.25*noise(p*6.0);
  }
  if (uMirror > 0.0) lit *= vec3(.73,.86,.92);
  gl_FragColor = vec4(lit, alpha);
}`;

function makeRenderer(canvas) {
  const gl = canvas.getContext("webgl", {alpha: false, antialias: true, stencil: true});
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
  const uniforms = Object.fromEntries(["Camera", "Angles", "Projection", "Roll", "Fog", "Ambient", "Range", "Time", "Burst", "Power", "Maze", "Submerged", "Mine", "Mirror"]
    .map(name => [name, gl.getUniformLocation(program, "u" + name)]));
  const basinsUniform = gl.getUniformLocation(program, "uBasins[0]");
  const mapBuffer = gl.createBuffer();
  const liveBuffer = gl.createBuffer();
  const glassBuffer = gl.createBuffer();
  const mirrorBuffer = gl.createBuffer();
  let mirror, mirrorCount;
  gl.enable(gl.DEPTH_TEST);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  let mapChunks = [];
  let ambient;
  let fog;
  let range;
  let maze;
  let mine;
  const upload = (buffer, vertices, usage) => {
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(vertices), usage);
    return vertices.length / 10;
  };
  const bind = buffer => {
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    for (const [location, size, offset] of fields) {
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, size, gl.FLOAT, false, 40, offset * 4);
    }
  };
  // Le shader a besoin d'une texture valide avant la première apparition.
  gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array(4));
  const paintMonsters = monsterPainter(gl,bind);
  const paint = (buffer, count) => {
    bind(buffer);
    gl.drawArrays(gl.TRIANGLES, 0, count);
  };

  return {
    load(level) {
      mapChunks = [];
      mirror = level.mirror;
      if (mirror) {
        const {z,x0,x1,bottom,height} = mirror;
        const surface = [];
        mesh(surface).face([[x0,bottom,z],[x1,bottom,z],[x1,bottom+height,z],[x0,bottom+height,z]],[.16,.21,.23],[0,0,1]);
        mirrorCount = upload(mirrorBuffer,surface,gl.STATIC_DRAW);
      }
      const step = level.id === "maze" ? 8 : Math.max(1,level.width || 0,level.depth);
      let total = 0;
      for (let row=0; row<level.depth; row+=step) for (let col=0; col<level.width; col+=step) {
        const right = Math.min(col+step,level.width), bottom = Math.min(row+step,level.depth);
        const data = new Float32Array(mapGeometry(level,col,row,right,bottom));
        mapChunks.push({left:col*TILE, top:row*TILE, right:right*TILE, bottom:bottom*TILE,
          start:total/10, count:data.length/10, data});
        total += data.length;
      }
      gl.bindBuffer(gl.ARRAY_BUFFER,mapBuffer);
      gl.bufferData(gl.ARRAY_BUFFER,total*Float32Array.BYTES_PER_ELEMENT,gl.STATIC_DRAW);
      for (const chunk of mapChunks) {
        gl.bufferSubData(gl.ARRAY_BUFFER,chunk.start*10*Float32Array.BYTES_PER_ELEMENT,chunk.data);
        delete chunk.data;
      }
      maze = level.id === "maze";
      mine = level.id === "mine";
      if (mine) gl.uniform3fv(basinsUniform,new Float32Array(level.basinLights.flatMap(({x,y,z}) => [x,y,z])));
      ambient = maze ? [.82, .79, .69] : level.id === "mine" ? [.34, .44, .48] : [.51, .47, .44];
      fog = level.fog;
      range = level.range;
    },
    draw(camera, time, vertices, glass, burst, attacker, reflection) {
      const ratio = Math.min(window.devicePixelRatio || 1, 1.5, 1440 / Math.max(1, canvas.clientWidth));
      const width = Math.max(1, Math.round(canvas.clientWidth * ratio));
      const height = Math.max(1, Math.round(canvas.clientHeight * ratio));
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
        gl.viewport(0, 0, width, height);
      }
      gl.clearColor(fog[0] * .52, fog[1] * .52, fog[2] * .52, 1);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT | gl.STENCIL_BUFFER_BIT);
      gl.uniform3f(uniforms.Camera, camera.x, camera.y, camera.z);
      gl.uniform4f(uniforms.Angles, Math.cos(camera.yaw), Math.sin(camera.yaw), Math.cos(camera.pitch), Math.sin(camera.pitch));
      const roll = camera.roll ?? 0;
      gl.uniform2f(uniforms.Roll, Math.cos(roll), Math.sin(roll));
      const focal = Math.max(1.3, .92 * height / width);
      gl.uniform2f(uniforms.Projection, focal * height / width, focal);
      gl.uniform3fv(uniforms.Fog, fog);
      gl.uniform3fv(uniforms.Ambient, ambient);
      gl.uniform1f(uniforms.Range, range);
      gl.uniform1f(uniforms.Maze, Number(maze));
      gl.uniform1f(uniforms.Mine, Number(mine));
      gl.uniform1f(uniforms.Submerged, Number(Boolean(camera.submerged)));
      gl.uniform1f(uniforms.Time, time % 120);
      gl.uniform3f(uniforms.Burst, burst?.x ?? 0, burst?.y ?? 0, burst?.z ?? 0);
      gl.uniform1f(uniforms.Power, burst ? 3.2*Math.max(0,(burst.life-1.10)/.30)**2 : 0);
      const drawMap = (eyeX, eyeZ = camera.z) => {
        bind(mapBuffer);
        for (const chunk of mapChunks) {
          const dx = Math.max(chunk.left-eyeX,0,eyeX-chunk.right);
          const dz = Math.max(chunk.top-eyeZ,0,eyeZ-chunk.bottom);
          if (dx*dx+dz*dz < (range+3)**2) gl.drawArrays(gl.TRIANGLES,chunk.start,chunk.count);
        }
      };
      drawMap(camera.x);
      paint(liveBuffer, upload(liveBuffer, vertices, gl.DYNAMIC_DRAW));
      paintMonsters(vertices.monsters);
      if (reflection && mirror) {
        gl.enable(gl.STENCIL_TEST);
        gl.stencilFunc(gl.ALWAYS,1,1);
        gl.stencilOp(gl.KEEP,gl.KEEP,gl.REPLACE);
        gl.colorMask(false,false,false,false);
        gl.depthMask(false);
        paint(mirrorBuffer,mirrorCount);
        gl.colorMask(true,true,true,true);
        gl.depthMask(true);
        gl.stencilFunc(gl.EQUAL,1,1);
        gl.stencilOp(gl.KEEP,gl.KEEP,gl.KEEP);
        gl.clear(gl.DEPTH_BUFFER_BIT);
        gl.uniform1f(uniforms.Mirror,mirror.z);
        drawMap(camera.x,2*mirror.z-camera.z);
        paint(liveBuffer,upload(liveBuffer,reflection,gl.DYNAMIC_DRAW));
        paintMonsters(reflection.monsters);
        gl.uniform1f(uniforms.Mirror,0);
        gl.disable(gl.STENCIL_TEST);
        // Rétablir la profondeur de la scène pour les vitres et les particules.
        if (glass.length) {
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.colorMask(false,false,false,false);
          drawMap(camera.x);
          paint(liveBuffer,upload(liveBuffer,vertices,gl.DYNAMIC_DRAW));
          paintMonsters(vertices.monsters);
          paint(mirrorBuffer,mirrorCount);
          gl.colorMask(true,true,true,true);
        }
      }
      if (glass.length) {
        gl.enable(gl.BLEND);
        gl.depthMask(false);
        paint(glassBuffer, upload(glassBuffer, glass, gl.DYNAMIC_DRAW));
        gl.depthMask(true);
        gl.disable(gl.BLEND);
      }
      // Le gros plan reste visible même si le joueur est acculé contre un mur.
      if (attacker?.length || attacker?.monsters) {
        gl.clear(gl.DEPTH_BUFFER_BIT);
        paint(liveBuffer, upload(liveBuffer, attacker, gl.DYNAMIC_DRAW));
        paintMonsters(attacker.monsters);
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
  function limb(a,b,r,color,end=r*.7,material=0) {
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
      face([shift(a,n,r),shift(a,m,r),shift(b,m,end),shift(b,n,end)],color,n,material);
    }
  }
  function oval(x,y,z,rx,ry,rz,color,material=0,segments=12) {
    const start = out.length;
    const bands = segments/2;
    const step = 2*Math.PI/segments;
    const ring = angle => Array.from({length:segments},(_,i) => [
      x+rx*Math.cos(angle)*Math.cos(i*step), y+ry*Math.sin(angle),
      z+rz*Math.cos(angle)*Math.sin(i*step)]);
    let low = ring(-Math.PI/2);
    for (let j=1;j<=bands;j++) {
      const high = ring((j-bands/2)*step);
      for (let i=0;i<segments;i++) {
        const k = (i+1)%segments;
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

const cardinalDirections = [[-1,0],[1,0],[0,-1],[0,1]];

function rockWall(face, x, z, dx, dz, low, high, color) {
  const bx = x+dx*TILE/2, bz = z+dz*TILE/2;
  const spanX = dz*TILE/2, spanZ = dx*TILE/2;
  const bands = Math.ceil((high-low)/2.8);
  for (let band=0; band<bands; band++) {
    const bottom = low+(high-low)*band/bands, top = low+(high-low)*(band+1)/bands;
    const edge = [
      [bx-spanX,bottom,bz-spanZ],[bx+spanX,bottom,bz+spanZ],
      [bx+spanX,top,bz+spanZ],[bx-spanX,top,bz-spanZ]
    ];
    const distortion = .10 + .14*Math.sin(x*1.33+z*.91+band);
    const middle = [bx+dx*distortion+spanX*.24*Math.cos(x+band),(bottom+top)/2+.31*Math.cos(x+z+band),
      bz+dz*distortion+spanZ*.24*Math.sin(z+band)];
    for (let i=0; i<4; i++) {
      const shade = .75 + .23*Math.abs(Math.sin(x*.77+z*.91+i*3.23+band));
      face([edge[i],edge[(i+1)%4],middle],tone(color,shade),[dx,0,dz],9);
    }
  }
}

function rockCeiling(face, x, z, ceiling, color) {
  const roof = (vx,vz) => ceiling+.62 + .2*Math.sin(vx*.53+vz*.71)+.24*Math.cos(vz*.83-vx*.61);
  const corners = [[x-1.5,z-1.5],[x+1.5,z-1.5],[x+1.5,z+1.5],[x-1.5,z+1.5]]
    .map(([vx,vz]) => [vx,roof(vx,vz),vz]);
  const peak = [x,roof(x,z)-.64,z];
  for (let i=0; i<4; i++) {
    const shade = .56+i*.097;
    face([corners[i],corners[(i+1)%4],peak],tone(color,shade),[0,-1,0],9);
  }
}

function dryTunnelGeometry(face, level, col, row, x, z, color) {
  const edges = [x-TILE/2,x+TILE/2];
  const ends = [-1,1].filter(dx => level.cells[row][col+dx] !== "t");
  const floorAngle = Math.asin(DRY_TUNNEL_MIDDLE/DRY_TUNNEL_RADIUS);
  const angles = Array.from({length:25},(_,i) => i*Math.PI/24);
  angles.push(floorAngle,Math.PI-floorAngle);
  angles.sort((a,b) => a-b);
  for (let i=1;i<angles.length;i++) {
    const a = angles[i-1], b = angles[i];
    const za = z-DRY_TUNNEL_RADIUS*Math.cos(a), zb = z-DRY_TUNNEL_RADIUS*Math.cos(b);
    for (const sign of [-1,1]) {
      const ya = Math.max(0,DRY_TUNNEL_MIDDLE+sign*DRY_TUNNEL_RADIUS*Math.sin(a));
      const yb = Math.max(0,DRY_TUNNEL_MIDDLE+sign*DRY_TUNNEL_RADIUS*Math.sin(b));
      const angle = (a+b)/2;
      if (ya > 0 || yb > 0) {
        face([[edges[0],ya,za],[edges[1],ya,za],[edges[1],yb,zb],[edges[0],yb,zb]],
          color,[0,-sign*Math.sin(angle),Math.cos(angle)],9);
      }
      for (const dx of ends) {
        const edge = x+dx*TILE/2, limit = sign > 0 ? level.height+1 : 0;
        if (sign < 0 && ya === 0 && yb === 0) continue;
        face([[edge,ya,za],[edge,yb,zb],[edge,limit,zb],[edge,limit,za]],color,[dx,0,0],9);
      }
    }
  }
}

function mapGeometry(level, left, top, right, bottom) {
  const out = [];
  const {box, plane, face, gem} = mesh(out);
  const mine = level.id === "mine";
  const maze = level.id === "maze";
  const wall = mine ? [.29,.31,.32] : maze ? [.70,.65,.48] : [.40,.365,.327];
  const floor = mine ? [.19,.197,.20] : maze ? [.40,.40,.34] : [.245,.23,.213];
  const inside = (x,z) => x >= left*TILE && x < right*TILE && z >= top*TILE && z < bottom*TILE;
  for (let row = top; row < bottom; row++) for (let col = left; col < right; col++) {
    const {x,z} = point(col, row);
    const tile = level.cells[row][col];
    const variation = .87 + ((row * 73 + col * 37) % 17) / 75;
    if (tile === "#") {
      const adjacent = cardinalDirections.filter(([dx,dz]) => {
        const neighbor = level.cells[row+dz]?.[col+dx];
        return neighbor && neighbor !== "#";
      });
      if (!adjacent.length) continue;
      const color = tone(wall, variation);
      if (maze) {
        for (const [dx,dz] of adjacent) {
          const a = x + dx*TILE/2, b = z + dz*TILE/2;
          const spanX = dz*TILE/2, spanZ = dx*TILE/2;
          face([[a-spanX,0,b-spanZ],[a+spanX,0,b+spanZ],[a+spanX,level.height,b+spanZ],
            [a-spanX,level.height,b-spanZ]],color,[dx,0,dz],4);
          box(a+dx*.012,.15,b+dz*.012,dx ? .037 : TILE,.3,dz ? .037 : TILE,[.31,.29,.23]);
        }
        continue;
      }
      if (mine) {
        for (const [dx,dz] of adjacent) {
          const water = isWater(level.cells[row+dz][col+dx]);
          rockWall(face,x,z,dx,dz,water ? WATER_FLOOR : 0,level.height+1,color);
        }
        continue;
      }
      box(x, level.height / 2, z, TILE, level.height, TILE, color, 1);
      if (!mine) box(x,.15,z,TILE+.014,.3,TILE+.014,tone(wall,.45));
      if (!mine && (col + row) % 3 === 0) {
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
      if (!["=",">"].includes(level.cells[row][col+1])) {
        for (let i=0;i<10;i++) box(x+1.36,DECK-.09,z-1.35+i*.3,.28,.2,.3,i%2 ? brass : [.06,.05,.04]);
      }
    } else if (tile === ">") {
      const step = TILE/STAIR_STEPS;
      for (let i=0;i<STAIR_STEPS;i++) {
        const treadX = col*TILE+(i+.5)*step;
        const treadY = DECK*(STAIR_STEPS-i)/STAIR_STEPS;
        box(treadX,treadY/2,z,step,treadY,TILE,[.39,.42,.42]);
        box(treadX+step*.38,treadY-.008,z,step*.24,.022,TILE,[.84,.61,.27]);
      }
    } else if (floorAt(level,x,z) > 0) {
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
    if (!isWater(tile)) plane(x,floorY,z,TILE,TILE,tone(floor,mine ? .94+variation*.06 : variation),mine ? 9 : 1);
    if (tile === "!") {
      const pit = [.073,.075,.08];
      for (const [dx,dz] of [[-1,0],[1,0],[0,-1],[0,1]]) {
        if (level.cells[row+dz]?.[col+dx] !== "!") box(x+dx*1.49,-1.45,z+dz*1.49,dx?.024:3,2.9,dz?.024:3,pit);
      }
    }
    if (mine) {
      const water = isWater(tile);
      if (water) plane(x,WATER_FLOOR,z,TILE,TILE,[.18,.27,.25],1);
      if (tile === "u") {
        const axis = tunnelAxis(level,col,row);
        const side = Math.sign(z-axis);
        const ends = [-1,1].filter(dx => level.cells[row][col+dx] === "~");
        for (let i=0; i<=12; i++) {
          const offset = j => j > 12 ? TILE : tunnelRadius*Math.sin(j*Math.PI/24);
          const a = offset(i), b = offset(i+1);
          for (const sign of [-1,1]) {
            const za = axis+side*a, zb = axis+side*b;
            const ya = tunnelMiddle+sign*tunnelSpan(a), yb = tunnelMiddle+sign*tunnelSpan(b);
            if (i<12) {
              const angle = (i+.5)*Math.PI/24;
              face([[x-TILE/2,ya,za],[x+TILE/2,ya,za],[x+TILE/2,yb,zb],[x-TILE/2,yb,zb]],
                tone(wall,variation),[0,-sign*Math.cos(angle),-side*Math.sin(angle)],9);
            }
            for (const dx of ends) {
              const edge = x+dx*TILE/2, limit = sign>0 ? level.height+1 : WATER_FLOOR;
              face([[edge,ya,za],[edge,yb,zb],[edge,limit,zb],[edge,limit,za]],
                tone(wall,variation),[dx,0,0],9);
            }
          }
        }
      } else if (tile === "t") dryTunnelGeometry(face,level,col,row,x,z,tone(wall,variation));
      else rockCeiling(face,x,z,level.height,tone(wall,variation));
      for (const [dx,dz] of cardinalDirections) {
        const neighbor = level.cells[row+dz]?.[col+dx];
        if (!water && isWater(neighbor)) {
          rockWall(face,x,z,dx,dz,WATER_FLOOR,0,wall);
          const edgeX = x+dx*1.41, edgeZ = z+dz*1.41;
          for (let i=-1; i<=1; i++) {
            const h = .19+.27*Math.abs(Math.sin(col+row+i*2.7));
            gem(edgeX+dz*i*.89,.14,edgeZ+dx*i*.89,.32,h,.40,tone(wall,variation*.88),i,1);
          }
          if (dx && row%2 === 0) {
            gem(edgeX+dx*.13,-.41,edgeZ,.22,.38,.32,[.14,.72,.74],row,3);
          }
        }
      }
    } else {
      const y = level.height;
      face([[x-1.5,y,z-1.5],[x+1.5,y,z-1.5],[x+1.5,y,z+1.5],[x-1.5,y,z+1.5]],
        maze ? tone([.72,.71,.64],variation) : tone(wall,.68*variation), [0,-1,0], maze ? 7 : 1);
    }
  }
  if (maze) {
    for (const furniture of [...level.furniture.values(),...level.floatingFurniture]) {
      if (inside(furniture.x,furniture.z)) furnitureGeometry(box,furniture);
    }
    if (level.classroom) {
      const x = level.classroom.x + TILE, z = level.classroom.z + 4*TILE;
      if (inside(x,z)) {
        box(x+.08,1.77,z,.16,2.1,8.2,brass);
        box(x+.18,1.77,z,.06,1.93,8.02,[.12,.25,.20]);
        box(x+.25,.75,z,.39,.07,8.2,iron);
        const chalk = [.98,.94,.79];
        box(x+.36,.82,z-2,.11,.08,.29,[.32,.19,.12]);
        box(x+.36,.81,z-1.6,.04,.04,.15,chalk);
        const {limb} = mesh(out);
        for (let group=0;group<4;group++) {
          const start = z+2.65-group*1.48;
          for (let i=0;i<4;i++) {
            const a = start-i*.26;
            limb([x+.23,1.34,a],[x+.23,2.19+.08*Math.sin(i+group),a-.08],.024,chalk,.018);
          }
          limb([x+.24,1.43,start+.13],[x+.24,2.09,start-1],.022,chalk,.022);
        }
      }
    }
  }
  for (const {x,y,z} of level.basinLights ?? []) {
    if (!inside(x,z)) continue;
    if (y < -1) {
      gem(x,WATER_FLOOR+.49,z,.30,.67,.41,[.11,.40,.48],z,3);
      continue;
    }
    const bank = tileAt(level,x-TILE,z) === "." ? -1 : 1;
    for (const side of [-1,1]) {
      gem(x+bank*1.72,.60,z+side*3.7,.34,1.03,.60,[.30,.88,.92],side,3);
      gem(x+bank*1.67,.31,z+side*3.19,.25,.50,.31,[.22,.62,.65],side*.6,3);
    }
  }
  for (const {x,z} of level.lights) {
    if (!inside(x,z)) continue;
    const warm = maze ? [.97,.99,.88] : mine ? [.45,.78,.85] : [1,.79,.55];
    const height = maze ? level.height : mine ? 6.7 : 5.1;
    if (!maze) box(x,(level.height+height)/2,z,.05,level.height-height,.05,iron);

    box(x,height-.12,z,maze ? 1.4 : .29,.24,mine ? .65 : 2.06,[.23,.23,.21],1);
    box(x,height-.25,z,maze ? 1.24 : .15,.045,mine ? .55 : 1.9,maze ? [1.6,1.57,1.31] : warm,3);
    if (maze) box(x,height-.284,z,.055,.025,1.9,[.24,.26,.22]);
  }
  const mirror = level.mirror;
  if (mirror && inside(mirror.x0+.1,mirror.z)) {
    const {x0,x1,z,bottom,height} = mirror;
    for (const x of [x0,x1]) box(x,bottom+height/2,z+.02,.11,height+.11,.12,iron);
    for (const y of [bottom,bottom+height]) box((x0+x1)/2,y,z+.02,x1-x0,.11,.12,iron);
  }
  return out;
}

function furnitureGeometry(box, item) {
  const {kind,x,z,turned,style} = item;
  const part = (dx,y,dz,width,height,depth,color,material) => {
    if (turned) box(x+dz,y+(item.y ?? 0),z-dx,depth,height,width,color,material);
    else box(x+dx,y+(item.y ?? 0),z+dz,width,height,depth,color,material);
  };
  const laminate = [.54,.44,.30];
  if (kind === "ladder") {
    const metal = [.59,.63,.63];
    for (const side of [-1,1]) {
      for (let i=0;i<5;i++) {
        const y = .15+i*.26, spread = .48-i*.075;
        part(side*.32,y,spread,.065,.30,.087,metal);
        part(side*.32,y,-spread,.065,.30,.087,metal);
      }
    }
    for (let i=0;i<5;i++) part(0,.15+i*.26,.48-i*.075,.69,.052,.17,[.58,.36,.15]);
    part(0,1.37,0,.76,.09,.46,[.81,.46,.14]);
    return;
  }
  if (kind === "chair") {
    const wood = [.62,.34,.17];
    part(0,.52,0,.58,.09,.65,wood);
    part(.27,.98,0,.08,.36,.66,wood);
    for (const side of [-1,1]) {
      part(.25,.53,side*.26,.045,1.06,.045,iron);
      part(-.23,.26,side*.26,.045,.52,.045,iron);
      part(0,.43,side*.26,.53,.055,.05,iron);
    }
    return;
  }
  if (kind === "cabinet") {
    const metal = [.48,.48,.40];
    part(0,.83,0,1.15,1.66,.68,metal);
    for (let i=0;i<4;i++) {
      const y = .23+i*.39;
      part(0,y,-.352,1.07,.35,.035,tone(metal,.92+.036*i));
      part(0,y+.045,-.384,.28,.046,.026,iron);
      part(.38,y+.075,-.374,.14,.08,.01,[.78,.74,.57]);
    }
    part(-.25,1.73,.02,.52,.14,.41,[.54,.48,.35],1);
    return;
  }
  part(0,.83,0,2.24,.092,1.54,laminate,1);
  for (const dx of [-1,1]) for (const dz of [-.64,.64]) part(dx,.405,dz,.085,.81,.085,iron);
  part(0,.58,.69,2.07,.43,.045,tone(laminate,.72));
  part(.69,.41,.35,.61,.74,.63,[.38,.40,.36]);
  part(.69,.57,.02,.52,.047,.03,iron);
  part(.69,.31,.02,.52,.047,.03,iron);
  if (style !== 2) {
    const plastic = [.46,.47,.42];
    part(-.34,.9,.36,.49,.065,.37,plastic);
    part(-.34,1.18,.39,.65,.47,.48,plastic);
    part(-.34,1.19,.137,.56,.37,.025,[.079,.106,.091]);
    part(-.34,.894,-.27,.63,.043,.245,plastic);
  }
  if (style !== 1) {
    part(.83,.9,.52,.34,.06,.33,iron);
    part(.83,1.17,.54,.055,.53,.055,iron);
    part(.83,1.46,.43,.39,.18,.35,[.38,.43,.36]);
    part(.83,1.365,.43,.29,.025,.27,style === 0 ? [.92,.84,.57] : [.51,.49,.41],style === 0 ? 3 : 0);
  }
  part(.42,.894,-.29,.34,.043,.43,[.76,.70,.53]);
  if (style === 2) part(-.66,1.00,-.20,.50,.23,.38,[.51,.40,.26],1);
}

const iron = [.22,.24,.25];
const red = [.93,.08,.04];
const green = [.28,.78,.43];
const brass = [.77,.49,.18];

function objectModel(vertices, glassVertices, item, time) {
  const {box, gem, plane, oval, limb} = mesh(vertices);
  const {x,z,type} = item;
  const start = vertices.length, glassStart = glassVertices.length;
  if (type === "displayDummy") {
    characterModel(vertices,{...item,type:"mannequin",display:true,home:item},time);
    return;
  }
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
    box(x,1.73,z,.2,1.76,2.32,[.29,.21,.16],1);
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
    const crystalStart = vertices.length;
    const {scale,color,mount,direction} = item;
    const {face} = mesh(vertices);
    for (let i = 0; i < 5; i++) {
      const h = scale*(.55+i*.19);
      const angle = i*2.39;
      const base = [Math.cos(angle)*.66,0,Math.sin(angle)*.66];
      const tip = [base[0]+Math.cos(angle)*h*.33,h,base[2]+Math.sin(angle)*h*.33];
      const width = (.31+i*.09)*scale*.61;
      const ring = Array.from({length:6},(_,j) => {
        const a = angle+j*Math.PI/3;
        return [base[0]+Math.cos(a)*width,h*.65,base[2]+Math.sin(a)*width];
      });
      for (let j=0; j<ring.length; j++) {
        const k = (j+1)%ring.length;
        const tint = tone(color,.49+.10*j);
        face([base,ring[j],ring[k]],tint,[0,1,0],3);
        face([ring[j],tip,ring[k]],tone(tint,1.23),[0,1,0],3);
      }
    }
    for (let i=0; i<4; i++) {
      const angle = i*1.57+item.col;
      gem(Math.cos(angle)*.58,-.06,Math.sin(angle)*.58,.68,.39,.57,tone(color,.63),angle,3);
    }
    for (let i=crystalStart; i<vertices.length; i+=10) {
      const [a,b,c] = [vertices[i],vertices[i+1],vertices[i+2]];
      if (mount === "wall") {
        const [dx,dz] = direction;
        vertices[i] = x-dx*1.63+dx*b*.83+dz*a;
        vertices[i+1] = 4.8 + (item.col%3)*2.1 + b*.6 + c;
        vertices[i+2] = z-dz*1.63+dz*b*.83+dx*a;
      } else {
        vertices[i] = x+a;
        vertices[i+1] = mount === "ceiling" ? 19.91-b : b;
        vertices[i+2] = z+c;
      }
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

function fusePoint(charge, offset, rise=0) {
  const horizontal = offset*Math.cos(charge.spin)-rise*Math.sin(charge.spin);
  const height = offset*Math.sin(charge.spin)+rise*Math.cos(charge.spin);
  return [charge.x+Math.sin(charge.yaw)*horizontal,charge.y+height,
    charge.z+Math.cos(charge.yaw)*horizontal];
}

function chargeModel(out, charge, time) {
  const {limb,oval} = mesh(out);
  const point = (offset,rise) => fusePoint(charge,offset,rise);
  const paper = [.59,.115,.073];
  limb(point(-.23),point(.22),.085,paper,.085);
  for (const offset of [-.22,-.13,.14,.21]) {
    limb(point(offset-.012),point(offset+.012),.089,offset < -.2 || offset > .2 ? [.39,.09,.057] : [.72,.49,.30],.089);
  }
  const neck = point(.26,.021), bend = point(.30,.056), tip = point(.34,.037);
  limb(point(.22),neck,.017,[.28,.22,.14],.016);
  limb(neck,bend,.016,[.34,.27,.16],.015);
  limb(bend,tip,.015,[.14,.095,.06],.010);
  const flicker = .026+.011*Math.sin(time*91);
  oval(...tip,flicker,flicker*1.3,flicker,[1.45,.58,.13],3);
  oval(...tip,.014,.017,.014,[1.8,1.37,.65],3);
}

function headHeight(type) {
  return type === "ape" ? 1.13 : type === "spider" ? 1.87 : 1.81;
}

function spiderOnCeiling(actor) {
  const support = actor.climb ?? actor.climbStart;
  return support === "ceiling" || support === "toDescent";
}

const ANGEL_FLAP_PERIOD = 1;

function armStep(stride, moving, side) {
  const cycle = (stride*.95+(side === 1 ? .5 : 0))%1;
  if (!moving) return {swing:.26,lift:0};
  if (cycle < .6) return {swing:.65-cycle/.95,lift:0};
  return {swing:.65-.6/.95*(1-cycle)/.4,lift:.30*Math.sin(Math.PI*(cycle-.6)/.4)};
}

function jumpArms(elapsed) {
  const ease = progress => {
    const t = Math.min(1,Math.max(0,progress));
    return t*t*(3-2*t);
  };
  const thrust = ease((elapsed-.11)/.17);
  return {
    bend:ease(elapsed/.11)*(1-thrust),
    extend:thrust*(1-ease((elapsed-.36)/.27))
  };
}

function poseJumpArm(elbow, hand, side, {bend,extend}) {
  const rest = 1-bend-extend;
  elbow[0] = elbow[0]*rest+side*(.60*bend+.49*extend);
  elbow[1] = elbow[1]*rest+.88*bend+1.15*extend;
  elbow[2] = elbow[2]*rest+.53*bend+.58*extend;
  hand[0] = hand[0]*rest+side*(.37*bend+.43*extend);
  hand[1] = hand[1]*rest+1.215*bend+1.175*extend;
  hand[2] = hand[2]*rest+.64*bend+1.20*extend;
}

// Le pelage et les mains des survivants servent aussi à la vue subjective.
function survivorSkin(color) {
  return {
    fur:color,
    shade:tone(color,.72),
    crest:tone(color,1.14),
    skin:color.map((channel,i) => channel*.28+[.16,.145,.13][i])
  };
}

function survivorBody({oval,limb}, skin, torsoY, headY, legless) {
  oval(0,torsoY-.06,-.075,.32,legless ? .57 : .49,.27,skin.shade);
  oval(0,torsoY+.21,-.055,.46,.32,.30,skin.fur);
  oval(0,torsoY+.135,.192,.254,.305,.114,skin.skin);
  limb([0,torsoY+.34,-.063],[0,headY-.11,.048],.25,skin.shade,.21);
}

function survivorHead({oval,gem}, skin, y, {goggles,mask}) {
  const detail = (x,dy,z,rx,ry,rz,color,material=0) => oval(x,y+dy,z,rx,ry,rz,color,material,8);
  detail(0,.024,.04,.323,.318,.288,skin.fur);
  for (const side of [-1,1]) {
    detail(side*.298,.027,.045,.095,.123,.082,skin.shade);
    detail(side*.341,.034,.093,.048,.075,.028,skin.skin);
    gem(side*.264,y-.078,.07,.092,.174,.146,skin.crest,.32);
  }
  gem(0,y+.257,.032,.17,.137,.218,skin.crest,.23);
  detail(0,-.045,.228,.247,.188,.104,skin.shade);
  if (!goggles) {
    for (const side of [-1,1]) {
      detail(side*.118,.061,.30,.087,.067,.039,[.09,.076,.064]);
      detail(side*.112,.06,.336,.042,.038,.016,[.88,.59,.30],3);
      detail(side*.107,.059,.350,.019,.027,.009,[.046,.029,.019]);
    }
  }
  if (!mask) {
    detail(0,-.091,.296,.194,.115,.106,skin.skin);
    detail(0,-.036,.371,.095,.041,.045,tone(skin.skin,.69));
    for (const side of [-1,1]) detail(side*.038,-.041,.41,.023,.013,.012,[.12,.09,.07]);
    detail(0,-.124,.386,.124,.015,.013,tone(skin.skin,.48));
  }
}

function survivorArm({oval,limb,gem}, skin, shoulder, elbow, palm, side, size, grip=false) {
  const [x,y,z] = palm;
  const forearm = tone(skin.fur,.87);
  oval(...shoulder,size*1.39,size*1.55,size*1.33,skin.fur,0,8);
  limb(shoulder,elbow,size*1.30,skin.fur,size*.89);
  oval(...elbow,size*1.04,size*1.15,size*1.04,forearm,0,8);
  limb(elbow,palm,size*.92,forearm,size*.74);
  oval(x,y,z,size*1.06,size*.77,size*.97,skin.skin,0,8);
  for (let finger=0; finger<4; finger++) {
    const fx = x+side*(finger-1.5)*size*.42;
    const fz = z+size*(.6-Math.abs(finger-1.5)*.11);
    const knuckle = [fx,y-size*.31,fz+size*.46];
    const tip = [fx,y-size*(grip ? 1.03 : .63),fz+size*(grip ? .34 : .56)];
    limb([fx,y,fz],knuckle,size*.25,skin.skin,size*.23);
    limb(knuckle,tip,size*.23,tone(skin.skin,.82),size*.17);
    gem(...tip,size*.17,size*.14,size*.17,tone(skin.skin,.82));
  }
  const thumb = [x-side*size*1.1,y-size*.53,z+size*.53];
  limb([x-side*size*.65,y+size*.13,z],thumb,size*.34,skin.skin,size*.23);
  gem(...thumb,size*.23,size*.24,size*.23,skin.skin);
}

function placeCharacter(out, offset, origin, right, up, forward, scale=1) {
  for (let i=offset; i<out.length; i+=10) {
    const x = out[i], y = out[i+1], z = out[i+2];
    const nx = out[i+6], ny = out[i+7], nz = out[i+8];
    for (let axis=0; axis<3; axis++) {
      out[i+axis] = origin[axis]+(x*right[axis]+y*up[axis]+z*forward[axis])*scale;
      out[i+6+axis] = nx*right[axis]+ny*up[axis]+nz*forward[axis];
    }
  }
}

function mottleApeSkin(out, offset) {
  for (let i=offset; i<out.length; i+=10) {
    const x = out[i], y = out[i+1], z = out[i+2];
    const patches = Math.sin(x*11+y*15-z*8)*Math.cos(y*13+z*11)
      + .42*Math.sin(x*39-y*31+z*27);
    const red = Math.min(1,Math.max(0,patches+.29));
    const shade = .91+.09*Math.sin(x*37+y*41-z*33);
    out[i+3] *= (1-.27*red)*shade;
    out[i+4] *= (1-.76*red)*shade;
    out[i+5] *= (1-.77*red)*shade;
  }
}

function apeHead(out, {oval,limb}, y, skin, open) {
  const start = out.length;
  oval(.018,y+.073,.28,.238,.238,.227,skin,skinSurface);
  oval(.129,y+.104,.32,.147,.181,.177,[.43,.17,.15],skinSurface);
  mottleApeSkin(out,start);

  const bone = [.77,.71,.62];
  const socket = [.044,.03,.029];
  // Plaques osseuses qui se rejoignent sur le chanfrein.
  oval(0,y+.115,.43,.224,.198,.115,bone,ceramicSurface);
  for (const side of [-1,1]) {
    oval(side*.098,y+.086,.526,.082,.083,.045,socket,0,8);
    oval(side*.091,y+.078,.567,.016,.026,.012,[.97,.41,.13],3,6);
    limb([side*.026,y+.13,.552],[side*.21,y+.208,.462],.037,bone,.013,ceramicSurface);
    limb([side*.184,y+.055,.485],[side*.103,y-.046,.54],.046,bone,.026,ceramicSurface);
  }
  oval(0,y-.006,.527,.075,.061,.061,bone,ceramicSurface,8);
  oval(0,y-.016,.584,.035,.026,.014,socket,0,8);
  const drop = .16*open;
  oval(.018,y-.082-drop*.45,.468,.144,.075+drop*.5,.076,socket,0,10);
  oval(.025,y-.137-drop,.422,.127,.067,.109,[.177,.115,.104],0,10);
  for (let i=-2; i<=2; i++) {
    const x = .012+i*.036;
    limb([x,y-.059,.527],[x,y-.085-(i%2)*.009,.533],.011,bone,.005);
    limb([x,y-.112-drop,.498],[x,y-.095-drop,.51],.010,tone(bone,.84),.004);
  }
}

function babyHead({oval,gem,limb}, y, body, open) {
  const muzzle = [.76,.75,.60];
  oval(0,y+.045,.10,.385,.314,.298,body,furSurface);
  for (let i=0;i<5;i++) {
    gem((i-2)*.116,y+.243+i*.024,.087,.127,.106,.195,tone(body,1+i*.047),i*.25,furSurface);
  }
  for (const side of [-1,1]) {
    oval(side*.351,y-.04,.09,.103,.119,.102,tone(body,.78),furSurface,8);
    oval(side*.376,y-.04,.171,.063,.072,.026,[.43,.268,.335],skinSurface,8);
    oval(side*.15,y+.036,.343,.142,.155,.084,[.32,.08,.105],skinSurface,10);
    oval(side*.15,y+.04,.398,.105,.113,.066,[.94,.29,.12],0,10);
    oval(side*.139,y+.04,.456,.048,.067,.019,[.054,.018,.032],0,8);
    oval(side*.12,y+.072,.472,.016,.018,.009,[1,.86,.54],3,6);
    limb([side*.043,y+.183,.383],[side*.26,y+.137,.321],.038,tone(body,.87),.045,furSurface);
  }
  const drop = .20*open;
  oval(0,y-.138,.298,.227,.14,.121,muzzle);
  oval(0,y-.171-drop*.43,.406,.147,.039+drop*.44,.040,[.082,.041,.045],0,8);
  oval(0,y-.191-drop,.385,.161,.047,.067,tone(muzzle,.86),0,8);
  for (const side of [-1,1]) {
    oval(side*.025,y-.110,.419,.016,.012,.008,[.092,.075,.058],0,8);
    limb([side*.057,y-.143,.444],[side*.053,y-.175,.45],.014,[.81,.77,.62],.004);
  }
}

const creatureSurface = {
  angel: [.89,.91,.86],
  spider: [.44,.43,.49],
  griner: [.48,.59,.72],
  miner: [.175,.155,.16],
  baby: [.36,.35,.62],
  mannequin: [.87,.83,.73],
  ape: [.59,.43,.37]
};

const ceramicSurface = -1;
const furSurface = -2;
const skinSurface = -3;

// Les marques du buste suivent la pierre, la peau ou la porcelaine du monstre.
const torsoMarks = {
  angel: {center:[0,0,0], radii:[.35,.59,.26], tint:[.34,.16,.15],
    patches:[[-.56,.16,.29,.74],[.52,-.30,.22,.47],[2.65,.23,.49,.43]]},
  griner: {center:[0,.16,.016], radii:[.407,.348,.244], tint:[.39,.126,.118],
    patches:[[-.66,.25,.49,.52],[.82,-.40,.26,.44],[3.32,.11,.52,.57]]},
  miner: {center:[0,0,0], radii:[.35,.59,.26], tint:[.30,.171,.124],
    patches:[[-1.28,-.04,.36,.78],[.90,-.35,.27,.39],[2.55,.28,.59,.56]]},
  mannequin: {center:[0,.16,0], radii:[.358,.387,.230], tint:[.42,.105,.078],
    patches:[[-.74,.34,.54,.56],[.46,-.32,.52,.45],[3.04,.15,.65,.62]]}
};

function characterModel(out, actor, time) {
  const model = !actor.display && monsterModels.get(actor.type);
  if (model) {
    (out.monsters ??= []).push({model,actor,time});
    return;
  }
  const offset = out.length;
  const geometry = mesh(out);
  const {box, gem, face, oval, limb} = geometry;
  const type = actor.type;
  const simian = type === "miner" || type === "spider";
  const dark = [.037,.021,.022];
  const ivory = [.78,.71,.58];
  const blood = [.58,.047,.034];
  const phase = actor.phase ?? 0;
  const body = type === "griner" && actor.attack === "scream" && actor.color
    ? hex(actor.color).map(c=>c+(.48-c)*phase)
    : type === "bot" ? hex(actor.color) : actor.display ? [.91,.90,.86] :
    creatureSurface[type] ?? [.47,.48,.48];
  const survivor = type === "bot" ? survivorSkin(body) : null;
  const headY = headHeight(type);
  const reach = actor.attack ? Math.min(1,phase/.34) : 0;
  const open = actor.attack === "scream" ? Math.min(1,Math.max(0,(phase-.28)*9)) :
    actor.attack === "cocoon" ? Math.max(0,Math.min(1,(phase-.69)*12)) :
    actor.attack === "bite" ? Math.max(0,Math.min(1,(phase-.23)*5,(.77-phase)*14)) : 0;
  const ape = type === "ape";
  const spider = type === "spider";
  const torsoY = ape ? .79 : spider ? 1.28 : 1.13;
  const material = type === "angel" || type === "mannequin" ? ceramicSurface :
    type === "miner" || type === "baby" ? furSurface : creatureSurface[type] ? skinSurface : 0;
  const mimic = type === "mimic";
  const knuckleWalk = type === "bot" && actor.knuckleWalk;
  const legless = actor.legless || actor.armWalk || knuckleWalk || mimic || !spider && !ape && type !== "bot" && type !== "miner" && type !== "mannequin";
  const lean = knuckleWalk ? .46 : 0;
  const leanCos = Math.cos(lean), leanSin = Math.sin(lean);
  const pivotY = .57;

  const stain = ([x,y,z], [rx,ry,rz], angle, latitude, width, length, tint=blood) => {
    const surface = (a,b) => [x+rx*Math.sin(a)*Math.cos(b), y+ry*Math.sin(b), z+rz*Math.cos(a)*Math.cos(b)];
    const middle = surface(angle,latitude);
    const normal = [Math.sin(angle),Math.sin(latitude),Math.cos(angle)];
    const rim = Array.from({length:11},(_,i) => {
      const direction = i * Math.PI*2/11;
      const radius = creatureSurface[type] ? .33+.67*Math.abs(Math.sin(i*1.65+angle)) :
        .61+.39*Math.abs(Math.sin(i*2.83+angle));
      const da = width*radius*Math.cos(direction), db = length*radius*Math.sin(direction);
      return [surface(angle+da,latitude+db),surface(angle+da*.52,latitude+db*.52)];
    });
    rim.forEach(([outer,inner],i) => {
      const [nextOuter,nextInner] = rim[(i+1)%rim.length];
      const color = tone(tint,.78+(i*7%11)*.023);
      face([middle,inner,nextInner],color,normal,1);
      face([inner,outer,nextOuter,nextInner],color,normal,1);
    });
  };
  if (survivor) {
    survivorBody(geometry,survivor,torsoY,headY,legless);
  } else if (spider) {
    const shell = [.255,.30,.31];
    oval(0,.99,-.92,.64,.49,.87,shell,skinSurface);
    oval(0,1.08,-.14,.42,.34,.52,tone(shell,1.12),skinSurface);
    stain([0,.99,-.92],[.65,.50,.88],2.65,.59,.79,.51);
    for (let i=0;i<4;i++) {
      const z = -.47-i*.19;
      const y = 1.40+Math.sin(i*.75)*.09;
      gem(0,y,z,.30,.12,.15,tone(body,.89+i*.08),0,skinSurface);
      for (const side of [-1,1]) {
        limb([side*.16,y-.01,z],[side*.45,y-.12,z-.16],.062,tone(body,.92),.041,skinSurface);
      }
    }
    oval(0,torsoY,.17,.35,.47,.29,body,skinSurface);
    // Nichée de perles de soie sous le thorax.
    oval(0,torsoY-.135,.384,.277,.314,.161,[.16,.085,.12],skinSurface);
    for (let i=0;i<11;i++) {
      const t = i*2.4, r = Math.sqrt(i)*.068;
      const x = r*Math.cos(t), y = r*Math.sin(t);
      const z = .54-.84*r*r;
      oval(x,torsoY-.135+y,z,.045,.054,.042,[.94,.87,.72],0,6);
    }
    limb([0,torsoY+.16,.12],[0,headY-.11,.10],.24,body,.18);
  } else if (ape) {
    oval(0,torsoY-.013,-.44,.244,.234,.37,tone(body,.88),skinSurface);
    oval(0,torsoY+.074,-.15,.202,.218,.45,body,skinSurface);
    oval(0,torsoY+.155,.103,.327,.278,.34,body,skinSurface);
    limb([0,torsoY+.15,.23],[.017,headY+.025,.30],.18,tone(body,.87),.12,skinSurface);
    mottleApeSkin(out,offset);
    for (let i=0;i<5;i++) {
      gem(0,1.224-i*.051,.06-i*.148,.065,.114-i*.008,.094,ivory,0,ceramicSurface);
    }
  } else if (type === "baby") {
    oval(0,torsoY+.10,-.13,.33,.31,.38,tone(body,.73),furSurface);
    oval(0,torsoY-.08,.035,.23,.22,.21,[.34,.29,.45],furSurface);
  } else if (type === "griner") {
    oval(0,torsoY+.16,.016,.40,.34,.238,body,skinSurface);
    oval(0,torsoY-.12,-.065,.228,.366,.185,tone(body,.83),skinSurface);
    limb([0,torsoY+.26,.035],[0,headY-.074,.079],.197,tone(body,.87),.15,skinSurface);
  } else if (type === "mannequin" && !actor.display) {
    oval(0,torsoY+.16,0,.351,.38,.224,body,ceramicSurface);
    oval(0,torsoY-.24,-.014,.263,.20,.174,tone(body,.86),ceramicSurface);
    limb([0,torsoY-.18,-.075],[0,torsoY+.03,-.076],.151,[.27,.25,.208],.16,ceramicSurface);
    limb([0,torsoY+.32,.022],[.044,headY-.12,.048],.115,tone(body,.85),.088,ceramicSurface);
  } else {
    oval(0,torsoY,0,.34,.57,.25,body,actor.display ? 0 : material);
    oval(0,torsoY+.23,0,.4,.22,.24,body,actor.display ? 0 : material);
    if (type === "miner") {
      oval(0,torsoY+.045,.161,.272,.386,.134,[.29,.245,.224],skinSurface);
      for (const side of [-1,1]) {
        limb([side*.29,torsoY+.32,.114],[side*.18,torsoY-.28,.206],.042,[.35,.20,.12],.033);
        box(side*.212,torsoY-.073,.259,.095,.086,.036,brass);
      }
    }
  }
  if (legless && !survivor && !mimic && type !== "griner" && type !== "baby") {
    oval(0,.57,-.16,.27,.33,.23,body);
  }
  const marks = torsoMarks[type];
  if (!actor.display && marks) {
    const [x,y,z] = marks.center;
    for (const [angle,latitude,width,length] of marks.patches) {
      stain([x,torsoY+y,z],marks.radii,angle,latitude,width,length,marks.tint);
    }
  } else if (mimic && !actor.display) {
    stain([0,torsoY,0],[.35,.59,.26],-.22,.08,1.08,.88);
    stain([0,torsoY,0],[.35,.59,.26],.64,-.53,.39,.45);
    stain([0,torsoY+.23,0],[.41,.23,.25],.89,.04,.32,.49);
    stain([0,torsoY,0],[.35,.59,.26],2.96,.14,.6,.57);
  }
  const headStart = out.length;
  if (survivor) {
    survivorHead(geometry,survivor,headY,actor);
  } else if (ape) {
    apeHead(out,geometry,headY,body,open);
  } else if (type === "baby") {
    babyHead(geometry,headY-.20,body,open);
  } else if (type === "mannequin" && !actor.display) {
    const head = [.116,headY,.056];
    oval(...head,.214,.308,.213,body,ceramicSurface);
    stain(head,[.22,.316,.22],-.63,-.50,.32,.52,[.40,.23,.17]);
    const split = [[.02,.24,.152],[.086,.13,.247],[.047,.048,.258],[.149,-.12,.25],[.114,-.216,.205]];
    for (let i=1;i<split.length;i++) {
      const point = ([x,y,z]) => [x,headY+y,z];
      limb(point(split[i-1]),point(split[i]),.011,[.21,.12,.09],.006);
    }
    for (let i=headStart;i<out.length;i+=10) {
      const x = out[i]-head[0], y = out[i+1]-headY;
      const nx = out[i+6], ny = out[i+7];
      out[i] = head[0]+x*.92+y*.392;
      out[i+1] = headY+y*.92-x*.392;
      out[i+6] = nx*.92+ny*.392;
      out[i+7] = ny*.92-nx*.392;
    }
  } else if (type === "miner") {
    oval(0,headY,.084,.307,.308,.287,body,furSurface);
    oval(0,headY-.082,.316,.227,.157,.111,[.36,.27,.208],skinSurface);
    oval(0,headY+.115,.236,.277,.104,.151,tone(body,.63),furSurface);
    if (!actor.hat) {
      oval(0,headY+.225,.05,.334,.156,.321,[.235,.202,.176]);
      oval(0,headY+.178,.152,.363,.041,.33,[.118,.102,.11]);
      oval(-.097,headY+.24,.389,.095,.092,.058,iron,0,8);
      oval(-.097,headY+.24,.442,.065,.064,.021,[1,.58,.21],3,8);
    }
  } else if (type === "griner") {
    oval(0,headY+.058,.104,.368,.383,.338,body,skinSurface);
    for (const side of [-1,1]) {
      gem(side*.343,headY+.078,.103,.096,.15,.086,tone(body,.67),0,skinSurface);
      limb([side*.04,headY+.109,.421],[side*.274,headY+.157,.306],.056,tone(body,.84),.047,skinSurface);
      oval(side*.15,headY+.07,.403,.088,.045,.036,dark,0,8);
      gem(side*.148,headY+.062,.44,.014,.025,.009,[1,.56,.27],0,3);
    }
  } else if (type === "angel") {
    oval(0,headY,.072,.264,.337,.261,body,ceramicSurface);
    // Diadème de pierre brisé au-dessus des orbites.
    for (let i=-3;i<=3;i++) {
      const x = i*.072, z = .274-i*i*.014;
      gem(x,headY+.208,z,.052,.10+.062*Math.cos(i*2),.052,tone(body,.82),0,ceramicSurface);
    }
    limb([0,headY+.065,.31],[0,headY-.061,.391],.026,body,.042,ceramicSurface);
    oval(0,headY-.157,.309,.041,.074,.025,dark,0,8);
  } else {
    oval(0,headY,.072,.297,.346,.277,body,actor.display ? 0 : material);
    if (!actor.display && type !== "bot") {
      stain([0,headY,.072],[.306,.354,.287],-.83,-.4,.42,.52);
      stain([0,headY,.072],[.306,.354,.287],.62,.65,.31,.43);
    }
  }
  if (actor.hat) {
    const y = headY+.24;
    if (actor.hat === "crown") {
      limb([0,y-.06,.07],[0,y+.04,.07],.29,brass,.3);
      for (let i=0;i<8;i++) {
        const a = i*Math.PI/4;
        gem(.26*Math.cos(a),y+.056,.07+.26*Math.sin(a),.085,.14,.085,brass);
      }
    } else if (actor.hat === "helmet" || actor.hat === "mining-lamp") {
      oval(0,y-.03,.07,.34,.19,.37,brass);
      const lamps = actor.hat === "mining-lamp" ? [-.105,.105] : [0];
      for (const x of lamps) oval(x,y,.42,.085,.085,.043,[1,1,.75],3);
    } else {
      const velvet = [.34,.21,.42];
      oval(0,y-.04,.07,.41,.045,.41,velvet);
      limb([0,y,.07],[0,y+.31,.07],.26,velvet,.29);
      oval(0,y+.31,.07,.29,.03,.29,velvet);
      limb([0,y,.07],[0,y+.07,.07],.275,[.36,.043,.039],.28);
    }
  }
  if (actor.goggles) {
    oval(0,headY+.077,.32,.245,.097,.06,[.18,.32,.36]);
    for (const side of [-1,1]) oval(side*.11,headY+.077,.366,.10,.073,.035,[.41,.63,.66]);
  }
  if (actor.mask) {
    oval(0,headY-.116,.305,.205,.135,.107,[.48,.57,.55]);
    for (const side of [-1,1]) oval(side*.092,headY-.136,.40,.048,.048,.021,iron);
  }
  if (type !== "bot" && type !== "mannequin" && type !== "griner" && type !== "baby" && !ape && !mimic && !actor.goggles) {
    for (const side of [-1,1]) {
      if (type === "angel") {
        oval(side*.103,headY+.057,.306,.074,.042,.024,dark,0,8);
        stain([0,headY,.072],[.272,.344,.27],side*.41,-.19,.102,.50,[.28,.085,.074]);
      } else {
        gem(side*.265,headY,.075,.11,.14,.09,body);
        const z = spider ? .323 : .406;
        oval(side*.107,headY+.056,z,.077,.075,.045,dark,0,8);
        oval(side*.107,headY+.058,z+.044,.026,.026,.014,[1,.45,.19],3,6);
        if (spider) {
          oval(side*.178,headY+.157,.272,.047,.046,.032,dark,0,8);
          limb([side*.146,headY-.06,.352],[side*.202,headY-.293,.451],.044,blood,.003);
        }
      }
    }
  }
  if (type === "griner") {
    const gape = .154+.018*Math.sin(time*5)+.28*open;
    // Deux arcs de dents suivent les joues même pendant le cri.
    for (let i=-6;i<=6;i++) {
      const curve = (i/6)**2, x = i*.047, z = .449-curve*.129;
      const top = headY-.056+curve*.131;
      const height = gape*(1-.63*curve);
      oval(x,top-height/2,z,.046,height*.61,.048,dark,0,6);
      oval(x,top-height,z,.047,.048,.047,[.39,.075,.075],skinSurface,6);
      for (const sign of [-1,1]) {
        const y = sign === 1 ? top : top-height;
        const fang = (.059+.022*Math.cos(i*3))*(1-.45*curve);
        limb([x,y,z+.04],[x+.009*sign,y-sign*fang,z+.061],.024,ivory,.004);
      }
    }
  } else if (!ape && type !== "baby" && (simian || open)) {
    const gape = .12+.32*open;
    const lip = type === "miner" ? .43 : .34;
    const mouthY = headY-(type === "miner" ? .131 : .078);
    oval(0,mouthY,lip,.2,gape*.58,.052,dark);
    for (let i=0; i<7; i++) {
      const x = (i-3)*.053;
      gem(x,mouthY+gape/2,lip+.047,.022,.034,.021,ivory,i);
      if (type === "miner" || open) gem(x+.009,mouthY-gape/2,lip+.047,.019,.029,.019,ivory,i);
    }
  }
  if (mimic) {
    for (const side of [-1,1]) {
      oval(side*.117,headY+.079,.33,.083,.087,.05,[.93,.89,.73],3);
      oval(side*.117,headY+.079,.379,.027,.039,.013,dark);
    }
    for (let i=-5;i<=5;i++) {
      const curve = (i/5)**2, y = headY-.145+curve*.11, z = .36-curve*.075;
      oval(i*.050,y,z,.043,.063-.02*curve,.038,dark);
      oval(i*.050,y+.027,z+.026,.020,.023,.013,ivory);
    }
    const tilt = (.65+Math.sin(time*5)*.11)*(actor.attack ? 1 : .35+.65*phase);
    const c = Math.cos(tilt), si = Math.sin(tilt);
    for (let i=headStart;i<out.length;i+=10) {
      const x = out[i], y = out[i+1]-headY+.26;
      const nx = out[i+6], ny = out[i+7];
      out[i] = x*c-y*si+.11;
      out[i+1] = headY-.26+x*si+y*c;
      out[i+6] = nx*c-ny*si;
      out[i+7] = nx*si+ny*c;
    }
  }
  // Incliner le buste au-dessus des mains en gardant leurs appuis au sol.
  if (knuckleWalk) {
    for (let i=offset;i<out.length;i+=10) {
      const y = out[i+1]-pivotY, z = out[i+2];
      const ny = out[i+7], nz = out[i+8];
      out[i+1] = pivotY+y*leanCos-z*leanSin;
      out[i+2] = y*leanSin+z*leanCos;
      out[i+7] = ny*leanCos-nz*leanSin;
      out[i+8] = ny*leanSin+nz*leanCos;
    }
  }
  for (const side of [-1,1]) {
    if (legless) {
      const {swing,lift} = armStep((actor.stride ?? 0)/actor.scale,actor.moving,side);
      const attackLift = side === 1 ? reach*.78 : 0;
      const shoulder = [side*.31,torsoY+.19,.05];
      const armOffset = knuckleWalk ? .17 : 0;
      const elbow = [side*.51,.65+lift*.46+attackLift*.4,swing*.48-.10+armOffset];
      const hand = [side*.48,.105+lift+attackLift,swing+attackLift*.3+armOffset];
      if (knuckleWalk) {
        const y = shoulder[1]-pivotY, z = shoulder[2];
        shoulder[1] = pivotY+y*leanCos-z*leanSin;
        shoulder[2] = y*leanSin+z*leanCos;
      }
      if (actor.swimming) {
        elbow[1] += .22;
        hand[1] = .45+lift+swing*.35;
        hand[0] += side*.28;
      }
      if (survivor) {
        if (actor.jumpArms) poseJumpArm(elbow,hand,side,actor.jumpArms);
        survivorArm(geometry,survivor,shoulder,elbow,hand,side,.135);
        continue;
      }
      if (mimic) {
        limb(shoulder,elbow,.19,body,.13);
        limb(elbow,hand,.148,body,.096);
        oval(...hand,.135,.105,.17,body);
        for (let i=-1;i<=1;i++) {
          oval(hand[0]+i*.073,hand[1]-.047,hand[2]+.105,.043,.058,.068,tone(body,.83));
        }
        continue;
      }
      const griner = type === "griner";
      const baby = type === "baby";
      const angel = type === "angel";
      const palm = griner ? [.35,.106,.123] : baby ? [.39,.181,.235] : tone(body,.86);
      if (baby) {
        shoulder[1] -= .17;
        elbow[1] += .15;
        elbow[0] *= .85;
        hand[2] += .19;
        hand[0] *= .70;
      } else if (griner) {
        shoulder[0] *= 1.13;
        elbow[0] *= .89;
        hand[0] *= 1.11;
      }
      if (angel) {
        elbow[0] *= .83;
        hand[0] *= .76;
      }
      oval(...shoulder,.162,.169,.146,body,material,8);
      const joint = elbow.map((value,i)=>value*.83+hand[i]*.17);
      const wrist = elbow.map((value,i)=>value*.27+hand[i]*.73);
      limb(shoulder,elbow,baby ? .138 : .17,body,.108,material);
      oval(...elbow,.111,.115,.112,tone(body,.84),material,8);
      limb(elbow,joint,angel ? .101 : .128,tone(body,.96),.117,material);
      const forearm = griner ? [.45,.205,.226] : tone(body,angel ? .78 : .90);
      limb(joint,wrist,.117,forearm,angel ? .091 : .079,material);
      if (angel) {
        gem(...wrist,.114,.071,.11,[.48,.25,.19]);
      }
      limb(wrist,hand,.079,griner ? palm : tone(body,.83),.065,material);
      oval(...hand,.104,.080,.115,palm,material,8);
      for (let i=-1;i<=1;i++) {
        const x = hand[0]+i*.066;
        const knuckle = [x,hand[1]-.022,hand[2]+.13];
        const tip = [x+i*.031,hand[1]-.077,hand[2]+(griner ? .293 : .174)];
        limb([x,hand[1],hand[2]+.064],knuckle,.032,palm,.023);
        limb(knuckle,tip,.023,tone(palm,.77),griner ? .003 : .012);
      }
    } else {
      const stride = actor.display ? 0 : type === "bot" ? Math.sin((actor.stride ?? 0)*5+side*Math.PI/2)*.24*Number(Boolean(actor.moving)) :
        Math.sin(time*8+side*1.6+actor.home.z)*.17;
      if (spider) {
        for (let leg = 0; leg < 4; leg++) {
          const phase = (actor.stride ?? 0)*4.8 + (leg+(side === 1 ? 1 : 0))*Math.PI;
          const step = actor.moving ? Math.sin(phase) : 0;
          const spread = .81 + .31*Math.sin((leg+.65)*Math.PI/4.2);
          const hip = [side*.38,1.08,-.14-leg*.29];
          const knee = [side*spread,1.65+.25*Math.sin(leg*1.1), .22-leg*.61+step*.09];
          const ankle = [side*(spread+.19),.41, .40-leg*.74+step*.18];
          const foot = [side*(spread+.43),.045+Math.max(0,step)*.24,.55-leg*.83+step*.23];
          const shin = knee.map((value,i)=>value*.48+ankle[i]*.52);
          limb(hip,knee,.109,body,.079,skinSurface);
          gem(...knee,.118,.159,.108,[.48,.137,.107],0,skinSurface);
          limb(knee,shin,.098,tone(body,1.04),.064,skinSurface);
          limb(shin,ankle,.064,tone(body,.82),.046,skinSurface);
          oval(...ankle,.052,.054,.053,tone(body,.77),skinSurface,8);
          limb(ankle,foot,.059,[.26,.084,.085],.009,skinSurface);
        }
        const swing = actor.attack === "cocoon" ? .22*Math.sin(phase*34+side) :
          actor.moving ? Math.sin((actor.stride ?? 0)*4.8+side)*.12 : 0;
        const elbow = [side*.53,1.13+.28*reach,.27+.26*reach];
        const hand = [side*(.42-.10*reach),.73+.61*reach,.49+swing+.37*reach];
        limb([side*.27,1.54,.18],elbow,.155,body,.109);
        limb(elbow,hand,.119,body,.081);
        oval(...hand,.113,.117,.102,[.43,.30,.23]);
        for (let i=-1;i<=1;i++) {
          const x = hand[0]+i*.055;
          limb([x,hand[1]-.05,hand[2]+.031],[x,hand[1]-.15,hand[2]+.065],.032,body,.016);
        }
        continue;
      }
      if (ape) {
        const claws = [.10,.10,.097];
        for (const fore of [true,false]) {
          const step = fore ? stride : -stride;
          const splay = fore ? .53 : .23;
          const hip = [side*(fore ? .24 : .15),torsoY+(fore ? .22 : -.04),fore ? .14 : -.54];
          const knee = [side*splay,fore ? .57 : .43,(fore ? .43 : -.65)+step];
          const restingZ = fore ? .73 : -.94;
          const paw = [side*(splay+.08),.09+Math.max(0,step)*.32,restingZ+step*1.1];
          const hand = actor.attack && fore ? [side*.34,headY-.11,.74] : paw;
          const start = out.length;
          oval(...hip,fore ? .162 : .131,.171,.157,body,skinSurface,8);
          limb(hip,knee,fore ? .150 : .130,body,.083,skinSurface);
          oval(...knee,.089,.093,.092,tone(body,.87),skinSurface,8);
          const forearm = knee.map((value,i)=>value*.67+hand[i]*.33);
          limb(knee,forearm,.084,tone(body,.90),.096,skinSurface);
          limb(forearm,hand,.096,tone(body,.90),.061,skinSurface);
          mottleApeSkin(out,start);
          const [x,y,z] = hand;
          oval(x,y,z,.082,.062,.105,fore ? claws : tone(body,.66),0,8);
          for (let toe=0; toe<4; toe++) {
            const spread = toe-1.5;
            const knuckle = [x+spread*.050,y-.014,z+.14-Math.abs(spread)*.015];
            const tip = [x+spread*.056-side*.016,y-.068,knuckle[2]+(fore ? .112 : .054)];
            limb([x+spread*.037,y,z+.056],knuckle,.025,claws,.018);
            limb(knuckle,tip,.019,claws,.003);
          }
        }
        continue;
      }
      if (!legless && (type === "miner" || type === "mannequin" || type === "bot")) {
        const knee = [side*.18,.46,.05+stride*.6];
        const porcelain = type === "mannequin" && !actor.display;
        const joint = porcelain ? [.36,.322,.269] : body;
        limb([side*.15,.83,0],knee,.154,body,porcelain ? .077 : .102,material);
        oval(...knee,.106,.106,.106,joint,material);
        const lift = type === "bot" ? Math.max(0,stride)*.65 : 0;
        const shin = [side*.18,.34+lift,.039+stride*.67];
        const foot = [side*.19,.095+lift,stride];
        if (porcelain) {
          limb(knee,shin,.071,joint,.079,ceramicSurface);
          limb(shin,foot,.116,[.39,.124,.092],.077,ceramicSurface);
          gem(side*.251,knee[1]+.01,knee[2],.116,.069,.061,ivory,0,ceramicSurface);
          oval(side*.183,.286+lift,.037+stride*.72,.112,.103,.086,body,ceramicSurface,8);
        } else {
          limb(knee,foot,.116,body,.073,material);
        }
        oval(foot[0],.087+lift,stride+.063,.098,.087,.17,body,material);
      }
      const shoulder = [side*.29,torsoY+.21,0];
      const elbow = [side*.51,torsoY-.06,stride];
      if (survivor) survivorArm(geometry,survivor,shoulder,elbow,
        [side*.48,torsoY-.42,stride*1.2],side,.126);
      if (actor.display) {
        const wrist = [side*.49,torsoY-.37,.03];
        oval(...shoulder,.14,.15,.14,body);
        limb(shoulder,elbow,.143,body,.104);
        oval(...elbow,.106,.106,.106,body);
        limb(elbow,wrist,.106,body,.072);
        oval(wrist[0],wrist[1]-.06,wrist[2],.085,.134,.075,body);
      }
      if (type === "mannequin" && !actor.display) {
        const stump = [side*(side < 0 ? .50 : .57),torsoY+(side < 0 ? .023 : -.10),stride*.65+.09];
        oval(...shoulder,.159,.164,.149,body,ceramicSurface,8);
        limb(shoulder,stump,.145,tone(body,.84),.091,ceramicSurface);
        gem(...stump,.102,.083,.086,[.35,.20,.153],0,ceramicSurface);
        for (let shard=0;shard<3;shard++) {
          const x = stump[0]+(shard-1)*.063;
          limb([x,stump[1]+.037,stump[2]+.054],
            [x+side*.022,stump[1]-.037-shard*.021,stump[2]+.071],.030,body,.003,ceramicSurface);
        }
      }
      if (type === "miner" && side === 1) {
        const strike = actor.attack === "pick" ? Math.min(1,Math.max(0,(phase-.5)/.22)) : 0;
        const raise = actor.attack === "pick" ? reach : 0;
        const swinging = actor.attack === "pick";
        const socket = swinging ? [.47-.35*strike,1.04+.76*raise-.36*strike,.37+.31*reach] :
          [.66,.94,.18+stride*.18];
        const angle = swinging ? .5-.83*raise+1.6*strike : 2.79;
        const length = swinging ? .72 : .86;
        const tip = [socket[0],socket[1]+length*Math.cos(angle),socket[2]+length*Math.sin(angle)];
        const pickElbow = [socket[0]+.066,(socket[1]+shoulder[1])*.5,
          (socket[2]+shoulder[2])*.5-.11];
        oval(...shoulder,.177,.176,.153,body,furSurface,8);
        limb(shoulder,pickElbow,.171,body,.124,furSurface);
        oval(...pickElbow,.126,.132,.122,tone(body,.85),furSurface,8);
        limb(pickElbow,socket,.123,tone(body,.86),.083,furSurface);
        oval(...socket,.132,.102,.127,tone(blood,.70));
        limb(socket,tip,.059,[.46,.269,.13],.045);
        gem(...tip,.141,.129,.114,iron);
        const ferrule = [socket[0],socket[1]+.17*Math.cos(angle),socket[2]+.17*Math.sin(angle)];
        limb(socket,ferrule,.104,iron,.076);
        for (const s of [-1,1]) {
          const pointed = s === 1;
          const edge = [tip[0]+s*(pointed ? .32 : .26),tip[1]+.035,tip[2]-.06];
          limb(tip,edge,.098,[.51,.57,.60],pointed ? .059 : .098);
          limb(edge,[tip[0]+s*(pointed ? .53 : .34),Math.max(.026,tip[1]-.10),tip[2]-.16],
            pointed ? .060 : .100,[.69,.75,.75],pointed ? .003 : .086);
        }
      } else if (type === "miner") {
        const hand = [side*.55,torsoY-.44,stride*1.3+.06];
        limb(shoulder,elbow,.18,body,.13,furSurface);
        oval(...elbow,.134,.139,.134,body,furSurface,8);
        limb(elbow,hand,.137,tone(body,.88),.096,furSurface);
        oval(...hand,.132,.102,.127,[.291,.209,.169],skinSurface,8);
      }
    }
    if (type === "angel") {
      const flap = .84+(actor.wingPhase === undefined ? 0 :
        .49*Math.cos(actor.wingPhase*2*Math.PI/ANGEL_FLAP_PERIOD));
      const wingPoint = (x,y,z) => {
        const reach = (x-.27)*.83, rise = y-1.46;
        return [side*(.27+reach*Math.cos(flap)-rise*Math.sin(flap)),
          1.46+reach*Math.sin(flap)+rise*Math.cos(flap),z];
      };
      const joint = wingPoint(.27,1.46,-.20);
      const bend = wingPoint(.76,1.88,-.43);
      const wrist = wingPoint(1.34,1.86,-.52);
      limb(joint,bend,.116,tone(body,1.07),.098);
      limb(bend,wrist,.106,tone(body,.97),.046);
      for (let feather=0; feather<12; feather++) {
        const t = feather/11;
        const root = wingPoint(.28+t*1.12,1.54+.34*Math.sin(t*1.9),-.26-t*.26);
        const tip = wingPoint(.35+t*1.36,.71+t*.47+.37*t*t+.06*Math.sin(feather*2.7),-.46-t*.22);
        const vane = wingPoint(.37+t*1.18,1.29+.32*t,-.45-t*.15);
        const leading = [vane[0]+side*.073,vane[1]+.05,vane[2]+.025];
        const trailing = [vane[0]-side*.073,vane[1]-.05,vane[2]-.028];
        const ridge = [vane[0],vane[1],vane[2]+.034];
        const tint = feather%5 === 1 ? [.51,.32,.28] : tone(body,.83+(feather%4)*.085);
        face([root,leading,tip,ridge],tint,[0,.15,1],ceramicSurface);
        face([root,ridge,tip,trailing],tone(tint,.79),[0,.15,1],ceramicSurface);
        limb(root,ridge,.067,tint,.041,ceramicSurface);
        limb(ridge,tip,.042,tone(tint,1.10),.004,ceramicSurface);
      }
      for (let feather=0; feather<8; feather++) {
        const t = feather/7;
        limb(wingPoint(.31+t*.93,1.66+t*.22,-.27-t*.19),
          wingPoint(.45+t*.86,1.36+t*.35,-.32-t*.25),.085,tone(body,1.08-t*.14),.012,ceramicSurface);
      }
    }
  }
  const sin = Math.sin(actor.angle), cos = Math.cos(actor.angle);
  const up = actor.surface?.up ?? [0,spiderOnCeiling(actor) ? -1 : 1,0];
  const forward = actor.surface?.forward ?? [sin,0,cos];
  const right = [up[1]*forward[2]-up[2]*forward[1],up[2]*forward[0]-up[0]*forward[2],
    up[0]*forward[1]-up[1]*forward[0]];
  placeCharacter(out,offset,[actor.x,actor.y ?? 0,actor.z],right,up,forward,actor.scale);
}

// Des tours de soie épais et des fils croisés se referment avant la morsure.
function cocoonModel(out,camera,progress) {
  const {limb} = mesh(out);
  const radius = .72-.22*progress;
  const strands = [
    {turns:5, offset:0, radius, thickness:.061, color:[.96,.91,.79]},
    {turns:5, offset:.58, radius:radius+.02, thickness:.026, color:[.80,.75,.66]},
    {turns:-3, offset:1.9, radius:radius+.045, thickness:.034, color:[1,.97,.88]}
  ];
  for (const strand of strands) {
    const sample = t => {
      const angle = camera.yaw+strand.offset+strand.turns*2*Math.PI*t;
      return [camera.x+strand.radius*Math.sin(angle), camera.y+.70-1.4*t,
        camera.z+strand.radius*Math.cos(angle)];
    };
    const segments = Math.abs(strand.turns)*20;
    let previous = sample(0);
    for (let i=1; i<=segments && (i-1)/segments<progress; i++) {
      const next = sample(Math.min(i/segments,progress));
      limb(previous,next,strand.thickness,strand.color,strand.thickness);
      previous = next;
    }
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
