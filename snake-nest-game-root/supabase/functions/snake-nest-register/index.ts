// The service key and Resend key are available only inside the Edge Function.
// This endpoint must not be deployed until the profile and limit migrations exist.
const json = (body: object, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});

export async function register(request: Request, env: { get(name: string): string | undefined }, fetcher = fetch): Promise<Response> {
  if (request.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  const base = env.get('SUPABASE_URL');
  const serviceKey = env.get('SUPABASE_SERVICE_ROLE_KEY');
  const resendKey = env.get('RESEND_API_KEY');
  if (!base || !serviceKey || !resendKey) return json({ error: 'Registration is unavailable' }, 503);
  const contentLength = Number(request.headers.get('content-length') || 0);
  if (contentLength > 1024) return json({ error: 'Invalid request' }, 400);
  let email: string;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > 1024) throw new Error();
    const body = JSON.parse(raw);
    if (!body || typeof body.email !== 'string' || Object.keys(body).length !== 1) throw new Error();
    email = body.email.trim().toLowerCase();
    if (email.length > 254 || !/^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$/i.test(email)) throw new Error();
  } catch {
    return json({ error: 'Invalid email' }, 400);
  }
  const auth = { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' };
  const neutral = { sent: false, message: 'Registration could not be completed. If you have an account, sign in.' };
  try {
    const budget = await fetcher(`${base}/rest/v1/rpc/snake_nest_reserve_registration`, {
      method: 'POST', headers: auth, body: JSON.stringify({ email_address: email }),
    });
    if (!budget.ok) return json({ error: 'Registration is unavailable' }, 503);
    if (await budget.json() !== true) return json(neutral);
    const bytes = crypto.getRandomValues(new Uint8Array(24));
    const password = Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
    const created = await fetcher(`${base}/auth/v1/admin/users`, {
      method: 'POST', headers: auth, body: JSON.stringify({ email, password, email_confirm: true }),
    });
    if (!created.ok) {
      // A duplicate must not reveal whether an account exists.
      if (created.status === 422) return json(neutral);
      return json({ error: 'Registration is unavailable' }, 503);
    }
    const user = await created.json();
    if (typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id)) return json({ error: 'Registration is unavailable' }, 503);
    const profileResponse = await fetcher(`${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(user.id)}&select=username`, { headers: auth });
    if (!profileResponse.ok) return json({ error: 'Registration is unavailable' }, 503);
    const profiles = await profileResponse.json();
    const username = profiles?.[0]?.username;
    if (typeof username !== 'string' || !/^[a-z0-9_]{3,32}$/.test(username)) return json({ error: 'Registration is unavailable' }, 503);
    const text = `Your Snake Nest account\n\nID: ${user.id}\nUsername: ${username}\nEmail: ${email}\nPassword: ${password}\n\nKeep these credentials private.`;
    // Include HTML as well as plain text for mail clients that only render HTML.
    const safe = text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');
    const sent = await fetcher('https://api.resend.com/emails', {
      method: 'POST', headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json', 'Idempotency-Key': `snake-nest-signup/${user.id}` },
      body: JSON.stringify({ from: 'Snake Nest <snake.nest@zevwax.com>', to: [email], subject: 'Snake Nest account', text, html: `<pre>${safe}</pre>` }),
    });
    if (!sent.ok) {
      // A definite provider rejection means no message was accepted; undo the new account.
      await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(user.id)}`, { method: 'DELETE', headers: auth });
      return json({ error: 'Registration is unavailable' }, 503);
    }
    return json({ sent: true, message: 'Check your email for your account details.' });
  } catch {
    // On ambiguous network failures do not delete: a message may have been accepted.
    return json({ error: 'Registration is unavailable' }, 503);
  }
}

if (typeof Deno !== 'undefined') Deno.serve(request => register(request, Deno.env));
