(()=>{
'use strict';
const q=s=>document.querySelector(s), many=s=>[...document.querySelectorAll(s)];
const header=q('header'),menu=q('.menu'),nav=many('#links a');
const sections=nav.map(a=>q(a.hash));
function refresh(){
  header.classList.toggle('floating',scrollY>45);
  const atEnd=scrollY+innerHeight>=document.documentElement.scrollHeight-4;
  const active=atEnd?nav.length-1:Math.max(0,sections.findLastIndex(el=>el.getBoundingClientRect().top<=innerHeight*.38));
  if(!nav[active].hasAttribute('aria-current')){
    nav.forEach(link=>link.removeAttribute('aria-current'));
    nav[active].setAttribute('aria-current','location');
  }
}
refresh();addEventListener('scroll',refresh,{passive:true});addEventListener('resize',refresh);
function toggle(on){header.classList.toggle('open',on);menu.setAttribute('aria-expanded',on)}
menu.addEventListener('click',()=>toggle(!header.classList.contains('open')));
document.addEventListener('click',e=>{if(!menu.contains(e.target))toggle(false)});
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&header.classList.contains('open')){toggle(false);menu.focus()}});
header.addEventListener('focusout',e=>{if(!header.contains(e.relatedTarget))toggle(false)});
const pc=q('#pc');
q('.windows').onclick=()=>pc.showModal();
q('.close').onclick=()=>pc.close();
pc.onclick=e=>{if(e.target===pc){const r=pc.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)pc.close()}};
const tones=many('.tones button');
tones.forEach(b=>b.onclick=()=>{
  q('.sky').dataset.tone=b.dataset.color;
  tones.forEach(t=>t.setAttribute('aria-pressed',t===b));
});
const data=[
  [11,'Cyber Eye','Eye'],[31,'Obsidian Crown','Luxury'],[45,'Raven','Mystic'],[6,'Phantom Mask','Underground'],
  [42,'Phantom Hourglass','Mystic'],[19,'Winged Eye','Eye'],[4,'Black Rose','Underground'],[25,'Glitch Skull','Hacker'],[30,'Royal Watch','Luxury']
];
const rail=q('.carousel'),orbit=q('.orbit'),dots=q('.dots'),editions=many('.edition button');
const count=data.length,half=(count-1)/2;
let current=0,edition=0,origin=null,swiped=false;
const models=data.map(([id,name],index)=>{
  const item=document.createElement('button'),dot=document.createElement('button');
  for(const num of [id,id+50]){
    const img=new Image();img.alt='';img.loading='lazy';img.draggable=false;
    img.src='assets/gift-'+num+'.png';item.append(img);
  }
  item.setAttribute('aria-label',name);
  dot.setAttribute('aria-label',name);
  item.tabIndex=-1;
  dot.onclick=()=>choose(index);
  item.onclick=e=>{if(!swiped||!e.detail)choose(index)};
  dots.append(dot);orbit.append(item);return {item,dot};
});
function choose(i){
  current=(i+count)%count;
  models.forEach(({item,dot},j)=>{
    const step=(j-current+half+count)%count-half;
    item.style.setProperty('--i',step);
    item.style.setProperty('--d',Math.abs(step));
    item.style.pointerEvents=Math.abs(step)>3?'none':'auto';
    item.setAttribute('aria-pressed',step===0);
    dot.setAttribute('aria-pressed',step===0);
  });
  q('.captions strong').textContent=data[current][1];
  q('.captions span').textContent='Коллекция '+data[current][2]+' · '+editions[edition].textContent;
}
editions.forEach((b,i)=>b.onclick=()=>{
  edition=i;editions.forEach((el,j)=>el.setAttribute('aria-pressed',i===j));
  orbit.classList.toggle('imperial',!!edition);choose(current);
});
rail.addEventListener('keydown',e=>{
  if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();choose(current+(e.key==='ArrowRight'?1:-1))}
});
rail.addEventListener('pointerdown',e=>{if(e.isPrimary){origin=e.clientX;swiped=false}});
rail.addEventListener('pointermove',e=>{
  if(origin==null||!e.isPrimary||Math.abs(e.clientX-origin)<34)return;
  rail.setPointerCapture(e.pointerId);
  if(!swiped)choose(current+(origin>e.clientX?1:-1));
  swiped=true;
});
for(const event of ['pointerup','pointercancel'])window.addEventListener(event,()=>{origin=null});
choose(0);
})();