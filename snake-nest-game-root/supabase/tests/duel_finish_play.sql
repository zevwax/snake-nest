-- Run on an isolated empty queue; all fixtures roll back.
begin;
do $test$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); su uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); ku text; kv text; t1 text; t2 text; r jsonb;
begin
 if exists(select 1 from public.snake_nest_matches where status in ('waiting','playing')) then raise exception 'Queue not isolated'; end if;
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u,'phase-'||u||'@snake-nest.invalid','x',now()),(v,'phase-'||v||'@snake-nest.invalid','x',now());
 insert into auth.sessions(id,user_id) values(su,u),(sv,v);
 ku:=public.snake_nest_claim_active_account(u,su)->>'lease_token'; kv:=public.snake_nest_claim_active_account(v,sv)->>'lease_token';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',su)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',ku)::text,true);
 r:=public.snake_nest_join_v5('["snake"]',19,0); t1:=r->>'token';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v,'session_id',sv)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',kv)::text,true);
 r:=public.snake_nest_join_v5('["snake"]',19,0); t2:=r->>'token';
 r:=public.snake_nest_duel_v5('finish_play',19,t2,null,null,0); if r->>'error'<>'Not your turn' then raise exception 'opponent %',r; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',su)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',ku)::text,true);
 r:=public.snake_nest_duel_v5('finish_play',19,t1,null,null,0); if r->>'draw_phase'<>'true' then raise exception 'finish %',r; end if;
 r:=public.snake_nest_duel_v5('discard_hand',19,t1,null,0,0); if r->>'error'<>'Choose a deck' then raise exception 'discard %',r; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v,'session_id',sv)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',kv)::text,true);
 r:=public.snake_nest_duel_v5('poll',19,t2,null,null,0); if r->>'draw_phase'<>'true' then raise exception 'poll %',r; end if;
 r:=public.snake_nest_history_v5(t2,19,0); if not exists(select 1 from jsonb_array_elements(r->'events') e where e->'after'->>'draw_phase'='true') then raise exception 'history %',r; end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',su)::text,true); perform set_config('request.headers',jsonb_build_object('x-snake-lease',ku)::text,true);
 r:=public.snake_nest_duel_v5('end_side',19,t1,null,null,0); if r->>'draw_phase'<>'false' or r->>'turn'<>'1' then raise exception 'end %',r; end if;
end $test$;
rollback;
