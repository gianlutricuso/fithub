// Prueba el servidor sin Cloudflare: node server/test.mjs
// Usa el SQLite que trae Node, con la misma interfaz que D1.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import worker from './worker.js';

function d1() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
  const statement = (sql, args = []) => {
    const values = () => args.map((a) => (a instanceof ArrayBuffer ? new Uint8Array(a) : a));
    return {
      bind: (...a) => statement(sql, a),
      first: async () => {
        const row = db.prepare(sql).get(...values());
        if (!row) return null;
        // D1 devuelve los BLOB como listas de números.
        return Object.fromEntries(Object.entries(row).map(([k, v]) => [k, v instanceof Uint8Array ? [...v] : v]));
      },
      run: async () => db.prepare(sql).run(...values()),
    };
  };
  return {
    prepare: (sql) => statement(sql),
    batch: async (list) => {
      db.exec('BEGIN');
      try {
        for (const s of list) await s.run();
        db.exec('COMMIT');
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },
  };
}

const env = { DB: d1(), MAX_USERS: '2' };
const key = 'a'.repeat(64);
const call = (method, path, { body, token } = {}) =>
  worker.fetch(new Request('https://x' + path, {
    method,
    headers: token ? { authorization: `Bearer ${token}` } : {},
    body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body),
  }), env);
const data = async (r) => [r.status, await r.json()];

let [status, res] = await data(await call('POST', '/v1/register', { body: { email: 'Ana@Test.com', key } }));
assert.equal(status, 200);
const token = res.token;

assert.equal((await call('POST', '/v1/register', { body: { email: 'ana@test.com', key } })).status, 409);
assert.equal((await call('POST', '/v1/register', { body: { email: 'mal', key } })).status, 400);
assert.equal((await call('POST', '/v1/login', { body: { email: 'ana@test.com', key } })).status, 200);
assert.equal((await call('POST', '/v1/login', { body: { email: 'nadie@test.com', key } })).status, 401);
assert.equal((await call('GET', '/v1/backup')).status, 401);
assert.equal((await call('GET', '/v1/backup', { token: 'inventado' })).status, 401);

[status, res] = await data(await call('GET', '/v1/backup', { token }));
assert.deepEqual([status, res.version, res.parts], [200, 0, 0]);

// Respaldo de 1,2 MB: se parte en 3 y vuelve idéntico.
const big = new Uint8Array(1_200_000).map((_, i) => (i * 7) % 251);
[status, res] = await data(await call('PUT', '/v1/backup?base=0', { token, body: big }));
assert.deepEqual([status, res.version], [200, 1]);
[status, res] = await data(await call('GET', '/v1/backup', { token }));
assert.deepEqual([res.version, res.parts], [1, 3]);
const parts = [];
for (let i = 0; i < res.parts; i++) {
  const r = await call('GET', `/v1/backup/1/${i}`, { token });
  assert.equal(r.status, 200);
  parts.push(Buffer.from(await r.arrayBuffer()));
}
assert.ok(Buffer.concat(parts).equals(Buffer.from(big)));

// No se puede pisar sin conocer la última versión.
assert.equal((await call('PUT', '/v1/backup?base=0', { token, body: new Uint8Array([1]) })).status, 409);
// Se conservan solo las últimas 3.
for (let base = 1; base <= 3; base++) {
  assert.equal((await call('PUT', `/v1/backup?base=${base}`, { token, body: new Uint8Array([base]) })).status, 200);
}
assert.equal((await call('GET', '/v1/backup/1/0', { token })).status, 404);
assert.equal((await call('GET', '/v1/backup/2/0', { token })).status, 200);
assert.equal((await call('PUT', '/v1/backup?base=4', { token, body: new Uint8Array(0) })).status, 400);
assert.equal((await call('PUT', '/v1/backup?base=4', { token, body: new Uint8Array(10_000_001) })).status, 413);

// Otra cuenta no ve los datos de la primera, y hay un tope de cuentas.
[, res] = await data(await call('POST', '/v1/register', { body: { email: 'beto@test.com', key } }));
const other = res.token;
[, res] = await data(await call('GET', '/v1/backup', { token: other }));
assert.equal(res.version, 0);
assert.equal((await call('GET', '/v1/backup/4/0', { token: other })).status, 404);
assert.equal((await call('POST', '/v1/register', { body: { email: 'caro@test.com', key } })).status, 403);

// Bloqueo tras 5 intentos fallidos.
const wrong = 'b'.repeat(64);
for (let i = 0; i < 5; i++) {
  assert.equal((await call('POST', '/v1/login', { body: { email: 'beto@test.com', key: wrong } })).status, 401);
}
assert.equal((await call('POST', '/v1/login', { body: { email: 'beto@test.com', key } })).status, 429);

// Resumen para widgets: se escribe con la sesión y se lee solo con el código.
const widget = (code) => worker.fetch(new Request('https://x/v1/widget', {
  headers: code ? { authorization: `Widget ${code}` } : {},
}), env);
assert.equal((await widget()).status, 401);
const first = 'ABCDE23456';
const link = (code, t = token) => call('POST', '/v1/widget/link', { token: t, body: { code } });
assert.equal((await widget(first)).status, 401);
assert.equal((await link('corto')).status, 400);
assert.equal((await link('abcde-23456')).status, 200);
assert.equal((await widget(first)).status, 404);
assert.equal((await call('PUT', '/v1/widget', { token, body: { steps: 10 } })).status, 200);
assert.deepEqual(await (await widget(first.toLowerCase())).json(), { steps: 10 });
assert.equal((await widget('ZZZZZZZZZZ')).status, 401);
assert.equal((await call('PUT', '/v1/widget', { token, body: new Uint8Array(5000) })).status, 413);
assert.equal((await call('PUT', '/v1/widget', { token: first, body: { steps: 1 } })).status, 401);
const second = 'FGHJK78922';
assert.equal((await link(second)).status, 200);
assert.equal((await widget(first)).status, 401);
assert.deepEqual(await (await widget(second)).json(), { steps: 10 });

// Cerrar sesión y borrar cuenta.
assert.equal((await call('POST', '/v1/logout', { token: other })).status, 200);
assert.equal((await call('GET', '/v1/backup', { token: other })).status, 401);
assert.equal((await call('DELETE', '/v1/account', { token, body: { email: 'ana@test.com', key: wrong } })).status, 401);
assert.equal((await call('DELETE', '/v1/account', { token, body: { email: 'ana@test.com', key } })).status, 200);
assert.equal((await call('GET', '/v1/backup', { token })).status, 401);
assert.equal((await call('POST', '/v1/login', { body: { email: 'ana@test.com', key } })).status, 401);

assert.equal((await widget(second)).status, 401);

console.log('Servidor: todas las pruebas pasaron');
