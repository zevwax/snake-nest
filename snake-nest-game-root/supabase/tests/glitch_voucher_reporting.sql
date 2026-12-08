-- Real reporting RPC with active lease; no fixtures survive the rollback.
begin;
do $test$
declare u uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); lease text; eid uuid:=gen_random_uuid(); payload jsonb; result jsonb;
begin
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u,'voucher-test-'||u||'@snake-nest.invalid','x',now());
 insert into auth.sessions(id,user_id) values(sid,u);
 lease:=public.snake_nest_claim_active_account(u,sid)->>'lease_token';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',sid)::text,true);
 perform set_config('request.headers',jsonb_build_object('x-snake-lease',lease)::text,true);
 payload:=jsonb_build_array(jsonb_build_object('id',u,'card','glitch_hacker','time',extract(epoch from now())::bigint),jsonb_build_object('id',eid,'card','snake','time',extract(epoch from now())::bigint));
 result:=public.snake_nest_report_vouchers(payload);
 if result->>'ok'<>'true' then raise exception 'report %',result; end if;
 result:=public.snake_nest_report_vouchers(payload);
 if (select count(*) from public.snake_nest_voucher_events where user_id=u)<>2 then raise exception 'not idempotent'; end if;
 begin
  perform public.snake_nest_report_vouchers(jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'card','invalid','time',extract(epoch from now())::bigint)));
  raise exception 'invalid card accepted';
 exception when check_violation then null;
 end;
end $test$;
rollback;
