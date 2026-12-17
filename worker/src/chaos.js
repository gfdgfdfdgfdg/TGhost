// The installation identifies the editor. Only a verified ID or a panel owner
// attestation can associate it with a Telegram profile. Never trust a badge.
const effects = ['shake','fracture','blur','visions','rgb','chromatic','particles','zoom'];
const fields = ['preset','lines','font','size','colors','speed','duration','sequence',...effects];
const exact = (obj,keys) => obj && typeof obj === 'object' && !Array.isArray(obj) &&
  Object.keys(obj).length === keys.length && keys.every(k=>Object.hasOwn(obj,k));
const within = (n,min,max) => Number.isSafeInteger(n) && n>=min && n<=max;
const textLine = s => typeof s==='string' && s.trim().length && s.length<=48 &&
  !/[<>\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]/u.test(s);
function valid(c) {
  return exact(c,fields) && ['wings','ice','inferno','singularity','rift','echo','spectrum'].includes(c.preset)
    && ['bold','mono','serif','rounded'].includes(c.font) && within(c.size,12,24)
    && Array.isArray(c.lines) && within(c.lines.length,1,3) && c.lines.every(textLine)
    && Array.isArray(c.colors) && c.colors.length===3 &&
       c.colors.every(s=>typeof s==='string' && /^#[0-9a-f]{6}$/i.test(s))
    && within(c.speed,50,150) && within(c.duration,6,40)
    && effects.every(k=>within(c[k],0,100))
    && Array.isArray(c.sequence) && within(c.sequence.length,1,8)
    && c.sequence.every(k=>effects.includes(k)) && new Set(c.sequence).size===c.sequence.length;
}

const deactivate = `UPDATE profile_chaos SET active=0,version=version+1,updated_at=unixepoch()
 WHERE active=1 AND user_id=`;
export async function chaosSchema(db) {
  for(const sql of [
    `CREATE TABLE IF NOT EXISTS profile_chaos(
      user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      telegram_id TEXT NOT NULL UNIQUE, profile_key TEXT NOT NULL UNIQUE,
      active INTEGER NOT NULL DEFAULT 0 CHECK(active IN (0,1)),
      config TEXT, version INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL DEFAULT(unixepoch()),
      CHECK(active=0 OR config IS NOT NULL))`,
    `CREATE TRIGGER IF NOT EXISTS chaos_revoke AFTER UPDATE OF role,status,linked_to,telegram_id ON users
       WHEN new.role!='admin' OR new.status!='active' OR new.linked_to IS NOT NULL
       OR (new.telegram_id IS NOT NULL AND new.telegram_id IS NOT old.telegram_id)
       BEGIN ${deactivate}new.id; END`,
    ...['INSERT','UPDATE'].map(op=>`CREATE TRIGGER IF NOT EXISTS chaos_access_${op} AFTER ${op} ON user_feature_overrides
       WHEN new.feature_key='app.access' AND new.enabled=0
       BEGIN ${deactivate}new.user_id; END`)
  ]) await db.prepare(sql).run();
}

const eligible = `u.role='admin' AND u.status='active' AND u.linked_to IS NULL
 AND (COALESCE(u.telegram_id,u.reported_telegram_id,c.telegram_id)=c.telegram_id)
 AND NOT EXISTS (SELECT 1 FROM users z WHERE z.telegram_id=c.telegram_id AND z.id<>u.id)
 AND NOT EXISTS (SELECT 1 FROM user_feature_overrides o WHERE o.user_id=u.id
 AND o.feature_key='app.access' AND o.enabled=0 AND (o.expires_at IS NULL OR julianday(o.expires_at)>julianday('now')))`;

async function bindIdentity(db,userId,tid,key) {
  return db.prepare(`INSERT INTO profile_chaos(user_id,telegram_id,profile_key)
    SELECT id,?,? FROM users WHERE id=? AND role='admin' AND status='active' AND linked_to IS NULL
    AND (COALESCE(telegram_id,reported_telegram_id)=? OR
        (telegram_id IS NULL AND reported_telegram_id IS NULL AND EXISTS(
          SELECT 1 FROM installations i JOIN profile_marks p ON p.device=i.id
          WHERE i.user_id=users.id AND p.profile_key=? AND p.seen>unixepoch()-2592000)))
    AND NOT EXISTS(SELECT 1 FROM users WHERE telegram_id=? AND id<>?)
    ON CONFLICT DO NOTHING`).bind(tid,key,userId,tid,key,tid,userId).run();
}

export async function chaosRequest(request,env,actor,{json,sha256,bearer,policyForUser,ownsPanel,auditStatement}) {
  const db=env.DB;
  const path=new URL(request.url).pathname;
  const fail=(error,status=400)=>json({error},status);
  if(request.method!=='POST')return fail('method',405);
  const raw=await request.text();
  if(raw.length>4096)return fail('too_large',413);
  let body;
  try {body=JSON.parse(raw);} catch {return fail('invalid_json');}
  const hash=tid=>sha256('EyeGram.profile.v1:'+tid);
  if(actor){
    if(!ownsPanel(actor,env))return fail('owner_only',403);
    if(!exact(body,['userId','telegramId'])||!Number.isSafeInteger(body.userId)||
      typeof body.telegramId!=='string'||!/^[1-9][0-9]{0,18}$/.test(body.telegramId))return fail('invalid_binding');
    await bindIdentity(db,body.userId,body.telegramId,await hash(body.telegramId));
    const match=await db.prepare('SELECT user_id FROM profile_chaos WHERE user_id=? AND telegram_id=?').bind(body.userId,body.telegramId).first();
    if(!match)return fail('binding_conflict',409);
    await auditStatement(env,actor.id,body.userId,'chaos.approved',{}).run();
    return json({ok:true});
  }
  const token=bearer(request);
  if(!/^[a-f0-9]{64}$/i.test(token||''))return fail('unauthorized',401);
  const u=await db.prepare('SELECT u.* FROM installations i JOIN users u ON i.user_id=u.id WHERE i.token_hash=?')
     .bind(await sha256(token)).first();
  if(!u||u.linked_to||(await policyForUser(env,u)).blocked)return fail('forbidden',403);
  if(path==='/api/v2/chaos/read'){
    if(!exact(body,['key','version'])||typeof body.key!=='string'||!/^[a-f0-9]{64}$/.test(body.key)
        ||!within(body.version,0,Number.MAX_SAFE_INTEGER))return fail('invalid_lookup');
    const r=await db.prepare(`SELECT c.version,c.config,c.updated_at FROM profile_chaos c JOIN users u ON u.id=c.user_id
      WHERE c.profile_key=? AND c.active=1 AND ${eligible}`).bind(body.key).first();
    if(!r)return json({active:false});
    let config;
    try{config=JSON.parse(r.config);}catch{return json({active:false});}
    if(!valid(config))return json({active:false});
    if(r.version===body.version)return json({active:true,version:r.version});
    return json({active:true,version:r.version,elapsedMs:Math.max(0,Date.now()-r.updated_at*1000),config});
  }
  if(u.role!=='admin'||u.status!=='active')return fail('admin_only',403);
  if(u.telegram_id)await bindIdentity(db,u.id,u.telegram_id,await hash(u.telegram_id));
  const row=await db.prepare(`SELECT c.* FROM profile_chaos c JOIN users u ON u.id=c.user_id
      WHERE c.user_id=? AND ${eligible}`).bind(u.id).first();
  if(!row)return fail('approval_required',403);
  if(body?.key!==row.profile_key)return fail('account_mismatch',403);
  if(exact(body,['key']))return json({...row,active:!!row.active,config:JSON.parse(row.config)});
  if(!exact(body,['key','active','version','config'])||typeof body.active!=='boolean'
     ||!within(body.version,0,Number.MAX_SAFE_INTEGER)||!valid(body.config))return fail('invalid_config');
  const saved=await db.prepare(`UPDATE profile_chaos SET config=?,active=?,version=version+1,updated_at=unixepoch()
    WHERE user_id=? AND version=? AND profile_key=? AND EXISTS(
      SELECT 1 FROM profile_chaos c JOIN users u ON u.id=c.user_id WHERE c.user_id=? AND ${eligible})
    RETURNING version,updated_at`).bind(JSON.stringify(body.config),Number(body.active),u.id,body.version,body.key,u.id).first();
  if(!saved)return fail('version_conflict',409);
  return json({...saved,active:body.active});
}
