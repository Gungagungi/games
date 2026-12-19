function flight(){
 const renderer=new THREE.WebGLRenderer({antialias:true})
 renderer.setSize(1200,500,false)
 const world=new THREE.Scene(),camera=new THREE.PerspectiveCamera(54,2.4,.1,120)
 world.background=new THREE.Color(0x17134e)
 world.fog=new THREE.FogExp2(0x685ad4,.022)
 world.add(new THREE.HemisphereLight(0xffebff,0x6256ff,2))
 const sun=new THREE.DirectionalLight(0xff99aa,3)
 sun.position.set(6,5,2);world.add(sun)
 function mesh(shape,color,x,y,z){
  const m=new THREE.Mesh(shape,new THREE.MeshStandardMaterial({color,flatShading:true}))
  m.position.set(x,y,z);world.add(m);return m
 }
 mesh(new THREE.BoxGeometry(180,.2,160),0x2151ab,0,-3,-50)
 const rocks=Array.from({length:140},(_,i)=>{
  const h=3+Math.random()*18
  return mesh(new THREE.ConeGeometry(3+Math.random()*5,h,5),i%3?0x463cab:0x935bbe,(i%2?1:-1)*(10+Math.random()*20),-5,-Math.random()*100)
 })
 const rings=Array.from({length:6},(_,i)=>{
  const ring=mesh(new THREE.TorusGeometry(2,.18,8,36),0x42ffef,i?Math.sin(i*3.7)*4:0,0,-10-i*16)
  ring.material.emissive.setHex(0x1ac7ad);return ring
 })
 const ship=mesh(new THREE.ConeGeometry(.7,1.8,4),0xff6d32,0,-.55,-5)
 ship.rotation.x=-Math.PI/2;ship.scale.z=.32
 let t=0
 return {view:renderer.domElement,dispose(){
  world.traverse(o=>{if(o.isMesh){o.geometry.dispose();o.material.dispose()}})
  renderer.dispose()
 },frame(dt,move,active){
  t+=dt
  camera.position.x=active?0:-2.3
  ship.position.x=Math.max(-5,Math.min(5,ship.position.x+move*dt*9))
  ship.rotation.y=-move*.45
  let miss=false
  for(const rock of rocks){
   rock.position.z+=dt*12
   if(rock.position.z>6)rock.position.z-=100
  }
  for(const r of rings){
   r.rotation.z=t
   if(!active)continue
   r.position.z+=dt*12
   if(r.position.z>=-5){
    miss=Math.abs(ship.position.x-r.position.x)>1.85
    r.position.z-=96;r.position.x=Math.random()*8-4
   }
  }
  renderer.render(world,camera)
  return miss
 }}
}

function bounce(){
 const {Engine,Bodies,Body,Composite,Events}=Matter
 const engine=Engine.create({gravity:{y:0}})
 const view=document.createElement('canvas')
 view.width=1200;view.height=500
 const g=view.getContext('2d')
 const fixed={isStatic:true,friction:0}
 const rect=(x,y,w,h)=>Bodies.rectangle(x,y,w,h,fixed)
 const paddle=rect(600,450,190,20)
 const ball=Bodies.circle(600,382,12,{friction:0,frictionAir:0,restitution:1})
 Body.setVelocity(ball,{x:4,y:-7})
 const bricks=Array.from({length:48},(_,i)=>rect(105+i%12*90,60+Math.floor(i/12)*38,82,30))
 Composite.add(engine.world,[...bricks,paddle,ball,rect(0,250,20,500),rect(1200,250,20,500),rect(600,0,1200,20)])
 Events.on(engine,'collisionStart',({pairs})=>{
  for(const pair of pairs){
   const b=pair.bodyA===ball?pair.bodyB:pair.bodyA
   if(bricks.includes(b)){Composite.remove(engine.world,b);b.gone=true}
  }
 })
 let remaining=0,t=0
 return {view,get score(){return bricks.filter(b=>b.gone).length},dispose:()=>Engine.clear(engine),frame(dt,move,active){
  t+=dt
  if(active){
   remaining+=dt
   while(remaining>=1/120){
    Body.setPosition(paddle,{x:Math.min(1095,Math.max(105,paddle.position.x+move*6)),y:450})
    Engine.update(engine,1000/120)
    if(Math.abs(ball.velocity.y)<3)Body.setVelocity(ball,{x:ball.velocity.x,y:ball.velocity.y<0?-3:3})
    Body.setSpeed(ball,8)
    remaining-=1/120
   }
  }
  g.fillStyle='#191030';g.fillRect(0,0,1200,500)
  function block(x,y,w,h,c){
   g.fillStyle=c;g.beginPath();g.roundRect(x-w/2,y-h/2,w,h,7);g.fill()
  }
  bricks.forEach((b,i)=>{
   if(!b.gone)block(b.position.x,b.position.y,82,30,['#fc4876','#ff9753','#ffd678','#9060ff'][Math.floor(i/12)])
  })
  block(active?paddle.position.x:850,450,190,20,'#65ffde')
  g.fillStyle='white';g.beginPath();g.arc(active?ball.position.x:850+90*Math.sin(t*3),active?ball.position.y:430-228*Math.abs(Math.sin(t*2)),12,0,Math.PI*2);g.fill()
  return ball.position.y>520
 }}
}
