-- Exercise actual authenticated v5 RPCs; run only with an empty queue.
begin;
do $test$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); su uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); ku text; kv text; a jsonb; b jsonb; t1 text; t2 text; r jsonb; mid uuid;
begin
 if exists(select 1 from public.snake_nest_matches where status in ('waiting','playing')) then raise exception 'Queue not isolated'; end if;
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u,'glitch-test-'||u||'@snake-nest.invalid','x',now()),(v,'glitch-test-'||v||'@snake-nest.invalid','x',now());
 insert into auth.sessions(id,user_id) values(su,u),(sv,v);
 ku:=public.snake_nest_claim_active_account(u,su)->>'lease_token'; kv:=public.snake_nest_claim_active_account(v,sv)->>'lease_token';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',su)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',ku)::text,true);
 a:=public.snake_nest_join_v5('["glitch_hacker","glitch_hacker","snake","snake"]',19,0); t1:=a->>'token'; if a->>'status'<>'waiting' then raise exception 'join1 %',a; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v,'session_id',sv)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',kv)::text,true);
 b:=public.snake_nest_join_v5('["snake"]',19,0); t2:=b->>'token'; if b->>'status'<>'matched' then raise exception 'join2 %',b; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',su)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',ku)::text,true);
 r:=public.snake_nest_duel_v5('poll',19,t1,null,null,0); if jsonb_array_length(r->'me'->'board')<>6 then raise exception 'board %',r; end if;
 r:=public.snake_nest_duel_v5('play',19,t1,4,(select ord::int-1 from jsonb_array_elements_text(r->'me'->'hand') with ordinality t(id,ord) where id='snake' limit 1),0); if r->>'error'<>'Glitch required' then raise exception 'invalid placement %',r; end if;
 r:=public.snake_nest_duel_v5('poll',19,t1,null,null,0);
 r:=public.snake_nest_duel_v5('play',19,t1,4,(select ord::int-1 from jsonb_array_elements_text(r->'me'->'hand') with ordinality t(id,ord) where id='glitch_hacker' limit 1),0); if r->'me'->'board'->4->>'id'<>'glitch_hacker' then raise exception 'left %',r; end if;
 r:=public.snake_nest_duel_v5('play',19,t1,5,(select ord::int-1 from jsonb_array_elements_text(r->'me'->'hand') with ordinality t(id,ord) where id='glitch_hacker' limit 1),0); if r->'me'->'board'->5->>'id'<>'glitch_hacker' then raise exception 'right %',r; end if;
 select id into mid from public.snake_nest_matches where p1=md5(t1);
 update public.snake_nest_matches set state=jsonb_set(state,'{players,1,board,4}','{"id":"glitch_hacker","hp":5,"max_hp":5}'::jsonb) where id=mid;
 r:=public.snake_nest_duel_v5('end_side',19,t1,null,null,0); if r->'enemy'->>'hp'<>'7' or r->'enemy'->'board'->4->>'hp'<>'5' then raise exception 'direct bypass %',r; end if;
 r:=public.snake_nest_history_v5(t1,19,0); if jsonb_array_length(r->'events')<3 then raise exception 'history %',r; end if;
 r:=public.snake_nest_duel_v2('poll',19,t1,null,null); if r->>'error'<>'Invalid session' then raise exception 'legacy bypass %',r; end if;
end $test$;
rollback;
