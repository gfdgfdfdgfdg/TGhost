(()=>{
 const sky=document.querySelector('.sky'),eye=document.querySelector('.scene');
 const canvas=document.querySelector('#glass'),img=document.querySelector('.sky-image');
 const reduce=matchMedia('(prefers-reduced-motion: reduce)');
 const gl=canvas.getContext('webgl',{antialias:false,depth:false,stencil:false,alpha:true,powerPreference:'low-power'});
 if(!gl)return;
 const vertex=`attribute vec2 point;
 varying vec2 uv;
 void main(){uv=vec2(0.5+point.x*0.5,0.5-point.y*0.5);gl_Position=vec4(point,0,1);}`;
 const fragment=`precision highp float;
 uniform sampler2D art;
 uniform vec2 size,gaze;
 uniform float t,scroll;
 varying vec2 uv;
 // Reproject the iris on a rotating corneal sphere. The outer glass frame stays still.
 void main(){
   vec2 axis=vec2(0.5,0.485);
   vec2 p=(uv-axis)*vec2(1672.,941.)/350.;
   float r=length(p);
   float z=sqrt(max(0.,1.-r*r));
   vec2 look=0.235*gaze+vec2(.068*sin(.85*t)*cos(.44*t),.04*sin(1.7*t));
   vec3 norm=vec3(p,z);
   vec2 cs=cos(look),sn=sin(look);
   vec3 rotated=vec3(cs.x*p.x-sn.x*z,p.y,sn.x*p.x+cs.x*z);
   rotated.y=cs.y*rotated.y-sn.y*rotated.z;
   vec2 delta=(rotated.xy-p)*(1.-smoothstep(.42,.95,r));
   delta+=p*.02*sin(t*2.)*(1.-smoothstep(.39,.66,r));
   vec3 col=texture2D(art,uv+delta*350./vec2(1672.,941.)).rgb;
   vec3 light=normalize(vec3(-.32+.34*sin(t*.71),-.41+.18*cos(t*.81),1.));
   float glint=pow(max(0.,dot(norm,light)),86.)*(1.-step(1.,r));
   col+=vec3(.39,.62,1.)*glint*.5;
   float strip=mod(t*.285+1.5,3.8)-1.4;
   float caustic=exp(-pow(abs(uv.x+.24*uv.y-strip)*12.,2.));
   col+=(col.b*.48)*caustic*vec3(.74,.97,1.)*smoothstep(.85,1.,r);
   gl_FragColor=vec4(col,1.);
 }
 `;
 function compile(type,src){
   const shader=gl.createShader(type);
   gl.shaderSource(shader,src);gl.compileShader(shader);
   if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader));
   return shader;
 }
 let frame=0,visible=true,start=0,last=0,enabled=false;
 let x=0,y=0,tx=0,ty=0,w,h;
 const program=gl.createProgram();
 function boot(){
   gl.attachShader(program,compile(gl.VERTEX_SHADER,vertex));
   gl.attachShader(program,compile(gl.FRAGMENT_SHADER,fragment));
   gl.linkProgram(program);
   if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
   gl.useProgram(program);
   const vbo=gl.createBuffer();
   gl.bindBuffer(gl.ARRAY_BUFFER,vbo);
   gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);
   const pos=gl.getAttribLocation(program,'point');
   gl.enableVertexAttribArray(pos);
   gl.vertexAttribPointer(pos,2,gl.FLOAT,false,0,0);
   gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
   gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
   gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
   gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
   gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
   gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,img);
   const loc=Object.fromEntries(['size','gaze','t','scroll'].map(n=>[n,gl.getUniformLocation(program,n)]));
   function resize(){
     w=eye.clientWidth;h=eye.clientHeight;
     const density=Math.min(devicePixelRatio||1,2,Math.sqrt(2350000/(w*h)));
     canvas.width=Math.round(w*density);canvas.height=Math.round(h*density);
     gl.viewport(0,0,canvas.width,canvas.height); gl.uniform2f(loc.size,w,h);request();
   }
   function request(){if(!frame&&visible&&!document.hidden)frame=requestAnimationFrame(render)}
   function render(now){
     frame=0;
     if(!visible||document.hidden)return;
     const motion=!reduce.matches;
     if(motion)request();
     if(!start)start=now;
     const dt=now-last;
     if(motion&&dt<1000/(w<=600?31:50))return;
     last=now;
     const k=1-Math.exp(-dt*.008);
     x+=(tx-x)*k;y+=(ty-y)*k;
     gl.uniform2f(loc.gaze,motion?x:0,motion?y:0);
     gl.uniform1f(loc.t,motion?(now-start)*.001:0);
     eye.style.setProperty('--tilt',motion?x*9+'deg':'0deg');
     eye.style.setProperty('--pitch',motion?-y*7+'deg':'0deg');
     eye.style.setProperty('--drift',motion?(scrollY*.14)+'px':'0px');
     gl.drawArrays(gl.TRIANGLES,0,3);
     if(!enabled){img.style.opacity=0;enabled=true}
   }
   new ResizeObserver(resize).observe(eye);
   new IntersectionObserver(([entry])=>{visible=entry.isIntersecting;request()}).observe(sky);
   document.addEventListener('visibilitychange',request);
   document.addEventListener('pointermove',e=>{
     if(!visible)return;
     const w=sky.clientWidth,h=sky.clientHeight;
     tx=Math.tanh((e.clientX-w*.5)/(w*.34));
     ty=Math.tanh((e.clientY+scrollY-h*.31)/(h*.37));
   },{passive:true});
   const release=()=>{tx=ty=0};
   document.addEventListener('pointerleave',release);
   document.addEventListener('touchend',release,{passive:true});
   reduce.addEventListener('change',request);
   canvas.addEventListener('webglcontextlost',()=>{img.style.opacity=1;canvas.style.opacity=0;visible=false;cancelAnimationFrame(frame)});
   resize();
 }
 img.decode().then(boot).catch(()=>{canvas.style.opacity=0});
})();