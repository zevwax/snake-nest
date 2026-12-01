-- Daily reported time begins when this migration is installed; old per-session
-- cumulative totals do not contain historical per-day timestamps.
create table public.snake_nest_playtime_daily (
  user_id uuid not null references auth.users(id) on delete cascade,
  day date not null,
  seconds bigint not null default 0 check (seconds >= 0),
  primary key(user_id,day)
);
alter table public.snake_nest_playtime_daily enable row level security;
revoke all on public.snake_nest_playtime_daily from public,anon,authenticated;
create function public.snake_nest_playtime_daily_record() returns trigger
language plpgsql security definer set search_path='' as $$
declare delta bigint;
begin
  delta := case when tg_op = 'INSERT' then new.seconds else greatest(new.seconds-old.seconds,0) end;
  if delta>0 then
    insert into public.snake_nest_playtime_daily(user_id,day,seconds) values (new.user_id,(now() at time zone 'UTC')::date,delta)
    on conflict (user_id,day) do update set seconds=public.snake_nest_playtime_daily.seconds+excluded.seconds;
  end if;
  return new;
end $$;
revoke all on function public.snake_nest_playtime_daily_record() from public,anon,authenticated;
create trigger snake_nest_playtime_daily_record after insert or update of seconds on public.snake_nest_playtime_sessions for each row execute function public.snake_nest_playtime_daily_record();

-- Service-role-only snapshot; never expose auth.users or saved bearer tokens to browsers.
create function public.snake_nest_admin_snapshot() returns jsonb
language sql security definer set search_path='' as $$
select jsonb_build_object(
  'users', coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'username',p.username,'email',u.email,'created_at',u.created_at,'last_sign_in_at',u.last_sign_in_at,'email_confirmed_at',u.email_confirmed_at,'playtime_seconds',coalesce(t.seconds,0),'revision',g.revision,'state',g.state) order by u.created_at desc)
     from public.snake_nest_profiles p join auth.users u on u.id=p.id
     left join (select user_id,sum(seconds)::bigint seconds from public.snake_nest_playtime_sessions group by user_id) t on t.user_id=p.id
     left join public.snake_nest_progress g on g.user_id=p.id),'[]'::jsonb),
  'daily',coalesce((select jsonb_agg(jsonb_build_object('date',d.day,'seconds',d.seconds,'players',d.players) order by d.day) from (select day,sum(seconds)::bigint seconds,count(*) players from public.snake_nest_playtime_daily group by day) d),'[]'::jsonb),
  'median',(select row_to_json(m) from public.snake_nest_playtime_median m),
  'release',(select jsonb_build_object('latest_version',latest_version,'download_url',download_url) from public.snake_nest_release where singleton)
)
$$;
revoke all on function public.snake_nest_admin_snapshot() from public,anon,authenticated;
grant execute on function public.snake_nest_admin_snapshot() to service_role;
