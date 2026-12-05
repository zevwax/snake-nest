-- Storage foundation only: the caller must authenticate the user and obtain
-- the IP from a trusted edge proxy. Do not expose these routines to clients.
-- Keys are encrypted with a separately managed server secret so the owner can
-- inspect their saved combinations without storing installation keys as text.
create table public.snake_nest_trusted_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  address inet not null check (masklen(address) in (32,128)),
  installation_id uuid not null,
  key_hash bytea not null,
  key_cipher bytea not null,
  last_online timestamptz not null default pg_catalog.clock_timestamp(),
  unique(user_id,address,installation_id,key_hash)
);
alter table public.snake_nest_trusted_devices enable row level security;
revoke all on public.snake_nest_trusted_devices from public,anon,authenticated;

create function public.snake_nest_trust_device(target uuid, client_ip inet, install_id uuid, install_key text, encryption_key text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare device_id uuid;
begin
  if target is null or client_ip is null or masklen(client_ip) <> (case family(client_ip) when 4 then 32 else 128 end)
     or install_id is null or install_key is null or install_key !~ '^[a-f0-9]{64}$'
     or encryption_key is null or length(encryption_key)<32 then return null; end if;
  insert into public.snake_nest_trusted_devices(user_id,address,installation_id,key_hash,key_cipher)
  values(target,client_ip,install_id,extensions.digest(install_key,'sha256'),extensions.pgp_sym_encrypt(install_key,encryption_key,'cipher-algo=aes256'))
  on conflict(user_id,address,installation_id,key_hash) do update set last_online=pg_catalog.clock_timestamp()
  returning id into device_id;
  return device_id;
end $$;

create function public.snake_nest_find_trusted_device(client_ip inet, install_id uuid, install_key text)
returns table(device_id uuid, user_id uuid) language sql security definer set search_path = '' as $$
  select d.id,d.user_id from public.snake_nest_trusted_devices d
  where client_ip is not null and masklen(client_ip)=(case family(client_ip) when 4 then 32 else 128 end)
    and install_id is not null and install_key ~ '^[a-f0-9]{64}$'
    and d.address=client_ip and d.installation_id=install_id and d.key_hash=extensions.digest(install_key,'sha256')
  order by d.last_online desc,d.id desc limit 1;
$$;

create function public.snake_nest_touch_trusted_devices(target uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare changed integer;
begin
 update public.snake_nest_trusted_devices set last_online=pg_catalog.clock_timestamp() where user_id=target;
 get diagnostics changed=row_count;
 return changed>0;
end $$;

create function public.snake_nest_list_trusted_devices(target uuid, encryption_key text)
returns table(id uuid,address text,installation_id uuid,installation_key text,last_online timestamptz)
language sql security definer set search_path = '' as $$
 select d.id,host(d.address),d.installation_id,extensions.pgp_sym_decrypt(d.key_cipher,encryption_key),d.last_online
 from public.snake_nest_trusted_devices d where d.user_id=target order by d.last_online desc,d.id desc;
$$;

create function public.snake_nest_delete_trusted_device(target uuid, device uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare changed integer;
begin
 delete from public.snake_nest_trusted_devices where id=device and user_id=target;
 get diagnostics changed=row_count;
 return changed=1;
end $$;
revoke all on function public.snake_nest_trust_device(uuid,inet,uuid,text,text),public.snake_nest_find_trusted_device(inet,uuid,text),public.snake_nest_touch_trusted_devices(uuid),public.snake_nest_list_trusted_devices(uuid,text),public.snake_nest_delete_trusted_device(uuid,uuid) from public,anon,authenticated;
grant execute on function public.snake_nest_trust_device(uuid,inet,uuid,text,text),public.snake_nest_find_trusted_device(inet,uuid,text),public.snake_nest_touch_trusted_devices(uuid),public.snake_nest_list_trusted_devices(uuid,text),public.snake_nest_delete_trusted_device(uuid,uuid) to service_role;
