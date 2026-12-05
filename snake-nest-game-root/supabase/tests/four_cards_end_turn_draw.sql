-- Run against an isolated test queue; all fixtures are rolled back.
begin;
do $$
declare a jsonb; b jsonb; r jsonb; h jsonb; t1 text; t2 text; i int;
begin
  if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
    raise exception 'Test requires an isolated matchmaking queue';
  end if;
  a := public.snake_nest_join_v2('["snake","snake","snake","snake","snake","snake","snake","snake"]', 16);
  b := public.snake_nest_join_v2('["alpha","alpha","alpha","alpha","alpha","alpha","alpha","alpha"]', 16);
  t1 := a->>'token'; t2 := b->>'token';
  if a->>'status'<>'waiting' or b->>'status'<>'matched' then raise exception 'Matchmaking failed'; end if;
  r := public.snake_nest_duel_v2('poll',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>4 or jsonb_array_length(r->'me'->'deck')<>4 or (r->'enemy'->>'hand_count')::int<>4 then raise exception 'Initial deal: %',r; end if;
  r := public.snake_nest_duel_v2('end',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>5 or jsonb_array_length(r->'me'->'deck')<>3 or (r->'enemy'->>'hand_count')::int<>4 then raise exception 'Player 1 end draw: %',r; end if;
  r := public.snake_nest_duel_v2('end',16,t2);
  if jsonb_array_length(r->'me'->'hand')<>5 or jsonb_array_length(r->'me'->'deck')<>3 or (r->'enemy'->>'hand_count')::int<>5 then raise exception 'Player 2 end draw: %',r; end if;
  for i in 1..3 loop
    perform public.snake_nest_duel_v2('end',16,t1);
    perform public.snake_nest_duel_v2('end',16,t2);
  end loop;
  r := public.snake_nest_duel_v2('poll',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>8 or jsonb_array_length(r->'me'->'deck')<>0 or (r->'enemy'->>'hand_count')::int<>8 then raise exception 'Full hand draw: %',r; end if;
  perform public.snake_nest_duel_v2('discard_hand',16,t1,null,0);
  r := public.snake_nest_duel_v2('end',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>7 or jsonb_array_length(r->'me'->'deck')<>0 or jsonb_array_length(r->'me'->'discard')<>1 then raise exception 'Empty deck recycled: %',r; end if;
  h := public.snake_nest_history_v2(t1,16,0);
  if jsonb_array_length(h->'events')<>11 then raise exception 'Missing replay events: %',h; end if;
end $$;
rollback;

-- Decks with fewer than four cards deal only the cards they contain.
begin;
do $$
declare a jsonb; b jsonb; r jsonb; t1 text; t2 text;
begin
  if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then raise exception 'Test requires isolated queue'; end if;
  a:=public.snake_nest_join_v2('["snake","snake"]',16);
  b:=public.snake_nest_join_v2('["alpha"]',16);
  t1:=a->>'token'; t2:=b->>'token';
  r:=public.snake_nest_duel_v2('poll',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>2 or (r->'enemy'->>'hand_count')::int<>1 then raise exception 'Short deck initial deal: %',r; end if;
  r:=public.snake_nest_duel_v2('end',16,t1);
  if jsonb_array_length(r->'me'->'hand')<>2 or (r->'enemy'->>'hand_count')::int<>1 then raise exception 'Short deck end draw: %',r; end if;
end $$;
rollback;
