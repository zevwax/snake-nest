-- Limit distributed guessing of an individual username. Accessible only to service role.
create table public.snake_nest_login_limits (
  username_hash text primary key,
  window_start timestamptz not null,
  attempts integer not null
);
alter table public.snake_nest_login_limits enable row level security;
revoke all on public.snake_nest_login_limits from public, anon, authenticated;

create function public.snake_nest_reserve_login(login_name text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare name_hash text; row_data public.snake_nest_login_limits%rowtype;
begin
  if login_name is null or login_name !~ '^[a-z0-9_]{3,32}$' then return false; end if;
  name_hash := pg_catalog.md5(login_name);
  if pg_catalog.random() < 0.01 then
    delete from public.snake_nest_login_limits where window_start < now() - interval '1 day';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(name_hash, 927416));
  select * into row_data from public.snake_nest_login_limits where username_hash = name_hash;
  if not found or row_data.window_start < now() - interval '15 minutes' then
    insert into public.snake_nest_login_limits(username_hash, window_start, attempts)
      values (name_hash, now(), 1)
      on conflict (username_hash) do update set window_start = excluded.window_start, attempts = 1;
    return true;
  end if;
  if row_data.attempts >= 10 then return false; end if;
  update public.snake_nest_login_limits set attempts = attempts + 1 where username_hash = name_hash;
  return true;
end $$;
revoke all on function public.snake_nest_reserve_login(text) from public, anon, authenticated;
grant execute on function public.snake_nest_reserve_login(text) to service_role;
