-- New turns draw only from the deck; the discard is a separate zone.
-- Serialize with matchmaking and avoid changing rules during a live match.
do $$
declare d text;
        old_rule text := 'if jsonb_array_length(deck)=0 and jsonb_array_length(discard)>0 then deck:=discard; foe:=jsonb_set(foe,''{discard}'',''[]''::jsonb); end if;';
begin
 perform pg_advisory_xact_lock(70283912);
 if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
  raise exception 'Active Snake Nest matches exist; retry after they finish';
 end if;
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into d;
 if position(old_rule in d)=0 or position(old_rule in substring(d from position(old_rule in d)+length(old_rule)))<>0 then
  raise exception 'Unexpected duel definition';
 end if;
 execute replace(d, old_rule, '-- An empty deck stays empty; discard remains untouched.');
end $$;
