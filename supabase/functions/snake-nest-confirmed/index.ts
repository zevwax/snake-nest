// Auth redirects here after Supabase has processed an email confirmation link.
// It deliberately does not inspect or transmit any URL fragments or credentials.
const page = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Snake Nest</title><style>body{background:#001414;color:#00dddd;font:18px sans-serif;max-width:38rem;margin:12vh auto;padding:1rem;line-height:1.5}h1{color:#00ffff}</style></head><body><h1>Snake Nest</h1><p>If confirmation succeeded, you can return to the game.</p><p>If you are changing your email, follow the confirmation links sent to both your old and new addresses.</p><hr><p>Если подтверждение прошло успешно, можно вернуться в игру.</p><p>При смене почты подтверди ссылки в письмах на старый и новый адреса.</p></body></html>`;
Deno.serve(request => {
  if (request.method !== 'GET') return new Response('Method not allowed', { status: 405 });
  return new Response(page, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'referrer-policy': 'no-referrer', 'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'", 'x-content-type-options': 'nosniff' } });
});
