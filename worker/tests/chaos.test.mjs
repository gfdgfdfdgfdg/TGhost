import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash,randomUUID} from 'node:crypto';
import {unlinkSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {setup,enroll,owner,call,D1} from './support.mjs';

const key=id=>createHash('sha256').update('EyeGram.profile.v1:'+id).digest('hex');
const config={
  preset:'rift',lines:['РАЗЛОМ','EyeGram · A','影'],font:'mono',size:20,
  colors:['#DD55AA','#11ADFE','#AAAAEE'],speed:150,duration:12,
  shake:100,fracture:100,blur:100,visions:100,rgb:100,chromatic:100,particles:100,zoom:100,
  sequence:['fracture','shake','zoom','visions','blur','rgb','chromatic','particles']
};
async function accounts(path){
 const env=setup(path),root=await owner(env);
 const a=await enroll(env,{telegram_id:'12345',username:'alice'});
 const b=await enroll(env,{telegram_id:'67890',username:'bob'});
 const patch=(u,path,body)=>call(env,'/api/admin/users/'+u.user.id+'/'+path,{token:root,method:'PATCH',body});
 const role=role=>patch(a,'role',{role,password:'sample-pass-12345'});
 assert.equal((await role('admin')).status,200);
 const post=(path,token,body)=>call(env,'/api/'+path,{method:'POST',token,body});
 const approve=(token=root,telegramId='12345')=>post('admin/chaos/approve',token,{telegramId,userId:a.user.id});
 const edit=(body={},token=a.key)=>post('v2/chaos/editor',token,{key:key('12345'),...body});
 const read=(version=0,id='12345')=>post('v2/chaos/read',b.key,{version,key:key(id)});
 const save=(version,active=true,c=config)=>edit({version,active,config:c});
 return {env,a,b,role,approve,edit,read,save,patch};
}
test('A publishes, B follows revisions, reconnect, rename, restart, disable, demotion',async()=>{
 const {env,a,b,role,approve,edit,read,save}=await accounts();
 assert.notEqual(a.key,b.key);assert.notEqual(a.user.id,b.user.id);
 assert.equal((await edit()).json.error,'approval_required');
 assert.equal((await approve()).status,200);
 assert.equal((await edit()).json.version,0);
 assert.equal((await save(0)).json.version,1);
 const {elapsedMs,...visible}=(await read()).json;
 assert.ok(Number.isSafeInteger(elapsedMs)&&elapsedMs>=0);
 assert.deepEqual(visible,{version:1,active:true,config});
 assert.deepEqual((await read(1)).json,{version:1,active:true});
 assert.deepEqual((await read(0,'67890')).json,{active:false});
 const next={...config,lines:['Новая надпись'],speed:80,colors:['#FF2233','#EE6677','#991155']};
 assert.equal((await save(1,true,next)).json.version,2);
 assert.equal((await save(1)).status,409);
 assert.deepEqual((await read(1)).json.config,next);
 env.DB.sql.prepare('UPDATE users SET username=? WHERE id=?').run('renamed',a.user.id);
 const db=new D1();db.sql=env.DB.sql;env.DB=db;
 for(const u of [a,b])assert.equal((await call(env,'/api/v2/installations',{method:'POST',body:u.body})).status,200);
 assert.deepEqual((await edit()).json.config,next);
 assert.deepEqual((await read()).json.config,next);
 assert.equal((await save(2,false,next)).json.version,3);
 assert.deepEqual((await read(2)).json,{active:false});
 assert.equal((await save(3)).json.version,4);
 assert.equal((await role('user')).status,200);
 assert.equal(db.sql.prepare('SELECT active FROM profile_chaos').get().active,0);
 assert.deepEqual((await read(4)).json,{active:false});
 assert.equal((await save(4)).status,403);
 assert.equal((await role('admin')).status,200);
 assert.deepEqual((await read()).json,{active:false});
});
test('spoofing, premium, badge and malformed payloads cannot authorize edits',async()=>{
 const {a,b,patch,approve,edit,save,read}=await accounts();
 assert.equal((await approve(a.key)).status,401);
 assert.equal((await approve(undefined,'67890')).status,409);
 await approve();
 await patch(b,'features',{features:{'eyegram.premium':true,'badge.admin':true}});
 for(const token of [null,b.key]){
   assert.ok([403,401].includes((await edit({},token)).status));
   assert.ok([403,401].includes((await edit({config,active:true,version:0},token)).status));
 }
 assert.equal((await edit({key:key('67890')})).status,403);
 assert.equal((await edit({userId:b.user.id,active:true,config,version:0})).status,400);
 for(const x of [{lines:['<script>']},{lines:['x'.repeat(49)]},{font:'URL'},{html:'x'},{shader:'x'},
 {speed:151},{duration:1},{particles:200},{shake:-1},{blur:0.1},{zoom:null},{colors:['#00ff00']},
 {sequence:['shake','shake']},{sequence:['eval']},{sequence:[]}]){
   assert.equal((await save(0,true,{...config,...x})).status,400);
 }
 assert.deepEqual((await read()).json,{active:false});
 assert.equal((await save(0)).status,200);
 await patch(a,'features',{features:{'app.access':false}});
 assert.deepEqual((await read()).json,{active:false});
 assert.equal((await save(1)).status,403);
});
test('two simultaneous writes cannot overwrite one revision',async()=>{
 const {save,approve}=await accounts();await approve();
 const replies=await Promise.all([save(0),save(0,false)]);
 assert.deepEqual(replies.map(r=>r.status).sort(),[200,409]);
});

test('durable store survives a closed DB, new Worker instance and independent viewer login',async t=>{
 const path=fileURLToPath(new URL('./'+randomUUID()+'.sqlite',import.meta.url));
 const {env,approve,save,a,b}=await accounts(path);
 t.after(()=>{env.DB.sql.close();unlinkSync(path);});
 await approve();
 assert.equal((await save(0)).status,200);
 env.DB.sql.close();
 env.DB=new D1(path);
 const worker=(await import('../src/worker.js?restart')).default;
 async function invoke(path,token,body){
   const response=await worker.fetch(new Request('https://control.test/api/v2/'+path,{
     method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(body)
   }),env);
   assert.equal(response.status,200);return response.json();
 }
 for(const user of [a,b])await invoke('installations',user.key,user.body);
 const lookup={key:key('12345')};
 const editor=await invoke('chaos/editor',a.key,lookup);
 const publicView=await invoke('chaos/read',b.key,{...lookup,version:0});
 assert.deepEqual(editor.config,config);
 assert.deepEqual(publicView.config,editor.config);
 assert.equal(publicView.version,editor.version);
 assert.equal(publicView.telegram_id,undefined);
 assert.equal(editor.telegram_id,'12345');
 assert.equal(editor.user_id,a.user.id);
});
test('verified ID has priority, moderator cannot publish and another admin cannot claim same profile',async()=>{
 const {env,a,b,patch,role,approve,edit,read}=await accounts();
 env.DB.sql.prepare('UPDATE users SET telegram_id=? WHERE id=?').run('43210',a.user.id);
 assert.equal((await approve()).status,409);
 const identity={key:key('43210')};
 assert.equal((await edit(identity)).status,200);
 assert.equal((await edit({...identity,version:0,active:true,config})).status,200);
 assert.deepEqual((await read(0,'43210')).json.config,config);
 assert.equal((await patch(b,'role',{role:'admin',password:'sample-pass-67890'})).status,200);
 assert.equal((await edit(identity,b.key)).status,403);
 assert.equal((await role('moderator')).status,200);
 assert.equal((await edit(identity)).status,403);
 assert.deepEqual((await read(1,'43210')).json,{active:false});
});

test('hash-only installation requires owner attestation and exact key without profile sync',async()=>{
 const env=setup(),token=await owner(env),admin=await enroll(env,{telegram_id:'',badge_key:key('9988')});
 const userId=admin.user.id;
 assert.equal((await call(env,'/api/admin/users/'+userId+'/role',{method:'PATCH',token,body:{role:'admin',password:'sample-pass-1111'}})).status,200);
 const approve=telegramId=>call(env,'/api/admin/chaos/approve',{token,method:'POST',body:{userId,telegramId}});
 const edit=()=>call(env,'/api/v2/chaos/editor',{method:'POST',token:admin.key,body:{key:key('9988')}});
 assert.equal((await edit()).status,403);
 assert.equal((await approve('9989')).status,409);
 assert.equal((await approve('9988')).status,200);
 assert.equal((await edit()).json.telegram_id,'9988');
});

test('singularity is public by Telegram profile hash, no editor fields or stale active state',async()=>{
 const {env,b,approve,edit,read,save,role}=await accounts();
 const design={...config,preset:'singularity',lines:['ГОРИЗОНТ','Время · 01']};
 assert.equal((await approve()).status,200);
 assert.equal((await save(0,true,design)).status,200);
 assert.equal((await edit({version:1,active:true,config:design},b.key)).status,403);
 const remote=(await read()).json;
 assert.deepEqual(remote.config,design);
 assert.deepEqual(Object.keys(remote).sort(),['active','config','elapsedMs','version']);
 const next={...design,lines:['Новый горизонт'],speed:90};
 assert.equal((await save(1,true,next)).status,200);
 assert.deepEqual((await read(1)).json.config,next);
 assert.equal((await call(env,'/api/v2/installations',{method:'POST',body:b.body})).status,200);
 assert.deepEqual((await read()).json.config,next);
 assert.equal((await save(2,false,next)).status,200);
 assert.deepEqual((await read(2)).json,{active:false});
 assert.equal((await save(3,true,design)).status,200);
 assert.equal((await role('user')).status,200);
 assert.deepEqual((await read(4)).json,{active:false});
});
test('wallet: same Telegram claim alone is insufficient, pair once, reconnect, revoke, no duplicate charge',async()=>{
 const env=setup(),a=await enroll(env),b=await enroll(env),c=await enroll(env),other=await enroll(env,{telegram_id:'67890'});
 const gift=(u,action,args={})=>call(env,'/api/v2/gifts',{token:u.key,method:'POST',body:{action,...args}});
 const mint={id:2,cost:75,nonce:'a'.repeat(32)};
 const {serial}=(await gift(a,'mint',mint)).json;
 assert.ok(serial);
 assert.equal((await gift(a,'mint',mint)).json.serial,serial);
 assert.equal((await gift(a,'wear',{serial})).status,200);
 const asset=(await gift(a,'mine')).json.rows[0];
 assert.equal((await gift(b,'mine')).json.total,0);
 assert.equal((await gift(b,'wear',{serial})).status,403);
 const {code}=(await gift(a,'issueWallet')).json;
 assert.ok(code);
 assert.equal((await gift(other,'pairWallet',{code})).status,403);
 assert.equal((await gift(b,'pairWallet',{code})).status,200);
 assert.equal((await gift(c,'pairWallet',{code})).status,403);
 assert.equal((await gift(b,'issueWallet')).status,403);
 assert.equal((await call(env,'/api/v2/installations',{method:'POST',body:b.body})).status,200);
 assert.deepEqual((await gift(b,'mine')).json.rows,[asset]);
 const listing=(await gift(b,'list')).json;
 assert.equal(listing.balance,925);
 assert.equal(listing.gift.serial,serial);
 assert.equal(listing.uid,a.user.id);
 assert.equal((await gift(b,'mint',mint)).json.serial,serial);
 assert.equal((await gift(a,'list')).json.balance,925);
 assert.equal((await gift(a,'disconnectWallet')).status,200);
 assert.equal((await gift(b,'mint',{...mint,walletId:a.user.id})).status,409);
 assert.equal((await gift(b,'list')).json.balance,1000);
 assert.equal((await gift(b,'mine')).json.total,0);
 const fresh=(await gift(a,'issueWallet')).json.code;
 env.DB.sql.exec('UPDATE eg_wallet_codes SET expires=0');
 assert.equal((await gift(b,'pairWallet',{code:fresh})).status,403);
 const reverse=(await gift(b,'issueWallet')).json.code;
 assert.equal((await gift(a,'pairWallet',{code:reverse})).status,403);
 assert.deepEqual((await gift(a,'mine')).json.rows,[asset]);
});

test('role changes permanently revoke outstanding wallet delegates and codes',async()=>{
 const env=setup(),a=await enroll(env),b=await enroll(env),c=await enroll(env);
 const gift=(u,action,args={})=>call(env,'/api/v2/gifts',{token:u.key,method:'POST',body:{action,...args}});
 const code=(await gift(a,'issueWallet')).json.code;
 assert.equal((await gift(b,'pairWallet',{code})).status,200);
 const other=(await gift(a,'issueWallet')).json.code;
 env.DB.sql.prepare("UPDATE users SET role='admin' WHERE id=?").run(a.user.id);
 assert.equal((await gift(b,'list')).json.uid,b.user.id);
 assert.equal((await gift(a,'issueWallet')).status,403);
 env.DB.sql.prepare("UPDATE users SET role='user' WHERE id=?").run(a.user.id);
 assert.equal((await gift(c,'pairWallet',{code:other})).status,403);
 assert.equal((await gift(b,'list')).json.uid,b.user.id);
});
