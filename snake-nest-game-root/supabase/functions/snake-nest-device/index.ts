// Trusted-device and active-game session service. IP must come from the
// deployment's trusted Cloudflare gateway; never use an address from the body
// or X-Forwarded-For. Do not deploy until the gateway behavior is verified.
const reply = (body: object, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const secretPattern = /^[0-9a-f]{64}$/;
const ipPattern = /^[0-9a-f:.]{2,45}$/i;
type Env = { get(name: string): string | undefined };

export async function deviceService(request: Request, env: Env, fetcher = fetch): Promise<Response> {
  if (request.method !== 'POST') return reply({ error: 'Method not allowed' }, 405);
  const base = env.get('SUPABASE_URL'), service = env.get('SUPABASE_SERVICE_ROLE_KEY'), anon = env.get('SUPABASE_ANON_KEY');
  // Stable dedicated key is preferred. On existing deployments the service
  // key is the fallback; rotating it requires re-encrypting trusted keys first.
  const encryption = env.get('SNAKE_NEST_DEVICE_ENCRYPTION_KEY') || service;
  if (!base || !service || !anon || !encryption || encryption.length < 32) return reply({ error: 'Device service unavailable' }, 503);
  let input: any;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > 2048) throw new Error();
    input = JSON.parse(raw);
    if (!input || typeof input.action !== 'string') throw new Error();
  } catch { return reply({ error: 'Invalid request' }, 400); }
  const admin = { apikey: service, Authorization: `Bearer ${service}`, 'Content-Type': 'application/json' };
  const publicHeaders = { apikey: anon, 'Content-Type': 'application/json' };
  const rpc = async (name: string, body: object) => {
    const result = await fetcher(`${base}/rest/v1/rpc/${name}`, { method: 'POST', headers: admin, body: JSON.stringify(body) });
    if (!result.ok) throw new Error('RPC failed');
    if (result.status === 204) return null;
    return result.json();
  };
  const parseSession = (token: string) => {
    try {
      const part = token.split('.')[1];
      const raw = atob(part.replaceAll('-', '+').replaceAll('_', '/'));
      const data = JSON.parse(raw);
      return typeof data.session_id === 'string' && uuid.test(data.session_id) ? data.session_id : null;
    } catch { return null; }
  };
  const validatedUser = async (token: string) => {
    if (!token || !/^[A-Za-z0-9_.-]+$/.test(token)) return null;
    const result = await fetcher(`${base}/auth/v1/user`, { headers: { ...publicHeaders, Authorization: `Bearer ${token}` } });
    if (!result.ok) return null;
    const user = await result.json();
    const session = parseSession(token);
    return typeof user.id === 'string' && uuid.test(user.id) && session ? { id: user.id, session } : null;
  };
  const claim = async (target: string, session: string) => rpc('snake_nest_claim_active_account', { target, auth_session: session });
  try {
    if (input.action === 'new_installation') {
      const bytes = crypto.getRandomValues(new Uint8Array(32));
      return reply({ installation_id: crypto.randomUUID(), installation_key: Array.from(bytes, x => x.toString(16).padStart(2, '0')).join('') });
    }
    const ip = request.headers.get('cf-connecting-ip');
    if (['trust', 'auto_login', 'seen'].includes(input.action) && (!ip || !ipPattern.test(ip))) return reply({ error: 'Device service unavailable' }, 503);
    // Which screen a launch opens: SIGN IN when this address has started the
    // game before, SIGN UP when it has not. Needs no token - the answer says
    // nothing about any account - and records the address for the next launch.
    if (input.action === 'seen') {
      const seen = await rpc('snake_nest_ip_seen', { client_ip: ip });
      // Nothing readable from the table counts as "not seen": SIGN UP, where
      // the sign-in link is one click away.
      return typeof seen === 'boolean' ? reply({ seen }) : reply({ seen: false });
    }
    if (['trust', 'auto_login'].includes(input.action) && (typeof input.installation_id !== 'string' || !uuid.test(input.installation_id) || typeof input.installation_key !== 'string' || !secretPattern.test(input.installation_key))) return reply({ error: 'Invalid device' }, 400);
    if (input.action === 'auto_login') {
      const matches = await rpc('snake_nest_find_trusted_device', { client_ip: ip, install_id: input.installation_id, install_key: input.installation_key });
      if (!Array.isArray(matches) || matches.length !== 1 || !uuid.test(matches[0].user_id) || !uuid.test(matches[0].device_id)) return reply({ trusted: false });
      const target = matches[0].user_id;
      const account = await fetcher(`${base}/auth/v1/admin/users/${encodeURIComponent(target)}`, { headers: admin });
      if (!account.ok) throw new Error('Account unavailable');
      const user = await account.json();
      if (typeof user.email !== 'string') throw new Error('Account unavailable');
      const link = await fetcher(`${base}/auth/v1/admin/generate_link`, { method: 'POST', headers: admin, body: JSON.stringify({ type: 'magiclink', email: user.email }) });
      if (!link.ok) throw new Error('Link unavailable');
      const linkData = await link.json();
      const verify = await fetcher(`${base}/auth/v1/verify`, { method: 'POST', headers: publicHeaders, body: JSON.stringify({ type: 'magiclink', token_hash: linkData.hashed_token }) });
      if (!verify.ok) throw new Error('Sign in unavailable');
      const tokens = await verify.json();
      const identity = await validatedUser(tokens.access_token);
      if (!identity || identity.id !== target || typeof tokens.refresh_token !== 'string') throw new Error('Invalid session');
      const lease = await claim(target, identity.session);
      if (!lease?.claimed || !secretPattern.test(lease.lease_token || '')) return reply({ error: 'Someone is already playing on this account' }, 409);
      // Recheck revocation after acquiring the lease; never return a session if
      // the owner deleted this trust while authentication was in progress.
      const check = await rpc('snake_nest_find_trusted_device', { client_ip: ip, install_id: input.installation_id, install_key: input.installation_key });
      if (!Array.isArray(check) || !check.some((row: any) => row.device_id === matches[0].device_id)) {
        await rpc('snake_nest_release_active_account', { target, auth_session: identity.session, lease_token: lease.lease_token });
        return reply({ trusted: false });
      }
      try { await rpc('snake_nest_touch_trusted_devices', { target }); }
      catch { await rpc('snake_nest_release_active_account', { target, auth_session: identity.session, lease_token: lease.lease_token }); throw new Error('Account unavailable'); }
      return reply({ trusted: true, access_token: tokens.access_token, refresh_token: tokens.refresh_token, expires_in: tokens.expires_in, lease_token: lease.lease_token });
    }
    const authorization = request.headers.get('authorization') || '';
    const token = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
    const identity = await validatedUser(token);
    if (!identity) return reply({ error: 'Unauthorized' }, 401);
    const target = identity.id, auth_session = identity.session;
    if (input.action === 'claim') {
      const lease = await claim(target, auth_session);
      if (!lease?.claimed || !secretPattern.test(lease.lease_token || '')) return reply({ error: 'Someone is already playing on this account' }, 409);
      try { await rpc('snake_nest_touch_trusted_devices', { target }); }
      catch { await rpc('snake_nest_release_active_account', { target, auth_session, lease_token: lease.lease_token }); throw new Error('Account unavailable'); }
      return reply(lease);
    }
    if (typeof input.lease_token !== 'string' || !secretPattern.test(input.lease_token)) return reply({ error: 'Invalid session' }, 401);
    const lease_token = input.lease_token;
    if (input.action === 'heartbeat') return (await rpc('snake_nest_heartbeat_active_account', { target, auth_session, lease_token })) === true ? reply({ active: true }) : reply({ error: 'Session expired' }, 401);
    if (input.action === 'release') { await rpc('snake_nest_release_active_account', { target, auth_session, lease_token }); return reply({ released: true }); }
    // A lease must be valid even for trusted-device management.
    if ((await rpc('snake_nest_heartbeat_active_account', { target, auth_session, lease_token })) !== true) return reply({ error: 'Session expired' }, 401);
    if (input.action === 'trust') {
      const id = await rpc('snake_nest_trust_device', { target, client_ip: ip, install_id: input.installation_id, install_key: input.installation_key, encryption_key: encryption });
      return typeof id === 'string' && uuid.test(id) ? reply({ trusted: true, id }) : reply({ error: 'Invalid device' }, 400);
    }
    if (input.action === 'list') return reply({ devices: await rpc('snake_nest_list_trusted_devices', { target, encryption_key: encryption }) });
    if (input.action === 'delete') {
      if (typeof input.device_id !== 'string' || !uuid.test(input.device_id)) return reply({ error: 'Invalid device' }, 400);
      return reply({ deleted: await rpc('snake_nest_delete_trusted_device', { target, device: input.device_id }) });
    }
    return reply({ error: 'Invalid action' }, 400);
  } catch { return reply({ error: 'Device service unavailable' }, 503); }
}
if (typeof Deno !== 'undefined') Deno.serve(request => deviceService(request, Deno.env));
