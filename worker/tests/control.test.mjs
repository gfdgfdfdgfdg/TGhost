import test from 'node:test';
import assert from 'node:assert/strict';
import { D1,setup,call,owner,enroll } from './support.mjs';
import { readFileSync } from 'node:fs';
import { createHash, createHmac, randomBytes, randomUUID, pbkdf2Sync } from 'node:crypto';
import worker from '../src/worker.js';

test('installation identity cannot overwrite owner; forwarded IP/body IP never win',async()=>{
  const env=setup(),admin=await owner(env),device=await enroll(env,{phone:env.ADMIN_PHONE,ip:'127.0.0.1'});
  assert.equal(device.user.identity_verified,false);assert.equal(device.user.role,'user');
  assert.equal(device.user.last_ip,'2001:db8::123');assert.equal(device.user.city,'Moscow');
  const me=await call(env,'/api/admin/me',{token:admin});assert.notEqual(me.json.id,device.user.id);
  const spoof=await call(env,'/api/v2/heartbeat',{method:'POST',body:{phone:env.ADMIN_PHONE,telegram_id:'123456'}});
  assert.equal(spoof.status,401);
});
test('ban survives heartbeat and app credential remains usable for unban',async()=>{
  const env=setup(),admin=await owner(env),device=await enroll(env);
  const path='/api/admin/users/'+device.user.id+'/status';
  assert.equal((await call(env,path,{method:'PATCH',token:admin,body:{status:'banned',reason:'Test reason'}})).status,200);
  let r=await call(env,'/api/v2/heartbeat',{method:'POST',token:device.key,body:{}});
  assert.equal(r.json.policy.blocked,true);assert.equal(r.json.policy.user.ban_reason,'Test reason');
  await call(env,path,{method:'PATCH',token:admin,body:{status:'active'}});
  r=await call(env,'/api/v2/heartbeat',{method:'POST',token:device.key,body:{}});
  assert.equal(r.json.policy.blocked,false);assert.equal(r.json.policy.user.status,'active');
});
test('feature change persists, unknown patch is atomic, restricted does not ban entire app',async()=>{
  const env=setup(),admin=await owner(env),device=await enroll(env),base='/api/admin/users/'+device.user.id;
  let r=await call(env,base+'/features',{method:'PATCH',token:admin,body:{features:{'appearance.premium':false}}});
  assert.equal(r.status,200);assert.equal(r.json.policy.features['appearance.premium'],false);
  r=await call(env,base+'/features',{method:'PATCH',token:admin,body:{features:{'app.access':false,'unknown':true}}});
  assert.equal(r.status,409);
  const fresh=await call(env,base,{token:admin});
  assert.equal(fresh.json.policy.features['app.access'],true);assert.equal(fresh.json.policy.features['appearance.premium'],false);
  await call(env,base+'/status',{method:'PATCH',token:admin,body:{status:'restricted'}});
  r=await call(env,'/api/v2/heartbeat',{method:'POST',token:device.key,body:{}});
  assert.equal(r.json.policy.blocked,false);assert.equal(r.json.policy.user.status,'restricted');
  assert.equal((await call(env,base+'/features',{method:'PATCH',token:admin,body:{features:{'ghost.local_notes':false}}})).status,409);
});
test('device tokens cannot administer; expired administrator session fails on same UTC day',async()=>{
  const env=setup(),admin=await owner(env),device=await enroll(env);
  assert.equal((await call(env,'/api/admin/users',{token:device.key})).status,401);
  env.DB.sql.prepare("UPDATE sessions SET expires_at=?").run(new Date(Date.now()-60000).toISOString());
  assert.equal((await call(env,'/api/admin/me',{token:admin})).status,401);
});
test('expired ban and override restore access; no supplied IP accepted',async()=>{
  const env=setup(),device=await enroll(env),past=new Date(Date.now()-60000).toISOString();
  env.DB.sql.prepare("UPDATE users SET status='banned',ban_expires_at=? WHERE id=?").run(past,device.user.id);
  env.DB.sql.prepare("INSERT INTO user_feature_overrides(user_id,feature_key,enabled,expires_at) VALUES(?,'appearance.premium',0,?)").run(device.user.id,past);
  const r=await call(env,'/api/v2/heartbeat',{method:'POST',token:device.key,body:{ip:'198.51.100.1'},headers:{'X-Forwarded-For':'198.51.100.2'}});
  assert.equal(r.json.policy.blocked,false);assert.equal(r.json.policy.features['appearance.premium'],true);assert.equal(r.json.policy.user.last_ip,null);
});
test('enrollment retry keeps the same user; another secret cannot take over',async()=>{
  const env=setup(),device=await enroll(env);
  let r=await call(env,'/api/v2/installations',{method:'POST',body:device.body});
  assert.equal(r.json.policy.user.id,device.user.id);
  r=await call(env,'/api/v2/installations',{method:'POST',body:{...device.body,installation_token:randomBytes(32).toString('hex')}});
  assert.equal(r.status,409);
});
test('search includes reported identity and display name; bad expiry leaves status unchanged',async()=>{
  const env=setup(),admin=await owner(env),device=await enroll(env);
  assert.equal((await call(env,'/api/admin/users?q=Alice',{token:admin})).json.users.length,1);
  assert.equal((await call(env,'/api/admin/users?q=123456',{token:admin})).json.users.length,1);
  const r=await call(env,'/api/admin/users/'+device.user.id+'/status',{method:'PATCH',token:admin,body:{status:'banned',expires_at:'invalid'}});
  assert.equal(r.status,400);assert.equal((await call(env,'/api/admin/users/'+device.user.id,{token:admin})).json.user.status,'active');
});

test('114 registration, refreshed handle, secure admin linking and server metadata',async()=>{
  const env=setup(),admin=await owner(env);
  const friend=await enroll(env,{username:'first'});
  const link=key=>call(env,'/api/admin/link-installation',{method:'POST',token:admin,body:{installation_token:key}});
  assert.equal((await link(friend.key)).status,403);
  const mine=await enroll(env,{phone:env.ADMIN_PHONE,username:'adminhandle',telegram_id:'7654321'});
  assert.equal((await link(mine.key)).status,200);
  const me=(await call(env,'/api/admin/me',{token:admin})).json;
  assert.equal(me.username,'adminhandle');
  assert.equal(me.last_ip,'2001:db8::123');
  assert.equal(me.identity_verified,false);
  const post=body=>call(env,'/api/v2/installations',{method:'POST',body});
  assert.equal((await post({...friend.body,username:'second'})).status,200);
  assert.equal((await post({...friend.body,telegram_id:'7654321'})).status,409);
  const rows=(await call(env,'/api/admin/users?q=second',{token:admin})).json.users;
  assert.equal(rows.length,1);
  assert.equal(rows[0].id,friend.user.id);
  assert.equal(rows[0].features['app.access'],true);
});

test('114 iOS uppercase keys, cookie login and device discovery end to end',async()=>{
  const env=setup();
  const admin=await owner(env);
  const headers={'X-EyeGram-Client':'eyegram-ios-114'};
  const body={installation_id:randomUUID().toUpperCase(), installation_token:(randomUUID()+randomUUID()).replaceAll('-','').toUpperCase(),
    phone:'+15555551234',telegram_id:'123450987',display_name:'Новый друг',username:'my_friend',platform:'ios',app_version:'13.0',build:'114'};
  const register=()=>call(env,'/api/v2/installations',{method:'POST',body,headers});
  const first=await register();
  assert.equal(first.status,200);
  const id=first.json.policy.user.id;
  assert.equal((await register()).json.policy.user.id,id);
  const list=async q=> {
    const result=await call(env,'/api/admin/users?q='+encodeURIComponent(q),{headers:{...headers,Cookie:'eyegram_admin='+admin}});
    assert.equal(result.status,200);
    return result.json.users;
  };
  for(const q of ['','@my_friend','+1 (555) 555-1234','123450987','Новый','№'+id,String(id)])
    assert.equal((await list(q)).filter(u=>u.id===id).length,1);
  assert.equal((await list('№'+id)).length,1);
  assert.equal((await list('№'+id))[0].app_build,'114');
  assert.equal((await list('myXfriend')).length,0);
});
test('profile without public name is visible and identifiable by receipt',async()=>{
  const env=setup(),token=await owner(env),d=await enroll(env,{username:'',display_name:''});
  const r=await call(env,'/api/admin/users?q='+encodeURIComponent('№'+d.user.id),{token});
  assert.equal(r.json.users[0].display_name,'EyeGram №'+d.user.id);
});

test('role grant, delegated login, restriction, unblock and revocation on real routes', async()=>{
  const env=setup(), token=await owner(env), d=await enroll(env), path='/api/admin/users/'+d.user.id;
  const password=randomBytes(15).toString('hex');
  const patch=(key,body)=>call(env,path+'/'+key,{token,method:'PATCH',body});
  const poll=async()=> (await call(env,'/api/v2/heartbeat',{method:'POST',token:d.key,body:{build:'116'}})).json.policy;
  const login=()=>call(env,'/api/admin/login',{method:'POST',body:{installation_token:d.key,password}});
  assert.equal((await patch('status',{status:'banned'})).status,200);
  assert.equal((await poll()).blocked,true);
  assert.equal((await patch('role',{role:'admin',password})).json.error,'restore_access_first');
  await patch('status',{status:'active'});
  assert.equal((await patch('role',{role:'admin',password})).status,200);
  assert.equal((await poll()).user.role,'admin');
  const session=await login();
  assert.equal(session.status,200);
  const me=()=>call(env,'/api/admin/me',{token:session.json.token});
  assert.equal((await me()).status,200);
  await patch('status',{status:'restricted'});
  const p=await poll();
  assert.equal(p.blocked,false);
  for(const k of ['ghost.deleted_messages','appearance.premium'])assert.equal(p.features[k],false);
  assert.equal((await me()).status,401);
  assert.equal((await login()).status,401);
  await patch('status',{status:'active'});
  await patch('features',{features:{'app.access':false}});
  assert.equal((await poll()).blocked,true);
  assert.equal((await login()).status,401);
  await patch('features',{features:{'app.access':true}});
  assert.equal((await login()).status,200);
  await patch('role',{role:'user'});
  assert.equal((await login()).status,401);
  assert.equal((await poll()).user.role,'user');
});

test('phone-free grant requires both the assigned device and the separate password',async()=>{
  const env=setup(),token=await owner(env);
  const device=await enroll(env,{phone:'',telegram_id:'',display_name:''});
  const other=await enroll(env,{phone:env.ADMIN_PHONE});
  const password=randomBytes(16).toString('hex');
  const grant=(role,p=password)=>call(env,'/api/admin/users/'+device.user.id+'/role',{method:'PATCH',token,body:{role,password:p}});
  const login=(key,p=password)=>call(env,'/api/admin/login',{method:'POST',body:{installation_token:key,password:p}});
  assert.equal((await grant('admin','short')).json.error,'invalid_admin_password');
  assert.equal((await grant('admin')).status,200);
  assert.equal((await login(other.key)).status,401);
  assert.equal((await login(device.key,'incorrect')).status,401);
  const active=await login(device.key);
  assert.equal(active.status,200);
  assert.equal(active.json.is_owner,false);
  assert.equal(active.json.user.phone,null);
  const asAdmin=active.json.token;
  assert.equal((await call(env,'/api/admin/users/'+other.user.id+'/role',{method:'PATCH',token:asAdmin,body:{role:'admin',password}})).status,403);
  assert.equal((await grant('user')).status,200);
  assert.equal((await call(env,'/api/admin/me',{token:asAdmin})).status,401);
  assert.equal((await login(device.key)).status,401);
});
test('reported contact never becomes an administrator login identifier',async()=>{
  const env=setup(),token=await owner(env),device=await enroll(env);
  const password=randomBytes(16).toString('hex');
  const grant=await call(env,'/api/admin/users/'+device.user.id+'/role',{method:'PATCH',token,body:{role:'moderator',password}});
  assert.equal(grant.status,200);
  assert.equal(grant.json.user.phone,null);
  assert.equal((await call(env,'/api/admin/login',{method:'POST',body:{phone:device.body.phone,password}})).status,401);
  const session=await call(env,'/api/admin/login',{method:'POST',body:{installation_token:device.key,password}});
  assert.equal(session.status,200);
  assert.equal(session.json.user.role,'moderator');
});
test('anonymous registration accepts later partial fields and rejects mismatches without data loss',async()=>{
  const env=setup(),d=await enroll(env,{phone:'',telegram_id:'',display_name:''});
  const send=fields=>call(env,'/api/v2/installations',{method:'POST',body:{installation_id:d.id,installation_token:d.key,...fields}});
  const first=await send({telegram_id:'9007199254740993'});
  assert.equal(first.json.policy.user.reported_telegram_id,'9007199254740993');
  assert.equal(first.json.policy.user.identity_verified,false);
  await send({phone:'+1 (555) 555-1234'});
  await send({username:'alice'});
  assert.equal((await send({telegram_id:'888',username:'other'})).status,409);
  const u=(await send({phone:'',display_name:'Alice'})).json.policy.user;
  assert.equal(u.reported_phone,'+15555551234');
  assert.equal(u.username,'alice');
  assert.equal(u.id,d.user.id);
  assert.equal(u.reported_telegram_id,'9007199254740993');
});
test('a second installation ID cannot reuse a token or leave an orphan',async()=>{
  const env=setup(),device=await enroll(env);
  const result=await call(env,'/api/v2/installations',{method:'POST',body:{...device.body,installation_id:randomUUID()}});
  assert.equal(result.status,409);
  assert.equal(env.DB.sql.prepare('SELECT count(*) AS n FROM users').get().n,1);
});

test('missing phones do not allow an administrator to attach a different anonymous installation',async()=>{
  const env=setup(),ownerToken=await owner(env),a=await enroll(env,{phone:''}),b=await enroll(env,{phone:''});
  const password=randomBytes(16).toString('hex');
  const promote=await call(env,'/api/admin/users/'+a.user.id+'/role',{method:'PATCH',token:ownerToken,body:{role:'admin',password}});
  assert.equal(promote.status,200);
  const {json:{token}}=await call(env,'/api/admin/login',{method:'POST',body:{installation_token:a.key,password}});
  const link=installation_token=>call(env,'/api/admin/link-installation',{method:'POST',body:{installation_token},token});
  assert.equal((await link(a.key)).status,200);
  assert.equal((await link(b.key)).status,403);
  const heartbeat=await call(env,'/api/v2/heartbeat',{method:'POST',token:b.key,body:{}});
  assert.equal(heartbeat.json.policy.user.role,'user');
  delete env.ADMIN_PHONE;
  assert.equal((await call(env,'/api/admin/me',{token})).json.is_owner,false);
  assert.equal((await call(env,'/api/admin/users/'+b.user.id+'/role',{method:'PATCH',token,body:{role:'admin',password}})).status,403);
});
test('role grant requires a reachable account and does not silently grant rights to duplicate installations',async()=>{
  const env=setup(),token=await owner(env),a=await enroll(env),b=await enroll(env);
  const password=randomBytes(16).toString('hex');
  const promote=id=>call(env,'/api/admin/users/'+id+'/role',{method:'PATCH',token,body:{role:'admin',password}});
  const orphan=env.DB.sql.prepare("INSERT INTO users(display_name) VALUES('legacy')").run().lastInsertRowid;
  assert.equal((await promote(orphan)).json.error,'installation_required');
  assert.equal((await promote(a.user.id)).status,200);
  assert.equal((await call(env,'/api/admin/login',{method:'POST',body:{installation_token:b.key,password}})).status,401);
  assert.equal((await call(env,'/api/admin/login',{method:'POST',body:{installation_token:a.key,password}})).status,200);
});
test('profile changes and missing profile fields never erase bans',async()=>{
  const env=setup(),token=await owner(env),a=await enroll(env,{phone:'',telegram_id:''});
  await call(env,'/api/admin/users/'+a.user.id+'/status',{method:'PATCH',token,body:{status:'banned'}});
  const r=await call(env,'/api/v2/installations',{method:'POST',body:{...a.body,telegram_id:'654321',phone:'+15555555555'}});
  assert.equal(r.json.policy.blocked,true);
  assert.equal(r.json.policy.user.id,a.user.id);
  assert.equal(r.json.policy.user.reported_telegram_id,'654321');
  assert.equal(r.json.policy.user.reported_phone,'+15555555555');
});

test('admin list action availability matches server authorization and protects owner',async()=>{
  const env=setup(),token=await owner(env),device=await enroll(env),peer=await enroll(env,{phone:''});
  const list=async credential=>(await call(env,'/api/admin/users',{token:credential})).json.users;
  const initial=await list(token);
  const self=initial.find(x=>x.role==='admin');
  assert.equal(self.can_change_role,false);
  assert.equal(self.can_change_features,false);
  assert.equal(initial.find(x=>x.id===device.user.id).can_change_role,true);
  const password=randomBytes(16).toString('hex');
  await call(env,'/api/admin/users/'+device.user.id+'/role',{method:'PATCH',token,body:{role:'moderator',password}});
  const session=await call(env,'/api/admin/login',{method:'POST',body:{installation_token:device.key,password}});
  const rows=await list(session.json.token);
  const subject=rows.find(x=>x.id===peer.user.id);
  assert.equal(subject.can_change_status,true);
  assert.equal(subject.can_change_role,false);
  assert.equal(subject.can_change_features,false);
  assert.equal(rows.find(x=>x.id===self.id).can_change_status,false);
});

test('logout revokes both admin credentials and tolerates malformed cookies',async()=>{
  const env=setup(),a=await owner(env),b=await owner(env);
  assert.equal((await call(env,'/api/admin/logout',{method:'POST',token:a,headers:{Cookie:'eyegram_admin='+b}})).status,200);
  for(const token of [a,b]) assert.equal((await call(env,'/api/admin/me',{token})).status,401);
  assert.equal((await call(env,'/api/admin/me',{headers:{Cookie:'eyegram_admin=%GG'}})).status,401);
});
test('invalid bodies and foreign origins fail closed',async()=>{
  const env=setup();
  for(const body of [null,[],true]) assert.equal((await call(env,'/api/admin/login',{method:'POST',body})).status,401);
  assert.equal((await call(env,'/api/admin/logout',{method:'POST',headers:{Origin:'https://different.test'}})).status,403);
});
function signed(env,fields={}){
  const body={id:987654,auth_date:Math.floor(Date.now()/1000),first_name:'Alice',...fields};
  const secret=createHash('sha256').update(env.TELEGRAM_BOT_TOKEN).digest();
  body.hash=createHmac('sha256',secret).update(Object.keys(body).sort().map(k=>k+'='+body[k]).join('\n')).digest('hex');
  return body;
}
test('signed web login validates identity, freshness, signature and single use',async()=>{
  const env=setup();env.TELEGRAM_BOT_TOKEN=randomBytes(32).toString('hex');
  const login=body=>call(env,'/api/auth/telegram',{method:'POST',body});
  const body=signed(env);
  for(const bad of [signed(env,{id:0}),signed(env,{auth_date:body.auth_date+100}),signed(env,{auth_date:body.auth_date-500}),{...body,id:123}])
    assert.equal((await login(bad)).status,401);
  const result=await login(body);assert.equal(result.status,200);
  assert.equal((await login({...body,hash:body.hash.toUpperCase()})).status,401);
  const token=result.json.token;
  await call(env,'/api/admin/logout',{method:'POST',token});
  assert.equal((await call(env,'/api/v1/policy',{token})).status,200);
  const admin=await owner(env);
  const r=await call(env,'/api/admin/users/'+result.json.user.id+'/features',{method:'PATCH',token:admin,body:{features:{'app.access':false}}});
  assert.equal(r.status,200);
  assert.equal((await call(env,'/api/v1/policy',{token})).status,403);
  assert.equal((await login(signed(env,{username:'alice'}))).status,403);
});
test('expired restriction is cleared consistently in detail, list and heartbeat',async()=>{
  const env=setup(),token=await owner(env),d=await enroll(env);
  env.DB.sql.prepare("UPDATE users SET status='restricted',ban_reason='old',ban_expires_at=? WHERE id=?").run(new Date(Date.now()-1000).toISOString(),d.user.id);
  const list=await call(env,'/api/admin/users?q=Alice',{token});
  const detail=await call(env,'/api/admin/users/'+d.user.id,{token});
  const ping=await call(env,'/api/v2/heartbeat',{method:'POST',token:d.key,body:{}});
  for(const u of [list.json.users[0],detail.json.user,ping.json.policy.user]){
    assert.equal(u.status,'active');assert.equal(u.ban_reason,null);
  }
  assert.deepEqual(list.json.users[0].features,ping.json.policy.features);
});
test('owner link returns canonical receipt and retires source row',async()=>{
  const env=setup(),token=await owner(env),d=await enroll(env,{phone:env.ADMIN_PHONE});
  const link=await call(env,'/api/admin/link-installation',{method:'POST',token,body:{installation_token:d.key}});
  const ping=await call(env,'/api/v2/heartbeat',{method:'POST',token:d.key,body:{}});
  assert.equal(link.json.user_id,ping.json.policy.user.id);
  assert.notEqual(link.json.user_id,d.user.id);
  assert.equal((await call(env,'/api/admin/users',{token})).json.users.length,1);
  assert.equal((await call(env,'/api/admin/users/'+d.user.id,{token})).status,404);
});
test('admin pagination continues after row 200',async()=>{
  const env=setup(),token=await owner(env);
  for(let i=0;i<201;i++) env.DB.sql.prepare('INSERT INTO users(display_name) VALUES(?)').run('Page'+i);
  const page=n=>call(env,'/api/admin/users?q=Page&offset='+n,{token});
  const a=(await page(0)).json,b=(await page(200)).json;
  assert.equal(a.truncated,true);assert.equal(b.truncated,false);
  assert.equal(new Set([...a.users,...b.users].map(x=>x.id)).size,201);
  assert.equal((await page(-1)).status,400);
});
test('web panel script parses and renders untrusted fields as text',async()=>{
  const page=await worker.fetch(new Request('https://control.test/admin'),setup());
  const html=await page.text();
  assert.equal(page.headers.get('cache-control'),'no-store');
  assert.doesNotThrow(()=>new Function(html.split('<script>')[1].split('</script>')[0]));
  assert.doesNotMatch(html,/innerHTML|�/);
  assert.match(html,/data.supported_features/);
});

test('web panel reads real flags, patches one value and reconciles against detail',async()=>{
  const env=setup(),token=await owner(env),d=await enroll(env);
  const html=await (await worker.fetch(new Request('https://control.test/admin'),env)).text();
  const node=()=>({children:[],append(el){this.children.push(el)},replaceChildren(){this.children=[]},reset(){}});
  const elements=new Map(),document={body:{},createElement:node,querySelector(key){
    if(!elements.has(key))elements.set(key,node());
    return elements.get(key);
  }};
  const calls=[];
  const fetch=async(path,opts)=>{
    calls.push([path,opts.method]);
    return worker.fetch(new Request('https://control.test'+path,{...opts,headers:{...opts.headers,Authorization:'Bearer '+token}}),env);
  };
  const script=html.split('<script>')[1].split('</script>')[0];
  await new Function('document','fetch','confirm',script.replace('run(async()=>{login.hidden=false','return run(async()=>{login.hidden=false'))(document,fetch,()=>true);
  const card=()=>elements.get('main').children.find(x=>x.children[0]?.textContent.includes('Alice'));
  const access=()=>card().children.at(-1).children[0];
  assert.equal(access().textContent,'Приложение · вкл');
  await access().onclick();
  assert.equal(access().textContent,'Приложение · выкл');
  assert.equal(calls.filter(x=>x[1]==='PATCH').length,1);
  assert.ok(calls.some(([path])=>path==='/api/admin/users/'+d.user.id));
  assert.match(elements.get('output').textContent,/Подтверждено/);
  const ping=await call(env,'/api/v2/heartbeat',{method:'POST',token:d.key,body:{}});
  assert.equal(ping.json.policy.blocked,true);
});

test('admin login throttles normalized phones across IPs, expires and clears after success',async()=>{
  const env=setup();
  const login=(password,i)=>call(env,'/api/admin/login',{method:'POST',body:{phone:i%2?env.ADMIN_PHONE:env.ADMIN_PHONE.replace('+1','+1 '),password},headers:{'CF-Connecting-IP':'192.0.2.'+i}});
  const batch=await Promise.all(Array.from({length:6},(_,i)=>login('wrong',i+1)));
  assert.equal(batch.filter(x=>x.status===401).length,5);
  assert.equal(batch.filter(x=>x.status===429).length,1);
  const locked=await login(env.password,9);
  assert.equal(locked.status,429);
  assert.ok(locked.json.retry_after>0 && locked.json.retry_after<=300);
  env.DB.sql.exec('UPDATE admin_login_limits SET expires=0');
  assert.equal((await login(env.password,10)).status,200);
  assert.equal(env.DB.sql.prepare('SELECT COUNT(*) AS n FROM admin_login_limits').get().n,1);
});
test('device throttle isolates installations and never persists plaintext',async()=>{
  const env=setup(),d=await enroll(env),other=await enroll(env);
  const login=installation_token=>call(env,'/api/admin/login',{method:'POST',body:{installation_token,password:'wrong'}});
  await Promise.all(Array.from({length:5},()=>login(d.key)));
  assert.equal((await login(d.key)).status,429);
  assert.equal((await login(other.key)).status,401);
  assert.ok(env.DB.sql.prepare('SELECT bucket FROM admin_login_limits').all().every(x=>x.bucket!==d.key && x.bucket!==other.key));
});
test('IP ceiling survives account rotation and reports Retry-After',async()=>{
  const env=setup();
  const request=i=>worker.fetch(new Request('https://control.test/api/admin/login',{method:'POST',headers:{'CF-Connecting-IP':'192.0.2.42'},body:JSON.stringify({phone:'+15550000'+String(100+i)})}),env);
  for(let i=0;i<30;i++) assert.equal((await request(i)).status,401);
  const response=await request(30);
  assert.equal(response.status,429);
  assert.equal(Number(response.headers.get('Retry-After')),(await response.json()).retry_after);
});

test('owner menu follows authenticated installation link, never a reported number',async()=>{
  const env=setup(),token=await owner(env);
  const mine=await enroll(env,{phone:env.ADMIN_PHONE});
  const peer=await enroll(env,{phone:env.ADMIN_PHONE});
  const ping=d=>call(env,'/api/v2/heartbeat',{method:'POST',token:d.key,body:{}});
  assert.equal((await ping(mine)).json.owner_login,false);
  assert.equal((await call(env,'/api/admin/link-installation',{method:'POST',token,body:{installation_token:mine.key}})).status,200);
  assert.equal((await ping(mine)).json.owner_login,true);
  assert.equal((await ping(peer)).json.owner_login,false);
});

test('iOS credential storage and owner fallback source invariants',()=>{
  const swift=['EyeGramAdminController.swift','EyeGramGifts.swift'].map(name=>readFileSync(new URL('../../migration/telegram-ios/'+name,import.meta.url),'utf8')).join('\n');
  assert.equal(swift.match(/EyeGramInstallation\.read\(/g)?.length,6);
  // The sixth caller is activity. It may read the current key but never enroll a device.
  const activity = swift.slice(swift.indexOf('fileprivate func activity('),swift.indexOf('@objc fileprivate func newVisitSession'));
  assert.match(activity,/guard isCurrent\(account\), !locked/);
  assert.match(activity,/EyeGramInstallation\.read\("EyeGram\.Installation\." \+ account, create: false\)\?\.token/);
  assert.doesNotMatch(activity,/create: true/);
  assert.doesNotMatch(swift,/defaults\.set\(token,|UserDefaults\.standard\.set\(token,/);
  assert.match(swift,/kSecAttrAccessibleWhenUnlockedThisDeviceOnly/);
  assert.match(swift,/SecItemAdd[^]*?\(status, value\) = lookup\(\)[^]*?guard value == candidate[^]*?removeObject\(forKey: oldKey\)/);
  assert.match(swift,/id: "eyegram.owner.login", section: GGMenuSectionID\("eyegram.sync"\)/);
  assert.match(swift,/let visible = elevated \|\| \(full && defaults.bool\(forKey: ownerKey\)\)/);
});

const markKey=id=>createHash('sha256').update('EyeGram.profile.v1:'+id).digest('hex');
const lookup=(env,token,key)=>call(env,'/api/v2/badges/read',{method:'POST',token,body:{key}});
test('automatic marks on enrollment and heartbeat, server roles only',async()=>{
  const env=setup(), key=markKey('123456'), a=await enroll(env), b=await enroll(env,{badge_key:key,role:'admin'});
  const read=async()=> (await lookup(env,a.key,key)).json;
  assert.deepEqual(await read(),{badge:'member'});
  const change=(role,status)=>env.DB.sql.prepare('UPDATE users SET role=?,status=? WHERE id=?').run(role,status,b.user.id);
  change('admin','active');assert.deepEqual(await read(),{badge:'admin',premium:true,style:'plain'});
  change('user','active');assert.deepEqual(await read(),{badge:'member'});
  change('admin','banned');assert.deepEqual(await read(),{badge:null});
  assert.equal((await lookup(env,b.key,key)).status,403);
});
test('existing installations publish marks without profile synchronization',async()=>{
  const env=setup(), key=markKey('789'), a=await enroll(env,{telegram_id:''});
  assert.deepEqual((await lookup(env,a.key,key)).json,{badge:null});
  const beat=badge_key=>call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{badge_key}});
  await beat(key);await beat(markKey('other'));
  assert.deepEqual((await lookup(env,a.key,key)).json,{badge:'member'});
  assert.deepEqual((await lookup(env,a.key,markKey('other'))).json,{badge:null});
  env.DB.sql.exec('UPDATE profile_marks SET seen=0');
  assert.deepEqual((await lookup(env,a.key,key)).json,{badge:null});
  await beat(key);assert.deepEqual((await lookup(env,a.key,key)).json,{badge:'member'});
});
test('marks require installation and hashed key',async()=>{
  const env=setup(), a=await enroll(env);
  assert.equal((await lookup(env,null,markKey('1'))).status,401);
  assert.equal((await lookup(env,a.key,'123456')).status,400);
});

test('premium styles controlled by server, removal and hiding',async()=>{
  const env=setup(),token=await owner(env),key=markKey('765');
  const a=await enroll(env,{badge_key:key,profile_style:'aurora',premium:true});
  const read=async()=> (await lookup(env,a.key,key)).json;
  const grant=enabled=>call(env,'/api/admin/users/'+a.user.id+'/features',{token,method:'PATCH',body:{features:{'eyegram.premium':enabled}}});
  assert.deepEqual(await read(),{badge:'member'});
  assert.equal((await grant(true)).status,200);
  assert.deepEqual(await read(),{badge:'member',premium:true,style:'aurora'});
  await grant(false);assert.deepEqual(await read(),{badge:'member'});
  await call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{badge_hidden:true,badge_key:key}});
  assert.deepEqual(await read(),{badge:null});
});
test('activity, announcements and version delivered through heartbeat',async()=>{
  const env=setup(), token=await owner(env),a=await enroll(env);
  const url='/api/admin/overview';
  assert.equal((await call(env,url)).status,401);
  const notice={text:'Update',build:119};
  assert.equal((await call(env,url,{token,method:'PATCH',body:notice})).status,200);
  assert.equal((await call(env,url,{token,method:'PATCH',body:{...notice,build:-1}})).status,400);
  assert.deepEqual((await call(env,url,{token})).json.stats,{total:1,day:1,week:1,month:1});
  const res=await call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{}});
  assert.deepEqual(res.json.notice,notice);
});
test('owner can assign profile marks without granting privileges', async()=>{
  const env=setup(), token=await owner(env), key=markKey('155');
  const a=await enroll(env,{badge_key:key});
  for (const type of ['early','developer']) {
    const res=await call(env,'/api/admin/users/'+a.user.id+'/features',{method:'PATCH',token,body:{features:{['badge.'+type]:true}}});
    assert.equal(res.status,200);
    assert.deepEqual((await lookup(env,a.key,key)).json,{badge:type});
    assert.equal(res.json.policy.user.role,'user');
  }
});
test('119 delegated admin controls peers, revokes sessions, protects owner and self',async()=>{
 const env=setup(),root=await owner(env),a=await enroll(env),b=await enroll(env),u=await enroll(env);
 const patch=(token,id,route,body)=>call(env,'/api/admin/users/'+id+'/'+route,{method:'PATCH',token,body});
 const password=randomBytes(16).toString('hex');
 async function elevate(d){
   assert.equal((await patch(root,d.user.id,'role',{role:'admin',password})).status,200);
   return (await call(env,'/api/admin/login',{method:'POST',body:{installation_token:d.key,password}})).json.token;
 }
 const x=await elevate(a),y=await elevate(b);
 const list=(await call(env,'/api/admin/users',{token:x})).json.users;
 const peer=list.find(r=>r.id===b.user.id);
 assert.equal(peer.can_change_role,true);
 assert.equal(peer.can_assign_role,false);
 assert.equal(peer.can_change_status,true);
 assert.equal(peer.features['eyegram.premium'],true);
 assert.equal(list.find(r=>r.id===u.user.id).can_change_features,true);
 for(const target of [list.find(r=>r.protection==='owner').id,a.user.id]){
   for(const [path,body] of [['status',{status:'banned'}],['features',{features:{'app.access':false}}],['role',{role:'user'}]])
     assert.equal((await patch(x,target,path,body)).status,403);
 }
 const feature=(id,k,v)=>patch(x,id,'features',{features:{[k]:v}});
 for(const id of [u.user.id,b.user.id]){
   assert.equal((await feature(id,'eyegram.premium',false)).json.policy.features['eyegram.premium'],false);
   assert.equal((await feature(id,'app.access',false)).json.policy.blocked,true);
   assert.equal((await feature(id,'eyegram.premium',true)).json.user.configured_features['eyegram.premium'],true);
   assert.equal((await feature(id,'app.access',true)).json.policy.features['eyegram.premium'],true);
   assert.equal((await patch(x,id,'status',{status:'restricted'})).status,200);
   assert.equal((await patch(x,id,'status',{status:'active'})).status,200);
 }
 assert.equal((await call(env,'/api/admin/me',{token:y})).status,401);
 const fresh=await elevate(b);
 assert.equal((await patch(x,b.user.id,'role',{role:'user'})).status,200);
 assert.equal((await call(env,'/api/admin/me',{token:fresh})).status,401);
 assert.equal((await call(env,'/api/admin/login',{method:'POST',body:{installation_token:b.key,password}})).status,401);
});
test('119 delegated badges are exclusive, decorative and removable',async()=>{
 const env=setup(),root=await owner(env),a=await enroll(env),key=markKey('990'),b=await enroll(env,{badge_key:key});
 const password=randomBytes(16).toString('hex');
 await call(env,'/api/admin/users/'+a.user.id+'/role',{method:'PATCH',token:root,body:{role:'admin',password}});
 const token=(await call(env,'/api/admin/login',{method:'POST',body:{installation_token:a.key,password}})).json.token;
 const edit=features=>call(env,'/api/admin/users/'+b.user.id+'/features',{method:'PATCH',token,body:{features}});
 for(const k of ['developer','admin','moderator','support','early']){
   const r=await edit({['badge.'+k]:true});
   assert.equal(r.status,200);
   assert.equal(r.json.user.role,'user');
   assert.equal(Object.keys(r.json.user.features).filter(n=>n.startsWith('badge.')&&r.json.user.features[n]).length,1);
   assert.equal((await lookup(env,a.key,key)).json.badge,k);
 }
 assert.equal((await edit({'badge.admin':true,'badge.support':true})).status,400);
 await edit({'badge.early':false});
 assert.equal((await lookup(env,a.key,key)).json.badge,'member');
});
test('119 confirms stored profile and changes between two clients',async()=>{
 const env=setup(),key=markKey('778'),a=await enroll(env),v=await enroll(env),token=await owner(env);
 await call(env,'/api/admin/users/'+a.user.id+'/features',{method:'PATCH',token,body:{features:{'eyegram.premium':true,'badge.support':true}}});
 for(const style of ['aurora','ocean','sunset','plain']){
   const reply=await call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{badge_key:key,profile_style:style}});
   assert.deepEqual(reply.json.profile,{synced:true,hidden:false,style,badge:'support'});
   assert.deepEqual((await lookup(env,v.key,key)).json,{premium:true,badge:'support',style});
 }
 const conflict=await call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{badge_key:markKey('777'),profile_style:'plain'}});
 assert.equal(conflict.json.profile.synced,false);
});
const giftsAPI=(env,token,body={})=>call(env,'/api/v2/gifts',{token,method:'POST',body});
test('120 gifts: account rights, public profile, no double spending and hiding',async()=>{
 const env=setup(),key=markKey('234'),a=await enroll(env,{badge_key:key}),b=await enroll(env);
 const request=body=>giftsAPI(env,a.key,body);
 const inventory=(await request({})).json;
 assert.equal(inventory.items.length,50);
 assert.equal(new Set(inventory.items.map(g=>g.name)).size,50);
 assert.equal((await giftsAPI(env,null)).status,401);
 const equip=(id,cost)=>request({action:'equip',id,cost,owner:true});
 for(const id of [0,5,41,46,51])assert.equal((await equip(id,0)).status,403);
 assert.equal((await equip(2,0)).status,409);
 const first=(await equip(2,75)).json;
 assert.equal(first.balance,925);
 assert.equal(first.gift.id,2);
 assert.equal((await equip(2,75)).json.balance,925);
 assert.equal((await lookup(env,b.key,key)).json.gift.serial,first.gift.serial);
 assert.equal((await request({action:'badge',badge:'admin'})).status,403);
 assert.equal((await equip(39,965)).status,409);
 assert.equal((await request({action:'remove'})).json.gift,undefined);
 assert.equal((await lookup(env,b.key,key)).json.gift,undefined);
 await equip(1,0);
 await call(env,'/api/v2/heartbeat',{method:'POST',token:a.key,body:{badge_hidden:true}});
 assert.deepEqual((await lookup(env,b.key,key)).json,{badge:null});
});
test('120 owner has free access to every collectible and badge, decorative roles never grant access',async()=>{
 const env=setup(),token=await owner(env),a=await enroll(env,{phone:env.ADMIN_PHONE}),b=await enroll(env);
 const link=await call(env,'/api/admin/link-installation',{method:'POST',token,body:{installation_token:a.key}});
 assert.equal(link.status,200);
 const all=(await giftsAPI(env,a.key)).json;
 assert.equal(all.owner,true);
 for(const item of all.items){
   assert.ok(item.allowed);
   const r=await giftsAPI(env,a.key,{action:'equip',id:item.id,cost:0});
   assert.equal(r.json.gift.id,item.id);
   assert.equal(r.json.balance,1000);
 }
 for(const badge of ['admin','moderator','developer','early','support','member'])
   assert.equal((await giftsAPI(env,a.key,{action:'badge',badge})).json.badge,badge);
 await call(env,'/api/admin/users/'+b.user.id+'/features',{token,method:'PATCH',body:{features:{'badge.admin':true}}});
 assert.equal((await giftsAPI(env,b.key,{action:'equip',id:50,cost:0})).status,403);
});

test('120 client names correspond to all 50 collectible IDs',()=>{
  const text=readFileSync(new URL('../../migration/telegram-ios/EyeGramGifts.swift',import.meta.url),'utf8');
  const names=JSON.parse(text.split('static let names = ')[1].split(']')[0]+']');
  assert.equal(names.length,50);assert.equal(new Set(names).size,50);
});
test('120 role revocation removes equipped gated gifts for viewers',async()=>{
 const env=setup(),admin=await owner(env),key=markKey('654'),a=await enroll(env,{badge_key:key}),b=await enroll(env);
 const dev=value=>call(env,'/api/admin/users/'+a.user.id+'/features',{method:'PATCH',token:admin,body:{features:{'badge.developer':value}}});
 await dev(true);
 assert.equal((await giftsAPI(env,a.key,{action:'equip',id:41,cost:0})).status,200);
 assert.equal((await giftsAPI(env,a.key,{action:'current'})).json.gift.id,41);
 await dev(false);
 assert.equal((await lookup(env,b.key,key)).json.gift,undefined);
 assert.equal((await giftsAPI(env,a.key,{action:'current'})).json.gift,undefined);
});
test('market: concurrent buyers, payment, custody, replay, history and filters',async()=>{
 const env=setup(),a=await enroll(env),b=await enroll(env),c=await enroll(env);
 const req=(u,action,rest={})=>giftsAPI(env,u.key,{action,...rest});
 const mint={id:2,cost:75,nonce:'a'.repeat(32),model:100,ground:20};
 const {serial}=(await req(a,'mint',mint)).json;
 assert.ok(serial);
 assert.equal((await req(a,'mint',mint)).json.serial,serial);
 const item=async()=> (await req(a,'detail',{serial})).json.item;
 const first=await item();
 assert.ok(first.model<2&&first.ground<16);
 assert.equal((await req(a,'wear',{serial})).status,200);
 const listing={serial,rev:0,price:200};
 assert.equal((await req(c,'sell',listing)).status,403);
 assert.equal((await req(a,'sell',{...listing,price:-1})).status,409);
 assert.equal((await req(a,'sell',listing)).status,200);
 assert.equal((await req(a,'reprice',{serial,rev:1,price:350})).status,200);
 assert.equal((await req(b,'buy',{serial,rev:1,price:200})).status,409);
 assert.equal((await req(b,'buy',{serial,rev:2,price:3})).status,409);
 assert.equal((await req(a,'transfer',{serial,rev:2,to:c.user.id})).status,409);
 const filters={q:'lighter',c:0,serial,model:first.model,ground:first.ground,motif:first.motif,tier:first.tier,min:350,max:350};
 assert.equal((await req(b,'market',{filters})).json.total,1);
 assert.equal((await req(b,'market',{filters:{...filters,c:4}})).json.total,0);
 const sale={serial,rev:2,price:350};
 const results=await Promise.all([b,c].map(u=>req(u,'buy',sale)));
 assert.deepEqual(results.map(r=>r.status).sort(),[200,409]);
 const [winner,other]=results[0].status===200?[b,c]:[c,b];
 assert.equal((await req(other,'buy',sale)).status,409);
 assert.equal((await req(a,'list')).json.balance,1275);
 assert.equal((await req(a,'current')).json.gift,undefined);
 assert.equal((await req(winner,'list')).json.balance,650);
 assert.equal((await req(other,'list')).json.balance,1000);
 assert.equal((await req(winner,'transfer',{serial,rev:3,to:other.user.id})).status,200);
 assert.equal((await req(other,'mine')).json.rows[0].serial,serial);
 assert.equal((await req(other,'sell',{serial,rev:4,price:9999})).status,200);
 assert.equal((await req(a,'buy',{serial,rev:5,price:9999})).status,409);
 assert.equal((await req(other,'cancel',{serial,rev:5})).status,200);
 assert.equal((await req(a,'market')).json.total,0);
 const last=await item();
 assert.equal(last.holder,other.user.id);
 for(const k of ['model','motif','ground','score','tier','created'])assert.equal(first[k],last[k]);
 assert.deepEqual((await req(a,'detail',{serial})).json.history.map(x=>x.kind),['cancel','sell','send','buy','reprice','sell','mint']);
});
test('migration preserves paid amounts, serials and pinned gifts exactly once',async()=>{
 const env=setup();
 env.DB.sql.exec("INSERT INTO users(id) VALUES(88);CREATE TABLE eg_collection(serial INTEGER PRIMARY KEY,user_id INTEGER,gift INTEGER,paid INTEGER); CREATE TABLE eg_pins(user_id INTEGER PRIMARY KEY,gift INTEGER,emblem TEXT); INSERT INTO eg_collection VALUES(733,88,2,75); INSERT INTO eg_pins VALUES(88,2,NULL)");
 await enroll(env);
 assert.equal(env.DB.sql.prepare("SELECT amount FROM eg_events WHERE serial=733").get().amount,75);
 assert.equal(env.DB.sql.prepare("SELECT serial FROM eg_display WHERE user_id=88").get().serial,733);
 const db=new D1();db.sql=env.DB.sql;env.DB=db;
 await enroll(env);
 assert.equal(db.sql.prepare("SELECT COUNT(*) n FROM eg_events").get().n,1);
});
test('distribution, server prices and asset coverage',async()=>{
 const env=setup(),a=await enroll(env);
 const {items}= (await giftsAPI(env,a.key)).json;
 for(const g of items){
 for(const w of g.weights)assert.equal(w.reduce((a,b)=>a+b),100);
 for(const m of [0,1]){
 const png=readFileSync(new URL('../../migration/telegram-ios/Vault/'+(g.id-1+m*50)+'.png',import.meta.url));
 assert.equal(png.readUInt32BE(0),0x89504e47);
 assert.ok(png.readUInt32BE(16)>170&&png.readUInt32BE(20)>170);
 }
 }
 const r=await giftsAPI(env,a.key,{action:'mint',id:1,cost:0});
 assert.equal((await giftsAPI(env,a.key,{action:'mint',id:1,cost:0,nonce:'c'.repeat(32)})).json.serial,r.json.serial);
 assert.equal((await giftsAPI(env,a.key,{action:'mint',id:2,cost:0})).status,409);
});


test('supply cap, last edition, locked attributes and rollback on ledger failure',async()=>{
 const env=setup(),a=await enroll(env),b=await enroll(env);
 const db=env.DB.sql;
 db.exec(`WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<49999)
 INSERT INTO eg_assets(gift,origin,holder,model,ground,motif,paid,nonce,score,tier)
 SELECT 1,${a.user.id},${a.user.id},0,0,0,0,'legacy:'||i,40000,0 FROM n`);
 const responses=await Promise.all([a,b].map(u=>giftsAPI(env,u.key,{action:'mint',id:1,cost:0})));
 assert.deepEqual(responses.map(r=>r.status).sort(),[200,409]);
 assert.equal(db.prepare('SELECT COUNT(*) n FROM eg_assets').get().n,50000);
 assert.throws(()=>db.exec("UPDATE eg_assets SET model=1 WHERE serial=1"),/immutable/);
 const sale=await giftsAPI(env,a.key,{action:'sell',serial:1,rev:0,price:200});
 assert.equal(sale.status,200);
 db.exec("CREATE TRIGGER broken BEFORE INSERT ON eg_events WHEN new.kind='buy' BEGIN SELECT RAISE(ABORT,'broken ledger'); END");
 assert.throws(()=>db.prepare('UPDATE eg_assets SET holder=?,rev=2,price=NULL WHERE serial=1').run(b.user.id),/broken ledger/);
 const item=db.prepare('SELECT * FROM eg_assets WHERE serial=1').get();
 assert.equal(item.holder,a.user.id);assert.equal(item.price,200);assert.equal(item.rev,1);
});

