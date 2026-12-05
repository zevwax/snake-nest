-- Apply migrations 038 and 040 in an isolated test database before running.
begin;
do $$
declare u uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); a jsonb; token text; denied boolean:=false;
begin
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u,'lease-guard-'||u||'@snake-nest.invalid','x',now());
 insert into auth.sessions(id,user_id) values(s,u);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',s,'role','authenticated')::text,true);
 a:=public.snake_nest_claim_active_account(u,s); token:=a->>'lease_token';
 perform set_config('request.headers','{}',true);
 begin perform public.snake_nest_progress_load(); exception when invalid_authorization_specification then denied:=true; end;
 if not denied then raise exception 'Missing lease header accepted'; end if;
 perform set_config('request.headers',jsonb_build_object('x-snake-lease',token)::text,true);
 perform public.snake_nest_progress_load();
 update public.snake_nest_active_account_leases set expires_at=clock_timestamp()-interval '1 second' where user_id=u;
 denied:=false;
 begin perform public.snake_nest_progress_load(); exception when invalid_authorization_specification then denied:=true; end;
 if not denied then raise exception 'Expired lease accepted'; end if;
end $$;
rollback;
