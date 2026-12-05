-- Run on the full Snake Nest schema; all fixtures are rolled back.
begin;
do $$
declare token text:=repeat('a',64); mid uuid; st jsonb; r jsonb;
begin
 st:='{"turn":0,"round":1,"winner":null,"players":[{"hp":9,"energy":2,"username":"one","rubies":0,"board":[{"id":"alpha","hp":1,"max_hp":1},{"id":"snake","hp":1,"max_hp":1},null,null],"hand":[],"deck":[],"discard":[]},{"hp":1,"energy":2,"username":"two","rubies":0,"board":[null,null,null,null],"hand":[],"deck":[],"discard":[]}]}'::jsonb;
 insert into public.snake_nest_matches(p1,p2,last2,status,state,match_protocol) values(md5(token),md5(repeat('b',64)),now(),'playing',st,4) returning id into mid;
 r:=public.snake_nest_duel_side_impl('end',token,1,null);
 select state into st from public.snake_nest_matches where id=mid;
 if st->'players'->0->>'rubies'<>'2' then raise exception 'incorrect ruby overkill: %',st; end if;
 r:=public.snake_nest_event_view(st,1,'playing');
 if r->'enemy'->>'username'<>'one' or r->'enemy'->>'rubies'<>'2' or r->'enemy' ? 'hand' then raise exception 'incorrect public event view: %',r; end if;
end $$;
rollback;
