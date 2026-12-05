// Name-only accounts intentionally permit anyone who knows the name to enter
// until a password is set. Only this server function holds the service key.
const json = (body: object, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});
const uuid = /^[0-9a-f-]{36}$/i;
const namePattern = /^[a-z0-9_]{1,2048}$/;
type Env = { get(name: string): string | undefined };

export async function nameAuth(request: Request, env: Env, fetcher = fetch): Promise<Response> {
  if (request.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  const base = env.get('SUPABASE_URL'), service = env.get('SUPABASE_SERVICE_ROLE_KEY'), anon = env.get('SUPABASE_ANON_KEY');
  if (!base || !service || !anon) return json({ error: 'Account service unavailable' }, 503);
  let action: string, username: string, password: string | undefined;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > 4096) throw new Error();
    const data = JSON.parse(raw);
    if (!data || !['register', 'check', 'login'].includes(data.action) || typeof data.username !== 'string') throw new Error();
    action = data.action;
    username = data.username.toLowerCase();
    if ((username !== '' || action !== 'register') && !namePattern.test(username)) throw new Error();
    if (action === 'register' && username.length > 1024) throw new Error();
    if (action === 'login') {
      if (typeof data.password !== 'string' || data.password.length < 1 || data.password.length > 128) throw new Error();
      password = data.password;
    }
  } catch { return json({ error: 'Invalid request' }, 400); }
  const admin = { apikey: service, Authorization: `Bearer ${service}`, 'Content-Type': 'application/json' };
  const publicHeaders = { apikey: anon, 'Content-Type': 'application/json' };
  let createdId: string | undefined;
  const cleanup = async () => {
    if (createdId) await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(createdId)}`, { method: 'DELETE', headers: admin }).catch(() => {});
  };
  const magicSignIn = async (email: string) => {
    const link = await fetcher(`${base}/auth/v1/admin/generate_link`, { method: 'POST', headers: admin, body: JSON.stringify({ type: 'magiclink', email }) });
    if (!link.ok) throw new Error('Link unavailable');
    const generated = await link.json();
    if (typeof generated.hashed_token !== 'string' || !generated.hashed_token) throw new Error('Invalid link');
    const verified = await fetcher(`${base}/auth/v1/verify`, { method: 'POST', headers: publicHeaders, body: JSON.stringify({ type: 'magiclink', token_hash: generated.hashed_token }) });
    if (!verified.ok) throw new Error('Sign in unavailable');
    return verified.json();
  };
  const session = (data: any, name: string) => {
    if (typeof data.access_token !== 'string' || typeof data.refresh_token !== 'string') throw new Error('Invalid session');
    return json({ access_token: data.access_token, refresh_token: data.refresh_token, expires_in: data.expires_in, username: name });
  };
  try {
    if (action === 'register') {
      const email = `${crypto.randomUUID()}@snake-nest.invalid`;
      const limit = await fetcher(`${base}/rest/v1/rpc/snake_nest_reserve_registration`, { method: 'POST', headers: admin, body: JSON.stringify({ email_address: email }) });
      if (!limit.ok) throw new Error('Budget unavailable');
      if (await limit.json() !== true) return json({ error: 'Please try again later' }, 429);
      const password = crypto.randomUUID() + crypto.randomUUID();
      const created = await fetcher(`${base}/auth/v1/admin/users`, { method: 'POST', headers: admin, body: JSON.stringify({ email, password, email_confirm: true }) });
      if (!created.ok) throw new Error('Cannot create account');
      const user = await created.json();
      if (typeof user.id !== 'string' || !uuid.test(user.id)) throw new Error('Invalid user');
      createdId = user.id;
      const claimed = await fetcher(`${base}/rest/v1/rpc/snake_nest_claim_name`, { method: 'POST', headers: admin, body: JSON.stringify({ target: createdId, requested: username }) });
      if (!claimed.ok) throw new Error('Cannot claim name');
      const assigned = await claimed.json();
      if (typeof assigned !== 'string' || !/^[a-z0-9_]{1,2048}$/.test(assigned)) throw new Error('Invalid assigned name');
      const profile = await fetcher(`${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(createdId)}`, { method: 'PATCH', headers: { ...admin, Prefer: 'return=representation' }, body: JSON.stringify({ passwordless: true }) });
      if (!profile.ok || (await profile.json()).length !== 1) throw new Error('Cannot set login mode');
      const login = await magicSignIn(email);
      const result = session(login, assigned);
      createdId = undefined;
      return result;
    }
    const budget = await fetcher(`${base}/rest/v1/rpc/snake_nest_reserve_login`, { method: 'POST', headers: admin, body: JSON.stringify({ login_name: username }) });
    if (!budget.ok) throw new Error('Budget unavailable');
    if (await budget.json() !== true) return json({ error: 'Please try again later' }, 429);
    const lookup = await fetcher(`${base}/rest/v1/snake_nest_profiles?username=eq.${encodeURIComponent(username)}&select=id,passwordless,password_email_notice_pending`, { headers: admin });
    if (!lookup.ok) throw new Error('Profile unavailable');
    const rows = await lookup.json();
    if (!Array.isArray(rows) || rows.length !== 1 || !uuid.test(rows[0].id)) return json({ error: 'Account not found' }, 404);
    if (action === 'check' && !rows[0].passwordless) {
      if (!rows[0].password_email_notice_pending) return json({ password_required: true });
      const detail = await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(rows[0].id)}`, { headers: admin });
      if (!detail.ok) throw new Error('Account unavailable');
      const info = await detail.json();
      const email = typeof info.email === 'string' && !info.email.toLowerCase().endsWith('@snake-nest.invalid') ? info.email : '';
      return json(email ? { password_required: true, password_sent_email: email } : { password_required: true });
    }
    if (action === 'login' && rows[0].passwordless) return json({ error: 'Password not set' }, 400);
    const user = await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(rows[0].id)}`, { headers: admin });
    if (!user.ok) throw new Error('Account unavailable');
    const userInfo = await user.json();
    if (typeof userInfo.email !== 'string') throw new Error('Account unavailable');
    if (action === 'check') {
      const token = await magicSignIn(userInfo.email);
      // Password may have been set while the one-time token was issued.
      const current = await fetcher(`${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(rows[0].id)}&select=passwordless`, { headers: admin });
      if (!current.ok || (await current.json())?.[0]?.passwordless !== true) return json({ password_required: true });
      return session(token, username);
    }
    const token = await fetcher(`${base}/auth/v1/token?grant_type=password`, { method: 'POST', headers: publicHeaders, body: JSON.stringify({ email: userInfo.email, password }) });
    if (token.status === 429) return json({ error: 'Please try again later' }, 429);
    if (!token.ok) return json({ error: 'Invalid credentials' }, 401);
    const loggedIn = await token.json();
    if (rows[0].password_email_notice_pending) {
      // Never suppress a successful sign-in if clearing the informational flag fails.
      await fetcher(`${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(rows[0].id)}`, {
        method: 'PATCH', headers: admin, body: JSON.stringify({ password_email_notice_pending: false }),
      }).catch(() => {});
    }
    return session(loggedIn, username);
  } catch {
    await cleanup();
    return json({ error: 'Account service unavailable' }, 503);
  }
}
if (typeof Deno !== 'undefined') Deno.serve(request => nameAuth(request, Deno.env));
