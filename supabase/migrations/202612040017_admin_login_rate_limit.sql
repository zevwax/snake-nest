-- Service-only global login budget shared by all Netlify function instances.
create table public.snake_nest_admin_login_budget (
  id boolean primary key default true check(id), window_start timestamptz not null, attempts integer not null
);
alter table public.snake_nest_admin_login_budget enable row level security;
revoke all on public.snake_nest_admin_login_budget from public,anon,authenticated;
create function public.snake_nest_admin_login_reserve() returns boolean
language plpgsql security definer set search_path='' as $$
declare entry public.snake_nest_admin_login_budget%rowtype;
begin
  perform pg_catalog.pg_advisory_xact_lock(5182731243);
  select * into entry from public.snake_nest_admin_login_budget where id=true;
  if not found or entry.window_start < now()-interval '15 minutes' then
    insert into public.snake_nest_admin_login_budget(id,window_start,attempts) values(true,now(),1)
      on conflict (id) do update set window_start=excluded.window_start, attempts=1;
    return true;
  end if;
  if entry.attempts >= 10 then return false; end if;
  update public.snake_nest_admin_login_budget set attempts=attempts+1 where id=true;
  return true;
end $$;
revoke all on function public.snake_nest_admin_login_reserve() from public,anon,authenticated;
grant execute on function public.snake_nest_admin_login_reserve() to service_role;
