'use strict';
const $=s=>document.querySelector(s);
const colors=['#494859','#99394b','#285573','#53794c','#38406b','#236b60','#684889','#a88451','#484c50','#4b7798','#a03c57','#505a6a','#94614a','#7399a3','#66394e','#818c45'];
const symbols=[10,2,21,30,7,45,5,4,20,6];
const grades=['#dadbe3','#a9e3be','#9bd7ff','#d4afff','#ffda91','#ffaaa5'];
const gates={public:'Для всех',premium:'Premium',developer:'Разработчик',admin:'Администратор'};
const verbs={mint:'Выпуск',sell:'Выставление',reprice:'Новая цена',cancel:'Снятие',buy:'Покупка',send:'Передача'};
const badges=['','admin','moderator','developer','support','early','member'];
const pending=new Map();
let seq=0,version=0,tab='list',offset=0,wallet,selected,detail,busy=false,timer,delay,preview=0,moreBefore=0;
const fmt=n=>n.toLocaleString('ru-RU'), ep=n=>fmt(n)+' EP';
const paths={
 swap:'M4 8h16l-4-4M20 16H4l4 4',
 back:'M6 6l12 12M18 6 6 18',menu:'M5 12h.2M12 12h.2M19 12h.2',
 search:'M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0ZM16 16l5 5',
 filter:'M3 7h3m5 0h10M3 17h10m5 0h3M11 7a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0ZM18 17a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0Z',
 gift:'M4 12v8q0 1 1 1h14q1 0 1-1v-8M3 8h18v4H3zM12 8v13M12 8C1 8 6-4 12 8 18-4 23 8 12 8Z',
 heart:'M12 21C-8 9 6-2 12 7c6-9 20 2 0 14Z'
};
const icon=k=>'<svg aria-hidden="true" viewBox="0 0 24 24"><path d="'+paths[k]+'" style="stroke-width:'+(k==='menu'?3.5:1.75)+'"/></svg>';
const btn=(a,t,cls='')=>'<button class="'+cls+'" data-a="'+a+'"'+(a==='back'?' aria-label="Закрыть"':a==='menu'?' aria-label="Действия"':'')+'>'+(a==='back'||a==='menu'?icon(a):t)+'</button>';
const option=(s,i)=>'<option value="'+i+'">'+s+'</option>';
const row=(k,v)=>'<tr><td>'+k+'</td><td>'+v+'</td></tr>';
const pct=n=>'<b>'+n+'%</b>';
const serial=n=>'#'+fmt(n);
const photo=(g,m)=>g.id-1+50*m+'.png';
function notify(msg,sticky=false,tone='success'){
 $('#notice').dataset.tone=sticky?'busy':tone;
 clearTimeout(timer);$('#notice').hidden=false;$('#notice').textContent=msg;
 if(!sticky)timer=setTimeout(()=>$('#notice').hidden=true,3600);
}
function reply(id,data){
 const cb=pending.get(id);if(!cb)return;
 pending.delete(id);
 cb(JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(data),c=>c.charCodeAt(0)))));
}
function api(body){
 return new Promise((resolve,reject)=>{
 const id=++seq;
 if(wallet&&body.action!=='list'&&body.action!=='current')body={...body,walletId:wallet.uid};
 const timeout=setTimeout(()=>{pending.delete(id);reject(Error('timeout'));},25000);
 pending.set(id,data=>{clearTimeout(timeout);data.error?reject(Error(data.error)):resolve(data);});
 window.webkit.messageHandlers.vault.postMessage({seq:id,body:JSON.parse(JSON.stringify(body))});
 });
}
function fail(err){
 if(err.message==='wallet_changed'||err.message==='wallet_unavailable'){
  hide();wallet=null;version++;$('#grid').setAttribute('aria-busy','false');$('#balance').textContent='';
  $('#grid').innerHTML='';$('#options').innerHTML='';$('nav').innerHTML='';
  $('[data-a="hub"]').hidden=true;
  $('#count').textContent='Кошелёк недоступен';
  $('#pages').innerHTML=btn('restart','Обновить')+(err.message==='wallet_unavailable'?btn('disconnectWallet','Отключить кошелёк'):'');
  return;
 }
 notify(({pair_rejected:'Проверьте код и аккаунт. Подключить можно только пустой кошелёк.',main_device:'Награда доступна на основном устройстве.',invalid_choice:'Проверьте тег, название или выбранное действие.',invalid_action:'Для этой функции требуется сервер EyeGram 121.',gift_locked:'Проверьте права владельца и получателя.',stale_or_insufficient_funds:'Проверьте цену, остаток EP и доступность подарка.',not_found:'Подарок не найден.'})[err.message]||'Нет ответа. Обновите данные перед повтором.',false,'error');
}
function style(b,p,t=0){
 return '--base:'+colors[b]+';--pattern:url('+symbols[p]+'.png);--gem:'+grades[t];
}
function controls(){
 $('nav').innerHTML=['Магазин','Маркет','Мои','Коллекции'].map((t,i)=>{
 const k=['list','market','mine','sets'][i];return btn('tab:'+k,t,tab===k?'on':'');
 }).join('');
 for(const el of document.querySelectorAll('nav button'))el.setAttribute('aria-pressed',String(el.classList.contains('on')));
 const catalog=tab==='list';
 const select=(k,label,list)=>'<label>'+label+'<select id="'+k+'"><option value="">Все</option>'+list.map(option).join('')+'</select></label>';
 const number=(k,title)=>'<label>'+title+'<input id="'+k+'" type="number" min="0" inputmode="numeric"></label>';
 $('#sort').hidden=tab==='sets';
 $('#sort').querySelector('[value=rare]').disabled=catalog;
 if(catalog&&$('#sort').value==='rare')$('#sort').value='number';
 $('#options').innerHTML=tab==='sets'?'':'<div class="search">'+icon('search')+'<input id="q" type="search" placeholder="Поиск по названию" aria-label="Поиск"></div><details><summary aria-label="Фильтры" title="Фильтры">'+icon('filter')+'</summary><div class="filters">'+
 select('c','Коллекция',wallet.collections)+select('state','Доступность',catalog?['Открытые','Закрытые']:['В продаже','Не продаются'])+
 number('min','От EP')+number('max','До EP')+
 (catalog?'':select('model','Модель',wallet.models)+select('ground','Фон',wallet.grounds)+select('motif','Узор',wallet.motifs)+select('tier','Редкость',wallet.tiers)+number('serial','Серийный номер')+number('seller','Продавец EyeGram'))+btn('reset','Сбросить')+'</div></details>';
 if(tab==='mine')$('#options').insertAdjacentHTML('beforeend','<p>Кошелёк EyeGram · №'+wallet.uid+'</p>');
 if(tab==='mine'&&wallet.owner)$('#options').insertAdjacentHTML('beforeend','<label>Бейдж владельца <select id="badge">'+['Авто','Админ','Модератор','Разработчик','Поддержка','Ранний участник','Участник'].map(option).join('')+'</select></label>');
 if(tab==='mine'&&wallet.pairing)$('#options').insertAdjacentHTML('beforeend',btn('devices',wallet.paired?'Кошелёк подключён':'Другие устройства'));
 if($('#badge'))$('#badge').value=Math.max(0,badges.indexOf(wallet.badge));
}
function filters(){
 const f={};
 for(const el of document.querySelectorAll('#options input,#options select:not(#badge)')){
 if(el.value!=='')f[el.id]=el.id==='q'?el.value.trim():Number(el.value);
 }
 if(tab!=='list'&&f.state!=null)f.state=f.state?'held':'sale';
 return f;
}
function claimed(g,m){
 return wallet.claims.includes(wallet.owner?'edition:'+g.id+':'+m:'base:'+g.id);
}
function available(g,m){
 return g.allowed&&wallet.counts[g.c]<wallet.supply&&!claimed(g,m);
}
function label(g,m){
 return !g.allowed?gates[g.gate]:claimed(g,m)?'Получено':wallet.counts[g.c]>=wallet.supply?'Тираж исчерпан':g.cost?ep(g.cost):'Бесплатно';
}
function catalog(f,sort){
 const rows=wallet.items.filter(g=>(f.c==null||f.c===g.c)&&(!f.q||g.name.toLowerCase().includes(f.q.toLowerCase()))&&
 (f.min==null||g.cost>=f.min)&&(f.max==null||g.cost<=f.max)&&
 (f.state==null||Boolean(f.state)!==(available(g,0)||available(g,1))));
 rows.sort((a,b)=>sort==='low'?a.cost-b.cost:sort==='high'?b.cost-a.cost:sort==='new'?b.id-a.id:a.id-b.id);
 return {rows:rows.slice(offset,offset+24),total:rows.length};
}
function card(r){
 const asset=r.model!=null,g=wallet.items[r.id-1],m=r.model??(wallet.owner&&claimed(g,0)?1:0);
 const status=asset?(r.price?ep(r.price):wallet.gift?.serial===r.serial?'В профиле':'У вас'):label(g,m);
 return '<button class="art card '+(asset?'edition':'')+'" data-a="'+(asset?'detail:'+r.serial:'show:'+g.id)+'" style="'+style(r.ground??g.c,r.motif??g.c,r.tier)+'">'+
 (asset?'<i aria-label="'+wallet.tiers[r.tier]+'"></i><em>'+serial(r.serial)+'</em>':'')+
 '<img alt="" loading="lazy" src="'+photo(g,m)+'"><small>'+g.name+'</small><b>'+status+'</b></button>';
}
async function refresh(){
 const ticket=++version;
 $('#grid').setAttribute('aria-busy','true');
 $('#count').textContent='Загрузка…';$('#pages').innerHTML='';$('#grid').innerHTML='';
 if(tab==='sets'){
 $('#grid').setAttribute('aria-busy','false');
 $('#count').textContent='Тираж коллекций';
 $('#grid').innerHTML=wallet.collections.map((name,i)=>'<button data-a="set:'+i+'" class="art edition card" style="'+style([14,2,5,7,6][i],i)+'"><img alt="" src="'+[53,11,22,81,92][i]+'.png"><small>'+name+'</small><b>'+fmt(wallet.counts[i])+' / '+fmt(wallet.supply)+'</b></button>').join('');
 return;
 }
 try{
 const f=filters(),sort=$('#sort').value;
 $('#options summary')?.classList.toggle('used',Object.keys(f).some(k=>k!=='q'));
 const {rows,total}=tab==='list'?catalog(f,sort):await api({action:tab,filters:f,sort,offset});
 if(ticket!==version)return;
 if(!rows.length&&offset){offset=0;return refresh();}
 $('#count').textContent=total?'Найдено '+fmt(total):'Ничего не найдено';
 $('#grid').innerHTML=rows.length?rows.map(card).join(''):'<p class="empty">'+icon('gift')+(tab==='mine'?'Здесь появятся ваши подарки. Попробуйте выбрать подарок в магазине.':'Измените запрос или выберите другие фильтры.')+'</p>';
 $('#pages').innerHTML=(offset?btn('prev','Назад'):'')+btn('reload','Обновить')+(offset+24<total?btn('next','Далее'):'');
 }catch(e){if(version===ticket){fail(e);if(!wallet)return;$('#count').textContent='Ошибка загрузки';$('#pages').innerHTML=btn('reload','Повторить');}}
 finally{if(version===ticket)$('#grid').setAttribute('aria-busy','false');}
}
async function load(){
 wallet=await api({action:'list'});
 $('#balance').textContent=ep(wallet.balance);
 const entry=$('[data-a="hub"]');
 if(entry)entry.hidden=wallet.identityRevision!==121;
}
async function start(initial=0){
 $('#grid').setAttribute('aria-busy','true');
 try{await load();controls();await refresh();if(initial<0)await hub('hub',{},-initial);else if(initial)await openGift(initial);}
 catch(e){$('#grid').setAttribute('aria-busy','false');fail(e);if(e.message==='wallet_unavailable')return;$('#pages').innerHTML=btn('restart','Обновить');}
}
function renderHistory(rows){
 return rows.map(h=>'<p>'+new Date(h.stamp*1000).toLocaleString('ru-RU')+' · '+verbs[h.kind]+'<br>'+(h.sender&&h.sender!==h.recipient?'№'+h.sender+' → ':'')+'№'+h.recipient+(h.amount?' · '+ep(h.amount):'')+'</p>').join('')+
 (rows.length===30&&rows[29].rev?btn('more','Ранее'):'');
}
async function openGift(n){
 const data=await api({action:'detail',serial:n});
 show(wallet.items[data.item.id-1],data.item,data.history);
}
let origin,transition;
function motion(el,frames,duration){
 if(!el?.animate||window.matchMedia?.('(prefers-reduced-motion: reduce)').matches)return;
 return el.animate(frames,{duration,easing:'cubic-bezier(.2,.82,.22,1)'});
}
function show(g,r=null,log=[]){
 const opening=$('#veil').hidden;
 if(opening)origin=$('[data-a="'+(r?'detail:'+r.serial:'show:'+g.id)+'"] img')?.getBoundingClientRect();
 const previous=$('.object img')?.src;
 selected=g;detail=r;
 const m=r?.model??preview,b=r?.ground??[14,2,5,7,6][g.c],p=r?.motif??g.c;
 const mine=r?.holder===wallet.uid,price=r?.price;
 const effect=g.id===1?'ember':g.id===2||g.id===48?'flame':g.c===1?'eye':g.c===2?'chip':'metal';
 const info=r?row('Владелец','EyeGram №'+r.holder)+row('Модель',wallet.models[m]+' '+pct(r.chances[0]))+
 row('Узор',wallet.motifs[p]+' '+pct(r.chances[2]))+row('Фон',wallet.grounds[b]+' '+pct(r.chances[1]))+
 row('Редкость',wallet.tiers[r.tier])+row('Выпущен',new Date(r.created*1000).toLocaleDateString('ru-RU')):
 row('Модели',wallet.models.map((name,i)=>'<span class="model">'+name+pct(g.weights[0][i])+'</span>').join(''))+row('Доступ',gates[g.gate]);
 let actions='';
 if(!r){
 actions+=btn('variant',icon('swap')+' '+wallet.models[1-m]);
 if(available(g,m))actions+=btn('mint',g.cost?'Купить за '+ep(g.cost):'Получить','primary');
 if(g.serial)actions+=btn('detail:'+g.serial,'Мой экземпляр');
 }else if(mine){
 if(g.allowed){
 actions+=wallet.gift?.serial===r.serial?btn('remove','Убрать из профиля'):btn('wear','В профиль','primary');
 actions+=price?(r.auction?'':btn('reprice','Изменить цену'))+btn('cancel','Снять с продажи'):(wallet.identityRevision===121?btn('auction','Аукцион'):'')+btn('sell','Выставить на продажу')+btn('transfer','Передать');
 }
 }else if(price&&g.allowed)actions+=btn('buy','Купить за '+ep(price),'primary');
 $('#veil').hidden=false;document.body.style.overflow='hidden';
 $('article').innerHTML='<div class="hero art" style="'+style(b,p,r?.tier)+'"><div class="tools">'+btn('menu','⋯')+btn('back','×')+'</div><div class="object '+effect+'" style="--icon:url('+photo(g,m)+')"><img src="'+photo(g,m)+'" alt=""><div class="shine"></div></div><h2>'+g.name+' <span>'+(r?serial(r.serial):wallet.models[m])+'</span></h2><b>'+(r?(price?'В продаже · '+ep(price):'Не продаётся'):(g.allowed?label(g,m):'Предпросмотр'))+'</b></div>'+
 '<section class="info"><div id="menu" hidden>'+btn('share','Поделиться')+btn('set:'+g.c,'К коллекции')+'</div><table>'+info+
 (r?.auction?row('Аукцион','Старт '+ep(r.auction)+' · −5% в час до 50%'):'')+row('Коллекция',wallet.collections[g.c])+row('Тираж',fmt(wallet.counts[g.c])+' из '+fmt(wallet.supply))+(r?row('Цена',price?ep(price):'—'):!g.allowed?row('Выпуск',g.cost?ep(g.cost):'Бесплатно'):'')+'</table><p>'+
 (r?'Проценты показывают шансы при обычном выпуске.':wallet.owner?'Владелец может выбрать модель. Узор и фон случайны.':'При выпуске модель, фон и узор выбираются случайно.')+'</p><div class="actions">'+actions+'</div>'+
 (r?prices(log)+'<details><summary>История операций</summary><div id="log">'+renderHistory(log)+'</div></details>':'')+'</section>';
 moreBefore=log[log.length-1]?.rev;
 $('article').scrollTop=0;
 const variant=$('[data-a=variant]');
 if(variant)variant.setAttribute('aria-label','Показать модель '+wallet.models[1-m]);
 const img=$('.object img');
 if(opening){
  transition=motion($('article'),[{opacity:0,transform:'translateY(24px)'},{opacity:1,transform:'none'}],280);
  const target=img.getBoundingClientRect();
  if(origin?.width&&target.width&&origin.bottom>0&&origin.top<innerHeight){
   const dx=origin.left-target.left+(origin.width-target.width)/2,dy=origin.top-target.top+(origin.height-target.height)/2;
   motion(img,[{transform:'translate('+dx+'px,'+dy+'px) scale('+origin.width/target.width+')'},{transform:'none'}],480);
  }
 }else if(previous!==img.src){
  motion(img,[{opacity:.15,transform:'rotateY(-34deg) scale(.93)'},{transform:'rotateY(4deg) scale(1.02)',offset:.7},{opacity:1,transform:'none'}],420);
  variant?.focus({preventScroll:true});
 }
}
async function dismissSheet(){
 transition?.cancel();
 const start=$('article').style.transform||'none';
 const end=motion($('article'),[{opacity:1,transform:start},{opacity:0,transform:'translateY(36px)'}],180);
 if(end?.finished)await end.finished.catch(()=>{});
 $('article').style.transform='';hide();
}
function hide(){silence();
 origin=null; $('article').replaceChildren();
 $('#veil').hidden=true;$('#confirm').hidden=true;document.body.style.overflow='';
}
let intent;
function ask(action,title){
 const field=action==='auction'?'Старт 20–1 000 000 EP. Каждый час −5% от старта, через 10 часов цена фиксируется на половине.':action==='transfer'?'Номер получателя EyeGram':action==='sell'||action==='reprice'?'Цена в EP (1–1 000 000)':'';
 intent={action,id:selected.id,cost:selected.cost,serial:detail?.serial,rev:detail?.rev,price:detail?.price,model:preview};
 if(action==='mint')intent.nonce=Array.from(crypto.getRandomValues(new Uint8Array(16)),v=>v.toString(16).padStart(2,'0')).join('');
 $('#confirm').hidden=false;
 $('#confirm section').innerHTML='<h2>'+title+'</h2><p>'+selected.name+' '+(detail?serial(detail.serial):'')+'</p>'+
 (field?'<label>'+field+'<input id="amount" type="number" inputmode="numeric"></label>':'')+
 '<div class="actions">'+btn('abort','Отмена')+btn('accept','Подтвердить','primary')+'</div>';
}
async function commit(body){
 const result=await api(body);
 $('#confirm').hidden=true;
 await load();await refresh();
 if(body.action==='badge'){notify('Бейдж обновлён');return;}
 await openGift(result.serial||body.serial);
 notify('Готово');
}
const tracks=['Без музыки','Nocturne','Violet rain','Deep orbit'];
let audioBus=null,loopId=null,cutoff=null;
function silence(){
 clearInterval(loopId);
 if(audioBus)audioBus.close();
 audioBus=null;
}
function playTrack(index){
 silence();if(!index)return;
 const ctx=audioBus=new (window.AudioContext||window.webkitAudioContext)();
 const notes=[[0,7,10,14,12,10,7,3],[0,4,11,14,9,7,4,11],[0,3,7,12,19,14,10,7]][index-1];
 cutoff=ctx.createBiquadFilter();cutoff.frequency.value=1200;
 const analyser=ctx.createAnalyser();analyser.fftSize=64;
 cutoff.connect(analyser);analyser.connect(ctx.destination);
 let next=ctx.currentTime;
 function schedule(){
 next=Math.max(next,ctx.currentTime);
 while(next<ctx.currentTime+0.6){
 const beat=Math.floor((Date.now()/1000+next-ctx.currentTime)*3);
 const osc=ctx.createOscillator(),gain=ctx.createGain();
 osc.type=index===2?'triangle':'sine';
 osc.frequency.value=[110,130.81,98][index-1]*Math.pow(2,notes[beat%8]/12);
 gain.gain.setValueAtTime(0,next);gain.gain.linearRampToValueAtTime(.085,next+.055);
 gain.gain.exponentialRampToValueAtTime(.0001,next+1.5);
 osc.connect(gain);gain.connect(cutoff);osc.start(next);osc.stop(next+1.55);next+=1/3;
 }
 }
 schedule();loopId=setInterval(schedule,180);
 const levels=new Uint8Array(32);
 function paint(){
 if(ctx!==audioBus)return;
 const canvas=$('#wave');if(!canvas)return;
 analyser.getByteFrequencyData(levels);
 const pen=canvas.getContext('2d');pen.clearRect(0,0,320,42);pen.fillStyle='#addafa';
 levels.forEach((v,i)=>pen.fillRect(i*10,41-v/7,6,v/7+1));
 requestAnimationFrame(paint);
 }
 if(!matchMedia('(prefers-reduced-motion: reduce)').matches)paint();
}
document.addEventListener('visibilitychange',()=>{
 if(document.hidden){silence();if($('#pairCode'))hide();return;}
 if(wallet&&!busy&&$('#veil').hidden)guarded(async()=>{
  const uid=wallet.uid;
  await load();
  if(wallet.uid!==uid)controls();
  await refresh();
 });
});
const esc=s=>String(s??'').replace(/[<>&"']/g,k=>'&#'+k.charCodeAt(0)+';');
let hubData;
async function hub(action='hub',data={},focus=0){
 const d=hubData=await api({section:'identity',action,...data}),m=d.me;
 silence();
 const artist=d.gallery.find(x=>x.uid===focus);
 const choices=(key,values,v)=>'<select id="'+key+'">'+values.map((t,i)=>'<option value="'+i+'" '+(i===v?'selected':'')+'>'+t+'</option>').join('')+'</select>';
 const group=(title,body)=>'<details><summary>'+title+'</summary>'+body+'</details>';
 const tile=x=>'<div class="art sample" style="'+style(x.theme,x.theme%10)+'"><b>'+esc(x.tag)+' '+esc(x.title||'EyeGram')+'</b><p>'+tracks[x.track]+'</p>'+
 btn('listen:'+x.track,'Слушать')+btn('copylook:'+x.uid,'Примерить')+(x.uid!==m.id?btn((x.liked?'unstar:':'star:')+x.uid,icon('heart')+' '+x.stars):'')+btn('seller:'+x.uid,'Витрина')+'</div>';
 $('#veil').hidden=false;document.body.style.overflow='hidden';
 $('article').innerHTML='<section class="info society"><div class="line"><strong>EyeGram Universe</strong>'+btn('back','×')+'</div>'+
 (artist?tile(artist):'')+
 '<h2>'+m.rank+' · '+m.level+'</h2><p>С '+esc(m.created_at.slice(0,10))+' · '+m.owned+' подарков · '+m.days+' дней с наградой</p><p>'+m.achievements.join(' · ')+'</p>'+
 (wallet.paired?'Награда доступна на основном устройстве':d.claimed?'Награда получена':btn('daily','Забрать 20 EP и уровень','primary'))+
 '<p>По уровню за день с наградой и за каждый из первых 20 подарков в наличии.</p>'+
 '<canvas id="wave" width="320" height="42"></canvas><div class="line">'+btn('listen:0','Стоп')+'<input aria-label="Частота фильтра" type="range" min="120" max="4800" id="tone" value="1200"></div>'+
 btn('offers','Предложения обмена')+
 group('Профиль и музыка','<input id="title" maxlength="24" placeholder="Титул" value="'+esc(m.title)+'">'+choices('theme',wallet.grounds,m.theme)+choices('track',tracks,m.track)+btn('previewSong','Слушать')+'<p><label><input id="public" type="checkbox" '+(m.public?'checked':'')+'> Показать титул, клан и музыку в профиле и галерее</label></p>'+btn('look','Сохранить','primary'))+
 group('Кланы · сезон '+d.season,(m.tag?'<h3>['+m.tag+']</h3>'+d.team.map(x=>'<p>№'+x.uid+' · '+(x.uid===m.chief?'Лидер':x.officer?'Офицер':'Участник')+(m.id===m.chief&&x.uid!==m.id?btn('officer:'+x.uid,'Сменить ранг'):'')+'</p>').join('')+(m.id!==m.chief?btn('leaveClan','Выйти'):''):'<input id="tag" placeholder="Тег A–Z, 0–9" maxlength="6">'+choices('emblem',wallet.items.map(g=>g.name),0)+btn('createClan','Создать'))+d.clans.map(c=>'<div class="line"><img width="42" src="'+c.emblem+'.png">'+c.tag+' · '+c.members+' чел. · '+c.points+' очк.'+(!m.tag?btn('joinClan:'+c.tag,'Вступить'):'')+'</div>').join(''))+
 group('Галерея и мастерская',d.gallery.map(tile).join('')||'Пока нет публикаций')+
 group('Что выпустить дальше?',['Новые треки','Эмблемы','Рамки'].map((t,i)=>btn('vote:'+i,t+' · '+(d.votes.find(x=>x.choice===i)?.n||0))).join(''))+'</section>';
 $('article').scrollTop=0;
 $('#tone').oninput=e=>{if(cutoff)cutoff.frequency.value=Number(e.target.value)};
 if(action!=='hub'){await load();notify('Сохранено');}
}
async function offers(){
 silence();
 const {results}=await api({action:'offers'});
 $('article').innerHTML='<section class="info"><div class="line"><strong>Обмен · 24 часа</strong>'+btn('back','×')+'</div><p>Укажи серийные номера двух подарков вне продажи. После согласия получателя предметы поменяются владельцами.</p><input type="number" placeholder="Отдаю №" id="give"><input type="number" placeholder="Получаю №" id="want">'+btn('offerSwap','Предложить обмен')+results.map(o=>'<p>От '+o.sender+' для '+o.recipient+' · '+btn('detail:'+o.give,serial(o.give))+' ⇄ '+btn('detail:'+o.want,serial(o.want))+'</p>'+(o.recipient===wallet.uid?btn('agree:'+o.id,'Принять обмен'):'')+btn('decline:'+o.id,'Отменить')).join('')+'</section>';
}
function prices(log){
 const sales=log.filter(x=>x.kind==='buy').reverse();
 if(!sales.length)return '';
 const high=Math.max(...sales.map(x=>x.amount));
 return '<h4>Продажи · EP</h4>'+sales.map(x=>'<div class="line"><small>'+new Date(x.stamp*1000).toLocaleDateString('ru-RU')+'</small><meter min="0" max="'+high+'" value="'+x.amount+'"></meter>'+ep(x.amount)+'</div>').join('');
}
function devices(){
 $('#veil').hidden=false;document.body.style.overflow='hidden';
 $('article').innerHTML='<section class="info"><div class="line"><strong>Устройства</strong>'+btn('back','')+'</div>'+
 (wallet.paired?'<p>Подключён кошелёк №'+wallet.uid+'. Отключение вернёт исходный кошелёк этого устройства.</p>':
 '<p>Для нового устройства с тем же аккаунтом Telegram создайте одноразовый код на основном устройстве и введите его на новом. Нужен пустой кошелёк.</p>'+
 '<p>Код действует 5 минут и даёт доступ к вашим EP и передаче подарков. Никому его не отправляйте.</p>'+
 '<label>Одноразовый код<input id="pairCode" autocomplete="off" spellcheck="false" autocapitalize="off" maxlength="32"></label><div class="actions">'+btn('issueWallet','Создать код')+btn('pairWallet','Подключить','primary')+'</div>')+
 '<div class="actions">'+btn('disconnectWallet',wallet.paired?'Отключить это устройство':'Отозвать код и отключить другие устройства')+'</div></section>';
}
async function act(a,title){
 const [key,arg]=a.split(':'),n=Number(arg);
 switch(key){
 case 'offers':return offers();
 case 'offerSwap':await api({action:key,give:Number($('#give').value),want:Number($('#want').value)});return offers();
 case 'agree':$('button[data-a="agree:'+n+'"]').outerHTML=btn('acceptSwap:'+n,'Подтвердить передачу');return;
 case 'acceptSwap':case 'decline':await api({action:key,offer:n});await load();await refresh();return offers();
 case 'listen':return playTrack(n);
 case 'previewSong':return playTrack(Number($('#track').value));
 case 'hub':if(wallet.identityRevision!==121){await load();if(wallet.identityRevision!==121)return notify('Для Universe требуется обновление сервера до 121.');}return hub();
 case 'daily':case 'leaveClan':return hub(key);
 case 'vote':return hub(key,{choice:n});
 case 'joinClan':return hub(key,{tag:arg});
 case 'star':case 'unstar':case 'officer':return hub(key,{target:n});
 case 'createClan':return hub(key,{tag:$('#tag').value.toUpperCase(),emblem:Number($('#emblem').value)});
 case 'look':return hub(key,{title:$('#title').value,theme:Number($('#theme').value),track:Number($('#track').value),public:$('#public').checked});
 case 'copylook':{
 const x=hubData.gallery.find(y=>y.uid===n);$('#theme').value=x.theme;$('#track').value=x.track;
 $('.society details').open=true;$('#theme').scrollIntoView();return;
 }
 case 'seller':hide();tab='market';offset=0;controls();$('#seller').value=n;return refresh();
 case 'close':case 'share':
 window.webkit.messageHandlers.vault.postMessage({seq:0,body:{action:key,text:key==='share'?'EyeGram · '+selected.name+(detail?' '+serial(detail.serial)+' · '+wallet.models[detail.model]+' · '+wallet.grounds[detail.ground]+' · '+wallet.motifs[detail.motif]:''):''}});return;
 case 'restart':return start();
 case 'back':return dismissSheet();
 case 'devices':return devices();
 case 'issueWallet':{
  const {code}=await api({action:key});
  const box=$('#pairCode');box.readOnly=true;box.value=code;box.focus();box.select();
  $('[data-a=pairWallet]').hidden=true;
  setTimeout(()=>{if(box.isConnected&&box.value===code)devices();},300000);return;
 }
 case 'disconnectWallet':case 'pairWallet':{
  await api({action:key,...(key==='pairWallet'?{code:$('#pairCode').value.trim().toLowerCase()}:{})});
  hide();await load();controls();await refresh();notify(key==='pairWallet'?'Кошелёк подключён':'Подключение отключено');return;
 }
 case 'menu':$('#menu').hidden=!$('#menu').hidden;
 if(!$('#menu').hidden)$('#menu button').focus();return;
 case 'detail':return openGift(n);
 case 'variant':preview=1-preview;return show(selected);
 case 'show':preview=wallet.owner&&claimed(wallet.items[n-1],0)?1:0;return show(wallet.items[n-1]);
 case 'more':{
 const d=await api({action:'detail',serial:detail.serial,before:moreBefore});
 $('#log button').remove();$('#log').insertAdjacentHTML('beforeend',renderHistory(d.history));moreBefore=d.history[d.history.length-1]?.rev;return;
 }
 case 'reset':case 'set':case 'tab':
 hide();offset=0;
 if(key==='tab')tab=arg;
 if(key==='set')tab='list';
 controls();if(key==='set')$('#c').value=n;
 return refresh();
 case 'reload':{const uid=wallet.uid;await load();if(uid!==wallet.uid)controls();return refresh();}
 case 'next':case 'prev':offset+=key==='next'?24:-24;window.scrollTo(0,0);return refresh();
 case 'abort':$('#confirm').hidden=true;return;
 case 'accept':{
 const el=$('#amount');
 if(el){
 const value=Number(el.value);
 if(!Number.isSafeInteger(value)||value<1||intent.action!=='transfer'&&value>1000000){notify('Проверьте число',false,'error');return;}
 if(intent.action==='transfer'){
 intent.to=value;
 el.parentElement.textContent='Передать безвозвратно пользователю EyeGram №'+value+'?';
 return;
 }
 intent.price=value;
 }
 return commit(intent);
 }
 case 'wear':case 'remove':return commit({action:key,serial:detail.serial});
 case 'auction':case 'mint':case 'sell':case 'cancel':case 'transfer':case 'reprice':case 'buy':return ask(key,title);
 }
}
async function guarded(fn){
 if(busy)return;
 busy=true;const wait=setTimeout(()=>notify('Загрузка…',true),400);
 try{await fn();}catch(e){fail(e);}finally{
 clearTimeout(wait);busy=false;
 if($('#notice').textContent==='Загрузка…')$('#notice').hidden=true;
 }
}
document.addEventListener('click',e=>{
 const b=e.target.closest('button');
 if(b&&!busy){
  b.setAttribute('aria-busy','true');
  guarded(()=>act(b.dataset.a,b.textContent)).finally(()=>b.removeAttribute('aria-busy'));
 }
 else if(!busy&&e.target===$('#veil'))guarded(dismissSheet);
});
document.addEventListener('keydown',e=>{if(!busy&&e.key==='Escape'){if(!$('#confirm').hidden)$('#confirm').hidden=true;else if(!$('#veil').hidden)guarded(dismissSheet);}});
document.addEventListener('input',e=>{
 if(e.target.matches('#options input')){clearTimeout(delay);delay=setTimeout(()=>{offset=0;refresh();},245);}
});
document.addEventListener('change',e=>{
 if(e.target.id==='badge')guarded(()=>commit({action:'badge',badge:badges[Number(e.target.value)]}));
 else if(e.target.matches('select')){offset=0;refresh();}
});

/* Keep the keyboard in the foreground sheet without changing the action pipeline. */
const sheets=[$('#veil'),$('#confirm')];
const focusReturn=new Map();
const front=()=>sheets[1].hidden?(sheets[0].hidden?null:sheets[0]):sheets[1];
const syncSheets=()=>{
 const top=front();
 $('main').inert=!!top;
 sheets[0].inert=top===sheets[1];
 for(const el of sheets){
  if(el.hidden&&focusReturn.has(el)){
   const saved=focusReturn.get(el);
   focusReturn.delete(el);
   if(saved?.isConnected&&(!top||top.contains(saved)))saved.focus({preventScroll:true});
  }
 }
 if(!top)return;
 if(!focusReturn.has(top))focusReturn.set(top,document.activeElement);
 if(!top.contains(document.activeElement))top.firstElementChild.focus({preventScroll:true});
};
const modalObserver=new MutationObserver(syncSheets);
for(const el of sheets)modalObserver.observe(el,{attributes:true,attributeFilter:['hidden']});
document.addEventListener('keydown',e=>{
 const top=front();
 if(!top||e.key!=='Tab')return;
 const items=[...top.querySelectorAll('button:enabled,input:enabled,select:enabled,summary')].filter(el=>el.getClientRects().length);
 if(!items.length){e.preventDefault();return;}
 const index=items.indexOf(document.activeElement);
 if(index<0||(e.shiftKey?index===0:index===items.length-1)){
  e.preventDefault();items[e.shiftKey?items.length-1:0].focus();
 }
});
// Pull the top of a sheet to dismiss. Keep vertical scrolling native elsewhere.
let drag;
document.addEventListener('pointerdown',e=>{
 if(busy||!e.isPrimary||!e.target.closest('.hero')||e.target.closest('button')||$('article').scrollTop>0)return;
 const sheet=$('article'); if(!sheet.setPointerCapture)return;
 sheet.setPointerCapture(e.pointerId); drag={id:e.pointerId,y:e.clientY,sheet};
});
document.addEventListener('pointermove',e=>{
 if(!drag||drag.id!==e.pointerId||window.matchMedia?.('(prefers-reduced-motion: reduce)').matches)return;
 drag.sheet.style.transform='translateY('+Math.max(0,e.clientY-drag.y)*.65+'px)';
});
for(const event of ['pointerup','pointercancel'])document.addEventListener(event,e=>{
 if(!drag||drag.id!==e.pointerId)return;
 const {sheet,y}=drag;drag=null;
 const transform=sheet.style.transform;
 if(event==='pointerup'&&e.clientY-y>92&&!busy)guarded(dismissSheet);
 else if(transform){sheet.style.transform='';motion(sheet,[{transform},{transform:'none'}],220);}
});
if(window.matchMedia){
 const still=window.matchMedia('(prefers-reduced-motion: reduce)');
 let frame=0,area=null;
 document.addEventListener('pointermove',ev=>{
  if(still.matches||ev.pointerType==='touch'||frame)return;
  const panel=ev.target.closest('.card,.hero');
  if(!panel)return;
  frame=requestAnimationFrame(()=>{
   frame=0;
   if(!panel.isConnected)return;
   const box=panel.getBoundingClientRect();
   if(!box.width||!box.height)return;
   if(area&&area!==panel){area.style.removeProperty('--x');area.style.removeProperty('--y');}
   area=panel;
   panel.style.setProperty('--x',((ev.clientX-box.left)*100/box.width).toFixed(1)+'%');
   panel.style.setProperty('--y',((ev.clientY-box.top)*100/box.height).toFixed(1)+'%');
  });
 },{passive:true});
}
