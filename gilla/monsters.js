"use strict";

// Les fichiers générés embarquent les données pour permettre l'ouverture en file://.
const monsterModels = new Map();

function registerMonster(type, asset) {
  const decode = (text, ArrayType) => {
    const bytes = Uint8Array.from(atob(text), c => c.charCodeAt(0));
    return new ArrayType(bytes.buffer);
  };
  const image = new Image();
  image.onload = () => {
    const vertices = decode(asset.vertices, Int16Array);
    const output = new Float32Array(vertices.length / 12 * 10);
    // Chaque sommet contient une position, une normale, deux UV et quatre
    // couples (indice d'os, poids). Les coordonnées ont 12 bits fractionnaires.
    for (let i=0, j=0; i<vertices.length; i+=12, j+=10) {
      output[j+3] = vertices[i+6]/4096;
      output[j+4] = 1-vertices[i+7]/4096;
      output[j+9] = -4;
    }
    monsterModels.set(type, {
      vertices, output, image, clips:asset.clips,
      indices:decode(asset.indices, Uint16Array),
      poses:decode(asset.poses, Int16Array),
      pose:new Float32Array(3+asset.bones*12)
    });
    image.onload = null;
  };
  image.src = 'data:image/webp;base64,'+asset.texture;
}

function monsterPose(model, actor, time) {
  const {clips, poses, pose} = model;
  // La course de Skull est sa seule démarche à quatre pattes.
  const frozen = actor.type === "angel" && !actor.moving;
  const clip = (actor.closeup || actor.attack) ? clips.Kill :
    actor.type === "ape" ? clips.Run : !actor.moving ? clips.Idle :
    actor.type === "mannequin" || actor.type === "spider" ? clips.Walk : clips.Run;
  const seconds = actor.moving ? (actor.stride ?? 0)/(actor.speed || 4) :
    frozen || actor.type === "ape" ? 0 : time;
  const frame = clip.count * (clip === clips.Kill ? Math.min(1,actor.phase ?? 0) :
    (seconds % clip.duration)/clip.duration);
  const a = clip.offset + Math.floor(frame)*pose.length;
  const b = clip.offset + Math.ceil(frame)*pose.length;
  const mix = frame-Math.floor(frame);
  // Les trois premières coordonnées suivent la tête pour cadrer les attaques.
  for (let i=0;i<pose.length;i++) {
    pose[i] = (poses[a+i]+mix*(poses[b+i]-poses[a+i]))/4096;
  }
}

function skinMonster(model, actor, time) {
  monsterPose(model,actor,time);
  const {vertices, output, pose} = model;
  for (let i=0,j=0;i<vertices.length;i+=12,j+=10) {
    const x=vertices[i]/4096, y=vertices[i+1]/4096, z=vertices[i+2]/4096;
    const nx=vertices[i+3]/4096, ny=vertices[i+4]/4096, nz=vertices[i+5]/4096;
    let px=0, py=0, pz=0, dx=0, dy=0, dz=0, sum=0;
    for (let k=i+8;k<i+12;k++) {
      const weight = (vertices[k]>>8)&255;
      if (!weight) continue;
      const m = 3+(vertices[k]&255)*12;
      sum += weight;
      px += weight*(pose[m]*x+pose[m+1]*y+pose[m+2]*z+pose[m+3]);
      py += weight*(pose[m+4]*x+pose[m+5]*y+pose[m+6]*z+pose[m+7]);
      pz += weight*(pose[m+8]*x+pose[m+9]*y+pose[m+10]*z+pose[m+11]);
      dx += weight*(pose[m]*nx+pose[m+1]*ny+pose[m+2]*nz);
      dy += weight*(pose[m+4]*nx+pose[m+5]*ny+pose[m+6]*nz);
      dz += weight*(pose[m+8]*nx+pose[m+9]*ny+pose[m+10]*nz);
    }
    output[j]=px/sum;
    output[j+1]=py/sum;
    output[j+2]=pz/sum;
    output[j+6]=dx/sum;
    output[j+7]=dy/sum;
    output[j+8]=dz/sum;
  }
  const sin = Math.sin(actor.angle), cos = Math.cos(actor.angle);
  const closeup = actor.closeup;
  const up = closeup ? [0,1,0] : actor.surface?.up ?? [0,spiderOnCeiling(actor) ? -1 : 1,0];
  const forward = !closeup && actor.surface ? actor.surface.forward : [sin,0,cos];
  const right = [up[1]*forward[2]-up[2]*forward[1],up[2]*forward[0]-up[0]*forward[2],
    up[0]*forward[1]-up[1]*forward[0]];
  const origin = [actor.x,actor.y ?? 0,actor.z];
  // Le pivot du bébé se trouve derrière ses mains. Le recentrer lorsqu'il
  // se redresse évite de décaler son visage de sa position dans le labyrinthe.
  if (!closeup && actor.type === "baby") {
    const shift = Math.max(0,pose[2]-.34)*actor.scale;
    for (let i=0;i<3;i++) origin[i] -= shift*forward[i];
  }
  if (closeup) {
    const depth = pose[2] + (actor.type === "baby" ? .69 : actor.type === "spider" ? .22 : 0);
    for (let i=0;i<3;i++) {
      origin[i] += actor.scale*((headHeight(actor.type)-pose[1])*up[i]-pose[0]*right[i]-depth*forward[i]);
    }
  }
  placeCharacter(output,0,origin,right,up,forward,actor.scale);
}

function monsterPainter(gl, bind) {
  const resources = new Map();
  const buffer = gl.createBuffer();
  return list => {
    if (!list) return;
    for (const {model,actor,time} of list) {
      if (!resources.has(model)) {
        const texture = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D,texture);
        gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB,gl.RGB,gl.UNSIGNED_BYTE,model.image);
        gl.generateMipmap(gl.TEXTURE_2D);
        const index = gl.createBuffer();
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,index);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,model.indices,gl.STATIC_DRAW);
        resources.set(model,{texture,index});
      }
      const {texture,index} = resources.get(model);
      skinMonster(model,actor,time);
      bind(buffer);
      gl.bufferData(gl.ARRAY_BUFFER,model.output,gl.DYNAMIC_DRAW);
      gl.bindTexture(gl.TEXTURE_2D,texture);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,index);
      gl.drawElements(gl.TRIANGLES,model.indices.length,gl.UNSIGNED_SHORT,0);
    }
  };
}
