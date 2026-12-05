-- Run after migration 35 in an isolated queue, fixtures are rolled back.
begin;
do $$
declare a jsonb; b jsonb; r jsonb; u1 uuid:=gen_random_uuid(); u2 uuid:=gen_random_uuid(); t1 text; t2 text; m public.snake_nest_matches%rowtype;
begin
 if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then raise exception 'Queue is not isolated'; end if;
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u1,'t-'||u1||'@snake-nest.invalid','x',now()),(u2,'t-'||u2||'@snake-nest.invalid','x',now());
 perform set_config('request.jwt.claim.sub',u1::text,true); a:=public.snake_nest_join_v3('["snake"]',16,1); t1:=a->>'token';
 perform set_config('request.jwt.claim.sub',u2::text,true); b:=public.snake_nest_join_v3('["snake"]',16,1); t2:=b->>'token';
 select * into m from public.snake_nest_matches where p1=md5(t1);
 if m.state->'players'->0->'board'->0->>'id'<>'hacker' or m.state->'players'->1->'board'->0<>'null'::jsonb then raise exception 'First turn wrong: %',m.state; end if;
 perform set_config('request.jwt.claim.sub',u1::text,true);
 r:=public.snake_nest_duel_v3('poll',16,t1,null,null,1);
 r:=public.snake_nest_duel_v3('discard_board',16,t1,0,null,1); if r->>'error'<>'This card cannot be sacrificed' then raise exception 'Ballast: %',r; end if;
 r:=public.snake_nest_duel_v2('discard_board',16,t1,0,null); if r->>'error'<>'Invalid session' then raise exception 'Legacy bypass: %',r; end if;
 r:=public.snake_nest_duel_v3('end',16,t1,null,null,1); if r->'enemy'->'board'->0->>'id'<>'hacker' then raise exception 'Second turn missing Hacker: %',r; end if;
 update public.snake_nest_profiles set linked_email='test-'||u1||'@example.invalid' where id=u1;
 r:=public.snake_nest_duel_v3('poll',16,t1,null,null,1); if r->'enemy'->'board'->0<>'null'::jsonb then raise exception 'Hacker not removed: %',r; end if;
 perform set_config('request.jwt.claim.sub',u2::text,true);
 r:=public.snake_nest_duel_v3('poll',16,t1,null,null,1); if r->>'error'<>'Invalid session' then raise exception 'Wrong account accepted: %',r; end if;
end $$;
rollback;
