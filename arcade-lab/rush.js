function rush(){
 const app=new PIXI.Application({width:600,height:250,autoStart:false})
 app.view.style.imageRendering='pixelated'
 const root=app.stage
 function sprite(w,h,paint){
  const c=document.createElement('canvas')
  c.width=w;c.height=h
  const g=c.getContext('2d')
  paint(g,(x,y,w,h,color)=>{g.fillStyle=color;g.fillRect(Math.floor(x),Math.floor(y),w,h)})
  const s=new PIXI.Sprite(PIXI.Texture.from(c))
  s.texture.baseTexture.scaleMode=PIXI.SCALE_MODES.NEAREST
  return root.addChild(s)
 }
 const pink='#ff3b94',dark='#100e29',blue='#4938ac'
 sprite(600,250,(g,r)=>{
  const sky=g.createLinearGradient(0,0,0,150)
  ;['#170f50','#50229a','#af3299','#ff557a','#ffad62'].forEach((c,i)=>sky.addColorStop(i/4,c))
  r(0,0,600,250,sky)
  for(let i=0;i<320;i++)r(Math.random()*600,Math.random()*106,1,1,'#ffffffaa')
  const glow=g.createRadialGradient(421,91,36,421,91,104)
  glow.addColorStop(0,'#ff8159bb');glow.addColorStop(1,'#ff477000')
  r(300,0,300,200,glow)
  for(let y=-55;y<=55;y++){
   let x=Math.sqrt(3025-y*y)
   if(y<0||y%8>1+y/22)r(421-x,91+y,Math.ceil(2*x),1,'hsl('+(30-y*.48)+' 100% '+(68-y*.31)+'%)')
  }
  for(let i=0;i<3;i++){
   let h=0
   for(let x=0;x<600;x++){
    h=h*.91+Math.random()*5-2.5
    let y=Math.floor(143+i*8-Math.min(1,Math.abs(x-421)/95)*(42+18*Math.sin(x*.053+i*4)+9*Math.cos(x*.133)+h))
    r(x,y,1,180,['#993794','#552689','#24175d'][i])
    r(x,y,1,Math.random()*5,'#ff65b155')
   }
  }
  for(let x=0;x<600;x+=6){
   let y=152-Math.random()*26
   r(x,y,6,40,dark);r(x+3,y-3,1,4,dark)
   for(let j=y+2;j<154;j+=3)r(x+1,j,2,1,Math.random()<.5?pink:blue)
  }
  r(0,155,600,100,'#1c1245')
  for(let i=-25;i<=25;i++){
   g.strokeStyle='#9236bb';g.beginPath();g.moveTo(420,151);g.lineTo(420+i*53,250);g.stroke()
  }
  function palm(x,y,s){
   for(let t=0;t<80*s;t++)r(x+t*t*.001/s,y+t,Math.ceil(5*s),1,dark)
   for(let i=-4;i<=4;i++)for(let j=0;j<39*s;j++){
    let u=j/s/39
    r(x+j*Math.sin(i*.47),y+j*(u*.97-Math.cos(i*.47)*1.45-.34),Math.ceil(3*s),Math.ceil((3+Math.random()*11)*(1-u)*s),dark)
   }
  }
  palm(555,72,1.3);palm(509,115,.6);palm(488,133,.35);palm(291,92,1);palm(340,125,.55)
 })
 const road=new PIXI.Graphics()
 root.addChild(road)
 const car=sprite(124,52,(g,r)=>{
  const red='#ed1645',light='#ff7354'
  r(0,46,124,5,'#09051c');r(10,48,104,2,pink)
  for(let i=0;i<2;i++){
   g.save()
   if(i){g.translate(124,0);g.scale(-1,1)}
   r(6,29,17,19,dark)
   for(let j=0;j<20;j++){
    let x=28-j*.81
    r(x,j,63-Math.floor(x),1,j<2?light:red)
    if(j>2)r(x+5,j,58-Math.floor(x),1,j%4===0?'#874289':dark)
   }
   r(0,14,10,5,red);r(1,14,9,1,light)
   r(4,19,59,23,'#810e43');r(4,19,59,8,red)
   r(4,19,59,2,light);r(7,25,56,11,dark)
   r(2,22,6,14,red);r(4,36,59,3,red);r(7,40,56,2,pink)
   for(let x=10;x<44;x+=12){
    r(x,26,10,8,'#ff1848');r(x+1,27,8,5,'#ff9866');r(x,29,10,1,'#ffffba')
   }
   r(16,41,12,4,dark);r(18,42,8,2,'#ac89c0')
   g.restore()
  }
  r(51,29,22,8,'#ffe999');g.font='bold 6px monospace';g.fillStyle=dark;g.fillText('RUSH',55,35)
 })
 car.anchor.set(.5,0);car.x=420;car.y=178
 const cones=new PIXI.Graphics()
 root.addChild(cones)
 let time=0,x=0,objects=[],next=0
 return {view:app.view,dispose:()=>app.destroy(true,{children:true,texture:true,baseTexture:true}),
 frame(dt,move,active){
  time+=dt
  x=Math.max(-1,Math.min(1,x+move*dt*2))
  const center=active?300:420
  car.x=Math.round(center+x*144);car.scale.set(active?.68:1);car.y=active?194:178
  road.clear();cones.clear()
  for(let j=0;j<96;j++){
   const w=17+j*2.7, y=155+j
   const band=(240/(j+5)-time*6+10000)%2<1
   const line=(color,left,width)=>road.beginFill(color).drawRect(Math.floor(left),y,Math.ceil(width),1).endFill()
   if(band&&(240/(j+5)-time*6+10000)%2<.12)line(0xd141dc,0,600)
   line(0x15122e,center-w,w*2)
   for(const side of [-1,1]){
    line(band?0xff3983:0xffbfd6,center+side*w,w*.06)
    if(band)line(0xb999ed,center+side*w*.32,w*.035)
   }
  }
  let crash=false
  if(active){
   next-=dt
   if(next<=0){objects.push({z:0,lane:Math.floor(Math.random()*3)-1});next=.93}
   for(const o of objects){
    o.z+=dt*.62
    const k=o.z**3,px=300+o.lane*(10+k*185),py=155+90*k,size=3+k*24
    cones.beginFill(0xff4821).drawPolygon([px-size,py,px,py-size*2,px+size,py]).endFill()
    cones.beginFill(0xffedbb).drawRect(px-size*.48,py-size,size*.96,size*.35).endFill()
    if(k>.61&&k<.8&&Math.abs(px-car.x)<48)crash=true
   }
   objects=objects.filter(o=>o.z<1.1)
  }
  app.render()
  return crash
 }}
}
