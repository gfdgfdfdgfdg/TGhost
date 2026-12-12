import { readFile } from 'node:fs/promises';

const token = process.env.CLOUDFLARE_API_TOKEN;
const accountId = process.env.CLOUDFLARE_ACCOUNT_ID;
if (!token || !accountId) throw new Error('CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID are required');
const api = `https://api.cloudflare.com/client/v4/accounts/${accountId}`;
const headers = { Authorization: `Bearer ${token}` };

async function cf(path, init = {}) {
  const response = await fetch(api + path, { ...init, headers: { ...headers, ...(init.headers || {}) } });
  const body = await response.json().catch(() => ({}));
  if (!response.ok || body.success === false) throw new Error(`${init.method || 'GET'} ${path}: ${response.status} ${JSON.stringify(body.errors || body)}`);
  return body.result;
}

const databases = await cf('/d1/database?name=eyegram-control');
let database = databases.find(item => item.name === 'eyegram-control');
if (!database) database = await cf('/d1/database', {
  method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ name: 'eyegram-control' })
});
const databaseId = database.uuid;

const schema = (await readFile(new URL('../schema.sql', import.meta.url), 'utf8'))
  .split(/\r?\n/).filter(line => !line.trimStart().startsWith('--')).join('\n');
const statements = schema.split(/;\s*(?:\r?\n|$)/).map(s => s.trim()).filter(Boolean);
for (const sql of statements) {
  await cf(`/d1/database/${databaseId}/query`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ sql })
  });
}

const source = await readFile(new URL('../src/worker.js', import.meta.url), 'utf8');
const metadata = {
  main_module: 'worker.js',
  compatibility_date: '2026-12-01',
  bindings: [
    { type: 'd1', name: 'DB', id: databaseId },
    { type: 'plain_text', name: 'ADMIN_PHONE', text: '+79933234320' },
    { type: 'plain_text', name: 'ADMIN_PASSWORD_HASH', text: 'pbkdf2$sha256$100000$z0elA1Gac2gLBhXHgGlb1w$JLdfHhM5yJfZOI2_49CdrGrNrSguEdOnei6kDHPMkxo' },
    { type: 'plain_text', name: 'SESSION_TTL_SECONDS', text: '43200' },
    { type: 'plain_text', name: 'POLICY_CACHE_SECONDS', text: '60' }
  ]
};
const form = new FormData();
form.set('metadata', new Blob([JSON.stringify(metadata)], { type: 'application/json' }));
form.set('worker.js', new Blob([source], { type: 'application/javascript+module' }), 'worker.js');
await cf('/workers/scripts/eyegram-control', { method: 'PUT', body: form });
await cf('/workers/scripts/eyegram-control/subdomain', {
  method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ enabled: true })
});

const subdomain = await cf('/workers/subdomain');
const url = `https://eyegram-control.${subdomain.subdomain}.workers.dev`;
console.log(JSON.stringify({ stage: 'deployed', databaseId, subdomain, url }));
const health = await fetch(url + '/health');
if (!health.ok) throw new Error(`Health check failed: ${health.status}`);
console.log(JSON.stringify({ ok: true, databaseId, url }));

