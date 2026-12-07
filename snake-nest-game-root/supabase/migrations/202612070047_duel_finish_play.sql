-- Persist the pre-draw phase in v5 match state. The existing journal transports
-- it to both perspectives, and the round marker expires automatically on turn.
do $migration$
declare d text; needle text;
begin
 select pg_get_functiondef('public.snake_nest_event_view(jsonb,integer,text)'::regprocedure) into d;
 needle:=$n$'winner',s->'winner','me'$n$;
 if position(needle in d)=0 then raise exception 'Unexpected event view'; end if;
 d:=replace(d,needle,$n$'winner',s->'winner','draw_phase',coalesce((s->>'draw_phase_round')::integer=(s->>'round')::integer,false),'me'$n$);
 execute d;
 select pg_get_functiondef('public.snake_nest_duel_v5(text,integer,text,integer,integer,bigint)'::regprocedure) into d;
 needle:=$n$'poll','play','end_main','end_side','leave','discard_hand','discard_board'$n$;
 if position(needle in d)=0 then raise exception 'Unexpected v5 operation list'; end if;
 d:=replace(d,needle,$n$'poll','play','end_main','end_side','leave','discard_hand','discard_board','finish_play'$n$);
 needle:=$n$if op='end_main' then op:='end'; lane:=0;$n$;
 if position(needle in d)=0 then raise exception 'Unexpected v5 end mapping'; end if;
 d:=replace(d,needle,$n$
if m.status='playing' and coalesce((m.state->>'draw_phase_round')::int=(m.state->>'round')::int,false) and op in ('play','discard_hand','discard_board') then
 return jsonb_build_object('error','Choose a deck');
end if;
if op='finish_play' then
 if m.status<>'playing' or before_turn<>who then return jsonb_build_object('error','Not your turn'); end if;
 if not coalesce((m.state->>'draw_phase_round')::int=(m.state->>'round')::int,false) then
  update public.snake_nest_matches set state=jsonb_set(state,'{draw_phase_round}',state->'round') where id=m.id returning * into m;
 end if;
 return public.snake_nest_event_view(m.state,who,m.status);
end if;
if op='end_main' then op:='end'; lane:=0;$n$);
 execute d;
end $migration$;
