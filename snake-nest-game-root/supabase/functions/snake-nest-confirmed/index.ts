// Supabase serves Edge Function responses as plain text on its shared domain.
// Do not inspect or transmit the URL fragment; it can contain session tokens.
const page = `Snake Nest

If confirmation succeeded, you can return to the game.
When changing email, follow the confirmation links in both messages.

For your security, close this tab and do not share its address. `;
Deno.serve(request => {
  if (request.method !== 'GET') return new Response('Method not allowed', { status: 405 });
  return new Response(page, { headers: { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store', 'referrer-policy': 'no-referrer', 'x-content-type-options': 'nosniff' } });
});
