// Automated tests for the ExpiryGuard API. Run with:  npm test
// They start their own copy of the server on port 3100 and use the sample database.
// Everything they create (a category, a user) is deleted again at the end.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';

const BASE = 'http://localhost:3100/api';
let server;

before(async () => {
  server = spawn(process.execPath, ['server/index.js'], { env: { ...process.env, PORT: '3100' }, stdio: ['ignore', 'pipe', 'inherit'] });
  await new Promise((ok, fail) => { server.stdout.on('data', (d) => String(d).includes('running') && ok()); server.on('exit', () => fail(new Error('server stopped'))); setTimeout(() => fail(new Error('server did not start')), 15000); });
});
after(() => server.kill());

// A small client that remembers the login cookie, like a browser tab.
const client = () => {
  let cookie = '';
  return async (path, method = 'GET', body) => {
    const r = await fetch(`${BASE}/${path}`, { method, headers: { 'Content-Type': 'application/json', cookie }, body: body && JSON.stringify(body) });
    cookie = (r.headers.getSetCookie?.() || []).map((c) => c.split(';')[0]).concat(cookie ? [cookie] : []).join('; ') || cookie;
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
};
const login = async (username, password = 'ChangeMe123') => { const c = client(); const r = await c('login', 'POST', { username, password }); return { c, r }; };

test('login: wrong password is refused, right password works', async () => {
  assert.equal((await login('owner', 'not-the-password')).r.status, 401);
  const { r } = await login('owner');
  assert.equal(r.status, 200);
  assert.equal(r.body.role, 'Owner');
});

test('pages need a login (401 without a session)', async () => {
  assert.equal((await client()('products')).status, 401);
});

test('too many wrong passwords are blocked (429)', async () => {
  const c = client(); let last;
  for (let i = 0; i < 6; i++) last = await c('login', 'POST', { username: 'nobody-test', password: 'wrong' });
  assert.equal(last.status, 429);
});

test('read: dashboard counts and the FEFO list', async () => {
  const { c } = await login('owner');
  const d = await c('dashboard');
  assert.equal(d.status, 200);
  assert.ok(Number(d.body.in_stock) > 0);
  const f = await c('fefo?limit=5&offset=0');
  assert.equal(f.body.length, 5);
  assert.ok(f.body.every((row) => ['Expired', 'High', 'Moderate', 'Low'].includes(row.risk_level)));
});

test('create, update and delete a category (CRUD)', async () => {
  const { c } = await login('owner');
  const name = `Test category ${Date.now()}`;
  assert.equal((await c('categories', 'POST', { category_name: name, moderate_days: 10, high_days: 3 })).status, 201);   // 201 = created
  const row = (await c('categories?limit=1000')).body.find((x) => x.category_name === name);
  assert.ok(row, 'new category is listed');
  assert.equal((await c(`categories/${row.category_id}`, 'PUT', { category_name: name, moderate_days: 12, high_days: 4 })).status, 200);
  assert.equal((await c('categories?limit=1000')).body.find((x) => x.category_id === row.category_id).moderate_days, 12);
  assert.equal((await c(`categories/${row.category_id}`, 'DELETE')).status, 200);
  assert.ok(!(await c('categories?limit=1000')).body.some((x) => x.category_id === row.category_id));
});

test('validation: the database refuses bad data (400)', async () => {
  const { c } = await login('owner');
  const r = await c('categories', 'POST', { category_name: 'Bad thresholds', moderate_days: 2, high_days: 9 });   // high must not exceed moderate
  assert.equal(r.status, 400);
  assert.ok(r.body.error);
});

test('roles: an employee cannot open owner pages or change categories (403)', async () => {
  const { c } = await login('employee');
  assert.equal((await c('users')).status, 403);
  assert.equal((await c('categories', 'POST', { category_name: 'x', moderate_days: 5, high_days: 1 })).status, 403);
  assert.equal((await c('products?limit=3')).status, 200);   // but they can read products
});

test('change password: needs the current password, then the new one works', async () => {
  const owner = (await login('owner')).c, user = `testuser${Date.now()}`;
  assert.equal((await owner('users', 'POST', { username: user, full_name: 'Test User', password: 'FirstPass123', role: 'Employee' })).status, 201);
  const id = (await owner('users?limit=1000')).body.find((u) => u.username === user).user_id;
  try {
    const { c } = await login(user, 'FirstPass123');
    assert.equal((await c(`password/${id}`, 'PUT', { current_password: 'wrong-one', new_password: 'SecondPass456' })).status, 400);
    assert.equal((await c(`password/${id}`, 'PUT', { current_password: 'FirstPass123', new_password: 'short' })).status, 400);
    assert.equal((await c(`password/${id}`, 'PUT', { current_password: 'FirstPass123', new_password: 'SecondPass456' })).status, 200);
    assert.equal((await login(user, 'FirstPass123')).r.status, 401);
    assert.equal((await login(user, 'SecondPass456')).r.status, 200);
    assert.equal((await c('password/1', 'PUT', { current_password: 'x', new_password: 'SecondPass789' })).status, 400);   // not your own id
  } finally { await owner(`users/${id}`, 'DELETE'); }
});
