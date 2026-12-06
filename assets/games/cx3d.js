'use strict';
// CYRUS TOURIST – shared mini 3D engine (raw WebGL, no libraries) + coin bridge. ~4 KB.
const $=s=>document.querySelector(s);let LANG='fa';const D={};const t=k=>(D[k]||[k,k])[LANG=='fa'?0:1];
window.__setLang=l=>{LANG=l;window.onLang&&onLang()};
const IN=!!(window.Eco&&Eco.postMessage);let BAL=0,_u=1;const _p={};
window.__ecoRes=(id,ok,bal,extra)=>{const r=_p[id];if(r){delete _p[id];r({ok,bal,extra})}};
const eco=(a,n,w)=>new Promise(res=>{if(IN){const id=_u++;_p[id]=res;Eco.postMessage(JSON.stringify({id,a,n:n||0,w:w||''}));setTimeout(()=>{if(_p[id]){delete _p[id];res({ok:false,bal:BAL,extra:0})}},5000)}else{let b=+(localStorage.cx_dev||500);if(a=='add')b+=n;localStorage.cx_dev=b;res({ok:true,bal:b,extra:n})}});
const Coins={async add(n){n=Math.min(150,Math.max(0,Math.round(n)));if(!n)return 0;const r=await eco('add',n);BAL=r.bal||BAL;return r.extra||0}};
const msg=o=>{try{IN&&Eco.postMessage(JSON.stringify(o))}catch(e){}};
const vib=()=>msg({id:0,a:'vib'}),orient=n=>msg({id:0,a:'orient',n});
const exitGame=()=>{if(IN){msg({id:0,a:'exit'});return}history.length>1&&history.back()};
const LS={g:(k,d)=>{try{return JSON.parse(localStorage[k])}catch(e){return d}},s:(k,v)=>{try{localStorage[k]=JSON.stringify(v)}catch(e){}}};
const hold=(id,o,k)=>{const e=$(id);e.onpointerdown=ev=>{o[k]=1;ev.preventDefault()};['onpointerup','onpointerleave','onpointercancel'].forEach(h=>e[h]=()=>o[k]=0)};
// ---- WebGL ----
const cv=$('#cv'),gl=cv.getContext('webgl',{antialias:false,alpha:false});
const sh=(y,s)=>{const o=gl.createShader(y);gl.shaderSource(o,s);gl.compileShader(o);return o};
const PR=gl.createProgram();
gl.attachShader(PR,sh(gl.VERTEX_SHADER,'attribute vec3 p,n,c;uniform mat4 M,V;varying vec3 vc;varying float vf;void main(){vec4 q=V*M*vec4(p,1.);gl_Position=q;float l=.5+.5*max(dot(normalize((M*vec4(n,0.)).xyz),vec3(.4,.8,.45)),0.);vc=c*l;vf=q.w;}'));
gl.attachShader(PR,sh(gl.FRAGMENT_SHADER,'precision mediump float;uniform vec3 fg,tn;uniform vec2 fr;uniform float em;varying vec3 vc;varying float vf;void main(){float f=clamp((vf-fr.x)/(fr.y-fr.x),0.,1.);gl_FragColor=vec4(mix(vc*tn+tn*em,fg,f),1.);}'));
['p','n','c'].forEach((a,i)=>gl.bindAttribLocation(PR,i,a));gl.linkProgram(PR);gl.useProgram(PR);gl.enable(gl.DEPTH_TEST);
const U=n=>gl.getUniformLocation(PR,n),uM=U('M'),uV=U('V'),uFg=U('fg'),uTn=U('tn'),uFr=U('fr'),uEm=U('em');
const mul=(a,b)=>{const o=new Float32Array(16);for(let i=0;i<4;i++)for(let j=0;j<4;j++){let s=0;for(let k=0;k<4;k++)s+=a[k*4+j]*b[i*4+k];o[i*4+j]=s}return o};
const persp=(f,a,n,r)=>{const q=1/Math.tan(f/2);return new Float32Array([q/a,0,0,0,0,q,0,0,0,0,(r+n)/(n-r),-1,0,0,2*r*n/(n-r),0])};
const look=(e,g)=>{let z=[e[0]-g[0],e[1]-g[1],e[2]-g[2]],l=Math.hypot(...z);z=z.map(v=>v/l);let x=[z[2],0,-z[0]];l=Math.hypot(x[0],x[2])||1;x=[x[0]/l,0,x[2]/l];const y=[z[1]*x[2]-z[2]*x[1],z[2]*x[0]-z[0]*x[2],z[0]*x[1]-z[1]*x[0]];
 return new Float32Array([x[0],y[0],z[0],0,x[1],y[1],z[1],0,x[2],y[2],z[2],0,-(x[0]*e[0]+x[1]*e[1]+x[2]*e[2]),-(y[0]*e[0]+y[1]*e[1]+y[2]*e[2]),-(z[0]*e[0]+z[1]*e[1]+z[2]*e[2]),1])};
const ID=new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]);
const mdl=(x,y,z,w,sx,sy,sz)=>{const c=Math.cos(w),s=Math.sin(w);return new Float32Array([c*sx,0,-s*sx,0,0,sy,0,0,s*sz,0,c*sz,0,x,y,z,1])};
const FC=[[1,0,0,0,1,0,0,0,1],[-1,0,0,0,1,0,0,0,-1],[0,1,0,0,0,1,1,0,0],[0,-1,0,0,0,-1,1,0,0],[0,0,1,1,0,0,0,1,0],[0,0,-1,-1,0,0,0,1,0]];
const QS=[[-1,-1],[1,-1],[1,1],[-1,-1],[1,1],[-1,1]];
function bx(a,x,y,z,w,h,d,c){for(const f of FC){const n=f.slice(0,3),u=f.slice(3,6),v=f.slice(6,9);for(const[s,q]of QS)a.push(x+(n[0]+s*u[0]+q*v[0])*w/2,y+(n[1]+s*u[1]+q*v[1])*h/2,z+(n[2]+s*u[2]+q*v[2])*d/2,n[0],n[1],n[2],c[0],c[1],c[2])}return a}
function qd(a,p,q,r,s,c){for(const P of[p,q,r,p,r,s])a.push(P[0],P[1],P[2],0,1,0,c[0],c[1],c[2])}
function sph(a,rx,ry,rz,c,la=6,lo=10){const P=(i,j)=>{const th=i/la*Math.PI,ph=j/lo*6.2832,x=Math.sin(th)*Math.cos(ph),y=Math.cos(th),z=Math.sin(th)*Math.sin(ph);return[x*rx,y*ry,z*rz,x,y,z,c[0],c[1],c[2]]};
 for(let i=0;i<la;i++)for(let j=0;j<lo;j++)for(const q of[P(i,j),P(i+1,j),P(i+1,j+1),P(i,j),P(i+1,j+1),P(i,j+1)])a.push(...q);return a}
function cyl(a,r,len,c,sd=14){const P=(j,z)=>{const ph=j/sd*6.2832;return[Math.cos(ph)*r,Math.sin(ph)*r,z,Math.cos(ph),Math.sin(ph),0,c[0],c[1],c[2]]};
 for(let j=0;j<sd;j++){const A=P(j,-len/2),B=P(j+1,-len/2),C=P(j+1,len/2),E=P(j,len/2);for(const q of[A,B,C,A,C,E])a.push(...q);
  for(const z of[-len/2,len/2]){const nz=z<0?-1:1;a.push(0,0,z,0,0,nz,c[0],c[1],c[2],...P(j,z).slice(0,3),0,0,nz,c[0],c[1],c[2],...P(j+1,z).slice(0,3),0,0,nz,c[0],c[1],c[2])}}return a}
const mk=a=>{const b=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,b);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(a),gl.STATIC_DRAW);return{b,n:a.length/9}};
const draw=(m,M,tn,em)=>{gl.bindBuffer(gl.ARRAY_BUFFER,m.b);for(let i=0;i<3;i++){gl.enableVertexAttribArray(i);gl.vertexAttribPointer(i,3,gl.FLOAT,false,36,i*12)}
 gl.uniformMatrix4fv(uM,false,M);gl.uniform3fv(uTn,tn||[1,1,1]);gl.uniform1f(uEm,em||0);gl.drawArrays(gl.TRIANGLES,0,m.n)};
function frame(sky,V,fn,ff){const dpr=Math.min(devicePixelRatio||1,1.5),w=innerWidth*dpr|0,h=innerHeight*dpr|0;if(cv.width!=w||cv.height!=h){cv.width=w;cv.height=h}
 gl.viewport(0,0,w,h);gl.clearColor(sky[0],sky[1],sky[2],1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);gl.useProgram(PR);gl.uniform3fv(uFg,sky);gl.uniform2f(uFr,fn,ff);gl.uniformMatrix4fv(uV,false,V)}
const asp=()=>innerWidth/innerHeight;
const confetti=()=>{for(let i=0;i<50;i++){const d=document.createElement('i');d.style.cssText=`position:fixed;z-index:30;top:-10px;left:${Math.random()*100}%;width:8px;height:12px;background:${['#d4af37','#00d0ff','#fff'][i%3]};animation:fall ${2+Math.random()*2}s linear forwards`;document.body.appendChild(d);setTimeout(()=>d.remove(),4500)}};
