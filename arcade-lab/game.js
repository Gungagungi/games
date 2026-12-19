const demos=[
 [rush,'Course rétro','Neon Rush','Évite les cônes pendant 30 secondes sur la route du soleil couchant.','PixiJS','pixijs.com','PixiJS dessine les sprites et les décors 2D sur le GPU. Ici, la voiture est un sprite et la route défile en perspective simulée.','Un jeu de survie avec des hordes animées ou une course rétro. Les collisions et les règles restent à programmer.'],
 [flight,'Vol 3D','Sky Loop','Traverse chaque anneau pendant 30 secondes en pilotant de gauche à droite.','Three.js','threejs.org','La caméra, les lumières et le brouillard donnent de la profondeur au canyon. Les anneaux et le vaisseau sont des objets 3D.','Un vol arcade ou une arène de mechas en 3D. Il faudra gérer les collisions et construire les outils de niveau.'],
 [bounce,'Casse-briques','Brick Pop','Garde la balle en jeu pendant 30 secondes et détruis un maximum de briques.','Matter.js','brm.io/matter-js','Le moteur calcule les contacts et les rebonds en 2D. Le dessin des briques et de la raquette se fait séparément sur Canvas.','Un flipper, un jeu de siège ou des puzzles de construction. On peut associer Matter.js à PixiJS pour le rendu.']
]
const $=s=>document.querySelector(s)
const stage=$('#stage'),cover=$('#cover'),play=$('#play'),pauseBtn=$('#pause'),hud=$('output')
let game,index,state,elapsed,last=0,audio,sound=false,touch=0
const keys=new Set()
function tone(freq){
 if(!sound)return
 const o=audio.createOscillator(),gain=audio.createGain()
 o.frequency.value=freq;gain.gain.value=.12
 gain.gain.exponentialRampToValueAtTime(.001,audio.currentTime+.24)
 o.connect(gain).connect(audio.destination);o.start();o.stop(audio.currentTime+.25)
}
function select(i){
 index=i
 const [create,type,title,goal,name,url,strong,use]=demos[i]
 document.querySelectorAll('nav button').forEach((b,j)=>b.setAttribute('aria-pressed',j===i))
 $('h3').textContent=name
 $('#docs').href='https://'+url+'/'
 document.querySelectorAll('article p').forEach((p,j)=>p.textContent=j?use:strong)
 $('#controls').textContent=['Conduire','Piloter','Déplacer'][i]+' ou toucher les côtés'
 game?.dispose();game=null
 state='intro';elapsed=0
 stage.classList.remove('playing')
 cover.hidden=false;hud.hidden=pauseBtn.hidden=true
 $('label').textContent=type;$('h2').textContent=title;$('#cover p').textContent=goal
 play.textContent='Jouer à la démo';play.hidden=false
 $('#screen').replaceChildren()
 try{
  game=create()
  $('#screen').append(game.view)
  game.frame(0,0,false)
 }catch(e){
  console.error(e);game=null;play.hidden=true
  $('#cover p').textContent='Rendu indisponible. Vérifie que WebGL est activé ou essaie Matter.js.'
 }
}
function start(){
 if(state==='end')select(index)
 if(!game)return
 state='run';stage.classList.add('playing')
 cover.hidden=true;hud.hidden=pauseBtn.hidden=false
 last=performance.now();tone(550)
}
function stop(paused){
 state=paused?'pause':'end';touch=0;keys.clear()
 cover.hidden=false;pauseBtn.hidden=hud.hidden=true
 $('h2').textContent=paused?'Pause':elapsed>=30?'Bravo !':'Partie finie'
 $('#cover p').textContent='Temps de jeu · '+elapsed.toFixed(1).replace('.',',')+' / 30 s'+(index===2?' · Briques '+game.score:'')
 play.textContent=paused?'Reprendre':'Rejouer'
 if(!paused)tone(elapsed>=30?880:130)
}
document.querySelectorAll('nav button').forEach((b,i)=>b.onclick=()=>select(i))
play.onclick=start
pauseBtn.onclick=()=>stop(true)
$('#sound').onclick=()=>{
 audio??=new AudioContext();audio.resume();sound=!sound
 $('#waves').setAttribute('d',sound?'M16 8q4 4 0 8m3-11q7 7 0 14':'m16 10 5 5m0-5-5 5')
 $('#sound').ariaLabel=sound?'Couper le son':'Activer le son';tone(700)
}
if(!document.fullscreenEnabled)$('#full').hidden=true
$('#full').onclick=()=>document.fullscreenElement?document.exitFullscreen():stage.requestFullscreen()
onkeydown=e=>{
 if(e.key.startsWith('Arrow'))e.preventDefault()
 keys.add(e.key)
 if(!e.repeat&&e.code==='KeyP'){
  if(state==='run')stop(true)
  else if(state==='pause')start()
 }
}
onkeyup=e=>keys.delete(e.key)
onblur=()=>{keys.clear();if(state==='run')stop(true)}
stage.onpointerdown=e=>{
 if(state!=='run'||e.target.closest('button'))return
 stage.setPointerCapture(e.pointerId)
 touch=e.clientX<stage.getBoundingClientRect().left+stage.clientWidth/2?-1:1
}
stage.onlostpointercapture=()=>touch=0
function loop(now){
 const dt=Math.max(0,Math.min(.06,(now-last)/1000));last=now
 if(game&&state==='intro')game.frame(dt,0,false)
 if(state==='run'){
  const move=touch||Number(keys.has('ArrowRight'))-Number(keys.has('ArrowLeft'))
  elapsed=Math.min(30,elapsed+dt)
  hud.textContent=(30-elapsed).toFixed(1).replace('.',',')+' s'+(index===2?' · '+game.score+' / 48':'')
  if(game.frame(dt,move,true)||elapsed>=30)stop(false)
 }
 requestAnimationFrame(loop)
}
select(0);requestAnimationFrame(loop)
