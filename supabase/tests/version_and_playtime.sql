-- Runs against the dedicated project and rolls back all test data and version changes.
begin;
insert into auth.users(id, aud, role, email, created_at, updated_at)
values ('f8a3764e-6f24-4d0b-bb20-2a3cdd5d1e11','authenticated','authenticated','playtime-test-a@example.invalid',now(),now()),
       ('d824c9ba-8fb5-4b9e-ae3d-e6143b1b8f22','authenticated','authenticated','playtime-test-b@example.invalid',now(),now());
do $$
declare r jsonb; m numeric;
begin
  if has_table_privilege('anon','public.snake_nest_playtime_sessions','select') or
     has_table_privilege('authenticated','public.snake_nest_playtime_median','select') or
     has_function_privilege('anon','public.snake_nest_duel_impl(text,text,integer,integer)','execute') then
    raise exception 'private data or implementation exposed';
  end if;
  perform set_config('request.jwt.claim.sub','f8a3764e-6f24-4d0b-bb20-2a3cdd5d1e11',true);
  r:=public.snake_nest_playtime_report('908bd302-9ac0-4c11-8ec9-2fa253a6b111',40);
  if (r->>'total_seconds')::int<>40 then raise exception 'initial time'; end if;
  r:=public.snake_nest_playtime_report('908bd302-9ac0-4c11-8ec9-2fa253a6b111',40);
  r:=public.snake_nest_playtime_report('908bd302-9ac0-4c11-8ec9-2fa253a6b111',30);
  if (r->>'total_seconds')::int<>40 then raise exception 'retry duplicated time'; end if;
  r:=public.snake_nest_playtime_report('492882ea-b1c0-4786-819d-34c6f368b222',20);
  if (r->>'total_seconds')::int<>60 then raise exception 'session totals'; end if;
  perform set_config('request.jwt.claim.sub','d824c9ba-8fb5-4b9e-ae3d-e6143b1b8f22',true);
  r:=public.snake_nest_playtime_report('908bd302-9ac0-4c11-8ec9-2fa253a6b111',30);
  if (r->>'total_seconds')::int<>30 then raise exception 'account isolation'; end if;
  select percentile_cont(0.5) within group (order by seconds) into m from (select sum(seconds)::bigint as seconds from public.snake_nest_playtime_sessions group by user_id) q where seconds>0;
  if (select median_players_seconds from public.snake_nest_playtime_median) is distinct from m then raise exception 'incorrect median'; end if;
  update public.snake_nest_release set latest_version=11;
  if public.snake_nest_join('["snake"]')->>'error'<>'Update required' or public.snake_nest_join_v2('["snake"]',10)->>'error'<>'Update required' then raise exception 'old clients not blocked'; end if;
  if public.snake_nest_duel_v2('poll',10,'invalid')->>'error'<>'Update required' or public.snake_nest_history_v2('invalid',10)->>'error'<>'Update required' then raise exception 'old match not blocked'; end if;
  if public.snake_nest_join_v2('["snake"]',11)->>'error' is not null then raise exception 'new client rejected'; end if;
end $$;
rollback;
