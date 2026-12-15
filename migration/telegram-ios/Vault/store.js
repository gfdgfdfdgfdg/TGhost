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
const btn=(a,t,cls='')=>'<button class="'+cls+'" data-a="'+a+'">'+t+'</button>';
const option=(s,i)=>'<option value="'+i+'">'+s+'</option>';
const row=(k,v)=>'<tr><td>'+k+'</td><td>'+v+'</td></tr>';
const pct=n=>'<b>'+n+'%</b>';
const serial=n=>'#'+fmt(n);
const photo=(g,m)=>g.id-1+50*m+'.png';
function notify(msg,sticky=false){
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
 const timeout=setTimeout(()=>{pending.delete(id);reject(Error('timeout'));},25000);
 pending.set(id,data=>{clearTimeout(timeout);data.error?reject(Error(data.error)):resolve(data);});
 window.webkit.messageHandlers.vault.postMessage({seq:id,body:JSON.parse(JSON.stringify(body))});
 });
}
function fail(err){
 notify(({gift_locked:'Проверьте права владельца и получателя.',stale_or_insufficient_funds:'Проверьте цену, остаток EP и доступность подарка.',not_found:'Подарок не найден.'})[err.message]||'Нет ответа. Обновите данные перед повтором.');
}
function style(b,p,t=0){
 return '--base:'+colors[b]+';--pattern:url('+symbols[p]+'.png);--gem:'+grades[t];
}
function controls(){
 $('nav').innerHTML=['Магазин','Маркет','Мои','Коллекции'].map((t,i)=>{
 const k=['list','market','mine','sets'][i];return btn('tab:'+k,t,tab===k?'on':'');
 }).join('');
 const catalog=tab==='list';
 const select=(k,label,list)=>'<label>'+label+'<select id="'+k+'"><option value="">Все</option>'+list.map(option).join('')+'</select></label>';
 const number=(k,title)=>'<label>'+title+'<input id="'+k+'" type="number" min="0" inputmode="numeric"></label>';
 $('#sort').hidden=tab==='sets';
 $('#sort').querySelector('[value=rare]').disabled=catalog;
 if(catalog&&$('#sort').value==='rare')$('#sort').value='number';
 $('#options').innerHTML=tab==='sets'?'':'<input id="q" type="search" placeholder="Поиск по названию" aria-label="Поиск"><details><summary>Фильтры</summary><div class="filters">'+
 select('c','Коллекция',wallet.collections)+select('state','Доступность',catalog?['Открытые','Закрытые']:['В продаже','Не продаются'])+
 number('min','От EP')+number('max','До EP')+
 (catalog?'':select('model','Модель',wallet.models)+select('ground','Фон',wallet.grounds)+select('motif','Узор',wallet.motifs)+select('tier','Редкость',wallet.tiers)+number('serial','Серийный номер'))+btn('reset','Сбросить')+'</div></details>';
 if(tab==='mine')$('#options').insertAdjacentHTML('beforeend','<p>Мой номер EyeGram · №'+wallet.uid+'</p>');
 if(tab==='mine'&&wallet.owner)$('#options').insertAdjacentHTML('beforeend','<label>Бейдж владельца <select id="badge">'+['Авто','Админ','Модератор','Разработчик','Поддержка','Ранний участник','Участник'].map(option).join('')+'</select></label>');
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
 $('#count').textContent='Загрузка…';$('#pages').innerHTML='';$('#grid').innerHTML='';
 if(tab==='sets'){
 $('#count').textContent='Тираж коллекций';
 $('#grid').innerHTML=wallet.collections.map((name,i)=>'<button data-a="set:'+i+'" class="art edition card" style="'+style([14,2,5,7,6][i],i)+'"><img alt="" src="'+[53,11,22,81,92][i]+'.png"><small>'+name+'</small><b>'+fmt(wallet.counts[i])+' / '+fmt(wallet.supply)+'</b></button>').join('');
 return;
 }
 try{
 const f=filters(),sort=$('#sort').value;
 const {rows,total}=tab==='list'?catalog(f,sort):await api({action:tab,filters:f,sort,offset});
 if(ticket!==version)return;
 if(!rows.length&&offset){offset=0;return refresh();}
 $('#count').textContent=total?'Найдено '+fmt(total):'Ничего не найдено';
 $('#grid').innerHTML=rows.map(card).join('');
 $('#pages').innerHTML=(offset?btn('prev','Назад'):'')+btn('reload','Обновить')+(offset+24<total?btn('next','Далее'):'');
 }catch(e){if(version===ticket){fail(e);$('#count').textContent='Ошибка загрузки';$('#pages').innerHTML=btn('reload','Повторить');}}
}
async function load(){
 wallet=await api({action:'list'});
 $('#balance').textContent=ep(wallet.balance);
}
async function start(initial=0){
 const grain=document.createElement('canvas');grain.width=grain.height=96;
 const ctx=grain.getContext('2d'),noise=ctx.createImageData(96,96);
 for(let i=0;i<noise.data.length;i+=4)noise.data[i+3]=Math.floor(Math.random()*255);
 ctx.putImageData(noise,0,0);
 document.documentElement.style.setProperty('--grain','url('+grain.toDataURL()+')');
 try{await load();controls();await refresh();if(initial)await openGift(initial);}
 catch(e){fail(e);$('#pages').innerHTML=btn('restart','Обновить');}
}
function renderHistory(rows){
 return rows.map(h=>'<p>'+new Date(h.stamp*1000).toLocaleString('ru-RU')+' · '+verbs[h.kind]+'<br>'+(h.sender&&h.sender!==h.recipient?'№'+h.sender+' → ':'')+'№'+h.recipient+(h.amount?' · '+ep(h.amount):'')+'</p>').join('')+
 (rows.length===30&&rows[29].rev?btn('more','Ранее'):'');
}
async function openGift(n){
 const data=await api({action:'detail',serial:n});
 show(wallet.items[data.item.id-1],data.item,data.history);
}
function show(g,r=null,log=[]){
 selected=g;detail=r;
 const m=r?.model??preview,b=r?.ground??[14,2,5,7,6][g.c],p=r?.motif??g.c;
 const mine=r?.holder===wallet.uid,price=r?.price;
 const effect=g.id===1?'ember':g.id===2||g.id===48?'flame':g.c===1?'eye':g.c===2?'chip':'metal';
 const info=r?row('Владелец','EyeGram №'+r.holder)+row('Модель',wallet.models[m]+' '+pct(r.chances[0]))+
 row('Узор',wallet.motifs[p]+' '+pct(r.chances[2]))+row('Фон',wallet.grounds[b]+' '+pct(r.chances[1]))+
 row('Редкость',wallet.tiers[r.tier])+row('Выпущен',new Date(r.created*1000).toLocaleDateString('ru-RU')):
 row('Модели',wallet.models.map((name,i)=>name+' '+pct(g.weights[0][i])).join(' · '))+row('Доступ',gates[g.gate]);
 let actions='';
 if(!r){
 actions+=btn('variant','Показать '+wallet.models[1-m]);
 if(available(g,m))actions+=btn('mint',g.cost?'Купить за '+ep(g.cost):'Получить','primary');
 if(g.serial)actions+=btn('detail:'+g.serial,'Мой экземпляр');
 }else if(mine){
 if(g.allowed){
 actions+=wallet.gift?.serial===r.serial?btn('remove','Убрать из профиля'):btn('wear','В профиль','primary');
 actions+=price?btn('reprice','Изменить цену')+btn('cancel','Снять с продажи'):btn('sell','Выставить на продажу')+btn('transfer','Передать');
 }
 }else if(price&&g.allowed)actions+=btn('buy','Купить за '+ep(price),'primary');
 $('#veil').hidden=false;document.body.style.overflow='hidden';
 $('article').innerHTML='<div class="hero art" style="'+style(b,p,r?.tier)+'"><div class="tools">'+btn('menu','⋯')+btn('back','×')+'</div><div class="object '+effect+'" style="--icon:url('+photo(g,m)+')"><img src="'+photo(g,m)+'" alt=""><div class="shine"></div></div><h2>'+g.name+' <span>'+(r?serial(r.serial):wallet.models[m])+'</span></h2><b>'+(r?(price?'В продаже · '+ep(price):'Не продаётся'):label(g,m))+'</b></div>'+
 '<section class="info"><div id="menu" hidden>'+btn('share','Поделиться')+btn('set:'+g.c,'К коллекции')+'</div><table>'+info+
 row('Коллекция',wallet.collections[g.c])+row('Тираж',fmt(wallet.counts[g.c])+' из '+fmt(wallet.supply))+row(r?'Цена':'Выпуск',r?(price?ep(price):'—'):label(g,m))+'</table><p>'+
 (r?'Проценты показывают шансы при обычном выпуске.':wallet.owner?'Владелец может выбрать модель. Узор и фон случайны.':'Предпросмотр. Модель, фон и узор выпадут случайно.')+
 (!g.allowed?' Требуется доступ «'+gates[g.gate]+'».':'')+'</p><div class="actions">'+actions+'</div>'+
 (r?'<details><summary>История операций</summary><div id="log">'+renderHistory(log)+'</div></details>':'')+'</section>';
 moreBefore=log[log.length-1]?.rev;
 $('article').scrollTop=0;
}
function hide(){
 $('#veil').hidden=true;$('#confirm').hidden=true;document.body.style.overflow='';
}
let intent;
function ask(action,title){
 const field=action==='transfer'?'Номер получателя EyeGram':action==='sell'||action==='reprice'?'Цена в EP (1–1 000 000)':'';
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
async function act(a,title){
 const [key,arg]=a.split(':'),n=Number(arg);
 switch(key){
 case 'close':case 'share':
 window.webkit.messageHandlers.vault.postMessage({seq:0,body:{action:key,text:key==='share'?'EyeGram · '+selected.name+(detail?' '+serial(detail.serial)+' · '+wallet.models[detail.model]+' · '+wallet.grounds[detail.ground]+' · '+wallet.motifs[detail.motif]:''):''}});return;
 case 'restart':return start();
 case 'back':return hide();
 case 'menu':$('#menu').hidden=!$('#menu').hidden;return;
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
 case 'reload':await load();return refresh();
 case 'next':case 'prev':offset+=key==='next'?24:-24;window.scrollTo(0,0);return refresh();
 case 'abort':$('#confirm').hidden=true;return;
 case 'accept':{
 const el=$('#amount');
 if(el){
 const value=Number(el.value);
 if(!Number.isSafeInteger(value)||value<1||intent.action!=='transfer'&&value>1000000){notify('Проверьте число');return;}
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
 case 'mint':case 'sell':case 'cancel':case 'transfer':case 'reprice':case 'buy':return ask(key,title);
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
 if(b)guarded(()=>act(b.dataset.a,b.textContent));
 else if(!busy&&e.target===$('#veil'))hide();
});
document.addEventListener('keydown',e=>{if(!busy&&e.key==='Escape'){if(!$('#confirm').hidden)$('#confirm').hidden=true;else hide();}});
document.addEventListener('input',e=>{
 if(e.target.matches('#options input')){clearTimeout(delay);delay=setTimeout(()=>{offset=0;refresh();},245);}
});
document.addEventListener('change',e=>{
 if(e.target.id==='badge')guarded(()=>commit({action:'badge',badge:badges[Number(e.target.value)]}));
 else if(e.target.matches('select')){offset=0;refresh();}
});
