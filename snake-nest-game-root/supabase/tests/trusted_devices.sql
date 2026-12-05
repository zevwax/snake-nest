begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); inst uuid:=gen_random_uuid(); da uuid; db uuid; chosen uuid; k text:=repeat('a',64); secret text:=repeat('s',64);
begin
 insert into auth.users(id,email,encrypted_password,email_confirmed_at) values (a,'trusted-'||a||'@snake-nest.invalid','x',now()),(b,'trusted-'||b||'@snake-nest.invalid','x',now());
 da:=public.snake_nest_trust_device(a,'192.0.2.1',inst,k,secret);
 if da is null then raise exception 'trust failed'; end if;
 if public.snake_nest_trust_device(a,'192.0.2.1',inst,k,secret)<>da then raise exception 'duplicate trust created'; end if;
 if public.snake_nest_trust_device(a,'192.0.2.0/24',inst,k,secret) is not null then raise exception 'network address accepted'; end if;
 if exists(select 1 from public.snake_nest_find_trusted_device('192.0.2.2',inst,k)) or exists(select 1 from public.snake_nest_find_trusted_device('192.0.2.1',inst,repeat('b',64))) then raise exception 'incorrect combination accepted'; end if;
 if not exists(select 1 from public.snake_nest_list_trusted_devices(a,secret) where id=da and address='192.0.2.1' and installation_key=k) then raise exception 'owner list mismatch'; end if;
 if exists(select 1 from public.snake_nest_list_trusted_devices(b,secret)) then raise exception 'other owner can list'; end if;
 db:=public.snake_nest_trust_device(b,'192.0.2.1',inst,k,secret);
 update public.snake_nest_trusted_devices set last_online='2000-01-01' where id=da;
 select user_id into chosen from public.snake_nest_find_trusted_device('192.0.2.1',inst,k);
 if chosen<>b then raise exception 'last online selection mismatch'; end if;
 if not public.snake_nest_touch_trusted_devices(a) then raise exception 'last online update failed'; end if;
 select user_id into chosen from public.snake_nest_find_trusted_device('192.0.2.1',inst,k);
 if chosen<>a then raise exception 'global last online update ignored'; end if;
 if public.snake_nest_delete_trusted_device(a,db) then raise exception 'other owner deleted'; end if;
 if not public.snake_nest_delete_trusted_device(b,db) then raise exception 'owner deletion failed'; end if;
 select user_id into chosen from public.snake_nest_find_trusted_device('192.0.2.1',inst,k);
 if chosen<>a then raise exception 'deletion did not revoke'; end if;
end $$;
rollback;
