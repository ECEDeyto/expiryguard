import 'dotenv/config';
import { randomBytes } from 'node:crypto';
import express from 'express';
import cookieSession from 'cookie-session';
import { run } from './db.js';
import { resources } from './resources.js';

// Which database role each kind of user works as (the database, not this file, decides what a role may do).
const ROLE = { Owner: 'eg_owner', Employee: 'eg_employee' };
// Values used when the page does not send them.
const DEFAULTS = { limit: 15, offset: 0, acknowledged: false };
// blank turns '' into NULL; marks(3) makes "$1, $2, $3" for a parameterised query.
const blank = (v) => (v === '' || v === undefined ? null : v);
const marks = (n) => Array.from({ length: n }, (_, i) => `$${i + 1}`).join(', ');
const h = (fn) => (req, res, next) => fn(req, res).catch(next);          // lets async routes send errors to the error handler

const app = express();
// The cookie secret comes from .env. If it is empty (or still the example text) a random one is made for this run,
// so there is never a secret that everyone knows.
const placeholder = !process.env.SESSION_SECRET || process.env.SESSION_SECRET.startsWith('change-this');
if (placeholder) console.warn('SESSION_SECRET is not set in .env: using a random one for this run (logins end when the server restarts).');
const secret = placeholder ? randomBytes(32).toString('hex') : process.env.SESSION_SECRET;

app.use(express.json());
app.use((req, res, next) => { res.set({ 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY', 'Referrer-Policy': 'same-origin' }); next(); });
app.use('/api', (req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });   // never cache data
app.use(cookieSession({ name: 'eg', secret, maxAge: 8 * 3600 * 1000, httpOnly: true, sameSite: 'lax', secure: process.env.COOKIE_SECURE === 'true' }));
app.use(express.static('public'));

// Login protection: after 5 wrong passwords for one username from one address, that pair is blocked for 10 minutes.
const fails = new Map();   // "address|username" -> { n: wrong attempts, until: time the block ends }
const MAX_FAILS = 5, BLOCK_MS = 10 * 60 * 1000;
setInterval(() => fails.forEach((f, k) => Date.now() > f.until && fails.delete(k)), 60 * 1000).unref();

// ---- session ----
app.post('/api/login', h(async (req, res) => {
  const key = `${req.ip}|${String(req.body.username).toLowerCase()}`, f = fails.get(key);
  if (f && f.n >= MAX_FAILS && Date.now() < f.until) return res.status(429).json({ error: 'Too many wrong attempts. Please wait 10 minutes and try again.' });
  const [u] = await run(null, null, 'SELECT * FROM fn_login($1, $2)', [req.body.username, req.body.password]);
  if (!u) {
    const n = f && Date.now() < f.until ? f.n + 1 : 1;
    fails.set(key, { n, until: Date.now() + BLOCK_MS });
    return res.status(401).json({ error: 'Wrong username or password.' });
  }
  fails.delete(key);
  req.session = { id: u.user_id, name: u.full_name, role: u.role };
  res.json(req.session);
}));
app.post('/api/logout', (req, res) => { req.session = null; res.json({}); });
app.use('/api', (req, res, next) => (req.session?.id ? next() : res.status(401).json({ error: 'Please log in.' })));
app.get('/api/me', (req, res) => res.json(req.session));

// ---- the four generic CRUD routes: every request becomes one function or procedure call ----
const call = (req, sql, args) => run(ROLE[req.session.role], req.session.id, sql, args.map(blank));
const need = (req, kind) => {
  const spec = resources[req.params.res]?.[kind];
  if (!spec) throw Object.assign(new Error('Not found.'), { status: 404 });
  return Array.isArray(spec) ? spec : [spec];
};

app.get('/api/:res', h(async (req, res) => {
  const [fn, ...keys] = need(req, 'list');
  const rows = await call(req, `SELECT * FROM ${fn}(${marks(keys.length)})`, keys.map((k) => req.query[k] ?? DEFAULTS[k]));
  res.json(fn === 'fn_dashboard' ? rows[0] : rows);
}));
app.post('/api/:res', h(async (req, res) => {
  const [proc, ...keys] = need(req, 'create');
  const [out] = await call(req, `CALL ${proc}(${marks(keys.length)}, NULL)`, keys.map((k) => req.body[k]));
  res.status(201).json(out);
}));
app.put('/api/:res/:id', h(async (req, res) => {
  const [proc, ...keys] = need(req, 'update');
  await call(req, `CALL ${proc}(${marks(keys.length + 1)})`, [req.params.id, ...keys.map((k) => req.body[k])]);
  res.json({});
}));
app.delete('/api/:res/:id', h(async (req, res) => {
  const [proc] = need(req, 'remove');
  await call(req, `CALL ${proc}($1)`, [req.params.id]);
  res.json({});
}));

// ---- errors: database messages written for people (RAISE EXCEPTION) are shown as they are ----
app.use((e, req, res, next) => {
  if (e.status) return res.status(e.status).json({ error: e.message });
  if (e.code === '42501') return res.status(403).json({ error: 'You are not allowed to do that.' });
  if (e.code === 'P0001' || /^2[23]/.test(e.code || '')) return res.status(400).json({ error: e.code === 'P0001' ? e.message : 'That value is not valid.' });
  console.error(e);
  res.status(500).json({ error: 'Something went wrong on the server.' });
});

// ---- automation: create alerts for batches that became at risk as time passed ----
const refreshAlerts = () => run(null, null, 'CALL sp_refresh_alerts()').catch((e) => console.error('Alert refresh failed:', e.message));
refreshAlerts();
setInterval(refreshAlerts, 3600 * 1000);

app.listen(process.env.PORT || 3000, () => console.log(`ExpiryGuard running at http://localhost:${process.env.PORT || 3000}`));
