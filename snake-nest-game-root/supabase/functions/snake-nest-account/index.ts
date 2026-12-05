// Each entry is deliberately unique and familiar. Two independent uniformly
// chosen words provide only 10 bits; server-side throttling is mandatory.
export const adjectives = [
  'blue', 'bright', 'calm', 'clever', 'cozy', 'cool', 'cute', 'dreamy',
  'eager', 'fair', 'fancy', 'fast', 'friendly', 'funny', 'gentle', 'golden',
  'happy', 'jolly', 'kind', 'lazy', 'little', 'lucky', 'magic', 'merry',
  'quiet', 'retro', 'shiny', 'silly', 'sleepy', 'sunny', 'sweet', 'tiny',
] as const;
export const nouns = [
  'apple', 'bear', 'bird', 'boat', 'book', 'bunny', 'cake', 'cat',
  'chair', 'cloud', 'coin', 'cookie', 'cup', 'dog', 'duck', 'fish',
  'flower', 'fork', 'fox', 'frog', 'guitar', 'hat', 'horse', 'key',
  'kite', 'lamp', 'laptop', 'lemon', 'moon', 'mouse', 'star', 'turtle',
] as const;

// With 32 words in each list, masking independent random bytes gives a uniform
// selection without modulo bias. The random source must be cryptographic.
export function generatePassword(random: Crypto = crypto): string {
  const bytes = random.getRandomValues(new Uint8Array(2));
  return `${adjectives[bytes[0] & 31]}_${nouns[bytes[1] & 31]}`;
}

// Derive the same password on retries without storing plaintext. The nonce is
// server-generated and scoped to the reservation. The key never leaves Edge.
export async function passwordForAttempt(key: string, attempt: string): Promise<string> {
  const enc = new TextEncoder();
  const hmac = await crypto.subtle.importKey('raw', enc.encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', hmac, enc.encode(`snake-nest-email-link/v1/${attempt}`)));
  return `${adjectives[bytes[0] & 31]}_${nouns[bytes[1] & 31]}`;
}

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
  // Forward the per-process lease to PostgREST so restrictive profile
  // policies can authorize reads and writes after lease enforcement is enabled.
  const lease = request.headers.get('x-snake-lease') || '';
  const headers = { apikey: anon, Authorization: bearer, 'Content-Type': 'application/json', ...(lease ? { 'x-snake-lease': lease } : {}) };
  try {
    const current = await fetcher(`${base}/auth/v1/user`, { headers });
    if (!current.ok) return response({ error: 'Unauthorized' }, 401);
    const user = await current.json();
    if (typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id)) return response({ error: 'Unauthorized' }, 401);
    const live = await fetcher(`${base}/rest/v1/rpc/snake_nest_require_active_account_lease`, { method: 'POST', headers, body: '{}' });
    if (!live.ok) return response({ error: 'Session expired' }, 401);
    const profileUrl = `${base}/rest/v1/snake_nest_profiles?id=eq.${encodeURIComponent(user.id)}`;
    if (body.action === 'get') {
      const profile = await fetcher(`${profileUrl}&select=username,passwordless,linked_email`, { headers });
      if (!profile.ok) return response({ error: 'Profile unavailable' }, 503);
      const data = await profile.json();
      if (!data?.[0]?.username) return response({ error: 'Profile unavailable' }, 503);
      // Auth stores the registration instant as timestamptz; expose it in UTC.
      const registered = typeof user.created_at === 'string' ? new Date(user.created_at) : null;
      const created_at = registered && Number.isFinite(registered.getTime()) ? registered.toISOString() : null;
      const email = typeof data[0].linked_email === 'string' ? data[0].linked_email : (typeof user.email_confirmed_at === 'string' && typeof user.email === 'string' && !user.email.toLowerCase().endsWith('@snake-nest.invalid') ? user.email : '');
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
    if (body.action === 'link_email') {
      const service = env.get('SUPABASE_SERVICE_ROLE_KEY'), resend = env.get('RESEND_API_KEY');
      const email = body.value.trim().toLowerCase();
      if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.endsWith('@snake-nest.invalid')) return response({ error: 'Invalid email' }, 400);
      if (!service || !resend) return response({ error: 'Account service unavailable' }, 503);
      const admin = { apikey: service, Authorization: `Bearer ${service}`, 'Content-Type': 'application/json' };
      const reservation = await fetcher(`${base}/rest/v1/rpc/snake_nest_begin_email_link`, {
        method: 'POST', headers: admin, body: JSON.stringify({ target: user.id, address: email }),
      });
      if (!reservation.ok) return response({ error: 'Account service unavailable' }, 503);
      const job = await reservation.json();
      if (job.completed === true && typeof job.email === 'string') return response({ linked: true, email: job.email });
      if (typeof job.attempt !== 'string' || !/^[0-9a-f-]{36}$/i.test(job.attempt) || typeof job.username !== 'string' || job.email !== email) return response({ error: job.error || 'Email unavailable' }, 400);
      const password = await passwordForAttempt(service, job.attempt);
      const text = `Snake Nest\nUsername: ${job.username}\nPassword: ${password}\n\nKeep these details private. If sign-in still does not ask for a password, retry linking your email in the game.`;
      const safe = text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');
      const sent = await fetcher('https://api.resend.com/emails', {
        method: 'POST', headers: { Authorization: `Bearer ${resend}`, 'Content-Type': 'application/json', 'Idempotency-Key': `snake-nest-email-link/${job.attempt}` },
        body: JSON.stringify({ from: 'Snake Nest <snake.nest@zevwax.com>', to: [email], subject: 'Snake Nest account', text, html: `<pre>${safe}</pre>` }),
      });
      if (!sent.ok) return response({ error: 'Email could not be sent. Please retry.' }, 503);
      const finished = await fetcher(`${base}/rest/v1/rpc/snake_nest_finish_email_link`, {
        method: 'POST', headers: admin, body: JSON.stringify({ target: user.id, attempt_id: job.attempt, password }),
      });
      if (!finished.ok) return response({ error: 'Account update failed. Please retry.' }, 503);
      const result = await finished.json();
      return result.linked === true ? response({ linked: true, email: result.email }) : response({ error: 'Account update failed. Please retry.' }, 503);
    }
    if (body.action === 'password' || body.action === 'email') {
      if (body.action === 'password') {
        if (body.value.length < 8 || body.value.length > 128) return response({ error: 'Invalid password' }, 400);
        const profile = await fetcher(`${profileUrl}&select=linked_email`, { headers });
        if (!profile.ok) return response({ error: 'Profile unavailable' }, 503);
        const rows = await profile.json();
        const linked = typeof rows?.[0]?.linked_email === 'string' && !!rows[0].linked_email;
        if (!linked && (typeof user.email !== 'string' || !user.email || user.email.toLowerCase().endsWith('@snake-nest.invalid') || typeof user.email_confirmed_at !== 'string' || !user.email_confirmed_at)) return response({ error: 'Link an email before setting a password' }, 400);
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
