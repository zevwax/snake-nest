-- Run after the identity migration against an isolated test queue; roll back.
begin;
do $$
declare a jsonb; b jsonb; u1 uuid := gen_random_uuid(); u2 uuid := gen_random_uuid(); m public.snake_nest_matches%rowtype;
begin
  if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then raise exception 'Queue is not isolated'; end if;
  insert into auth.users(id,email,encrypted_password,email_confirmed_at) values
    (u1, 't-'||u1||'@snake-nest.invalid', 'x', now()), (u2, 't-'||u2||'@snake-nest.invalid', 'x', now());
  perform set_config('request.jwt.claim.sub', u1::text, true);
  a := public.snake_nest_join_v2('["snake"]',16);
  perform set_config('request.jwt.claim.sub', u2::text, true);
  b := public.snake_nest_join_v2('["snake"]',16);
  select * into m from public.snake_nest_matches where p1=md5(a->>'token');
  if a->>'status'<>'waiting' or b->>'status'<>'matched' or m.account1 is distinct from u1 or m.account2 is distinct from u2 then
    raise exception 'Account identity mismatch';
  end if;
end $$;
rollback;
