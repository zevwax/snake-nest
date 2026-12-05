-- Transactional Auth trigger test; fixtures are rolled back.
begin;
do $$
declare u uuid := gen_random_uuid(); blocked boolean := false;
begin
  insert into auth.users(id,email,encrypted_password,email_confirmed_at)
    values(u,'test-'||u::text||'@snake-nest.invalid','initial',now());
  begin update auth.users set encrypted_password='new' where id=u; exception when check_violation then blocked:=true; end;
  if not blocked then raise exception 'Internal email permitted password change'; end if;
  update auth.users set email='test-'||u::text||'@example.invalid', email_confirmed_at=null where id=u;
  blocked:=false;
  begin update auth.users set encrypted_password='new' where id=u; exception when check_violation then blocked:=true; end;
  if not blocked then raise exception 'Unconfirmed email permitted password change'; end if;
  update auth.users set email_confirmed_at=now() where id=u;
  update auth.users set encrypted_password='new' where id=u;
  if not exists(select 1 from auth.users where id=u and encrypted_password='new') then raise exception 'Confirmed email blocked'; end if;
end $$;
rollback;
