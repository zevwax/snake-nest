-- Execute against an isolated, empty test queue. Rolls back even on success.
begin;
do $$ declare a jsonb; b jsonb; x jsonb; t1 text; t2 text; begin
 a:=public.snake_nest_duel('join'); t1:=a->>'token';
 b:=public.snake_nest_duel('join'); t2:=b->>'token';
 if a->>'status' <> 'waiting' or b->>'status' <> 'matched' then raise exception 'matchmaking failed'; end if;
 x:=public.snake_nest_duel('poll',t1);
 if x->>'status' <> 'playing' or (x->>'turn')::int <> 0 or (x->'me'->>'hp')::int <> 9 or (x->'enemy'->>'hp')::int <> 9 then raise exception 'poll failed'; end if;
 x:=public.snake_nest_duel('play',t2,0,0);
 if x->>'error' <> 'Not your turn' then raise exception 'turn check failed'; end if;
 x:=public.snake_nest_duel('play',t1,0,0);
 if x->'me'->'board'->0->>'id' <> 'snake' then raise exception 'play failed'; end if;
 x:=public.snake_nest_duel('end',t1);
 if (x->'enemy'->>'hp')::int <> 8 or (x->>'turn')::int <> 1 then raise exception 'combat failed'; end if;
 x:=public.snake_nest_duel('leave',t2);
 if x->>'status' <> 'finished' or (x->>'winner')::int <> 0 then raise exception 'leave failed'; end if;
 if has_table_privilege('anon','public.snake_nest_matches','select') then raise exception 'match table exposed'; end if;
end $$;
rollback;

-- Run after migration 202611230004, in the same rollback-only manner.
begin;
do $$
declare a jsonb; b jsonb; h jsonb; t1 text; t2 text; last_id bigint;
begin
  a := public.snake_nest_duel('join');
  b := public.snake_nest_duel('join');
  t1 := a->>'token'; t2 := b->>'token';
  perform public.snake_nest_duel('play', t1, 0, 0);
  perform public.snake_nest_duel('end', t1);
  h := public.snake_nest_history(t2, 0);
  if jsonb_array_length(h->'events') <> 3 then raise exception 'Wrong history: %', h; end if;
  if h->'events'->0->'after'->'enemy' ? 'hand' or h->'events'->0->'after'->'enemy' ? 'deck' then
    raise exception 'Opponent private cards exposed';
  end if;
  last_id := (h->'events'->2->>'id')::bigint;
  if jsonb_array_length(public.snake_nest_history(t2, last_id)->'events') <> 0 then raise exception 'History cursor failed'; end if;
  if has_table_privilege('anon', 'public.snake_nest_duel_events', 'select') then raise exception 'Event table exposed'; end if;
end $$;
rollback;
