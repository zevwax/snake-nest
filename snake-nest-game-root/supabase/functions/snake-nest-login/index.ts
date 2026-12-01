// Resolve a username privately, then delegate password verification to Supabase Auth.
// The service key and resolved email never leave this function.
const json = (body: object, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});

export async function login(request: Request, env: { get(name: string): string | undefined }, fetcher = fetch): Promise<Response> {
  if (request.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  const base = env.get('SUPABASE_URL');
  const service = env.get('SUPABASE_SERVICE_ROLE_KEY');
  const anon = env.get('SUPABASE_ANON_KEY');
  if (!base || !service || !anon) return json({ error: 'Sign in unavailable' }, 503);
  let username: string, password: string;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > 1024) throw new Error();
    const body = JSON.parse(raw);
    if (!body || typeof body.username !== 'string' || typeof body.password !== 'string' || Object.keys(body).length !== 2 || !/^[a-z0-9_]{3,32}$/.test(body.username) || body.password.length < 1 || body.password.length > 128) throw new Error();
    username = body.username;
    password = body.password;
  } catch { return json({ error: 'Invalid credentials' }, 400); }
  const adminHeaders = { apikey: service, Authorization: `Bearer ${service}` };
  try {
    const budget = await fetcher(`${base}/rest/v1/rpc/snake_nest_reserve_login`, {
      method: 'POST', headers: { ...adminHeaders, 'Content-Type': 'application/json' }, body: JSON.stringify({ login_name: username }),
    });
    if (!budget.ok) return json({ error: 'Sign in unavailable' }, 503);
    if (await budget.json() !== true) return json({ error: 'Please try again later' }, 429);
    const profile = await fetcher(`${base}/rest/v1/snake_nest_profiles?username=eq.${encodeURIComponent(username)}&select=id`, { headers: adminHeaders });
    if (!profile.ok) return json({ error: 'Sign in unavailable' }, 503);
    const rows = await profile.json();
    let email = 'nonexistent-login@snake-nest.invalid';
    const found = Array.isArray(rows) && rows.length === 1 && /^[0-9a-f-]{36}$/i.test(rows[0].id);
    if (found) {
      const userResponse = await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(rows[0].id)}`, { headers: adminHeaders });
      if (!userResponse.ok) return json({ error: 'Sign in unavailable' }, 503);
      const user = await userResponse.json();
      if (typeof user.email !== 'string') return json({ error: 'Sign in unavailable' }, 503);
      email = user.email;
    }
    const token = await fetcher(`${base}/auth/v1/token?grant_type=password`, {
      method: 'POST', headers: { apikey: anon, 'Content-Type': 'application/json' }, body: JSON.stringify({ email, password }),
    });
    if (token.status === 429) return json({ error: 'Please try again later' }, 429);
    if (!token.ok || !found) return json({ error: 'Invalid credentials' }, 401);
    const result = await token.json();
    if (!result.access_token || !result.refresh_token) return json({ error: 'Sign in unavailable' }, 503);
    // Avoid returning user metadata or email.
    return json({ access_token: result.access_token, refresh_token: result.refresh_token, expires_in: result.expires_in });
  } catch { return json({ error: 'Sign in unavailable' }, 503); }
}

if (typeof Deno !== 'undefined') Deno.serve(request => login(request, Deno.env));
