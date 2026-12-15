import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import { createHash, createHmac, randomBytes, randomUUID, pbkdf2Sync } from 'node:crypto';
import worker from '../src/worker.js';

class D1 {
  constructor(path=':memory:') { this.sql = new DatabaseSync(path); }
  prepare(query) {
    const db=this.sql;
    return { bind(...args) { this.args=args; return this; }, args:[],
      async first() { return db.prepare(query).get(...this.args) || null; },
      async all() { return {results:db.prepare(query).all(...this.args)}; },
      async run() { return db.prepare(query).run(...this.args); }
    };
  }
  async batch(items) {
    this.sql.exec('BEGIN');
    try { const results=[]; for(const item of items) results.push(await item.run()); this.sql.exec('COMMIT'); return results; }
    catch(error) { this.sql.exec('ROLLBACK'); throw error; }
  }
}
function setup(path) {
  const DB=new D1(path); DB.sql.exec(readFileSync(new URL('../schema.sql',import.meta.url),'utf8'));
  const salt=randomBytes(16),password='fixture-password-only';
  const hash=['pbkdf2','sha256','1000',salt.toString('base64url'),pbkdf2Sync(password,salt,1000,32,'sha256').toString('base64url')].join('$');
  return {DB,ADMIN_PHONE:'+15550000001',ADMIN_PASSWORD_HASH:hash,SESSION_TTL_SECONDS:'43200',password};
}
async function call(env,path,{method='GET',body,token,cf,headers={}}={}) {
  const request=new Request('https://control.test'+path,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{}),...headers},body:body===undefined?undefined:JSON.stringify(body)});
  if(cf) Object.defineProperty(request,'cf',{value:cf});
  const response=await worker.fetch(request,env);return {status:response.status,json:await response.json()};
}
async function owner(env) {
  const r=await call(env,'/api/admin/login',{method:'POST',body:{phone:env.ADMIN_PHONE,password:env.password}});
  assert.equal(r.status,200);return r.json.token;
}
async function enroll(env,overrides={}) {
  const key=randomBytes(32).toString('hex'),id=randomUUID();
  const body={installation_id:id,installation_token:key,phone:'+15550000002',telegram_id:'123456',display_name:'Alice',...overrides};
  const r=await call(env,'/api/v2/installations',{method:'POST',body,headers:{'CF-Connecting-IP':'2001:db8::123'},cf:{country:'RU',city:'Moscow',region:'Moscow',asn:64500,asOrganization:'Test network'}});
  assert.equal(r.status,200,JSON.stringify(r.json));return {key,id,body,user:r.json.policy.user};
}
export { D1,setup,call,owner,enroll };
