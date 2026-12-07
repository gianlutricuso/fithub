// Servidor de cuentas y respaldo de FitHub (Cloudflare Workers + D1).
//
// La contraseña nunca llega acá: el iPhone manda una clave derivada de ella (PBKDF2),
// y el servidor guarda solo un hash de esa clave.

const PART_BYTES = 500_000;          // D1 admite hasta 2 MB por fila
const MAX_BYTES = 10_000_000;        // tamaño máximo de un respaldo
const KEEP_VERSIONS = 3;
const MAX_FAILS = 5;
const LOCK_MS = 15 * 60 * 1000;
const WIDGET_CODE = /^[A-Z0-9]{10}$/;
const MAX_FEED = 4_000;             // el resumen para widgets es chico

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const fail = (status, error) => json({ error }, status);

const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
const random = () => hex(crypto.getRandomValues(new Uint8Array(32)));
const sha256 = async (text) => hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));

/** Comparación en tiempo constante. */
function same(a, b) {
  let diff = a.length ^ b.length;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function credentials(request) {
  const body = await request.json().catch(() => null);
  const email = String(body?.email ?? '').trim().toLowerCase();
  const key = String(body?.key ?? '');
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.length > 200) return null;
  if (!/^[0-9a-f]{64}$/.test(key)) return null;
  return { email, key };
}

async function newSession(db, userId) {
  const token = random();
  await db.prepare('INSERT INTO sessions (token_hash, user_id, created) VALUES (?, ?, ?)')
    .bind(await sha256(token), userId, Date.now()).run();
  return token;
}

/** Devuelve el usuario si la clave es correcta, o una respuesta de error. */
async function checkPassword(db, user, key) {
  if (!user) return fail(401, 'Email o contraseña incorrectos.');
  if (user.locked_until > Date.now()) return fail(429, 'Demasiados intentos. Probá de nuevo en unos minutos.');
  if (!same(await sha256(user.salt + key), user.hash)) {
    const fails = user.fails + 1;
    await db.prepare('UPDATE users SET fails = ?, locked_until = ? WHERE id = ?')
      .bind(fails >= MAX_FAILS ? 0 : fails, fails >= MAX_FAILS ? Date.now() + LOCK_MS : 0, user.id).run();
    return fail(401, 'Email o contraseña incorrectos.');
  }
  await db.prepare('UPDATE users SET fails = 0, locked_until = 0 WHERE id = ?').bind(user.id).run();
  return null;
}

async function register(request, env) {
  const c = await credentials(request);
  if (!c) return fail(400, 'Revisá el email y la contraseña.');
  const db = env.DB;
  if (await db.prepare('SELECT id FROM users WHERE email = ?').bind(c.email).first()) {
    return fail(409, 'Ya existe una cuenta con ese email. Tocá "Ingresar".');
  }
  const { total } = await db.prepare('SELECT COUNT(*) AS total FROM users').first();
  if (total >= Number(env.MAX_USERS ?? 3)) return fail(403, 'No se pueden crear más cuentas en este servidor.');
  const id = crypto.randomUUID();
  const salt = random();
  await db.prepare('INSERT INTO users (id, email, salt, hash, created) VALUES (?, ?, ?, ?, ?)')
    .bind(id, c.email, salt, await sha256(salt + c.key), Date.now()).run();
  return json({ token: await newSession(db, id) });
}

async function login(request, env) {
  const c = await credentials(request);
  if (!c) return fail(400, 'Revisá el email y la contraseña.');
  const user = await env.DB.prepare('SELECT * FROM users WHERE email = ?').bind(c.email).first();
  const error = await checkPassword(env.DB, user, c.key);
  return error ?? json({ token: await newSession(env.DB, user.id) });
}

async function latest(db, userId) {
  return db.prepare(
    'SELECT version, created, COUNT(*) AS parts FROM backups WHERE user_id = ? GROUP BY version ORDER BY version DESC LIMIT 1'
  ).bind(userId).first();
}

// GET /v1/backup            -> { version, parts, updated }
// GET /v1/backup/3/0        -> bytes de la parte 0 de la versión 3
async function download(db, userId, path) {
  const part = path.match(/^\/v1\/backup\/(\d+)\/(\d+)$/);
  if (!part) {
    const row = await latest(db, userId);
    return json({ version: row?.version ?? 0, parts: row?.parts ?? 0, updated: row?.created ?? 0 });
  }
  const row = await db.prepare('SELECT data FROM backups WHERE user_id = ? AND version = ? AND part = ?')
    .bind(userId, Number(part[1]), Number(part[2])).first();
  if (!row) return fail(404, 'Ese respaldo ya no existe.');
  return new Response(new Uint8Array(row.data), { headers: { 'content-type': 'application/octet-stream' } });
}

// PUT /v1/backup?base=N : solo se acepta si N es la última versión, para no pisar datos sin verlos.
async function upload(request, db, userId, url) {
  const base = Number(url.searchParams.get('base'));
  const current = (await latest(db, userId))?.version ?? 0;
  if (base !== current) return fail(409, 'Hay un respaldo más nuevo.');
  const bytes = await request.arrayBuffer();
  if (!bytes.byteLength) return fail(400, 'Respaldo vacío.');
  if (bytes.byteLength > MAX_BYTES) return fail(413, 'El respaldo es demasiado grande.');

  const version = current + 1;
  const now = Date.now();
  const statements = [];
  for (let part = 0; part * PART_BYTES < bytes.byteLength; part++) {
    statements.push(db.prepare('INSERT INTO backups (user_id, version, part, data, created) VALUES (?, ?, ?, ?, ?)')
      .bind(userId, version, part, bytes.slice(part * PART_BYTES, (part + 1) * PART_BYTES), now));
  }
  statements.push(db.prepare('DELETE FROM backups WHERE user_id = ? AND version <= ?')
    .bind(userId, version - KEEP_VERSIONS));
  try {
    await db.batch(statements); // todo o nada
  } catch {
    return fail(409, 'Hay un respaldo más nuevo.');
  }
  return json({ version, updated: now });
}

// El widget no puede iniciar sesión: usa un código que solo sirve para leer el resumen del día.
async function readFeed(request, db) {
  const code = (request.headers.get('authorization') ?? '').replace(/^Widget /, '').trim().toUpperCase();
  const row = WIDGET_CODE.test(code) &&
    await db.prepare('SELECT data FROM feeds WHERE code_hash = ?').bind(await sha256(code)).first();
  if (!row) return fail(401, 'Código inválido.');
  if (!row.data) return fail(404, 'Todavía no hay datos.');
  return new Response(row.data, { headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
}

/** Vincula el código que muestra el widget; el anterior deja de servir. */
async function linkWidget(request, db, userId) {
  const body = await request.json().catch(() => null);
  const code = String(body?.code ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (!WIDGET_CODE.test(code)) return fail(400, 'El código tiene 10 letras y números.');
  try {
    await db.prepare(
      'INSERT INTO feeds (user_id, code_hash, updated) VALUES (?, ?, ?) ' +
      'ON CONFLICT(user_id) DO UPDATE SET code_hash = excluded.code_hash'
    ).bind(userId, await sha256(code), Date.now()).run();
  } catch {
    return fail(409, 'Ese código no se puede usar.');
  }
  return json({ ok: true });
}

async function writeFeed(request, db, userId) {
  const text = await request.text();
  if (text.length > MAX_FEED) return fail(413, 'Demasiado grande.');
  try { JSON.parse(text); } catch { return fail(400, 'Datos inválidos.'); }
  await db.prepare('UPDATE feeds SET data = ?, updated = ? WHERE user_id = ?').bind(text, Date.now(), userId).run();
  return json({ ok: true });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const route = `${request.method} ${url.pathname}`;
    try {
      if (route === 'GET /') return json({ ok: true, service: 'fithub' });
      if (route === 'POST /v1/register') return await register(request, env);
      if (route === 'POST /v1/login') return await login(request, env);
      if (route === 'GET /v1/widget') return await readFeed(request, env.DB);

      // De acá en adelante hace falta haber iniciado sesión.
      const token = (request.headers.get('authorization') ?? '').replace(/^Bearer /, '');
      const tokenHash = await sha256(token);
      const session = token &&
        await env.DB.prepare('SELECT user_id FROM sessions WHERE token_hash = ?').bind(tokenHash).first();
      if (!session) return fail(401, 'La sesión venció. Volvé a ingresar.');
      const userId = session.user_id;

      if (request.method === 'GET' && url.pathname.startsWith('/v1/backup')) {
        return await download(env.DB, userId, url.pathname);
      }
      if (route === 'PUT /v1/backup') return await upload(request, env.DB, userId, url);
      if (route === 'POST /v1/widget/link') return await linkWidget(request, env.DB, userId);
      if (route === 'PUT /v1/widget') return await writeFeed(request, env.DB, userId);
      if (route === 'POST /v1/logout') {
        await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(tokenHash).run();
        return json({ ok: true });
      }
      if (route === 'DELETE /v1/account') {
        const c = await credentials(request);
        const user = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(userId).first();
        if (!c || c.email !== user.email) return fail(401, 'Email o contraseña incorrectos.');
        const error = await checkPassword(env.DB, user, c.key);
        if (error) return error;
        await env.DB.batch([
          env.DB.prepare('DELETE FROM backups WHERE user_id = ?').bind(userId),
          env.DB.prepare('DELETE FROM feeds WHERE user_id = ?').bind(userId),
          env.DB.prepare('DELETE FROM sessions WHERE user_id = ?').bind(userId),
          env.DB.prepare('DELETE FROM users WHERE id = ?').bind(userId),
        ]);
        return json({ ok: true });
      }
      return fail(404, 'No existe.');
    } catch (e) {
      console.error(e);
      return fail(500, 'El servidor tuvo un error.');
    }
  },
};
