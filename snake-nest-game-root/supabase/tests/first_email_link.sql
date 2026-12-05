-- Test only in an isolated transaction; no email is sent.
begin;
do $$
declare u uuid:=gen_random_uuid(); a jsonb; b jsonb; blocked boolean:=false; addr text;
begin
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values(u,'test-'||u::text||'@snake-nest.invalid','initial',now());
 update public.snake_nest_profiles set passwordless=true where id=u;
 begin update auth.users set encrypted_password='x' where id=u; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Unlinked password allowed'; end if;
 addr:='test-'||u::text||'@example.invalid';
 a:=public.snake_nest_begin_email_link(u,addr); if a->>'attempt' is null then raise exception 'Reservation failed: %',a; end if;
 b:=public.snake_nest_begin_email_link(u,addr); if b->>'attempt'<>a->>'attempt' then raise exception 'Retry changed attempt'; end if;
 b:=public.snake_nest_finish_email_link(u,(a->>'attempt')::uuid,'blue_chair'); if b->>'linked'<>'true' then raise exception 'Finish failed: %',b; end if;
 if not exists(select 1 from public.snake_nest_profiles p join auth.users q on q.id=p.id where p.id=u and not p.passwordless and p.password_email_notice_pending and p.linked_email=addr and q.encrypted_password=extensions.crypt('blue_chair',q.encrypted_password) and q.email like '%@snake-nest.invalid') then raise exception 'Linked state mismatch'; end if;
 b:=public.snake_nest_finish_email_link(u,(a->>'attempt')::uuid,'blue_chair'); if b->>'linked'<>'true' then raise exception 'Finish not idempotent'; end if;
end $$;
rollback;
