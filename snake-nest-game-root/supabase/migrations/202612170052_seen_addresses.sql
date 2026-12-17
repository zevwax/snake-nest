-- Which screen the game opens with. A network that has started the game before
-- gets SIGN IN, one that has not gets SIGN UP, so the address has to be
-- remembered between launches. The address itself is stored, like the trusted
-- devices already store it: a hash would also answer "seen", but it would make
-- a trusted device and a launch impossible to correlate by hand.
create table if not exists public.snake_nest_seen_ips (
  client_ip text primary key,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  launches bigint not null default 1,
  constraint snake_nest_seen_ips_address check (client_ip ~ '^[0-9a-f:.]{2,45}$')
);

-- Service role only: the game reaches this table through the device function,
-- which takes the address from the gateway and never from the request body.
alter table public.snake_nest_seen_ips enable row level security;
revoke all on public.snake_nest_seen_ips from public, anon, authenticated;

-- true when the address was already known before this call.
create or replace function public.snake_nest_ip_seen(client_ip text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  known boolean := false;
begin
  if client_ip is null or client_ip !~ '^[0-9a-f:.]{2,45}$' then
    raise exception 'invalid address';
  end if;
  select true into known from public.snake_nest_seen_ips where snake_nest_seen_ips.client_ip = snake_nest_ip_seen.client_ip;
  insert into public.snake_nest_seen_ips as seen (client_ip)
  values (client_ip)
  on conflict (client_ip) do update
    set last_seen = now(), launches = seen.launches + 1;
  return coalesce(known, false);
end $$;

revoke all on function public.snake_nest_ip_seen(text) from public, anon, authenticated;
grant execute on function public.snake_nest_ip_seen(text) to service_role;
