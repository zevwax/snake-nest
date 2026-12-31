-- No side is an exception: a duelist's hearts are the main deck they
-- submitted for this match, neither more nor fewer, and nobody carries
-- permanent hearts into a duel. The v5 join used to deal both sides a flat
-- nine hearts whatever deck arrived; now each player's hp (and max_hp, the
-- base the heart row reads from) is the length of that player's deck.
-- Ship together with the client that plays by the same rule and move the
-- release gate (/lv+) with it, so older clients are not paired into matches
-- whose hearts they cannot read.
do $migration$
declare d text; needle text; first_at integer; second_at integer;
begin
  select pg_get_functiondef('public.snake_nest_join_v5(jsonb,integer,bigint)'::regprocedure) into d;
  needle := $n$'hp',9,'energy',2$n$;
  first_at := position(needle in d);
  if first_at = 0 then raise exception 'Unexpected v5 join hearts'; end if;
  d := substring(d, 1, first_at - 1)
       || $n$'hp',jsonb_array_length(a),'max_hp',jsonb_array_length(a),'energy',2$n$
       || substring(d, first_at + length(needle));
  second_at := position(needle in d);
  if second_at = 0 then raise exception 'Unexpected v5 join second hearts'; end if;
  d := substring(d, 1, second_at - 1)
       || $n$'hp',jsonb_array_length(b),'max_hp',jsonb_array_length(b),'energy',2$n$
       || substring(d, second_at + length(needle));
  execute d;

  select pg_get_functiondef('public.snake_nest_event_view(jsonb,integer,text)'::regprocedure) into d;
  needle := $n$'hp',s->'players'->(1-who)->'hp',$n$;
  if position(needle in d) = 0 then raise exception 'Unexpected event view hearts'; end if;
  execute replace(d, needle, $n$'hp',s->'players'->(1-who)->'hp','max_hp',s->'players'->(1-who)->'max_hp',$n$);
end $migration$;
