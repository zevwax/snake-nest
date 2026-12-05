-- Run against the full project schema in a transaction. Fixtures are rolled back.
begin;
do $$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s1 uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); other uuid:=gen_random_uuid();
begin
  insert into auth.users(id,email,encrypted_password,email_confirmed_at) values
    (u,'lease-'||u||'@snake-nest.invalid','x',now()), (v,'lease-'||v||'@snake-nest.invalid','x',now());
  insert into auth.sessions(id,user_id) values (s1,u),(s2,u),(other,v);
  if public.snake_nest_claim_active_account(u,other) then raise exception 'another account session accepted'; end if;
  if not public.snake_nest_claim_active_account(u,s1) then raise exception 'first session rejected'; end if;
  if public.snake_nest_claim_active_account(u,s2) then raise exception 'concurrent session accepted'; end if;
  if not public.snake_nest_heartbeat_active_account(u,s1) then raise exception 'heartbeat rejected'; end if;
  if public.snake_nest_heartbeat_active_account(u,s2) then raise exception 'foreign heartbeat accepted'; end if;
  perform public.snake_nest_release_active_account(u,s2);
  if public.snake_nest_claim_active_account(u,s2) then raise exception 'foreign release worked'; end if;
  update public.snake_nest_active_account_leases set expires_at=clock_timestamp()-interval '1 second' where user_id=u;
  if public.snake_nest_heartbeat_active_account(u,s1) then raise exception 'expired lease revived'; end if;
  if not public.snake_nest_claim_active_account(u,s2) then raise exception 'expired lease not reclaimed'; end if;
  if public.snake_nest_heartbeat_active_account(u,s1) then raise exception 'old session heartbeat accepted'; end if;
  perform public.snake_nest_release_active_account(u,s1);
  if public.snake_nest_claim_active_account(u,s1) then raise exception 'old session released new lease'; end if;
  perform public.snake_nest_release_active_account(u,s2);
  if not public.snake_nest_claim_active_account(u,s1) then raise exception 'released lease not reclaimed'; end if;
end $$;
rollback;
