-- The latest release is set explicitly by the operator only after acceptance.
create table public.snake_nest_release (
  singleton boolean primary key default true check (singleton),
  latest_version integer not null check (latest_version between 1 and 9999),
  download_url text check (download_url is null or (length(download_url) <= 2048 and download_url ~ '^https://'))
);
insert into public.snake_nest_release(singleton, latest_version) values (true, 10);
alter table public.snake_nest_release enable row level security;
revoke all on public.snake_nest_release from public, anon, authenticated;

create function public.snake_nest_version() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('latest_version', latest_version, 'download_url', download_url) from public.snake_nest_release where singleton
$$;
revoke all on function public.snake_nest_version() from public;
grant execute on function public.snake_nest_version() to anon, authenticated, service_role;

-- Clients older than this migration have no version argument; treat them as
-- version 10 until a newer release is declared, then stop their online RPCs.
alter function public.snake_nest_join(jsonb) rename to snake_nest_join_impl;
alter function public.snake_nest_duel(text,text,integer,integer) rename to snake_nest_duel_impl;
alter function public.snake_nest_history(text,bigint) rename to snake_nest_history_impl;
revoke all on function public.snake_nest_join_impl(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.snake_nest_duel_impl(text,text,integer,integer) from public, anon, authenticated, service_role;
revoke all on function public.snake_nest_history_impl(text,bigint) from public, anon, authenticated, service_role;

create function public.snake_nest_join_v2(selected jsonb, client_version integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton), 10000) then
    return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton));
  end if;
  return public.snake_nest_join_impl(selected);
end $$;
create function public.snake_nest_duel_v2(op text, client_version integer, token text default null, lane integer default null, card_index integer default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton), 10000) then
    return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton));
  end if;
  return public.snake_nest_duel_impl(op, token, lane, card_index);
end $$;
create function public.snake_nest_history_v2(token text, client_version integer, after_id bigint default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton), 10000) then
    return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton));
  end if;
  return public.snake_nest_history_impl(token, after_id);
end $$;
create function public.snake_nest_join(selected jsonb) returns jsonb
language sql security definer set search_path = '' as $$ select public.snake_nest_join_v2(selected,10) $$;
create function public.snake_nest_duel(op text, token text default null, lane integer default null, card_index integer default null) returns jsonb
language sql security definer set search_path = '' as $$ select public.snake_nest_duel_v2(op,10,token,lane,card_index) $$;
create function public.snake_nest_history(token text, after_id bigint default 0) returns jsonb
language sql security definer set search_path = '' as $$ select public.snake_nest_history_v2(token,10,after_id) $$;
revoke all on function public.snake_nest_join_v2(jsonb,integer), public.snake_nest_duel_v2(text,integer,text,integer,integer), public.snake_nest_history_v2(text,integer,bigint), public.snake_nest_join(jsonb), public.snake_nest_duel(text,text,integer,integer), public.snake_nest_history(text,bigint) from public;
grant execute on function public.snake_nest_join_v2(jsonb,integer), public.snake_nest_duel_v2(text,integer,text,integer,integer), public.snake_nest_history_v2(text,integer,bigint), public.snake_nest_join(jsonb), public.snake_nest_duel(text,text,integer,integer), public.snake_nest_history(text,bigint) to anon, authenticated, service_role;

-- Cumulative per-device-session values make retries and lost responses idempotent.
create table public.snake_nest_playtime_sessions (
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid not null,
  seconds bigint not null check (seconds between 0 and 315360000),
  updated_at timestamptz not null default now(),
  primary key (user_id, session_id)
);
alter table public.snake_nest_playtime_sessions enable row level security;
revoke all on public.snake_nest_playtime_sessions from public, anon, authenticated;

create function public.snake_nest_playtime_report(session_id uuid, elapsed_seconds bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); total bigint; acknowledged bigint;
begin
  if uid is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if session_id is null or elapsed_seconds is null or elapsed_seconds < 0 or elapsed_seconds > 315360000 then
    raise exception 'Invalid playtime' using errcode = '22023';
  end if;
  insert into public.snake_nest_playtime_sessions as p(user_id, session_id, seconds)
    values (uid, session_id, elapsed_seconds)
    on conflict on constraint snake_nest_playtime_sessions_pkey do update set seconds = greatest(p.seconds, excluded.seconds), updated_at = now()
    returning seconds into acknowledged;
  select coalesce(sum(p.seconds),0)::bigint into total from public.snake_nest_playtime_sessions p where p.user_id=uid;
  return jsonb_build_object('total_seconds', total, 'session_seconds', acknowledged);
end $$;
revoke all on function public.snake_nest_playtime_report(uuid,bigint) from public, anon;
grant execute on function public.snake_nest_playtime_report(uuid,bigint) to authenticated;

-- Only the project owner/service role can see aggregate analytics.
create view public.snake_nest_playtime_median as
select count(*) as registered_accounts,
       count(*) filter (where t.seconds > 0) as players_with_time,
       percentile_cont(0.5) within group (order by coalesce(t.seconds,0)) as median_all_seconds,
       percentile_cont(0.5) within group (order by t.seconds) filter (where t.seconds > 0) as median_players_seconds
from public.snake_nest_profiles p
left join (select user_id, sum(seconds)::bigint as seconds from public.snake_nest_playtime_sessions group by user_id) t on t.user_id=p.id;
revoke all on public.snake_nest_playtime_median from public, anon, authenticated;
grant select on public.snake_nest_playtime_median to service_role;
