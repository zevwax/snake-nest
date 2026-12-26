-- The main menu shows how many players hold a live account lease right now
-- (claimed at sign-in, heartbeated every 25 seconds, gone 90 seconds after
-- the last beat). Only the aggregate count leaves the database.
create function public.snake_nest_players_online() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('online', count(*)) from public.snake_nest_active_account_leases where expires_at > statement_timestamp()
$$;
revoke all on function public.snake_nest_players_online() from public;
grant execute on function public.snake_nest_players_online() to anon, authenticated, service_role;
