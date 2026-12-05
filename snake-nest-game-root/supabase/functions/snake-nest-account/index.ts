// An authenticated player's profile operations. Auth and RLS enforce ownership.
const response = (body: object, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});

export async function account(request: Request, env: { get(name: string): string | undefined }, fetcher = fetch): Promise<Response> {
  if (request.method !== 'POST') return response({ error: 'Method not allowed' }, 405);
  const base = env.get('SUPABASE_URL');
  const anon = env.get('SUPABASE_ANON_KEY');
  const bearer = request.headers.get('authorization') || '';
  if (!base || !anon) return response({ error: 'Account service unavailable' }, 503);
  if (!/^Bearer [A-Za-z0-9_.-]+$/.test(bearer)) return response({ error: 'Unauthorized' }, 401);
  let body: { action?: string; value?: string };
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > 2048) throw new Error();
    body = JSON.parse(raw);
    if (!body || typeof body.action !== 'string') throw new Error();
  } catch { return response({ error: 'Invalid request' }, 400); }
  const headers = { apikey: anon, Authorization: bearer, 'Content-Type': 'application/json' };
  try {
    const current = await fetcher(`${base}/auth/v1/user`, { headers });
    if (!current.ok) return response({ error: 'Unauthorized' }, 401);
    const user = await current.json();
    if (typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id)) return response({ error: 'Unauthorized' }, 401);
    const profileUrl = `${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(user.id)}`;
    if (body.action === 'get') {
      const profile = await fetcher(`${profileUrl}&select=username,passwordless`, { headers });
      if (!profile.ok) return response({ error: 'Profile unavailable' }, 503);
      const data = await profile.json();
      if (!data?.[0]?.username) return response({ error: 'Profile unavailable' }, 503);
      // Auth stores the registration instant as timestamptz; expose it in UTC.
      const registered = typeof user.created_at === 'string' ? new Date(user.created_at) : null;
      const created_at = registered && Number.isFinite(registered.getTime()) ? registered.toISOString() : null;
      const email = typeof user.email_confirmed_at === 'string' && typeof user.email === 'string' && !user.email.toLowerCase().endsWith('@snake-nest.invalid') ? user.email : '';
      return response({ id: user.id, email, username: data[0].username, passwordless: data[0].passwordless === true, created_at });
    }
    if (typeof body.value !== 'string') return response({ error: 'Invalid value' }, 400);
    if (body.action === 'username') {
      if (!/^[a-z0-9_]{1,1024}$/.test(body.value)) return response({ error: 'Invalid username' }, 400);
      const updated = await fetcher(profileUrl, { method: 'PATCH', headers: { ...headers, Prefer: 'return=representation' }, body: JSON.stringify({ username: body.value }) });
      if (!updated.ok) return response({ error: 'Username unavailable' }, 400);
      const rows = await updated.json();
      if (rows.length !== 1) return response({ error: 'Profile unavailable' }, 503);
      return response({ username: rows[0].username });
    }
    if (body.action === 'password' || body.action === 'email') {
      if (body.action === 'password') {
        if (body.value.length < 8 || body.value.length > 128) return response({ error: 'Invalid password' }, 400);
        if (typeof user.email !== 'string' || !user.email || user.email.toLowerCase().endsWith('@snake-nest.invalid') || typeof user.email_confirmed_at !== 'string' || !user.email_confirmed_at) return response({ error: 'Confirm an email before setting a password' }, 400);
      }
      if (body.action === 'email' && (body.value.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(body.value))) return response({ error: 'Invalid email' }, 400);
      const updated = await fetcher(`${base}/auth/v1/user`, { method: 'PUT', headers, body: JSON.stringify({ [body.action]: body.value }) });
      if (!updated.ok) return response({ error: 'Account update failed' }, 400);
      return response({ message: body.action === 'email' ? 'Confirm your email change by email.' : 'Password changed.' });
    }
    return response({ error: 'Invalid action' }, 400);
  } catch { return response({ error: 'Account service unavailable' }, 503); }
}

if (typeof Deno !== 'undefined') Deno.serve(request => account(request, Deno.env));
