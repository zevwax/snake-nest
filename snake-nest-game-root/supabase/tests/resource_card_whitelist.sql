-- Read-only deployment check; no test users are created.
do $$
declare d text;
begin
  select pg_get_functiondef('public.snake_nest_join_v5(jsonb,integer,bigint)'::regprocedure) into d;
  if position('''snake'',''double'',''alpha'',''siren'',''flyer'',''glitch_hacker''' in d) = 0 then
    raise exception 'Active online deck whitelist is not installed';
  end if;
  if position('''poison''' in d) > 0 or position('''moon''' in d) > 0 then
    raise exception 'Unavailable card still admitted to online decks';
  end if;
end $$;
