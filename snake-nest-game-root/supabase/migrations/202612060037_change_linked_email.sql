-- Changing a linked address uses the same emailed-credentials workflow.
-- The old address and password hash are preconditions so concurrent changes
-- cannot silently overwrite each other. Plaintext passwords are never stored.
alter table public.snake_nest_email_link_requests add column original_address text, add column credential_hash text;

create or replace function public.snake_nest_begin_email_link(target uuid, address text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.snake_nest_profiles%rowtype; r public.snake_nest_email_link_requests%rowtype; hash text;
begin
 if target is null or address is null or length(address)>254 or address !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or lower(address) like '%@snake-nest.invalid' then return jsonb_build_object('error','Invalid email'); end if;
 address:=lower(trim(address));
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(target::text,341837));
 select * into p from public.snake_nest_profiles where id=target for update;
 if not found then return jsonb_build_object('error','Account unavailable'); end if;
 select encrypted_password into hash from auth.users where id=target;
 select * into r from public.snake_nest_email_link_requests where user_id=target for update;
 if lower(p.linked_email)=address and r.completed then return jsonb_build_object('completed',true,'email',p.linked_email); end if;
 if p.linked_email is null and not p.passwordless then return jsonb_build_object('error','Password already set'); end if;
 if exists(select 1 from public.snake_nest_profiles where lower(linked_email)=address and id<>target) then return jsonb_build_object('error','Email unavailable'); end if;
 if r.user_id is not null and not r.completed and r.address=address and r.username=p.username and r.original_address is not distinct from p.linked_email and r.credential_hash is not distinct from hash then return jsonb_build_object('attempt',r.attempt,'username',r.username,'email',r.address); end if;
 if not public.snake_nest_reserve_registration(address) then return jsonb_build_object('error','Please try again later'); end if;
 insert into public.snake_nest_email_link_requests(user_id,address,username,original_address,credential_hash) values(target,address,p.username,p.linked_email,hash)
 on conflict(user_id) do update set attempt=gen_random_uuid(),address=excluded.address,username=excluded.username,original_address=excluded.original_address,credential_hash=excluded.credential_hash,created_at=now(),completed=false returning * into r;
 return jsonb_build_object('attempt',r.attempt,'username',r.username,'email',r.address);
end $$;

create or replace function public.snake_nest_finish_email_link(target uuid,attempt_id uuid,password text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.snake_nest_profiles%rowtype; r public.snake_nest_email_link_requests%rowtype; hash text;
begin
 if target is null or attempt_id is null or password is null or length(password)<8 or length(password)>128 then return jsonb_build_object('error','Invalid request'); end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(target::text,341837));
 select * into p from public.snake_nest_profiles where id=target for update;
 select * into r from public.snake_nest_email_link_requests where user_id=target for update;
 select encrypted_password into hash from auth.users where id=target for update;
 if p.id is null or r.user_id is null or r.attempt<>attempt_id then return jsonb_build_object('error','Invalid request'); end if;
 if r.completed then return jsonb_build_object('linked',true,'email',p.linked_email); end if;
 if p.linked_email is distinct from r.original_address or hash is distinct from r.credential_hash or p.username<>r.username or (p.linked_email is null and not p.passwordless) then return jsonb_build_object('error','Account changed'); end if;
 update public.snake_nest_profiles set linked_email=r.address,password_email_notice_pending=true where id=target;
 update auth.users set encrypted_password=extensions.crypt(password,extensions.gen_salt('bf')),updated_at=now() where id=target;
 update public.snake_nest_email_link_requests set completed=true where user_id=target;
 return jsonb_build_object('linked',true,'email',r.address);
end $$;
