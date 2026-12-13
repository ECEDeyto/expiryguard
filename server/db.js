import pg from 'pg';

pg.types.setTypeParser(1082, (v) => v);        // keep SQL dates as 'YYYY-MM-DD' text (no time-zone shifting)
pg.types.setTypeParser(20, (v) => Number(v));  // bigint counts as numbers

const { DB_HOSTS = 'localhost:5432', DB_NAME = 'expiryguard', DB_USER = 'eg_app', DB_PASSWORD = '' } = process.env;
const hosts = DB_HOSTS.split(',').map((h) => h.trim());
const ROLES = new Set(['eg_owner', 'eg_employee']);
let pool = null;

// High availability: use the first host that is a primary (not in recovery). After a failover the next call finds the new primary.
async function findPrimary() {
  for (const h of hosts) {
    const [host, port = 5432] = h.split(':');
    const candidate = new pg.Pool({ host, port: Number(port), database: DB_NAME, user: DB_USER, password: DB_PASSWORD, max: 10, connectionTimeoutMillis: 2000 });
    candidate.on('error', () => { pool = null; });
    try {
      const { rows } = await candidate.query('SELECT pg_is_in_recovery() AS standby');
      if (!rows[0].standby) return candidate;
    } catch { /* try the next host */ }
    await candidate.end().catch(() => {});
  }
  throw new Error('No PostgreSQL primary server is reachable.');
}

const isConnectionError = (e) => ['ECONNREFUSED', 'ECONNRESET', 'ETIMEDOUT', '57P01', '57P02', '57P03', '08006', '08001', '25006'].includes(e.code) || /terminating connection|read-only/i.test(e.message);

// Runs one statement in its own transaction. With a role, the transaction switches to that database role (SET LOCAL ROLE)
// and tells the triggers which user is acting. A failed statement rolls back everything.
export async function run(role, userId, sql, params = []) {
  for (let attempt = 0; ; attempt++) {
    let client, broken = false;
    try {
      pool ??= await findPrimary();
      client = await pool.connect();
      await client.query('BEGIN');
      if (role) {
        if (!ROLES.has(role)) throw new Error('Unknown role');
        await client.query(`SET LOCAL ROLE ${role}`);
        await client.query("SELECT set_config('app.user_id', $1, true)", [String(userId)]);
      }
      const { rows } = await client.query(sql, params);
      await client.query('COMMIT');
      return rows;
    } catch (e) {
      broken = isConnectionError(e);
      await client?.query('ROLLBACK').catch(() => {});
      if (broken && attempt === 0) { pool = null; continue; }   // the server is gone: look for the (new) primary and try once more
      throw e;
    } finally {
      client?.release(broken);                                  // release(true) throws a broken connection away
    }
  }
}
