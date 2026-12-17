import { chaosSchema, chaosRequest } from './chaos.js';
const encoder = new TextEncoder();
const supportedFeatures = new Set(['app.access', 'ghost.deleted_messages', 'appearance.premium','eyegram.premium','badge.developer','badge.early','badge.admin','badge.moderator','badge.support']);
const badgeKeys = [...supportedFeatures].filter(k=>k.startsWith('badge.'));

let nextExpiry = 0;
export default {
  async scheduled(_event,env) { await pruneActivity(env.DB); },
  async fetch(request, env, ctx) {
    if(ctx?.waitUntil && Date.now() >= nextExpiry && env.DB) {
      nextExpiry = Date.now()+300000;
      ctx.waitUntil(pruneActivity(env.DB).catch(()=>{ nextExpiry=Date.now()+30000; }));
    }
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
  const origin = request.headers.get('Origin');
  if (request.method !== 'GET' && origin && origin !== url.origin) return json({error:'invalid_origin'},403);
  if(path==='/api/v2/activity' && request.method==='POST'){
    await ensureRuntimeSchema(env);
    return activity(request,env);
  }
  if(path==='/api/v2/chaos/read'||path==='/api/v2/chaos/editor'){
    await ensureRuntimeSchema(env);
    return chaosRequest(request,env,null,{json,sha256,bearer,policyForUser,ownsPanel,auditStatement});
  }
  if(request.method==='POST' && path==='/api/v2/gifts')return giftAction(request,env);
  if (request.method === 'POST' && path === '/api/v2/badges/read') return readBadge(request,env);
  if (request.method === 'GET' && path === '/health') return json({ ok: true, service: 'eyegram-control', admin_revision:119, gifts_revision:120, identity_revision:121, policy_protocol: 2 });
  if (request.method === 'POST' && path === '/api/v2/installations') return enrollInstallation(request, env);
  if (request.method === 'POST' && path === '/api/v2/heartbeat') return installationHeartbeat(request, env);
  if (request.method === 'GET' && path === '/admin') return html(adminPage());
  if (request.method === 'POST' && path === '/api/v1/heartbeat') return json({ error: 'client_upgrade_required' }, 410);
  if (request.method === 'POST' && path === '/api/admin/login') return adminLogin(request, env);
  if (request.method === 'POST' && path === '/api/admin/logout') return adminLogout(request, env);

  if (path.startsWith('/api/admin/')) {
    const actor = await requireSession(request, env, 'admin');
    if (actor instanceof Response) return actor;
    if(path==='/api/admin/chaos/approve')return chaosRequest(request,env,actor,{json,sha256,bearer,policyForUser,ownsPanel,auditStatement});
    if (path === '/api/admin/overview') {
      if (request.method === 'GET') {
        const stats=await env.DB.prepare(`SELECT COUNT(*) total,
          COUNT(CASE WHEN active>=unixepoch()-86400 THEN 1 END) day,
          COUNT(CASE WHEN active>=unixepoch()-604800 THEN 1 END) week,
          COUNT(CASE WHEN active>=unixepoch()-2592000 THEN 1 END) month FROM device_activity`).first();
        return json({stats,notice:await notice(env)});
      }
      if (request.method === 'PATCH') {
        if (!ownsPanel(actor,env)) return json({error:'owner_only'},403);
        const {text,build}=await readJson(request);
        if(typeof text!=='string'||text.length>400||!Number.isSafeInteger(build)||build<0||build>999999)
          return json({error:'invalid_notice'},400);
        await env.DB.batch([
          env.DB.prepare('INSERT OR REPLACE INTO eye_notice(id,text,build) VALUES(1,?,?)').bind(text.trim(),build),
          auditStatement(env,actor.id,actor.id,'notice.changed',{build})
        ]);
        return json({ok:true});
      }
    }
    if (request.method === 'GET' && path === '/api/admin/me') return json({ ...publicUser(actor), is_owner: ownsPanel(actor,env), supported_features: [...supportedFeatures] });
    if (request.method === 'GET' && path === '/api/admin/users') return listUsers(url, env, actor);
    if (request.method === 'POST' && path === '/api/admin/link-installation') {
      await ensureRuntimeSchema(env);
      const body = await readJson(request);
      if (typeof body.installation_token !== "string" || !/^[0-9a-f]{64}$/i.test(body.installation_token || '')) return json({error:'invalid_installation'},400);
      const installed = await env.DB.prepare('SELECT * FROM installations WHERE token_hash=?').bind(await sha256(body.installation_token)).first();
      if (!installed) return json({error:'installation_not_found'},404);
      const deviceUser = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(installed.user_id).first();
      if (!deviceUser) return json({error:'installation_not_found'},404);
      if (deviceUser.id === actor.id) return json({ok:true,user_id:actor.id});
      if (!ownsPanel(actor,env) || normalizePhone(deviceUser.reported_phone || deviceUser.phone_e164) !== actor.phone_e164)
        return json({error:'account_mismatch'},403);
      if (deviceUser.role !== 'user' || deviceUser.telegram_id || effectiveStatus(deviceUser) !== 'active')
        return json({error:'link_not_allowed'},403);
      if ((actor.reported_telegram_id && deviceUser.reported_telegram_id && actor.reported_telegram_id !== deviceUser.reported_telegram_id) ||
          (await policyForUser(env,deviceUser)).blocked) return json({error:'link_not_allowed'},403);
      await env.DB.batch([
        env.DB.prepare(`UPDATE users SET username=COALESCE(?,username),display_name=COALESCE(?,display_name),
          reported_telegram_id=COALESCE(?,reported_telegram_id),last_ip=?,country=?,city=?,region=?,network_name=?,asn=?,colo=?,timezone=?,
          app_version=?,app_build=?,last_seen_at=?,updated_at=datetime('now') WHERE id=?`)
          .bind(deviceUser.username,deviceUser.display_name,deviceUser.reported_telegram_id,deviceUser.last_ip,
            deviceUser.country,deviceUser.city,deviceUser.region,deviceUser.network_name,deviceUser.asn,
            deviceUser.colo,deviceUser.timezone,deviceUser.app_version,deviceUser.app_build,deviceUser.last_seen_at,actor.id),
        env.DB.prepare('UPDATE installations SET user_id=? WHERE id=?').bind(actor.id,installed.id),
        env.DB.prepare("UPDATE users SET linked_to=? WHERE id=? AND NOT EXISTS (SELECT 1 FROM installations WHERE user_id=?)").bind(String(actor.id),deviceUser.id,deviceUser.id),
        auditStatement(env,actor.id,actor.id,'installation.linked',{source_id:deviceUser.id})
      ]);
      return json({ok:true,user_id:actor.id});
    }
    if (request.method === 'GET' && path === '/api/admin/audit') return listAudit(env);
    const match = path.match(/^\/api\/admin\/users\/(\d+)(?:\/(status|features|role))?$/);
    if (match && request.method === 'GET' && !match[2]) return userDetail(env, Number(match[1]));
    if (match && request.method === 'PATCH' && match[2] === 'status') return updateStatus(request, env, actor, Number(match[1]));
    if (match && request.method === 'PATCH' && match[2] === 'features') return updateFeatures(request, env, actor, Number(match[1]));
    if (match && request.method === 'PATCH' && match[2] === 'role') return updateRole(request, env, actor, Number(match[1]));
    return json({ error: 'not_found' }, 404);
  }

  if (request.method === 'POST' && path === '/api/auth/telegram') return telegramLogin(request, env);
  if (request.method === 'GET' && path === '/api/v1/policy') return getPolicy(request, env);
  return json({ error: 'not_found' }, 404);
}

function ownsPanel(user,env) {
  const owner = normalizePhone(env.ADMIN_PHONE);
  return Boolean(owner && user?.phone_e164 === owner && user.role === 'admin');
}

// One fixed window per credential, plus a separate ceiling per Cloudflare source.
async function reserveLogin(env, scope, value, limit) {
  const now = Math.floor(Date.now()/1000);
  const key = await sha256(scope + ':' + value);
  const row = await env.DB.prepare(`INSERT INTO admin_login_limits(bucket,attempts,expires) VALUES(?,1,?)
    ON CONFLICT(bucket) DO UPDATE SET
      attempts=CASE WHEN expires<=? THEN 1 ELSE attempts+1 END,
      expires=CASE WHEN expires<=? THEN excluded.expires ELSE expires END
    WHERE expires<=? OR attempts<?
    RETURNING expires`).bind(key,now+300,now,now,now,limit).first();
  if (row) return {key,expires:row.expires};
  const current = await env.DB.prepare('SELECT expires FROM admin_login_limits WHERE bucket=?').bind(key).first();
  const retry = Math.max(1,(current?.expires || now+1)-now);
  return json({error:'too_many_attempts',retry_after:retry},429,{'Retry-After':String(retry)});
}

async function adminLogin(request, env) {
  await ensureRuntimeSchema(env);
  const body = await readJson(request);
  await env.DB.prepare("DELETE FROM admin_login_limits WHERE bucket IN (SELECT bucket FROM admin_login_limits WHERE expires<=unixepoch() LIMIT 64)").run();
  const source = request.headers.get('CF-Connecting-IP');
  if (source) {
    const ip = await reserveLogin(env,'ip',source,30);
    if (ip instanceof Response) return ip;
  }
  const phone = normalizePhone(body.phone);
  const deviceLogin = body.installation_token !== undefined;
  const isOwner = !deviceLogin && Boolean(phone && phone === normalizePhone(env.ADMIN_PHONE));
  if (typeof body.password !== 'string' || !body.password || body.password.length > 256)
    return json({error:'invalid_credentials'},401);
  if (deviceLogin ? typeof body.installation_token !== 'string' || !/^[0-9a-f]{64}$/i.test(body.installation_token) : !phone)
    return json({error:'invalid_credentials'},401);
  const slot = await reserveLogin(env,deviceLogin?'device':'phone',deviceLogin?body.installation_token:phone,5);
  if (slot instanceof Response) return slot;
  let user = null;
  if (deviceLogin) {
    const secret = body.installation_token;
    if (typeof secret === 'string' && /^[0-9a-f]{64}$/i.test(secret)) {
      user = await env.DB.prepare(`SELECT u.* FROM installations i JOIN users u ON u.id=i.user_id
        WHERE i.token_hash=?`).bind(await sha256(secret)).first();
      if (ownsPanel(user,env)) user = null;
    }
  } else if (phone) {
    user = await env.DB.prepare('SELECT * FROM users WHERE phone_e164=?').bind(phone).first();
  }
  let valid = false;
  if (isOwner) {
    valid = await verifyPassword(body.password || '', env.ADMIN_PASSWORD_HASH || '');
    if (valid) user = await ensureAdmin(env, phone);
  } else if (user && ['admin', 'moderator'].includes(user.role)) {
    const credential = await env.DB.prepare('SELECT password_hash FROM admin_credentials WHERE user_id=?').bind(user.id).first();
    valid = Boolean(credential && await verifyPassword(body.password || '', credential.password_hash));
  }
  if (!valid || !user || effectiveBan(user) || (!isOwner && (effectiveStatus(user) === 'restricted' || (await policyForUser(env,user)).blocked))) {
    await delay(350);
    return json({ error: 'invalid_credentials' }, 401);
  }
  const token = randomToken();
  await env.DB.prepare('DELETE FROM admin_login_limits WHERE bucket=? AND expires=?').bind(slot.key,slot.expires).run();
  await createSession(env, user.id, token, 'admin', request);
  return json({ token, user: publicUser(user), is_owner: isOwner }, 200, {
    'Set-Cookie': cookie('eyegram_admin', token, Number(env.SESSION_TTL_SECONDS || 43200))
  });
}

async function adminLogout(request, env) {
  const tokens = new Set([bearer(request),cookieValue(request,'eyegram_admin')].filter(Boolean));
  for (const token of tokens) {
    await env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE token_hash=? AND kind='admin'").bind(await sha256(token)).run();
  }
  return json({ ok: true }, 200, { 'Set-Cookie': cookie('eyegram_admin', '', 0) });
}

async function telegramLogin(request, env) {
  if (!env.TELEGRAM_BOT_TOKEN) return json({ error: 'telegram_login_not_configured' }, 503);
  const body = await readJson(request);
  if (!await verifyTelegramLogin(body, env.TELEGRAM_BOT_TOKEN)) return json({ error: 'invalid_telegram_signature' }, 401);
  await ensureRuntimeSchema(env);
  const now = Math.floor(Date.now()/1000);
  await env.DB.prepare('DELETE FROM telegram_receipts WHERE expires < ?').bind(now).run();
  const receipt = await env.DB.prepare('INSERT INTO telegram_receipts(signature,expires) VALUES(?,?) ON CONFLICT DO NOTHING RETURNING expires')
    .bind(body.hash.toLowerCase(),Number(body.auth_date)+300).first();
  if (!receipt) return json({error:'telegram_login_replayed'},401);
  const telegramId = String(body.id || '');
  const user = await env.DB.prepare(`INSERT INTO users(telegram_id,username,display_name,last_seen_at)
    VALUES(?,?,?,datetime('now')) ON CONFLICT(telegram_id) DO UPDATE SET username=excluded.username,
    display_name=excluded.display_name,last_seen_at=datetime('now'),updated_at=datetime('now') RETURNING *`)
    .bind(telegramId, body.username || null, [body.first_name, body.last_name].filter(Boolean).join(' ') || null).first();
  if (effectiveBan(user)) return json({ error: 'banned', reason: user.ban_reason, expires_at: user.ban_expires_at }, 403);
  const policy = await policyForUser(env,user);
  if (policy.blocked) return json({error:'access_disabled'},403);
  const token = randomToken();
  await createSession(env, user.id, token, 'app', request);
  return json({ token, user: publicUser(user), policy });
}

async function getPolicy(request, env) {
  const user = await requireSession(request, env, 'app');
  if (user instanceof Response) return user;
  if (effectiveBan(user)) return json({ error: 'banned', reason: user.ban_reason, expires_at: user.ban_expires_at }, 403);
  const policy = await policyForUser(env,user);
  if (policy.blocked) return json({error:'access_disabled'},403);
  return json(policy, 200, { 'Cache-Control': 'private, no-store' });
}

async function listUsers(url, env, actor) {
  await ensureRuntimeSchema(env);
  const raw = (url.searchParams.get('q') || '').trim().slice(0,128);
  const offset = Number(url.searchParams.get("offset") || 0);
  if (!Number.isSafeInteger(offset) || offset<0) return json({error:"invalid_offset"},400);
  const receipt = /^[№#]\s*(\d+)$/.exec(raw)?.[1] || '';
  const query = /^[+\d ()-]+$/.test(raw) ? raw.replace(/[ ()+-]/g,'') : raw.replace(/^@/,'');
  const like = `%${query.replaceAll('%', '\\%').replaceAll('_', '\\_')}%`;
  const rows = await env.DB.prepare(`SELECT u.*, COUNT(o.feature_key) override_count FROM users u
    LEFT JOIN user_feature_overrides o ON o.user_id=u.id
    WHERE u.linked_to IS NULL AND ((?<>'' AND CAST(u.id AS TEXT)=?) OR (?='' AND (?='' OR u.phone_e164 LIKE ? ESCAPE '\\' OR u.username LIKE ? ESCAPE '\\' OR u.telegram_id LIKE ? ESCAPE '\\' OR u.reported_phone LIKE ? ESCAPE '\\' OR u.reported_telegram_id LIKE ? ESCAPE '\\' OR u.display_name LIKE ? ESCAPE '\\')
    ))
    GROUP BY u.id ORDER BY CASE WHEN CAST(u.id AS TEXT)=? THEN 0 ELSE 1 END,
      u.last_seen_at DESC, u.id DESC LIMIT 201 OFFSET ?`)
    .bind(receipt,receipt,receipt,query,like,like,like,like,like,like,query,offset).all();
  const truncated = rows.results.length > 200;
  if (truncated) rows.results.pop();
  const users = [];
  if (rows.results.length) {
    const ids = rows.results.map(u=>u.id);
    const catalog = (await env.DB.prepare('SELECT feature_key,default_enabled FROM feature_catalog').all()).results;
    const byUser = new Map();
    for (let i=0;i<ids.length;i+=90) {
      const chunk = ids.slice(i,i+90);
      const overrides = await env.DB.prepare('SELECT user_id,feature_key,enabled,expires_at FROM user_feature_overrides WHERE user_id IN ('+chunk.map(()=>'?').join(',')+')').bind(...chunk).all();
      for (const o of overrides.results) byUser.set(o.user_id+':'+o.feature_key,o);
    }
    for (const row of rows.results) {
      const policy = computePolicy(row,catalog.map(c=>({...c,...byUser.get(row.id+':'+c.feature_key)})));
      const item = {...policy.user, features:policy.features};
      if (!item.display_name && !item.username && !item.phone) item.display_name = 'EyeGram №' + item.id;
      const editable = !mutationError(actor,row,env,'status');
      item.can_change_status = editable;
      item.can_change_features = !mutationError(actor,row,env,'features');
      item.can_assign_role = editable && ownsPanel(actor,env);
      item.can_change_role = item.can_assign_role || (editable && actor.role==='admin' && row.role!=='user');
      item.configured_features = policy.configured_features;
      item.protection = actor.id===row.id?'self':ownsPanel(row,env)?'owner':null;
      users.push(item);
    }
  }
  return json({ users, offset, limit: 200, truncated, device_admin_login:true, supported_features: [...supportedFeatures] });
}

function mutationError(actor, target, env, permission) {
  if (!target || target.linked_to) return json({ error: 'user_not_found' }, 404);
  if (target.id === actor.id || ownsPanel(target,env)) return json({ error: 'protected_user' }, 403);
  if (target.role !== 'user' && actor.role !== 'admin') return json({ error: 'owner_required' }, 403);
  if (permission === 'features' && actor.role === 'moderator') return json({ error: 'permission_denied' }, 403);
  return null;
}
function mutationExpiry(value) {
  if (value === undefined || value === null || value === '') return null;
  const ms = Date.parse(value);
  if (!Number.isFinite(ms) || ms <= Date.now()) throw new Error('invalid_expiry');
  return new Date(ms).toISOString();
}
function auditStatement(env, actor, target, action, details) {
  return env.DB.prepare('INSERT INTO audit_log(actor_user_id,target_user_id,action,details_json) VALUES(?,?,?,?)')
    .bind(actor, target, action, JSON.stringify(details));
}
async function userDetail(env, id) {
  const row = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(id).first();
  if (!row || row.linked_to) return json({ error: 'user_not_found' }, 404);
  const policy = await policyForUser(env, row);
  return json({ user: { ...publicUser(row), configured_features:policy.configured_features, features: policy.features }, policy, supported_features: [...supportedFeatures] });
}
async function updateStatus(request, env, actor, targetId) {
  const body = await readJson(request);
  if (!['active','restricted','banned'].includes(body.status)) return json({ error: 'invalid_status' },400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  const denied = mutationError(actor,target,env,'status'); if (denied) return denied;
  let expiry; try { expiry = mutationExpiry(body.expires_at); } catch { return json({error:'invalid_expiry'},400); }
  const reason = typeof body.reason === 'string' ? body.reason.trim().slice(0,500) : null;
  const statements = [
    env.DB.prepare("UPDATE users SET status=?,ban_reason=?,ban_expires_at=?,updated_at=datetime('now') WHERE id=?")
      .bind(body.status,body.status === 'active' ? null : reason,body.status === 'active' ? null : expiry,targetId),
    auditStatement(env,actor.id,targetId,'user.status_changed',{status:body.status,reason,expires_at:expiry})
  ];
  // Keep the installation credential: a blocked device must still fetch its ban and later unban.
  if (body.status !== 'active') statements.push(env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE user_id=? AND kind='admin'").bind(targetId));
  await env.DB.batch(statements);
  return userDetail(env,targetId);
}
async function updateFeatures(request, env, actor, targetId) {
  const body = await readJson(request);
  if (!body.features || Array.isArray(body.features) || typeof body.features !== 'object' || !Object.keys(body.features).length) return json({error:'invalid_features'},400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  const denied = mutationError(actor,target,env,'features'); if (denied) return denied;
  let expiry; try { expiry = mutationExpiry(body.expires_at); } catch { return json({error:'invalid_expiry'},400); }
  // Validate the entire patch before writing anything.
  for (const [key,value] of Object.entries(body.features)) {
    if (!supportedFeatures.has(key)) return json({error:'feature_not_supported',feature:key},409);
    if (![true,false,null].includes(value)) return json({error:'invalid_feature',feature:key},400);
  }
  const selected=badgeKeys.filter(key=>body.features[key]===true);
  if (selected.length>1) return json({error:'one_badge_only'},400);
  if (selected.length) for (const key of badgeKeys) if(key!==selected[0]) body.features[key]=null;
  const reason = typeof body.reason === 'string' ? body.reason.trim().slice(0,500) : null;
  const statements = Object.entries(body.features).map(([key,value]) => value === null
    ? env.DB.prepare('DELETE FROM user_feature_overrides WHERE user_id=? AND feature_key=?').bind(targetId,key)
    : env.DB.prepare(`INSERT INTO user_feature_overrides(user_id,feature_key,enabled,reason,expires_at)
      VALUES(?,?,?,?,?) ON CONFLICT(user_id,feature_key) DO UPDATE SET enabled=excluded.enabled,
      reason=excluded.reason,expires_at=excluded.expires_at,updated_at=datetime('now')`).bind(targetId,key,value ? 1 : 0,reason,expiry));
  statements.push(env.DB.prepare("UPDATE users SET updated_at=datetime('now') WHERE id=?").bind(targetId));
  if (body.features['app.access'] === false)
    statements.push(env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE user_id=? AND kind='admin'").bind(targetId));
  statements.push(auditStatement(env,actor.id,targetId,'user.features_changed',{features:body.features,reason}));
  await env.DB.batch(statements);
  return userDetail(env,targetId);
}

async function updateRole(request, env, actor, targetId) {
  const body = await readJson(request);
  if (!ownsPanel(actor,env) && (actor.role!=='admin' || body.role!=='user'))
    return json({error:'owner_required'},403);
  if (!['user','moderator','admin'].includes(body.role)) return json({error:'invalid_role'},400);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(targetId).first();
  if (!target || target.linked_to || target.id === actor.id) return json({error:'protected_user'},403);
  if (ownsPanel(target,env)) return json({error:"protected_user"},403);
  if (body.role !== 'user' && (effectiveStatus(target) === 'restricted' || (await policyForUser(env,target)).blocked))
    return json({error:'restore_access_first'},409);
  if (body.role !== 'user') {
    if (typeof body.password !== 'string' || body.password.trim().length < 10 || body.password.length > 256)
      return json({error:'invalid_admin_password'},400);
    const linked = await env.DB.prepare('SELECT id FROM installations WHERE user_id=? LIMIT 1').bind(targetId).first();
    if (!linked && !target.phone_e164) return json({error:'installation_required'},409);
  }
  // A reported phone or Telegram ID never becomes a login identifier.
  const passwordHash = body.role === 'user' ? null : await hashPassword(String(body.password));
  const statements = [
    env.DB.prepare("UPDATE users SET role=?,updated_at=datetime('now') WHERE id=?").bind(body.role,targetId),
    env.DB.prepare("UPDATE sessions SET revoked_at=datetime('now') WHERE user_id=? AND kind='admin'").bind(targetId)
  ];
  if (body.role === 'user') statements.push(env.DB.prepare('DELETE FROM admin_credentials WHERE user_id=?').bind(targetId));
  else statements.push(env.DB.prepare(`INSERT INTO admin_credentials(user_id,password_hash,permissions_json,updated_at)
    VALUES(?,?,?,datetime('now')) ON CONFLICT(user_id) DO UPDATE SET password_hash=excluded.password_hash,
    permissions_json=excluded.permissions_json,updated_at=datetime('now')`)
    .bind(targetId,passwordHash,JSON.stringify(body.role === 'admin' ? ['users.read','users.write','features.write'] : ['users.read','users.write'])));
  statements.push(auditStatement(env,actor.id,targetId,'user.role_changed',{role:body.role}));
  await env.DB.batch(statements);
  return userDetail(env,targetId);
}

async function enrollInstallation(request, env) {
  await ensureRuntimeSchema(env);
  const body = await readJson(request);
  // This is an installation credential, NOT proof of Telegram identity.
  if (typeof body.installation_id !== 'string' || typeof body.installation_token !== 'string') return json({error:'invalid_installation'},400);
  const id = String(body.installation_id || '');
  const token = String(body.installation_token || '');
  if (!/^[0-9a-f-]{36}$/i.test(id) || !/^[0-9a-f]{64}$/i.test(token)) return json({error:'invalid_installation'},400);
  const digest = await sha256(token);
  let registration = await env.DB.prepare('SELECT * FROM installations WHERE id=?').bind(id).first();
  if (registration && !timingSafeEqual(encoder.encode(registration.token_hash),encoder.encode(digest))) return json({error:'installation_conflict'},409);
  if (body.telegram_id != null && !['string','number'].includes(typeof body.telegram_id)) return json({error:'invalid_telegram_id'},400);
  const tid = String(body.telegram_id ?? '').trim();
  if (tid && !/^[1-9][0-9]{0,19}$/.test(tid)) return json({error:'invalid_telegram_id'},400);
  const phone = normalizePhone(body.phone);
  const field = (value,limit)=>typeof value==='string' ? value.trim().slice(0,limit) : null;
  const username = field(body.username,64), name = field(body.display_name,128);
  if (!registration) {
    const marker = crypto.randomUUID();
    try {
      await env.DB.batch([
        env.DB.prepare(`INSERT INTO users(installation_id,reported_phone,reported_telegram_id,username,display_name)
          VALUES(?,?,?,?,?)`).bind(marker,phone,tid||null,username||null,name||null),
        env.DB.prepare(`INSERT INTO installations(id,user_id,token_hash)
          SELECT ?,id,? FROM users WHERE installation_id=?`).bind(id,digest,marker)
      ]);
    } catch (error) {
      registration = await env.DB.prepare('SELECT * FROM installations WHERE id=?').bind(id).first();
      if (!registration || registration.token_hash!==digest) {
        if (/unique constraint/i.test(String(error))) return json({error:'installation_conflict'},409);
        throw error;
      }
    }
  }
  if (registration && (tid || phone || username!==null || name!==null)) {
    const change = await env.DB.prepare(`UPDATE users SET
      username=CASE WHEN ? IS NULL THEN username ELSE NULLIF(?,'') END,
      display_name=COALESCE(NULLIF(?,''),display_name),
      reported_telegram_id=COALESCE(NULLIF(?,''),reported_telegram_id),
      reported_phone=COALESCE(?,reported_phone),updated_at=datetime('now')
      WHERE id=? AND (telegram_id IS NULL OR telegram_id=?)
      AND (NULLIF(reported_telegram_id,'') IS NULL OR reported_telegram_id=? OR ?='')
      RETURNING id`).bind(username,username,name,tid,phone,registration.user_id,tid,tid,tid).first();
    if (!change) return json({error:'installation_account_mismatch'},409);
  }
  return installationHeartbeat(request,env,body,token);
}
async function installationHeartbeat(request, env, suppliedBody, suppliedToken) {
  await ensureRuntimeSchema(env);
  const token = suppliedToken || bearer(request);
  if (!token || !/^[0-9a-f]{64}$/i.test(token)) return json({error:'unauthorized'},401);
  const registration = await env.DB.prepare('SELECT * FROM installations WHERE token_hash=?').bind(await sha256(token)).first();
  if (!registration) return json({error:'unauthorized'},401);
  const body = suppliedBody || await readJson(request);
  // Cloudflare-provided metadata only; ignore every IP/geo field submitted by the client.
  const cf = request.cf || {};
  const ip = request.headers.get('CF-Connecting-IP') || null;
  await env.DB.prepare(`UPDATE users SET last_seen_at=datetime('now'),last_ip=?,country=?,region=?,city=?,timezone=?,colo=?,
    asn=?,network_name=?,app_version=?,app_build=? WHERE id=?`)
    .bind(ip,cf.country || null,cf.region || null,cf.city || null,cf.timezone || null,cf.colo || null,
      cf.asn ? String(cf.asn) : null,cf.asOrganization || null,String(body.app_version || '').slice(0,30),
      String(body.build || '').slice(0,30),registration.user_id).run();
  const user = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(registration.user_id).first();
  await env.DB.prepare(`INSERT INTO device_activity(device,active) VALUES(?,unixepoch())
    ON CONFLICT(device) DO UPDATE SET active=unixepoch() WHERE active<unixepoch()-300`).bind(registration.id).run();
  if (body.badge_hidden===true) {
    await env.DB.prepare('DELETE FROM profile_marks WHERE device=?').bind(registration.id).run();
  } else if (validBadgeKey(body.badge_key)) {
    await env.DB.prepare(`INSERT INTO profile_marks(device,profile_key,seen) VALUES(?,?,unixepoch())
      ON CONFLICT(device) DO UPDATE SET seen=unixepoch() WHERE profile_key=excluded.profile_key AND seen<unixepoch()-3600`)
      .bind(registration.id,body.badge_key).run();
  }
  if (['aurora','sunset','ocean','plain'].includes(body.profile_style))
    await env.DB.prepare('UPDATE profile_marks SET style=? WHERE device=? AND style<>?').bind(body.profile_style,registration.id,body.profile_style).run();
  const policy=await policyForUser(env,user);
  const mark=await env.DB.prepare('SELECT profile_key,style FROM profile_marks WHERE device=?').bind(registration.id).first();
  const synced=body.badge_hidden===true ? !mark : !!mark && mark.profile_key===body.badge_key && mark.style===body.profile_style;
  const profile={synced,hidden:!mark,style:mark?.style||'plain',badge:displayBadge(user,policy),...await wornGift(env,user,policy)};
  return json({ok:true,profile,notice:await notice(env),owner_login:ownsPanel(user,env),policy},200,{'Cache-Control':'private, no-store'});
}

const schemaPromises = new WeakMap();
async function ensureRuntimeSchema(env) {
  if (schemaPromises.has(env.DB)) return schemaPromises.get(env.DB);
  const promise = (async () => {
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS admin_login_limits(bucket TEXT PRIMARY KEY, attempts INTEGER NOT NULL, expires INTEGER NOT NULL)').run();
    await env.DB.prepare('CREATE INDEX IF NOT EXISTS login_expiry ON admin_login_limits(expires)').run();
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS telegram_receipts(signature TEXT PRIMARY KEY, expires INTEGER NOT NULL)').run();
    const result = await env.DB.prepare('PRAGMA table_info(users)').all();
    const existing = new Set(result.results.map(x=>x.name));
    for (const name of ['linked_to','last_ip','country','region','city','timezone','colo','installation_id','last_user_agent','app_version','app_build','reported_phone','reported_telegram_id','asn','network_name']) {
      if (!existing.has(name)) await env.DB.prepare(`ALTER TABLE users ADD COLUMN ${name} TEXT`).run();
    }
    await env.DB.prepare(`CREATE TABLE IF NOT EXISTS installations (
      id TEXT PRIMARY KEY,user_id INTEGER NOT NULL REFERENCES users(id),token_hash TEXT NOT NULL UNIQUE,
      created_at TEXT NOT NULL DEFAULT (datetime('now')))`).run();
    await env.DB.prepare(`CREATE TABLE IF NOT EXISTS profile_marks (
      device TEXT PRIMARY KEY REFERENCES installations(id) ON DELETE CASCADE,
      profile_key TEXT NOT NULL, seen INTEGER NOT NULL)`).run();
    await env.DB.prepare('CREATE INDEX IF NOT EXISTS marks_by_key ON profile_marks(profile_key,seen)').run();
    if (!(await env.DB.prepare('PRAGMA table_info(profile_marks)').all()).results.some(c=>c.name==='style'))
      await env.DB.prepare("ALTER TABLE profile_marks ADD COLUMN style TEXT NOT NULL DEFAULT 'plain'").run();
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS device_activity(device TEXT PRIMARY KEY,active INTEGER NOT NULL)').run();
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS eye_notice(id INTEGER PRIMARY KEY,text TEXT NOT NULL,build INTEGER NOT NULL)').run();
    await env.DB.prepare("INSERT OR IGNORE INTO feature_catalog(feature_key,title,description,default_enabled) VALUES('eyegram.premium','EyeGram Premium','Profile themes',0)").run();
    await env.DB.prepare("INSERT OR IGNORE INTO feature_catalog(feature_key,title,description,default_enabled) VALUES('badge.developer','Developer','Profile badge',0),('badge.early','Early member','Profile badge',0)").run();
    await env.DB.prepare("INSERT OR IGNORE INTO feature_catalog(feature_key,title,description,default_enabled) VALUES('badge.admin','Admin','Display only',0),('badge.moderator','Moderator','Display only',0),('badge.support','Supporter','Display only',0)").run();
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS eg_collection(serial INTEGER PRIMARY KEY AUTOINCREMENT,user_id INTEGER NOT NULL REFERENCES users(id),gift INTEGER NOT NULL,paid INTEGER NOT NULL CHECK(paid>=0),UNIQUE(user_id,gift))').run();
    await env.DB.prepare('CREATE TABLE IF NOT EXISTS eg_pins(user_id INTEGER PRIMARY KEY REFERENCES users(id),gift INTEGER,emblem TEXT)').run();
    await chaosSchema(env.DB);
    await upgradeGifts(env.DB);
    for(const sql of socialDDL)await env.DB.prepare(sql).run();
    await env.DB.prepare(`CREATE TABLE IF NOT EXISTS admin_credentials (
      user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,password_hash TEXT NOT NULL,
      permissions_json TEXT NOT NULL DEFAULT '[]',updated_at TEXT NOT NULL DEFAULT (datetime('now')))`).run();
  })();
  schemaPromises.set(env.DB,promise);
  try { await promise; } catch (error) { schemaPromises.delete(env.DB); throw error; }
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
  return computePolicy(user,rows.results);
}

function computePolicy(user,rows) {
  const now = Date.now();
  const features = {};
  for (const row of rows) {
    const overrideActive = row.enabled !== null && row.enabled !== undefined && (!row.expires_at || Date.parse(row.expires_at) > now);
    features[row.feature_key] = overrideActive ? Boolean(row.enabled) : Boolean(row.default_enabled);
  }
  const configured_features={...features};
  if (user.role==='admin' && effectiveStatus(user)==='active' && features['app.access']) {
    for (const k of ['appearance.premium','eyegram.premium','ghost.deleted_messages']) {
      const row=rows.find(r=>r.feature_key===k);
      if (row && (row.enabled==null || (row.expires_at && Date.parse(row.expires_at)<=now))) features[k]=configured_features[k]=true;
    }
  }
  if (effectiveBan(user)) features['app.access'] = false;
  if (effectiveStatus(user) === 'restricted' || !features['app.access']) {
    features['ghost.deleted_messages'] = false;
    features['appearance.premium'] = false;
    features['eyegram.premium'] = false;
  }
  const status = effectiveStatus(user);
  return { version: 2, configured_features, user: { ...publicUser(user), status }, features, supported_features: [...supportedFeatures], blocked: features['app.access'] === false, fetched_at: new Date().toISOString() };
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
  await ensureRuntimeSchema(env);
  const token = kind === 'admin' ? (bearer(request) || cookieValue(request, 'eyegram_admin')) : bearer(request);
  if (!token) return json({ error: 'unauthorized' }, 401);
  const row = await env.DB.prepare(`SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id
    WHERE s.token_hash=? AND s.kind=? AND s.revoked_at IS NULL AND julianday(s.expires_at)>julianday('now')`).bind(await sha256(token), kind).first();
  if (!row || (kind === 'admin' && (!['admin', 'moderator'].includes(row.role) || effectiveStatus(row) === 'restricted' || (await policyForUser(env,row)).blocked))) return json({ error: 'unauthorized' }, 401);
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
  if (typeof hash !== 'string' || !/^[a-fA-F0-9]{64}$/.test(hash) ||
      !/^[1-9]\d{0,15}$/.test(String(data.id)) || !Number.isSafeInteger(Number(data.id)) ||
      !Number.isSafeInteger(authDate) || authDate > Math.floor(Date.now()/1000)+30 || Date.now()/1000-authDate > 300 ||
      Object.entries(data).some(([k,v])=> !/^[a-z_]+$/.test(k) || !['string','number'].includes(typeof v) || /[\r\n]/.test(String(v)))) return false;
  const check = Object.entries(data).filter(([k, v]) => k !== 'hash' && v !== undefined && v !== null)
    .sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0).map(([k, v]) => `${k}=${v}`).join('\n');
  const secret = await crypto.subtle.digest('SHA-256', encoder.encode(botToken));
  const key = await crypto.subtle.importKey('raw', secret, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(check)));
  return timingSafeEqual(signature, hexBytes(hash));
}

async function audit(env, actor, target, action, details) {
  await env.DB.prepare('INSERT INTO audit_log(actor_user_id,target_user_id,action,details_json) VALUES(?,?,?,?)')
    .bind(actor, target, action, JSON.stringify(details)).run();
}

function publicUser(u) { return { identity_verified: Boolean(u.telegram_id), reported_phone: u.reported_phone, reported_telegram_id: u.reported_telegram_id, asn: u.asn, network_name: u.network_name, id: u.id, telegram_id: u.telegram_id, phone: u.phone_e164, username: u.username, display_name: u.display_name, role: u.role, status: effectiveStatus(u), ban_reason: effectiveStatus(u)==="active"?null:u.ban_reason, ban_expires_at: effectiveStatus(u)==="active"?null:u.ban_expires_at, created_at: u.created_at, updated_at: u.updated_at, last_seen_at: u.last_seen_at, last_ip: u.last_ip, country: u.country, region: u.region, city: u.city, timezone: u.timezone, colo: u.colo, app_version: u.app_version, app_build: u.app_build, override_count: u.override_count }; }
function effectiveStatus(u) {
  return ['restricted','banned'].includes(u.status) && u.ban_expires_at && Date.parse(u.ban_expires_at)<=Date.now() ? 'active' : u.status;
}
function effectiveBan(u) { return effectiveStatus(u)==='banned'; }
function normalizePhone(v) {
  if (typeof v !== 'string') return null;
  const s = v.replace(/[ ()-]/g,'');
  return /^\+[1-9]\d{6,14}$/.test(s) ? s : null;
}
function bearer(r) { const h = r.headers.get('Authorization') || ''; return h.startsWith('Bearer ') ? h.slice(7) : null; }
function cookieValue(r, name) { const match = (r.headers.get('Cookie') || '').match(new RegExp(`(?:^|;\\s*)${name}=([^;]*)`)); try { return match ? decodeURIComponent(match[1]) : null; } catch { return null; } }
function cookie(name, value, maxAge) { return `${name}=${encodeURIComponent(value)}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${maxAge}`; }
function randomToken() { const b = crypto.getRandomValues(new Uint8Array(32)); return base64url(b); }
async function sha256(v) { return [...new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(v)))].map(x => x.toString(16).padStart(2, '0')).join(''); }
function base64url(bytes) { return btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, ''); }
function fromBase64url(v) { return Uint8Array.from(atob(v.replaceAll('-', '+').replaceAll('_', '/') + '==='.slice((v.length + 3) % 4)), c => c.charCodeAt(0)); }
function hexBytes(v) { if (!/^[0-9a-f]{64}$/i.test(v)) return new Uint8Array(); return Uint8Array.from(v.match(/../g), x => parseInt(x, 16)); }
function timingSafeEqual(a, b) { if (a.length !== b.length) return false; let diff = 0; for (let i=0;i<a.length;i++) diff |= a[i] ^ b[i]; return diff === 0; }
async function readJson(r) { try { const data = await r.json(); return data && typeof data==="object" && !Array.isArray(data) ? data : {}; } catch { return {}; } }
function delay(ms) { return new Promise(resolve => setTimeout(resolve, ms)); }
function json(body, status=200, headers={}) { return new Response(JSON.stringify(body), { status, headers: { 'Content-Type':'application/json; charset=utf-8','X-Content-Type-Options':'nosniff','Cache-Control':'no-store',...headers } }); }
function html(body) { return new Response(body, { headers: { 'Content-Type':'text/html; charset=utf-8','Content-Security-Policy':"default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",'Cache-Control':'no-store','X-Frame-Options':'DENY' } }); }

function adminPage() { return `<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>EyeGram Admin</title>
<style>
body{background:#09090e;color:#f1efff;font:16px system-ui;max-width:880px;margin:auto;padding:20px}
article,form{padding:16px;background:#191821;border:1px solid #38334c;border-radius:18px;margin-bottom:12px;overflow-wrap:anywhere}
button,input{font:inherit;color:inherit;background:#302949;border:0;border-radius:10px;padding:10px;margin:4px;max-width:90%}
button{cursor:pointer}button:disabled{opacity:.55}p{color:#c2bcd8}output{display:block;margin:12px;color:#ccafff}
</style><h1>EyeGram Admin</h1>
<form id="login" hidden><input type="tel" autocomplete="username" placeholder="Телефон" required>
<input type="password" autocomplete="current-password" placeholder="Пароль" required><button>Войти</button></form>
<form id="tools" hidden><input type="search" placeholder="Имя, телефон, ID, №"><button>Найти</button>
<button type="button" id="logout">Выйти</button></form><output id="message"></output>
<main></main><script>
const get=s=>document.querySelector(s), login=get('#login'), tools=get('#tools'), main=get('main'), message=get('output');
let offset=0, query='';
function clearPanel(){
  main.replaceChildren(); tools.reset(); tools.hidden=true; login.hidden=false; query=''; offset=0;
}
async function api(path,method='GET',body){
  const r=await fetch('/api/admin/'+path,{method,cache:'no-store',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
  if(r.status===401) clearPanel();
  if(r.status===429) throw Error('Слишком много попыток. Повторите через '+r.headers.get('Retry-After')+' с.');
  if(!r.ok) throw Error(r.status===401?'Проверьте доступ и войдите снова':'Ошибка сервера '+r.status);
  return r.json();
}
async function run(task){
  document.body.inert=true;
  message.textContent='Загрузка…';
  try { await task(); }
  catch(e){ message.textContent=e.message; }
  finally { document.body.inert=false; }
}
function add(parent,tag,label,action){
  const el=document.createElement(tag);
  el.textContent=label;
  if(action) el.onclick=()=>run(action);
  parent.append(el);
  return el;
}
async function change(u,field,value,label){
  if(!confirm(label+' · №'+u.id+'?')) {message.textContent='Отменено';return;}
  const path='users/'+u.id, status=field==='status';
  let result='Изменение не подтверждено';
  try {
    await api(path+(status?'/status':'/features'),'PATCH',status?{status:value}:{features:{[field]:value}});
    const fresh=(await api(path)).user;
    if((status?fresh.status:fresh.features[field])===value) result='Подтверждено · №'+u.id;
  } finally { if(!tools.hidden) await load(offset,result); }
}
async function load(page,notice){
  main.replaceChildren();
  const data=await api('users?q='+encodeURIComponent(query)+'&offset='+page);
  offset=page; tools.hidden=false; login.hidden=true;
  message.textContent=notice || (data.users.length?'Показано '+data.users.length+' · с позиции '+(page+1):'Никого не найдено');
  for(const u of data.users){
    const card=add(main,'article','');
    add(card,'strong','№'+u.id+' · '+(u.display_name||'Без имени')+(u.username?' @'+u.username:''));
    add(card,'p',[u.role,u.status,u.last_seen_at].filter(Boolean).join(' · '));
    add(card,'p','Telegram ID '+(u.telegram_id||u.reported_telegram_id||'—')+(u.identity_verified?' ✓':' (не подтверждён)')+' · '+(u.phone||u.reported_phone||'нет номера'));
    if(u.can_change_status) for(const [v,label] of Object.entries({active:'Активировать',restricted:'Ограничить',banned:'Заблокировать'})){
      if(u.status!==v) add(card,'button',label,()=>change(u,'status',v,label));
    }
    const row=add(card,'div','');
    for(const k of data.supported_features){
      const label=({'app.access':'Приложение','ghost.deleted_messages':'Удалённые сообщения','appearance.premium':'Оформление'})[k]||k;
      const value=(u.configured_features||u.features)[k];
      const btn=add(row,'button',label+(value?' · вкл':' · выкл'),()=>change(u,k,!value,(value?'Отключить ':'Включить ')+label));
      btn.disabled=!u.can_change_features||typeof value!=='boolean';
    }
  }
  if(page) add(main,'button','Назад',()=>load(Math.max(0,page-data.limit)));
  if(data.truncated) add(main,'button','Далее',()=>load(page+data.limit));
}
login.onsubmit=e=>{
  e.preventDefault();
  const body={phone:login.elements[0].value,password:login.elements[1].value};
  login.reset();
  run(async()=>{await api('login','POST',body);tools.hidden=false;login.hidden=true;await load(0)});
};
tools.onsubmit=e=>{e.preventDefault();query=tools.elements[0].value;run(()=>load(0))};
get('#logout').onclick=()=>run(async()=>{
  clearPanel();await api('logout','POST');message.textContent='Сеанс завершён';
});
run(async()=>{login.hidden=false;await load(0)});
</script></html>`; }

// An installation reports membership only. Display marks never authorize panel access.
function validBadgeKey(key) { return typeof key==='string' && /^[a-f0-9]{64}$/.test(key); }
async function readBadge(request,env) {
  const token=bearer(request);
  if (!/^[0-9a-f]{64}$/i.test(token||'')) return json({error:'unauthorized'},401);
  await ensureRuntimeSchema(env);
  const viewer=await env.DB.prepare('SELECT u.* FROM installations i JOIN users u ON u.id=i.user_id WHERE i.token_hash=?')
    .bind(await sha256(token)).first();
  if (!viewer || (await policyForUser(env,viewer)).blocked) return json({error:'forbidden'},403);
  const {key}=await readJson(request);
  if (!validBadgeKey(key)) return json({error:'invalid_key'},400);
  const rows=await env.DB.prepare(`SELECT u.*,p.style AS profile_style FROM profile_marks p JOIN installations i ON p.device=i.id
    JOIN users u ON u.id=i.user_id WHERE p.profile_key=? AND p.seen>unixepoch()-2592000
    ORDER BY (u.role='admin' AND u.status='active') DESC,p.seen DESC LIMIT 10`).bind(key).all();
  for (const target of rows.results) {
    const policy=await policyForUser(env,target);
    if (policy.blocked) continue;
    const badge=displayBadge(target,policy);
    const premium=policy.features['eyegram.premium']===true && policy.features['appearance.premium']===true;
    return json({badge,...(premium?{style:target.profile_style,premium:true}:{}),...await wornGift(env,target,policy)});
  }
  return json({badge:null});
}

async function notice(env) {
  return await env.DB.prepare('SELECT text,build FROM eye_notice WHERE id=1').first() || {text:'',build:0};
}

function displayBadge(target,policy) {
  if(effectiveStatus(target)!=='active'||policy.blocked) return 'member';
  const assigned=badgeKeys.find(k=>policy.features[k]);
  return assigned?assigned.slice(6):target.role==='user'?'member':target.role;
}

function allowsGift(g,user,policy,env) {
  return !!g && effectiveStatus(user)==='active' && !policy.blocked &&
    (ownsPanel(user,env)||g.gate==='public'||(g.gate==='admin'&&user.role==='admin')||
    (g.gate==='developer'&&policy.features['badge.developer']===true)||
    (g.gate==='premium'&&policy.features['eyegram.premium']===true));
}
// Issuance weights are percentages, not observed frequencies.
const titles=["Cuban Cigar","Black Lighter","Golden Skull","Mafia Ring","Black Rose","Ace of Spades","Phantom Mask","Silver Chain","Vinyl Record","Vintage Microphone","Evil Vision","Cyber Eye","Blood Eye","Eternal Eye","Glitch Eye","Dead Eye","Golden Vision","Dragon Eye","Cat Eye","Winged Eye","Zero Day","Root Access","Ghost Terminal","Dark Web","Encrypted Drive","Glitch Skull","Anonymous","Black Circuit","Cyber drone","Signal satellite","Royal Watch","Obsidian Crown","Diamond Ring","Golden Vault","Black Card","Royal Signet","Midnight Perfume","Leather bag","Jeweled chalice","Royal fountain pen","Forbidden Book","Cursed Coin","Phantom Hourglass","Dark Relic","Soul Mirror","Raven","Blood Moon","Oracle candle","Bone serpent","Alchemist"];
const collections=['Underground','Eye','Hacker','Luxury','Mystic'];
const models=['Noir','Imperial'];
const grounds='Obsidian|Blood Red|Deep Ocean|Toxic Green|Midnight|Dark Emerald|Royal Purple|Champagne Gold|Carbon|Frozen Blue|Crimson|Graphite|Antique Bronze|Arctic|Black Cherry|Lemongrass'.split('|');
const motifs='Eyes|Skulls|Keys|Crowns|Chains|Ravens|Cards|Roses|Chips|Masks'.split('|');
const tiers=['Common','Uncommon','Rare','Epic','Legendary','Mythic'];
const supply=50000;
function odds(c){
  function rotate(values,offset){return values.map((_,i)=>values[(i+offset)%values.length]);}
  const rare=[20,14,24,10,16][c];
  return [[100-rare,rare],rotate([20,15,12,10,8,7,6,5,4,3,3,2,2,1.5,1,0.5],c*3),
    rotate([25,20,16,12,10,7,5,3,1.5,0.5],c*2)];
}
function draw(weights){
  let n;
  do n=crypto.getRandomValues(new Uint16Array(1))[0];while(n>=65000);
  n%=1000;
  return weights.findIndex(w=>(n-=w*10)<0);
}
function attributes(g,m,b,p){
  const chances=[m,b,p].map((v,i)=>g.weights[i][v]);
  const score=chances.reduce((x,y)=>x*y,1);
  const tier=[5000,1500,300,50,5].filter(n=>score<n).length;
  return {model:m,ground:b,motif:p,chances,score,tier};
}
const gifts=titles.map((name,index)=>{
 const id=index+1,c=Math.floor(index/10),series=Math.floor(index/5);
 const gate=series===8?'developer':series===9?'admin':index%5===4?'premium':'public';
 const value=50+series*120+(index%5)*25;
 return {id,name,c,gate,value,cost:gate==='public'&&index%5!==0?value:0,weights:odds(c)};
});
const ddl=[
`CREATE TABLE IF NOT EXISTS eg_assets(
 serial INTEGER PRIMARY KEY AUTOINCREMENT, gift INTEGER NOT NULL CHECK(gift BETWEEN 1 AND 50),
 origin INTEGER NOT NULL REFERENCES users(id), holder INTEGER NOT NULL REFERENCES users(id),
 model INTEGER NOT NULL, ground INTEGER NOT NULL, motif INTEGER NOT NULL,
 score REAL NOT NULL, tier INTEGER NOT NULL, paid INTEGER NOT NULL CHECK(paid>=0),
 created INTEGER NOT NULL DEFAULT (unixepoch()), changed INTEGER NOT NULL DEFAULT (unixepoch()),
 price INTEGER CHECK(price BETWEEN 1 AND 1000000), rev INTEGER NOT NULL DEFAULT 0,
 nonce TEXT NOT NULL, UNIQUE(origin,nonce))`,
'CREATE INDEX IF NOT EXISTS eg_holder ON eg_assets(holder,serial)',
'CREATE INDEX IF NOT EXISTS eg_sale ON eg_assets(price,serial)',
'CREATE INDEX IF NOT EXISTS eg_supply ON eg_assets(gift)',
`CREATE TABLE IF NOT EXISTS eg_events(serial INTEGER NOT NULL REFERENCES eg_assets(serial),rev INTEGER NOT NULL,
 sender INTEGER,recipient INTEGER,kind TEXT NOT NULL,amount INTEGER NOT NULL,stamp INTEGER NOT NULL DEFAULT(unixepoch()),PRIMARY KEY(serial,rev))`,
'CREATE INDEX IF NOT EXISTS eg_in ON eg_events(recipient,kind)',
'CREATE INDEX IF NOT EXISTS eg_out ON eg_events(sender,kind)',
'CREATE TABLE IF NOT EXISTS eg_display(user_id INTEGER PRIMARY KEY,serial INTEGER UNIQUE REFERENCES eg_assets(serial))',
`CREATE TRIGGER IF NOT EXISTS eg_immutable BEFORE UPDATE OF serial,origin,gift,model,ground,motif,score,tier,paid,nonce,created ON eg_assets BEGIN
 SELECT RAISE(ABORT,'immutable gift attributes');
 END`,
`CREATE TRIGGER IF NOT EXISTS eg_mint AFTER INSERT ON eg_assets BEGIN
 INSERT INTO eg_events(serial,rev,recipient,kind,amount) VALUES(new.serial,0,new.holder,'mint',new.paid);
 END`,
`CREATE TRIGGER IF NOT EXISTS eg_trade AFTER UPDATE ON eg_assets BEGIN
 INSERT INTO eg_events(serial,rev,sender,recipient,kind,amount) VALUES(new.serial,new.rev,old.holder,new.holder,
 CASE WHEN new.holder!=old.holder THEN CASE WHEN old.price IS NULL THEN 'send' ELSE 'buy' END
 WHEN new.price IS NULL THEN 'cancel' WHEN old.price IS NULL THEN 'sell' ELSE 'reprice' END,
 COALESCE(new.price,old.price,0));
 DELETE FROM eg_display WHERE serial=new.serial AND user_id!=new.holder;
 END`,
`CREATE TABLE IF NOT EXISTS eg_upgrades(id INTEGER PRIMARY KEY)`];
async function upgradeGifts(db){
 for(const sql of ddl)await db.prepare(sql).run();
 if(await db.prepare('SELECT id FROM eg_upgrades WHERE id=1').first())return;
 // Reserve legacy numbers before allowing any new issuance. One atomic migration.
 await db.batch([
 db.prepare(`INSERT OR IGNORE INTO eg_assets(serial,gift,origin,holder,model,ground,motif,paid,nonce,score,tier)
 SELECT serial,gift,user_id,user_id,0,0,0,paid,'base:'||gift,
 CASE CAST((gift-1)/10 AS INTEGER) ${gifts.filter(g=>g.id%10===1).map(g=>'WHEN '+g.c+' THEN '+attributes(g,0,0,0).score).join(' ')} END,
 CASE CAST((gift-1)/10 AS INTEGER) ${gifts.filter(g=>g.id%10===1).map(g=>'WHEN '+g.c+' THEN '+attributes(g,0,0,0).tier).join(' ')} END
 FROM eg_collection WHERE NOT EXISTS(SELECT 1 FROM eg_upgrades WHERE id=1)`),
 db.prepare(`INSERT OR IGNORE INTO eg_display SELECT p.user_id,a.serial FROM eg_pins p JOIN eg_assets a ON a.holder=p.user_id AND a.gift=p.gift WHERE NOT EXISTS(SELECT 1 FROM eg_upgrades WHERE id=1)`),
 db.prepare('INSERT OR IGNORE INTO eg_upgrades VALUES(1)')]);
}
async function swap(env,user,policy,b) {
 const db=env.DB,uid=user.id;
 const fail=()=>json({error:'stale_or_insufficient_funds'},409);
 if(b.action==='offers'){
 const {results}=await db.prepare(`SELECT s.* FROM eg_swap s JOIN eg_assets a ON a.serial=s.give AND a.rev=s.ar JOIN eg_assets z ON z.serial=s.want AND z.rev=s.br
 WHERE s.state=0 AND s.expires>unixepoch() AND (s.sender=? OR s.recipient=?) ORDER BY s.id DESC LIMIT 50`).bind(uid,uid).all();
 return json({results});
 }
 if(b.action==='decline'){
 if(!Number.isSafeInteger(b.offer))return fail();
 const ok=await db.prepare('UPDATE eg_swap SET state=2 WHERE id=? AND state=0 AND (sender=? OR recipient=?) RETURNING id').bind(b.offer,uid,uid).first();
 return ok?json({ok:true}):fail();
 }
 let offer;
 if(b.action==='acceptSwap'){
 if(!Number.isSafeInteger(b.offer))return fail();
 offer=await db.prepare('SELECT * FROM eg_swap WHERE id=? AND recipient=? AND state=0 AND expires>unixepoch()').bind(b.offer,uid).first();
 if(!offer)return fail();
 }else if(!Number.isSafeInteger(b.give)||!Number.isSafeInteger(b.want))return fail();
 const asset=s=>db.prepare('SELECT * FROM eg_assets WHERE serial=? AND price IS NULL').bind(s).first();
 const a=await asset(offer?.give??b.give),z=await asset(offer?.want??b.want);
 if(!a||!z||a.holder===z.holder||a.holder!==(offer?.sender??uid)||offer&&(z.holder!==uid||a.rev!==offer.ar||z.rev!==offer.br))return fail();
 const other=await db.prepare('SELECT * FROM users WHERE id=? AND linked_to IS NULL').bind(offer?a.holder:z.holder).first();
 if(!other)return fail();
 const rights=await policyForUser(env,other);
 for(const x of [a,z])if(!allowsGift(gifts[x.gift-1],user,policy,env)||!allowsGift(gifts[x.gift-1],other,rights,env))return fail();
 if(!offer){
 const created=await db.prepare(`INSERT INTO eg_swap(sender,recipient,give,want,ar,br)
 SELECT ?,?,?,?,?,? WHERE (SELECT COUNT(*) FROM eg_swap WHERE sender=? AND state=0 AND expires>unixepoch())<10 RETURNING id`).bind(uid,z.holder,a.serial,z.serial,a.rev,z.rev,uid).first();
 return created?json(created):fail();
 }
 const ok=await db.prepare(`UPDATE eg_swap SET state=1 WHERE id=? AND state=0 AND recipient=? AND expires>unixepoch()
 AND EXISTS(SELECT 1 FROM eg_assets WHERE serial=give AND holder=sender AND rev=ar AND price IS NULL)
 AND EXISTS(SELECT 1 FROM eg_assets WHERE serial=want AND holder=recipient AND rev=br AND price IS NULL) RETURNING id`).bind(offer.id,uid).first();
 return ok?json({ok:true}):fail();
}
const socialDDL=[
 "CREATE TABLE IF NOT EXISTS eg_wallet_codes(source INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,digest TEXT NOT NULL UNIQUE,expires INTEGER NOT NULL)",
 "CREATE TABLE IF NOT EXISTS eg_wallet_links(member INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,source INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,CHECK(member<>source))",
 "CREATE TRIGGER IF NOT EXISTS eg_wallet_retire AFTER UPDATE OF role,status,linked_to,reported_telegram_id ON users WHEN new.role<>'user' OR new.status<>'active' OR new.linked_to IS NOT NULL OR old.reported_telegram_id IS NOT new.reported_telegram_id BEGIN DELETE FROM eg_wallet_codes WHERE source=new.id; DELETE FROM eg_wallet_links WHERE source=new.id OR member=new.id; END",
 "CREATE INDEX IF NOT EXISTS eg_wallet_source ON eg_wallet_links(source)",
 "CREATE TRIGGER IF NOT EXISTS eg_wallet_consume AFTER INSERT ON eg_wallet_links BEGIN DELETE FROM eg_wallet_codes WHERE source IN (new.source,new.member); END",
 "CREATE TABLE IF NOT EXISTS eg_dutch(serial INTEGER PRIMARY KEY REFERENCES eg_assets(serial),start INTEGER NOT NULL,opened INTEGER NOT NULL DEFAULT(unixepoch()))",
 "CREATE TRIGGER IF NOT EXISTS eg_dutch_open AFTER INSERT ON eg_dutch BEGIN UPDATE eg_assets SET price=new.start,rev=rev+1,changed=unixepoch() WHERE serial=new.serial; END",
 "CREATE TRIGGER IF NOT EXISTS eg_dutch_close AFTER UPDATE ON eg_assets WHEN new.price IS NULL BEGIN DELETE FROM eg_dutch WHERE serial=new.serial; END",
 "CREATE TABLE IF NOT EXISTS eg_swap(id INTEGER PRIMARY KEY,sender INTEGER,recipient INTEGER,give INTEGER,want INTEGER,ar INTEGER,br INTEGER,state INTEGER DEFAULT 0,expires INTEGER DEFAULT(unixepoch()+86400))",
 "CREATE TRIGGER IF NOT EXISTS eg_accept AFTER UPDATE OF state ON eg_swap WHEN new.state=1 AND old.state=0 BEGIN UPDATE eg_assets SET holder=CASE serial WHEN new.give THEN new.recipient ELSE new.sender END,rev=rev+1,changed=unixepoch() WHERE serial IN(new.give,new.want); END",
 "CREATE TABLE IF NOT EXISTS eg_daily(uid INTEGER REFERENCES users(id),day INTEGER,PRIMARY KEY(uid,day))",
 "CREATE TABLE IF NOT EXISTS eg_clan(tag TEXT PRIMARY KEY,chief INTEGER UNIQUE REFERENCES users(id),emblem INTEGER)",
 "CREATE TABLE IF NOT EXISTS eg_member(uid INTEGER PRIMARY KEY REFERENCES users(id),tag TEXT REFERENCES eg_clan(tag),officer INTEGER DEFAULT 0)",
 "CREATE TABLE IF NOT EXISTS eg_look(uid INTEGER PRIMARY KEY REFERENCES users(id),title TEXT,theme INTEGER,track INTEGER,public INTEGER,updated INTEGER)",
 "CREATE TABLE IF NOT EXISTS eg_vote(uid INTEGER REFERENCES users(id),season INTEGER,topic TEXT,choice INTEGER,PRIMARY KEY(uid,season,topic))",
 "CREATE TABLE IF NOT EXISTS eg_star(uid INTEGER REFERENCES users(id),artist INTEGER REFERENCES users(id),PRIMARY KEY(uid,artist))",
 "CREATE TRIGGER IF NOT EXISTS eg_chief AFTER INSERT ON eg_clan BEGIN INSERT INTO eg_member(uid,tag,officer) VALUES(new.chief,new.tag,1); END"
];
const dailyEP='(SELECT COUNT(*)*20 FROM eg_daily WHERE uid=?)';
async function identity(db,uid){
 const row=await db.prepare(`SELECT u.id,u.created_at,u.role,l.title,l.theme,l.track,l.public,m.tag,m.officer,c.chief,c.emblem,
 (SELECT COUNT(*) FROM eg_daily WHERE uid=u.id) days,
 (SELECT COUNT(*) FROM eg_assets WHERE holder=u.id) owned,
 (SELECT COUNT(*) FROM eg_star WHERE artist=u.id) stars
 FROM users u LEFT JOIN eg_look l ON l.uid=u.id LEFT JOIN eg_member m ON m.uid=u.id
 LEFT JOIN eg_clan c ON c.tag=m.tag WHERE u.id=?`).bind(uid).first();
 const level=Math.min(100,1+row.days+Math.min(20,row.owned));
 const rank=['Stranger','Phantom','Shadow','Spectre','Overlord','Immortal'][[10,25,50,75,100].filter(n=>n<=level).length];
 return {...row,level,rank,achievements:[row.days>=1&&'Первый вход',row.days>=7&&'Неделя',row.owned>=5&&'Коллекционер',row.chief===uid&&'Основатель клана',row.stars>=3&&'Автор'].filter(Boolean)};
}
async function society(db,u,b){
 const uid=u.id,season=Math.floor(Date.now()/2592000000),day=Math.floor(Date.now()/86400000);
 const bad=()=>json({error:'invalid_choice'},400);
 const num=(v,max)=>Number.isInteger(v)&&v>=0&&v<=max;
 const run=(s,...a)=>db.prepare(s).bind(...a).run();
 const rows=async(s,...a)=>(await db.prepare(s).bind(...a).all()).results;
 switch(b.action){
 case 'daily':
 await run('INSERT OR IGNORE INTO eg_daily VALUES(?,?)',uid,day);break;
 case 'look':
 if(typeof b.title!=='string'||b.title.length>24||/[<>\x00-\x1f\u202e]/.test(b.title)||!num(b.theme,15)||!num(b.track,3)||typeof b.public!=='boolean')return bad();
 await run('INSERT OR REPLACE INTO eg_look VALUES(?,?,?,?,?,unixepoch())',uid,b.title.trim(),b.theme,b.track,+b.public);break;
 case 'createClan':case 'joinClan':
 if(typeof b.tag!=='string'||!/^[A-Z0-9]{2,6}$/.test(b.tag))return bad();
 if(b.action==='createClan'){
 if(!num(b.emblem,99))return bad();
 if(!await db.prepare('INSERT OR IGNORE INTO eg_clan SELECT ?,?,? WHERE NOT EXISTS(SELECT 1 FROM eg_member WHERE uid=?) RETURNING tag').bind(b.tag,uid,b.emblem,uid).first())return bad();
 }else if(!await db.prepare('INSERT OR IGNORE INTO eg_member(uid,tag) SELECT ?,tag FROM eg_clan WHERE tag=? RETURNING uid').bind(uid,b.tag).first())return bad();
 break;
 case 'leaveClan':await run('DELETE FROM eg_member WHERE uid=? AND NOT EXISTS(SELECT 1 FROM eg_clan WHERE chief=?)',uid,uid);break;
 case 'officer':
 if(!Number.isSafeInteger(b.target)||b.target===uid)return bad();
 if(!await db.prepare('UPDATE eg_member SET officer=1-officer WHERE uid=? AND tag IN (SELECT tag FROM eg_clan WHERE chief=?) RETURNING uid').bind(b.target,uid).first())return bad();break;
 case 'vote':
 if(!num(b.choice,2))return bad();
 await run("INSERT OR REPLACE INTO eg_vote VALUES(?,?,'roadmap',?)",uid,season,b.choice);break;
 case 'star':
 if(!Number.isSafeInteger(b.target)||uid===b.target)return bad();
 await run('INSERT OR IGNORE INTO eg_star SELECT ?,uid FROM eg_look WHERE uid=? AND public=1',uid,b.target);break;
 case 'unstar':if(!Number.isSafeInteger(b.target))return bad();
 await run('DELETE FROM eg_star WHERE uid=? AND artist=?',uid,b.target);break;
 case 'hub':break;
 default:return bad();
 }
 const me=await identity(db,uid);
 const gallery=await rows(`SELECT l.uid,l.title,l.theme,l.track,m.tag,COUNT(s.uid) stars,MAX(s.uid=?) liked
 FROM eg_look l JOIN users u ON u.id=l.uid LEFT JOIN eg_member m ON m.uid=l.uid LEFT JOIN eg_star s ON s.artist=l.uid
 WHERE l.public=1 AND u.status='active' AND u.linked_to IS NULL GROUP BY l.uid ORDER BY stars DESC,l.updated DESC LIMIT 50`,uid);
 const clans=await rows(`SELECT c.tag,c.emblem,COUNT(DISTINCT m.uid) members,COUNT(d.day) points FROM eg_clan c JOIN eg_member m ON m.tag=c.tag LEFT JOIN eg_daily d ON m.uid=d.uid AND d.day>=? GROUP BY c.tag ORDER BY points DESC LIMIT 50`,season*30);
 const team=me.tag?await rows('SELECT uid,officer FROM eg_member WHERE tag=? ORDER BY officer DESC LIMIT 80',me.tag):[];
 const votes=await rows("SELECT choice,COUNT(*) n FROM eg_vote WHERE season=? AND topic='roadmap' GROUP BY choice",season);
 const claimed=!!await db.prepare('SELECT uid FROM eg_daily WHERE uid=? AND day=?').bind(uid,day).first();
 return json({me,gallery,clans,team,votes,season,claimed});
}
const funds=`(1000+${dailyEP}+COALESCE((SELECT SUM(amount) FROM eg_events WHERE sender=? AND kind='buy'),0)
 -COALESCE((SELECT SUM(amount) FROM eg_events WHERE recipient=? AND kind IN ('mint','buy')),0))`;
function renderAsset(row){
 const g=gifts[row.gift-1];
 const {gift,...data}=row;
 return {...data,id:gift,...attributes(g,row.model,row.ground,row.motif)};
}
async function wornGift(env,user,policy){
 const wallet=await walletFor(env,user);
 const rights=wallet&&wallet.id!==user.id?await policyForUser(env,wallet):policy;
 const row=await env.DB.prepare('SELECT a.serial,a.gift,a.model,a.ground,a.motif FROM eg_display d JOIN eg_assets a ON a.serial=d.serial AND a.holder=d.user_id WHERE d.user_id=?').bind(wallet?.id??-1).first();
 const result={};
 if(ownsPanel(user,env)){
 const pin=await env.DB.prepare('SELECT emblem FROM eg_pins WHERE user_id=?').bind(user.id).first();
 if(pin?.emblem)result.badge=pin.emblem;
 }
 if(row&&wallet&&allowsGift(gifts[row.gift-1],wallet,rights,env)) result.gift=renderAsset(row);
 const look=await env.DB.prepare('SELECT l.uid,l.title,l.theme,l.track,m.tag FROM eg_look l LEFT JOIN eg_member m ON m.uid=l.uid WHERE l.uid=? AND l.public=1').bind(user.id).first();
 if(look){
   const info=await identity(env.DB,user.id);
   const badge=ownsPanel(user,env)?'Founder':user.role==='admin'?'Administrator':user.role==='moderator'?'Moderator':
     policy.features['badge.developer']?'Developer':policy.features['badge.support']?'Supporter':
     policy.features['badge.early']?'Early Supporter':info.owned>=5?'Collector':info.rank;
   result.gift={...(result.gift||{}),look:{...look,level:info.level,badge}};
 }
 return result;
}
const fields='serial,gift,holder,model,ground,motif,price,rev,created,changed,score,tier,(SELECT start FROM eg_dutch d WHERE d.serial=eg_assets.serial) AS auction';
const duePrice='(SELECT max(1,start-(start*min(10,max(0,(unixepoch()-opened)/3600)))/20) FROM eg_dutch d WHERE d.serial=eg_assets.serial)';
async function browse(db,uid,body){
 const conditions=[body.action==='mine'?'holder=?':'price IS NOT NULL'],args=body.action==='mine'?[uid]:[];
 const f=body.filters||{};
 for(const key of ['serial','model','ground','motif','tier','gift']){
 if(Number.isSafeInteger(f[key])){conditions.push(key+'=?');args.push(f[key]);}
 }
 if(Number.isSafeInteger(f.min)){conditions.push('price>=?');args.push(f.min);}
 if(Number.isSafeInteger(f.max)){conditions.push('price<=?');args.push(f.max);}
 if(f.state==='sale')conditions.push('price IS NOT NULL');
 if(f.state==='held')conditions.push('price IS NULL');
 if(f.q||Number.isInteger(f.c)){
 const ids=gifts.filter(g=>(!Number.isInteger(f.c)||g.c===f.c)&&g.name.toLowerCase().includes(String(f.q||'').toLowerCase())).map(g=>g.id);
 conditions.push('gift IN ('+(ids.join(',')||'0')+')');
 }
 if(Number.isSafeInteger(f.seller)){conditions.push('holder=?');args.push(f.seller);}
 const where=conditions.join(' AND ');
 const sort=new Map([['low','price ASC'],['high','price DESC'],['rare','score ASC'],['number','serial ASC']]).get(body.sort)||'changed DESC';
 const offset=Number.isSafeInteger(body.offset)&&body.offset>0?body.offset:0;
 const {results}=await db.prepare('SELECT '+fields+' FROM eg_assets WHERE '+where+' ORDER BY '+sort+',serial DESC LIMIT 24 OFFSET ?').bind(...args,offset).all();
 const {total}=await db.prepare('SELECT COUNT(*) total FROM eg_assets WHERE '+where).bind(...args).first();
 return json({rows:results.map(renderAsset),total});
}
async function trade(env,user,policy,owner,body,action,paired=false){
 const db=env.DB,uid=user.id,serial=body.serial,rev=body.rev;
 const conflict=()=>json({error:'stale_or_insufficient_funds'},409);
 const denied=()=>json({error:'gift_locked'},403);
 let target=serial;
 if(['market','mine','detail','buy'].includes(action)){
   await db.prepare(`UPDATE eg_assets SET price=${duePrice},rev=rev+1,changed=unixepoch()
     WHERE serial IN(SELECT serial FROM eg_dutch WHERE opened<=unixepoch()-3600) AND price>${duePrice}`).run();
 }
 if(action==='market'||action==='mine')return browse(db,uid,body);
 if(action==='equip'||action==='mint'){
 const g=Number.isInteger(body.id)?gifts[body.id-1]:null;
 if(!allowsGift(g,user,policy,env))return denied();
 const cost=owner?0:g.cost;
 if(body.cost!==cost)return conflict();
 const edition=owner&&[0,1].includes(body.model)?body.model:null;
 const nonce=edition!==null?'edition:'+g.id+':'+edition:cost&&action==='mint'?body.nonce:'base:'+g.id;
 if(cost&&action==='mint'&&(typeof nonce!=='string'||!/^([a-f0-9]{32})$/.test(nonce)))return json({error:'invalid_nonce'},400);
 const a=attributes(g,edition??draw(g.weights[0]),draw(g.weights[1]),draw(g.weights[2]));
 await db.prepare(`INSERT INTO eg_assets(gift,origin,holder,model,ground,motif,paid,nonce,score,tier)
 SELECT ?,?,?,?,?,?,?,?,?,? WHERE ${funds}>=? AND (SELECT COUNT(*) FROM eg_assets WHERE gift BETWEEN ? AND ?)<?
 ON CONFLICT(origin,nonce) DO NOTHING`).bind(g.id,uid,uid,a.model,a.ground,a.motif,cost,nonce,a.score,a.tier,uid,uid,uid,cost,g.c*10+1,g.c*10+10,supply).run();
 const minted=await db.prepare('SELECT serial FROM eg_assets WHERE origin=? AND nonce=? AND holder=? AND gift=?').bind(uid,nonce,uid,g.id).first();
 if(!minted)return conflict();
 target=minted.serial;
 if(action==='mint')return json({serial:target});
 }
 if(action==='badge'){
 if(!owner||!['','developer','early','support','moderator','admin','member'].includes(body.badge))return denied();
 await db.prepare('INSERT INTO eg_pins(user_id,emblem) VALUES(?,?) ON CONFLICT(user_id) DO UPDATE SET emblem=excluded.emblem').bind(uid,body.badge).run();
 }else if(action==='remove'){
 await db.prepare('DELETE FROM eg_display WHERE user_id=?').bind(uid).run();
 }else if(action!=='list'){
 if(!Number.isSafeInteger(target))return json({error:'invalid_serial'},400);
 const r=await db.prepare('SELECT '+fields+' FROM eg_assets WHERE serial=?').bind(target).first();
 if(!r)return json({error:'not_found'},404);
 const g=gifts[r.gift-1];
 if(action==='detail'){
 const history=await db.prepare('SELECT rev,sender,recipient,kind,amount,stamp FROM eg_events WHERE serial=? AND rev<? ORDER BY rev DESC LIMIT 30').bind(target,Number.isSafeInteger(body.before)?body.before:2147483647).all();
 return json({item:renderAsset(r),history:history.results});
 }
 if(!allowsGift(g,user,policy,env))return denied();
 if(action==='wear'||action==='equip'){
 const pin=await db.prepare(`INSERT INTO eg_display(user_id,serial) SELECT holder,serial FROM eg_assets WHERE holder=? AND serial=?
 ON CONFLICT(user_id) DO UPDATE SET serial=excluded.serial RETURNING serial`).bind(uid,target).first();
 if(!pin)return denied();
 }else{
 if(!Number.isSafeInteger(rev)||rev!==r.rev)return conflict();
 const price=body.price;
 let update;
 const stamp='rev=rev+1,changed=unixepoch()';
 if(action==='buy'){
 if(uid===r.holder||!Number.isSafeInteger(price)||price!==r.price)return conflict();
 update=db.prepare(`UPDATE eg_assets SET holder=?,price=NULL,${stamp} WHERE serial=? AND rev=? AND holder<>? AND price=? AND price=COALESCE(${duePrice},price) AND ${funds}>=price RETURNING serial`).bind(uid,serial,rev,uid,price,uid,uid,uid);
 }else{
 if(r.holder!==uid)return denied();
 if(action==='auction'){
 if(!Number.isSafeInteger(price)||price<20||price>1000000||r.price!==null)return conflict();
 update=db.prepare('INSERT INTO eg_dutch(serial,start) SELECT serial,? FROM eg_assets WHERE serial=? AND holder=? AND rev=? AND price IS NULL RETURNING serial').bind(price,serial,uid,rev);
 }else if(action==='transfer'){
 if(r.price!==null||!Number.isSafeInteger(body.to)||body.to===uid)return conflict();
 const dest=await db.prepare('SELECT * FROM users WHERE id=?').bind(body.to).first();
 if(!dest||dest.linked_to||!allowsGift(g,dest,await policyForUser(env,dest),env))return denied();
 update=db.prepare(`UPDATE eg_assets SET holder=?,${stamp} WHERE serial=? AND rev=? AND holder=? AND price IS NULL RETURNING serial`).bind(dest.id,serial,rev,uid);
 }else if(['sell','reprice','cancel'].includes(action)){
 if(r.auction&&action==='reprice')return conflict();
 if((action==='sell')!==(r.price===null)||action!=='cancel'&&(!Number.isSafeInteger(price)||price<1||price>1000000||price===r.price))return conflict();
 update=db.prepare(`UPDATE eg_assets SET price=?,${stamp} WHERE serial=? AND rev=? AND holder=? RETURNING serial`).bind(action==='cancel'?null:price,serial,rev,uid);
 }else return json({error:'invalid_action'},400);
 }
 return await update.first()?json({serial}):conflict();
 }
 }
 const {balance}=await db.prepare('SELECT '+funds+' balance').bind(uid,uid,uid).first();
 const {results}=await db.prepare('SELECT CAST((gift-1)/10 AS INTEGER) c,count(*) n FROM eg_assets GROUP BY 1').all();
 const owned=await db.prepare('SELECT gift,MIN(serial) serial FROM eg_assets WHERE holder=? GROUP BY gift').bind(uid).all();
 const claims=await db.prepare("SELECT nonce FROM eg_assets WHERE origin=? AND paid=0").bind(uid).all();
 return json({owner,uid,balance,paired,pairing:!owner&&user.role==='user'&&!!user.reported_telegram_id,identityRevision:121,claims:claims.results.map(x=>x.nonce),collections,grounds,motifs,models,tiers,supply,
 counts:collections.map((_,c)=>results.find(r=>r.c===c)?.n||0),
 items:gifts.map(g=>({...g,cost:owner?0:g.cost,serial:owned.results.find(r=>r.gift===g.id)?.serial||0,allowed:allowsGift(g,user,policy,env)})),
 badge:displayBadge(user,policy),...await wornGift(env,user,policy)});
}

// Pair a wallet only. Installation ownership, Telegram verification, roles,
// sessions, Universe identity and access policy are never reassigned here.
async function walletFor(env,u) {
  const account=await env.DB.prepare(`SELECT s.* FROM eg_wallet_links l JOIN users s ON s.id=l.source
    WHERE l.member=?`).bind(u.id).first();
  if(!account)return u;
  if(u.role!=='user'||account.role!=='user'||account.linked_to||ownsPanel(account,env)||
    !account.reported_telegram_id||u.reported_telegram_id!==account.reported_telegram_id||
    effectiveStatus(account)!=='active'||(await policyForUser(env,account)).blocked)return null;
  return account;
}
async function pairWallet(env,user,body) {
  const db=env.DB;
  const deny=()=>json({error:'pair_rejected'},403);
  if(user.role!=='user'||user.linked_to||!user.reported_telegram_id||ownsPanel(user,env))return deny();
  if(body.action==='disconnectWallet'){
    await db.batch([db.prepare('DELETE FROM eg_wallet_codes WHERE source=?').bind(user.id),
      db.prepare('DELETE FROM eg_wallet_links WHERE source=? OR member=?').bind(user.id,user.id)]);
    return json({ok:true});
  }
  if(await db.prepare('SELECT 1 FROM eg_wallet_links WHERE member=?').bind(user.id).first())return deny();
  if(body.action==='issueWallet'){
    const code=crypto.randomUUID().replaceAll('-','');
    await db.prepare(`INSERT INTO eg_wallet_codes(source,digest,expires) VALUES(?,?,unixepoch()+300)
      ON CONFLICT(source) DO UPDATE SET digest=excluded.digest,expires=excluded.expires`).bind(user.id,await sha256(code)).run();
    return json({code},200,{'Cache-Control':'private, no-store'});
  }
  if(typeof body.code!=='string'||!/^[a-f0-9]{32}$/.test(body.code))return deny();
  const hash=await sha256(body.code);
  const source=await db.prepare(`SELECT s.* FROM users s JOIN eg_wallet_codes c ON c.source=s.id
    WHERE c.digest=? AND c.expires>unixepoch()`).bind(hash).first();
  if(!source||source.id===user.id||source.reported_telegram_id!==user.reported_telegram_id||
    source.role!=='user'||source.linked_to||ownsPanel(source,env)||effectiveStatus(source)!=='active'||
    (await policyForUser(env,source)).blocked)return deny();
  // Consume in the same statement via trigger. Never hide an existing collection or wallet history.
  const row=await db.prepare(`INSERT OR IGNORE INTO eg_wallet_links(member,source)
    SELECT ?,c.source FROM eg_wallet_codes c JOIN users u ON u.id=c.source
    WHERE c.digest=? AND c.expires>unixepoch() AND u.role='user' AND u.status='active'
      AND u.linked_to IS NULL AND u.reported_telegram_id=?
      AND NOT EXISTS(SELECT 1 FROM eg_wallet_links WHERE source=? OR member=c.source)
      AND NOT EXISTS(SELECT 1 FROM eg_events WHERE sender=? OR recipient=?)
      AND NOT EXISTS(SELECT 1 FROM eg_daily WHERE uid=?)
    RETURNING source`).bind(user.id,hash,user.reported_telegram_id,user.id,user.id,user.id,user.id).first();
  return row?json({ok:true}):deny();
}
async function giftAction(request,env){
  const token=bearer(request);
  if(!/^[a-f0-9]{64}$/i.test(token||'')) return json({error:'unauthorized'},401);
  await ensureRuntimeSchema(env);
  const user=await env.DB.prepare('SELECT u.* FROM installations i JOIN users u ON i.user_id=u.id WHERE i.token_hash=?').bind(await sha256(token)).first();
  if(!user) return json({error:'unauthorized'},401);
  const policy=await policyForUser(env,user);
  if(policy.blocked||effectiveStatus(user)!=='active') return json({error:'access_denied'},403);
  const owner=ownsPanel(user,env),body=await readJson(request);
  const action=body.action||'list';
  if(['issueWallet','pairWallet','disconnectWallet'].includes(action))return pairWallet(env,user,body);
  const wallet=await walletFor(env,user);
  if(!wallet)return json({error:'wallet_unavailable'},403);
  if(body.walletId!==undefined&&body.walletId!==wallet.id)return json({error:'wallet_changed'},409);
  const paired=wallet.id!==user.id;
  const rights=paired?await policyForUser(env,wallet):policy;
  if(action==='current')return json({badge:displayBadge(user,policy),...await wornGift(env,user,policy)});
  if(['offerSwap','acceptSwap','decline','offers'].includes(action))return swap(env,wallet,rights,body);
  if(body.section==='identity'){
    if(paired&&body.action==='daily')return json({error:'main_device'},403);
    return society(env.DB,user,body);
  }
  return trade(env,wallet,rights,owner&&!paired,body,action,paired);
}

// Activity is separate from the access heartbeat and audit log.
async function activitySchema(db) {
  await db.batch([
    db.prepare(`CREATE TABLE IF NOT EXISTS eg_visits(
      actor INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      event TEXT NOT NULL, subject TEXT NOT NULL, target INTEGER NOT NULL,
      stamp INTEGER NOT NULL DEFAULT (unixepoch()), PRIMARY KEY(actor,event))`),
    db.prepare('CREATE INDEX IF NOT EXISTS eg_visits_lookup ON eg_visits(subject,target,stamp)'),
    db.prepare('CREATE INDEX IF NOT EXISTS eg_visits_target ON eg_visits(target,stamp)'),
    db.prepare('CREATE INDEX IF NOT EXISTS eg_visits_expiry ON eg_visits(stamp)')
  ]);
}
async function pruneActivity(db) {
  await activitySchema(db);
  await db.prepare('DELETE FROM eg_visits WHERE stamp<=unixepoch()-172800').run();
}
async function activity(request,env) {
  const token=bearer(request);
  if(!/^[a-f0-9]{64}$/i.test(token||'')) return json({error:'unauthorized'},401);
  const db=env.DB;
  const u=await db.prepare('SELECT u.* FROM installations i JOIN users u ON u.id=i.user_id WHERE i.token_hash=?').bind(await sha256(token)).first();
  const deny=()=>json({error:'forbidden'},403);
  if(!u || u.linked_to || effectiveStatus(u)!=='active') return deny();
  const policy=await policyForUser(env,u);
  if(policy.blocked || !policy.features['app.access']) return deny();
  const {action,event,subject,key}=await readJson(request);
  if(action==='visitors'){
    if(u.role!=='admin') return deny();
    await activitySchema(db);
    const rows=await db.prepare(`SELECT v.stamp,p.id,p.display_name,p.username
      FROM eg_visits v JOIN users p ON p.id=v.actor
      WHERE v.target=? AND v.stamp>unixepoch()-86400 AND v.actor<>?
      AND p.role='user' AND p.linked_to IS NULL ORDER BY v.stamp DESC,v.rowid DESC`).bind(u.id,u.id).all();
    return json({visitors:rows.results});
  }
  if(action==='history'){
    if(u.role!=='admin'||!validBadgeKey(key)) return deny();
    await activitySchema(db);
    const rows=await db.prepare(`SELECT v.stamp FROM eg_visits v JOIN users p ON p.id=v.actor
      WHERE v.subject=? AND p.role='user' AND p.linked_to IS NULL AND v.actor<>?
      AND v.target=0 AND v.stamp>unixepoch()-172800 ORDER BY v.stamp DESC`).bind(key,u.id).all();
    return json({entries:rows.results.map(r=>r.stamp)});
  }
  if(u.role!=='user') return deny();
  if(action==='erase'){
    await activitySchema(db);
    await db.prepare('DELETE FROM eg_visits WHERE actor=?').bind(u.id).run();
    return json({ok:true});
  }
  if(!['open','visit'].includes(action)||!validBadgeKey(subject)||typeof event!=='string'||
     !/^[0-9a-f-]{36}$/i.test(event)) return json({error:'invalid_event'},400);
  const tid=u.telegram_id||u.reported_telegram_id;
  if(tid && await sha256('EyeGram.profile.v1:'+tid)!==subject) return deny();
  if(!tid && !await db.prepare('SELECT 1 FROM installations i JOIN profile_marks m ON m.device=i.id WHERE i.user_id=? AND m.profile_key=?').bind(u.id,subject).first()) return deny();
  let target=0;
  if(action==='visit'){
    if(!validBadgeKey(key)||key===subject) return deny();
    const admin=await db.prepare(`SELECT u.* FROM users u WHERE u.role='admin' AND u.status='active' AND u.linked_to IS NULL
      AND u.id IN (SELECT i.user_id FROM installations i JOIN profile_marks m ON m.device=i.id WHERE m.profile_key=?
        UNION SELECT user_id FROM profile_chaos WHERE profile_key=?) LIMIT 1`).bind(key,key).first();
    if(!admin || (await policyForUser(env,admin)).blocked) return json({ok:true});
    target=admin.id;
  }
  await activitySchema(db);
  await db.prepare(`INSERT OR IGNORE INTO eg_visits(actor,event,subject,target)
    SELECT ?,?,?,? WHERE (SELECT COUNT(*) FROM eg_visits WHERE actor=? AND stamp>unixepoch()-60)<60`)
    .bind(u.id,event,subject,target,u.id).run();
  return json({ok:true});
}
