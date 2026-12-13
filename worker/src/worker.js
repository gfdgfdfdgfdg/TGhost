const encoder = new TextEncoder();

export default {
  async fetch(request, env) {
    try {
      return await route(request, env);
    } catch (error) {
      console.error('request_failed', error?.stack || String(error));
      return json({ error: 'internal_error' }, 500);
    }
  }
};

async function route(request, env) {
  const url = new URL(request.url);
  const path = url.pathname;
  if (request.method === 'GET' && path === '/health') return json({ ok: true, service: 'eyegram-control' });
  if (request.method === 'GET' && path === '/admin') return html(adminPage());
  if (request.method === 'POST' && path === '/api/v1/heartbeat') return heartbeat(request, env);
  if (request.method === 'POST' && path === '/api/admin/login') return adminLogin(request, env);
  if (request.method === 'POST' && path === '/api/admin/logout') return adminLogout(request, env);

  if (path.startsWith('/api/admin/')) {
    const actor = await requireSession(request, env, 'admin');
    if (actor instanceof Response) return actor;
    if (request.method === 'GET' && path === '/api/admin/me') return json(publicUser(actor));
    if (request.method === 'GET' && path === '/api/admin/users') return listUsers(url, env);
    if (request.method === 'GET' && path === '/api/admin/audit') return listAudit(env);
    const match = path.match(/^\/api\/admin\/users\/(\d+)(?:\/(status|features|role))?$/);
    if (match && request.method === 'PATCH' && match[2] === 'status') return updateStatus(request, env, actor, Number(match[1]));
    if (match && request.method === 'PATCH' && match[2] === 'features') return updateFeatures(request, env, actor, Number(match[1]));
    if (match && request.method === 'PATCH' && match[2] === 'role') return updateRole(request, env, actor, Number(match[1]));
    return json({ error: 'not_found' }, 404);
  }

  if (request.method === 'POST' && path === '/api/auth/telegram') return telegramLogin(request, env);
  if (request.method === 'GET' && path === '/api/v1/policy') return getPolicy(request, env);
  return json({ error: 'not_found' }, 404);
}

async function adminLogin(request, env) {
  await ensureRuntimeSchema(env);
  const body = await readJson(request);
  const phone = normalizePhone(body.phone);
  if (!phone) return json({ error: 'invalid_credentials' }, 401);
  let user = await env.DB.prepare('SELECT * FROM users WHERE phone_e164=?').bind(phone).first();
  const isOwner = phone === normalizePhone(env.ADMIN_PHONE);
  let valid = false;
  if (isOwner) {
    valid = await verifyPassword(body.password || '', env.ADMIN_PASSWORD_HASH || '');
    if (valid) user = await ensureAdmin(env, phone);
  } else if (user && ['admin', 'moderator'].includes(user.role)) {
    const credential = await env.DB.prepare('SELECT password_hash FROM admin_credentials WHERE user_id=?').bind(user.id).first();
    valid = Boolean(credential && await verifyPassword(body.password || '', credential.password_hash));
  }
  if (!valid || !user) {
    await delay(350);
    return json({ error: 'invalid_credentials' }, 401);
  }
  const token = randomToken();
  await createSession(env, user.id, token, 'admin', request);
  return json({ user: publicUser(user) }, 200, {
    'Set-Cookie': cookie('eyegram_admin', token, Number(env.SESSION_TTL_SECONDS || 43200))
  });
}

async function adminLogout(request, env) {
  const token = cookieValue(request, 'eyegram_admin');
  if (token) await env.DB.prepare('UPDATE sessions SET revoked_at=datetime(\'now\') WHERE token_hash=?').bind(await sha256(token)).run();
  return json({ ok: true }, 200, { 'Set-Cookie': cookie('eyegram_admin', '', 0) });
}

async function telegramLogin(request, env) {
  if (!env.TELEGRAM_BOT_TOKEN) return json({ error: 'telegram_login_not_configured' }, 503);
  const body = await readJson(request);
  if (!await verifyTelegramLogin(body, env.TELEGRAM_BOT_TOKEN)) return json({ error: 'invalid_telegram_signature' }, 401);
  const telegramId = String(body.id || '');
  const user = await env.DB.prepare(`INSERT INTO users(telegram_id,username,display_name,last_seen_at)
    VALUES(?,?,?,datetime('now')) ON CONFLICT(telegram_id) DO UPDATE SET username=excluded.username,
    display_name=excluded.display_name,last_seen_at=datetime('now'),updated_at=datetime('now') RETURNING *`)
    .bind(telegramId, body.username || null, [body.first_name, body.last_name].filter(Boolean).join(' ') || null).first();
  if (effectiveBan(user)) return json({ error: 'banned', reason: user.ban_reason, expires_at: user.ban_expires_at }, 403);
  const token = randomToken();
  await createSession(env, user.id, token, 'app', request);
  return json({ token, user: publicUser(user), policy: await policyForUser(env, user) });
}

async function getPolicy(request, env) {
  const user = await requireSession(request, env, 'app');
  if (user instanceof Response) return user;
  if (effectiveBan(user)) return json({ error: 'banned', reason: user.ban_reason, expires_at: user.ban_expires_at }, 403);
  return json(await policyForUser(env, user), 200, { 'Cache-Control': 'private, no-store' });
}

async function listUsers(url, env) {
  await ensureRuntimeSchema(env);
  const query = (url.searchParams.get('q') || '').trim();
  const like = `%${query.replaceAll('%', '\\%').replaceAll('_', '\\_')}%`;
  const rows = await env.DB.prepare(`SELECT u.*, COUNT(o.feature_key) override_count FROM users u
    LEFT JOIN user_feature_overrides o ON o.user_id=u.id
    WHERE (?='' OR u.phone_e164 LIKE ? ESCAPE '\\' OR u.username LIKE ? ESCAPE '\\' OR u.telegram_id LIKE ? ESCAPE '\\')
    GROUP BY u.id ORDER BY CASE u.role WHEN 'admin' THEN 0 WHEN 'moderator' THEN 1 ELSE 2 END, u.updated_at DESC LIMIT 200`)
    .bind(query, like, like, like).all();
  const users = [];
  for (const row of rows.results) {
    const policy = await policyForUser(env, row);
    users.push({ ...publicUser(row), features: policy.features });
  }
  return json({ users });
}

async function updateStatus(request, env, actor, targetId) {
  const body = await readJson(request);
  if (!['active', 'restricted', 'banned'].includes(body.status)) return json({ error: 'invalid_status' }, 400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  if (!target) return json({ error: 'user_not_found' }, 404);
  if (target.role === 'admin' || target.id === actor.id) return json({ error: 'admin_protected' }, 403);
  const expires = body.expires_at || null;
  await env.DB.prepare(`UPDATE users SET status=?,ban_reason=?,ban_expires_at=?,updated_at=datetime('now') WHERE id=?`)
    .bind(body.status, body.reason || null, expires, targetId).run();
  if (body.status === 'banned') await env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE user_id=? AND revoked_at IS NULL").bind(targetId).run();
  await audit(env, actor.id, targetId, 'user.status_changed', { status: body.status, reason: body.reason || null, expires_at: expires });
  return json({ ok: true });
}

async function updateFeatures(request, env, actor, targetId) {
  const body = await readJson(request);
  if (!body.features || typeof body.features !== 'object') return json({ error: 'invalid_features' }, 400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  if (!target) return json({ error: 'user_not_found' }, 404);
  if (target.role === 'admin') return json({ error: 'admin_protected' }, 403);
  const known = await env.DB.prepare('SELECT feature_key FROM feature_catalog').all();
  const allowed = new Set(known.results.map(x => x.feature_key));
  for (const [key, value] of Object.entries(body.features)) {
    if (!allowed.has(key) || ![true, false, null].includes(value)) return json({ error: 'invalid_feature', feature: key }, 400);
    if (value === null) await env.DB.prepare('DELETE FROM user_feature_overrides WHERE user_id=? AND feature_key=?').bind(targetId, key).run();
    else await env.DB.prepare(`INSERT INTO user_feature_overrides(user_id,feature_key,enabled,reason,expires_at)
      VALUES(?,?,?,?,?) ON CONFLICT(user_id,feature_key) DO UPDATE SET enabled=excluded.enabled,reason=excluded.reason,
      expires_at=excluded.expires_at,updated_at=datetime('now')`)
      .bind(targetId, key, value ? 1 : 0, body.reason || null, body.expires_at || null).run();
  }
  await audit(env, actor.id, targetId, 'user.features_changed', { features: body.features, reason: body.reason || null });
  return json({ ok: true, policy: await policyForUser(env, target) });
}

async function updateRole(request, env, actor, targetId) {
  if (actor.phone_e164 !== normalizePhone(env.ADMIN_PHONE)) return json({ error: 'owner_required' }, 403);
  const body = await readJson(request);
  if (!['user', 'moderator', 'admin'].includes(body.role)) return json({ error: 'invalid_role' }, 400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  if (!target || target.id === actor.id) return json({ error: 'protected_user' }, 403);
  if (body.role !== 'user' && String(body.password || '').length < 10) return json({ error: 'password_too_short' }, 400);
  await env.DB.prepare("UPDATE users SET role=?,updated_at=datetime('now') WHERE id=?").bind(body.role, targetId).run();
  if (body.role === 'user') {
    await env.DB.prepare('DELETE FROM admin_credentials WHERE user_id=?').bind(targetId).run();
    await env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE user_id=? AND kind='admin'").bind(targetId).run();
  } else {
    const passwordHash = await hashPassword(String(body.password));
    await env.DB.prepare(`INSERT INTO admin_credentials(user_id,password_hash,permissions_json,updated_at)
      VALUES(?,?,?,datetime('now')) ON CONFLICT(user_id) DO UPDATE SET password_hash=excluded.password_hash,
      permissions_json=excluded.permissions_json,updated_at=datetime('now')`)
      .bind(targetId, passwordHash, JSON.stringify(body.role === 'admin' ? ['users.read','users.write','features.write'] : ['users.read','users.write'])).run();
  }
  await audit(env, actor.id, targetId, 'user.role_changed', { role: body.role });
  return json({ ok: true });
}

async function heartbeat(request, env) {
  if (request.headers.get('X-EyeGram-Client') !== 'eyegram-ios-110') return json({ error: 'invalid_client' }, 401);
  await ensureRuntimeSchema(env);
  const body = await readJson(request);
  const phone = normalizePhone(body.phone);
  const installationId = String(body.installation_id || '').slice(0, 100);
  if (!phone || installationId.length < 16) return json({ error: 'invalid_identity' }, 400);
  const cf = request.cf || {};
  const ip = (request.headers.get('CF-Connecting-IP') || '').slice(0, 64);
  const user = await env.DB.prepare(`INSERT INTO users(phone_e164,last_seen_at,last_ip,country,region,city,timezone,colo,installation_id,last_user_agent,app_version,app_build)
    VALUES(?,datetime('now'),?,?,?,?,?,?,?,?,?,?)
    ON CONFLICT(phone_e164) DO UPDATE SET last_seen_at=datetime('now'),last_ip=excluded.last_ip,country=excluded.country,
    region=excluded.region,city=excluded.city,timezone=excluded.timezone,colo=excluded.colo,installation_id=excluded.installation_id,
    last_user_agent=excluded.last_user_agent,app_version=excluded.app_version,app_build=excluded.app_build,updated_at=datetime('now')
    RETURNING *`)
    .bind(phone, ip || null, cf.country || null, cf.region || null, cf.city || null, cf.timezone || null, cf.colo || null,
      installationId, (request.headers.get('User-Agent') || '').slice(0,300), String(body.app_version || '').slice(0,30), String(body.build || '').slice(0,30)).first();
  if (effectiveBan(user)) return json({ error: 'banned', reason: user.ban_reason, expires_at: user.ban_expires_at }, 403);
  return json({ ok: true, policy: await policyForUser(env, user) });
}

let schemaReady;
async function ensureRuntimeSchema(env) {
  if (schemaReady) return schemaReady;
  schemaReady = (async () => {
    const columns = [
      ['last_ip','TEXT'],['country','TEXT'],['region','TEXT'],['city','TEXT'],['timezone','TEXT'],['colo','TEXT'],
      ['installation_id','TEXT'],['last_user_agent','TEXT'],['app_version','TEXT'],['app_build','TEXT']
    ];
    for (const [name, type] of columns) {
      try { await env.DB.prepare(`ALTER TABLE users ADD COLUMN ${name} ${type}`).run(); } catch {}
    }
    await env.DB.prepare(`CREATE TABLE IF NOT EXISTS admin_credentials (
      user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      password_hash TEXT NOT NULL,
      permissions_json TEXT NOT NULL DEFAULT '[]',
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    )`).run();
  })();
  return schemaReady;
}

async function listAudit(env) {
  const rows = await env.DB.prepare(`SELECT a.*, actor.phone_e164 actor_phone, target.phone_e164 target_phone
    FROM audit_log a LEFT JOIN users actor ON actor.id=a.actor_user_id LEFT JOIN users target ON target.id=a.target_user_id
    ORDER BY a.id DESC LIMIT 200`).all();
  return json({ events: rows.results });
}

async function policyForUser(env, user) {
  const rows = await env.DB.prepare(`SELECT c.feature_key,c.default_enabled,o.enabled,o.expires_at FROM feature_catalog c
    LEFT JOIN user_feature_overrides o ON o.feature_key=c.feature_key AND o.user_id=?`).bind(user.id).all();
  const now = Date.now();
  const features = {};
  for (const row of rows.results) {
    const overrideActive = row.enabled !== null && row.enabled !== undefined && (!row.expires_at || Date.parse(row.expires_at) > now);
    features[row.feature_key] = overrideActive ? Boolean(row.enabled) : Boolean(row.default_enabled);
  }
  if (user.status === 'restricted') features['app.access'] = false;
  return { version: 1, user: publicUser(user), features, fetched_at: new Date().toISOString() };
}

async function ensureAdmin(env, phone) {
  return env.DB.prepare(`INSERT INTO users(phone_e164,display_name,role,status,last_seen_at) VALUES(?, 'EyeGram Administrator','admin','active',datetime('now'))
    ON CONFLICT(phone_e164) DO UPDATE SET role='admin',status='active',last_seen_at=datetime('now'),updated_at=datetime('now') RETURNING *`).bind(phone).first();
}

async function createSession(env, userId, token, kind, request) {
  const ttl = Number(env.SESSION_TTL_SECONDS || 43200);
  const expires = new Date(Date.now() + ttl * 1000).toISOString();
  const ip = request.headers.get('CF-Connecting-IP') || '';
  await env.DB.prepare('INSERT INTO sessions(id,user_id,token_hash,kind,expires_at,ip_hash,user_agent) VALUES(?,?,?,?,?,?,?)')
    .bind(crypto.randomUUID(), userId, await sha256(token), kind, expires, ip ? await sha256(ip) : null, (request.headers.get('User-Agent') || '').slice(0, 300)).run();
}

async function requireSession(request, env, kind) {
  const token = kind === 'admin' ? cookieValue(request, 'eyegram_admin') : bearer(request);
  if (!token) return json({ error: 'unauthorized' }, 401);
  const row = await env.DB.prepare(`SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id
    WHERE s.token_hash=? AND s.kind=? AND s.revoked_at IS NULL AND s.expires_at>datetime('now')`).bind(await sha256(token), kind).first();
  if (!row || (kind === 'admin' && !['admin', 'moderator'].includes(row.role))) return json({ error: 'unauthorized' }, 401);
  return row;
}

async function verifyPassword(password, encoded) {
  const parts = encoded.split('$');
  if (parts.length !== 5 || parts[0] !== 'pbkdf2' || parts[1] !== 'sha256') return false;
  const iterations = Number(parts[2]);
  const salt = fromBase64url(parts[3]);
  const expected = fromBase64url(parts[4]);
  const key = await crypto.subtle.importKey('raw', encoder.encode(password), 'PBKDF2', false, ['deriveBits']);
  const actual = new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt, iterations }, key, expected.length * 8));
  return timingSafeEqual(actual, expected);
}

async function hashPassword(password) {
  const iterations = 100000;
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await crypto.subtle.importKey('raw', encoder.encode(password), 'PBKDF2', false, ['deriveBits']);
  const derived = new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt, iterations }, key, 256));
  return `pbkdf2$sha256$${iterations}$${base64url(salt)}$${base64url(derived)}`;
}

async function verifyTelegramLogin(data, botToken) {
  const hash = data.hash;
  const authDate = Number(data.auth_date || 0);
  if (!hash || !authDate || Math.abs(Date.now() / 1000 - authDate) > 300) return false;
  const check = Object.entries(data).filter(([k, v]) => k !== 'hash' && v !== undefined && v !== null)
    .sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => `${k}=${v}`).join('\n');
  const secret = await crypto.subtle.digest('SHA-256', encoder.encode(botToken));
  const key = await crypto.subtle.importKey('raw', secret, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(check)));
  return timingSafeEqual(signature, hexBytes(hash));
}

async function audit(env, actor, target, action, details) {
  await env.DB.prepare('INSERT INTO audit_log(actor_user_id,target_user_id,action,details_json) VALUES(?,?,?,?)')
    .bind(actor, target, action, JSON.stringify(details)).run();
}

function publicUser(u) { return { id: u.id, telegram_id: u.telegram_id, phone: u.phone_e164, username: u.username, display_name: u.display_name, role: u.role, status: u.status, ban_reason: u.ban_reason, ban_expires_at: u.ban_expires_at, created_at: u.created_at, updated_at: u.updated_at, last_seen_at: u.last_seen_at, last_ip: u.last_ip, country: u.country, region: u.region, city: u.city, timezone: u.timezone, colo: u.colo, app_version: u.app_version, app_build: u.app_build, override_count: u.override_count }; }
function effectiveBan(u) { return u.status === 'banned' && (!u.ban_expires_at || Date.parse(u.ban_expires_at) > Date.now()); }
function normalizePhone(v) { const s = String(v || '').replace(/[^\d+]/g, ''); return /^\+\d{10,15}$/.test(s) ? s : null; }
function bearer(r) { const h = r.headers.get('Authorization') || ''; return h.startsWith('Bearer ') ? h.slice(7) : null; }
function cookieValue(r, name) { const match = (r.headers.get('Cookie') || '').match(new RegExp(`(?:^|;\\s*)${name}=([^;]*)`)); return match ? decodeURIComponent(match[1]) : null; }
function cookie(name, value, maxAge) { return `${name}=${encodeURIComponent(value)}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${maxAge}`; }
function randomToken() { const b = crypto.getRandomValues(new Uint8Array(32)); return base64url(b); }
async function sha256(v) { return [...new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(v)))].map(x => x.toString(16).padStart(2, '0')).join(''); }
function base64url(bytes) { return btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, ''); }
function fromBase64url(v) { return Uint8Array.from(atob(v.replaceAll('-', '+').replaceAll('_', '/') + '==='.slice((v.length + 3) % 4)), c => c.charCodeAt(0)); }
function hexBytes(v) { if (!/^[0-9a-f]{64}$/i.test(v)) return new Uint8Array(); return Uint8Array.from(v.match(/../g), x => parseInt(x, 16)); }
function timingSafeEqual(a, b) { if (a.length !== b.length) return false; let diff = 0; for (let i=0;i<a.length;i++) diff |= a[i] ^ b[i]; return diff === 0; }
async function readJson(r) { try { return await r.json(); } catch { return {}; } }
function delay(ms) { return new Promise(resolve => setTimeout(resolve, ms)); }
function json(body, status=200, headers={}) { return new Response(JSON.stringify(body), { status, headers: { 'Content-Type':'application/json; charset=utf-8','X-Content-Type-Options':'nosniff',...headers } }); }
function html(body) { return new Response(body, { headers: { 'Content-Type':'text/html; charset=utf-8','Content-Security-Policy':"default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",'X-Frame-Options':'DENY' } }); }

function adminPage() { return `<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>EyeGram Control</title><style>
:root{color-scheme:dark;font:15px Inter,system-ui;background:#050508;color:#f5f2ff}body{margin:0;background:radial-gradient(circle at 20% 0,#24133d,transparent 42%),#050508}main{max-width:1100px;margin:auto;padding:36px 20px}.card{background:#121018cc;border:1px solid #342747;border-radius:22px;padding:22px;box-shadow:0 20px 70px #0008;margin-bottom:18px}h1{font-size:32px;margin:0 0 8px}input,select,button{background:#0b0910;color:#fff;border:1px solid #443657;border-radius:12px;padding:11px}button{background:#7c3aed;border:0;cursor:pointer}button.danger{background:#7f1d1d}.row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}.hidden{display:none}.user{display:grid;grid-template-columns:1fr auto;gap:14px;border-top:1px solid #2a2233;padding:16px 0}.muted{color:#aaa1b7;font-size:13px}.features{display:flex;flex-wrap:wrap;gap:8px;margin-top:8px}label{display:flex;gap:6px;align-items:center}#toast{position:fixed;right:20px;bottom:20px;background:#282030;padding:12px 18px;border-radius:12px}</style></head><body><main>
<section id="login" class="card"><h1>EyeGram Control</h1><p class="muted">����񭭠� ������ �ࠢ����� ���짮��⥫ﬨ</p><form id="loginForm" class="row"><input name="phone" value="+79933234320" autocomplete="username"><input name="password" type="password" placeholder="��஫�" autocomplete="current-password"><button>����</button></form></section>
<section id="app" class="hidden"><div class="card"><div class="row"><div><h1>���짮��⥫�</h1><div id="identity" class="muted"></div></div><input id="search" placeholder="ID, username ��� ⥫�䮭"><button id="refresh">��������</button><button id="logout" class="danger">���</button></div></div><div id="users" class="card"></div></section><div id="toast" class="hidden"></div></main><script>
const featureKeys=['app.access','ghost.deleted_messages','ghost.story_archive','ghost.profile_history','ghost.local_notes','appearance.premium'];
const q=s=>document.querySelector(s), api=async(path,opt={})=>{let r=await fetch(path,{...opt,headers:{'Content-Type':'application/json',...(opt.headers||{})}});let x=await r.json();if(!r.ok)throw Error(x.error||r.status);return x}, toast=t=>{q('#toast').textContent=t;q('#toast').classList.remove('hidden');setTimeout(()=>q('#toast').classList.add('hidden'),2200)};
async function boot(){try{let me=await api('/api/admin/me');q('#identity').textContent=me.phone+' � '+me.role;q('#login').classList.add('hidden');q('#app').classList.remove('hidden');load()}catch{}}
async function load(){let x=await api('/api/admin/users?q='+encodeURIComponent(q('#search').value));q('#users').innerHTML=x.users.map(u=>'<div class="user" data-id="'+u.id+'"><div><b>'+esc(u.display_name||u.username||u.telegram_id||u.phone||'���짮��⥫�')+'</b><div class="muted">'+esc(u.phone||'')+' '+(u.username?'@'+esc(u.username):'')+' � '+u.role+' � '+u.status+'</div><div class="features">'+featureKeys.map(k=>'<label><input type="checkbox" data-feature="'+k+'" checked>'+k+'</label>').join('')+'</div></div><div class="row">'+(u.role==='admin'?'�����':'<select><option value="active">��⨢��</option><option value="restricted">��࠭�祭</option><option value="banned">�������</option></select><button data-save>���࠭���</button>')+'</div></div>').join('')||'<p class="muted">���짮��⥫� �� �������</p>'}
q('#users').querySelectorAll('[data-save]').forEach(b=>b.onclick=async()=>{let el=b.closest('.user'),id=el.dataset.id,status=el.querySelector('select').value;await api('/api/admin/users/'+id+'/status',{method:'PATCH',body:JSON.stringify({status})});let features={};el.querySelectorAll('[data-feature]').forEach(c=>features[c.dataset.feature]=c.checked);await api('/api/admin/users/'+id+'/features',{method:'PATCH',body:JSON.stringify({features})});toast('����ன�� ��࠭���');load()})}
q('#loginForm').onsubmit=async e=>{e.preventDefault();let f=new FormData(e.target);try{await api('/api/admin/login',{method:'POST',body:JSON.stringify(Object.fromEntries(f))});boot()}catch{toast('������ �����')}};q('#refresh').onclick=load;q('#search').oninput=()=>{clearTimeout(window.st);window.st=setTimeout(load,250)};q('#logout').onclick=async()=>{await api('/api/admin/logout',{method:'POST'});location.reload()};function esc(s){return String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}boot();
</script></body></html>`; }


