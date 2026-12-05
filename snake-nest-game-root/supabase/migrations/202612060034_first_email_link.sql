-- An address is linked after the mail provider accepts the credentials message.
-- This is NOT proof of delivery or ownership. Auth's synthetic email remains
-- internal, so we do not falsely mark an unverified address as confirmed.
alter table public.snake_nest_profiles add column linked_email text;
create unique index snake_nest_linked_email_unique on public.snake_nest_profiles (lower(linked_email)) where linked_email is not null;

create table public.snake_nest_email_link_requests (
  user_id uuid primary key references auth.users(id) on delete cascade,
  attempt uuid not null default gen_random_uuid(),
  address text not null,
  username text not null,
  created_at timestamptz not null default now(),
  completed boolean not null default false
);
alter table public.snake_nest_email_link_requests enable row level security;
revoke all on public.snake_nest_email_link_requests from public, anon, authenticated;

create or replace function public.snake_nest_require_email_for_password() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password
     and not exists(select 1 from public.snake_nest_profiles p where p.id=old.id and p.linked_email is not null)
     and (old.email is null or old.email = '' or lower(old.email) like '%@snake-nest.invalid' or old.email_confirmed_at is null) then
    raise exception 'Link an email before setting a password' using errcode = '23514';
  end if;
  return new;
end $$;

create function public.snake_nest_begin_email_link(target uuid, address text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.snake_nest_profiles%rowtype; r public.snake_nest_email_link_requests%rowtype;
begin
  if target is null or address is null or length(address)>254 or address !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or lower(address) like '%@snake-nest.invalid' then
    return jsonb_build_object('error','Invalid email');
  end if;
  address := lower(trim(address));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(target::text, 341837));
  select * into p from public.snake_nest_profiles where id=target for update;
  if not found then return jsonb_build_object('error','Account unavailable'); end if;
  select * into r from public.snake_nest_email_link_requests where user_id=target for update;
  if p.linked_email is not null then
    if r.completed and lower(p.linked_email)=address then return jsonb_build_object('completed',true,'email',p.linked_email); end if;
    return jsonb_build_object('error','Email already linked');
  end if;
  if not p.passwordless then return jsonb_build_object('error','Password already set'); end if;
  if exists(select 1 from public.snake_nest_profiles where lower(linked_email)=address and id<>target) then return jsonb_build_object('error','Email unavailable'); end if;
  if r.user_id is not null and not r.completed and r.address=address and r.username=p.username then
    return jsonb_build_object('attempt',r.attempt,'username',r.username,'email',r.address);
  end if;
  if not public.snake_nest_reserve_registration(address) then return jsonb_build_object('error','Please try again later'); end if;
  insert into public.snake_nest_email_link_requests(user_id,address,username) values(target,address,p.username)
    on conflict(user_id) do update set attempt=gen_random_uuid(), address=excluded.address, username=excluded.username, created_at=now(), completed=false
    returning * into r;
  return jsonb_build_object('attempt',r.attempt,'username',r.username,'email',r.address);
end $$;

create function public.snake_nest_finish_email_link(target uuid, attempt_id uuid, password text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.snake_nest_profiles%rowtype; r public.snake_nest_email_link_requests%rowtype;
begin
  if target is null or attempt_id is null or password is null or length(password)<8 or length(password)>128 then return jsonb_build_object('error','Invalid request'); end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(target::text, 341837));
  select * into p from public.snake_nest_profiles where id=target for update;
  select * into r from public.snake_nest_email_link_requests where user_id=target for update;
  if p.id is null or r.user_id is null or r.attempt<>attempt_id then return jsonb_build_object('error','Invalid request'); end if;
  if r.completed then return jsonb_build_object('linked',true,'email',p.linked_email); end if;
  if p.linked_email is not null or not p.passwordless or p.username<>r.username then return jsonb_build_object('error','Account changed'); end if;
  update public.snake_nest_profiles set linked_email=r.address, password_email_notice_pending=true where id=target;
  update auth.users set encrypted_password=extensions.crypt(password,extensions.gen_salt('bf')), updated_at=now() where id=target;
  update public.snake_nest_email_link_requests set completed=true where user_id=target;
  return jsonb_build_object('linked',true,'email',r.address);
end $$;
revoke all on function public.snake_nest_begin_email_link(uuid,text), public.snake_nest_finish_email_link(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.snake_nest_begin_email_link(uuid,text), public.snake_nest_finish_email_link(uuid,uuid,text) to service_role;

-- Linked addresses are intentionally not called confirmed: mail acceptance
-- does not establish that a mailbox is owned by the player.
create or replace function public.snake_nest_admin_snapshot() returns jsonb language sql security definer set search_path = '' as $$
 select jsonb_build_object('users', coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'username',p.username,'email',coalesce(p.linked_email,case when u.email is null or lower(u.email) like '%@snake-nest.invalid' then 'none' else u.email end),'created_at',u.created_at,'last_sign_in_at',u.last_sign_in_at,'email_confirmed_at',case when p.linked_email is not null or u.email is null or lower(u.email) like '%@snake-nest.invalid' then null else u.email_confirmed_at end,'playtime_seconds',coalesce(t.seconds,0),'revision',g.revision,'state',g.state) order by u.created_at desc) from public.snake_nest_profiles p join auth.users u on u.id=p.id left join (select user_id,sum(seconds)::bigint seconds from public.snake_nest_playtime_sessions group by user_id) t on t.user_id=p.id left join public.snake_nest_progress g on g.user_id=p.id),'[]'::jsonb), 'daily',coalesce((select jsonb_agg(jsonb_build_object('date',d.day,'seconds',d.seconds,'players',d.players) order by d.day) from (select day,sum(seconds)::bigint seconds,count(*) players from public.snake_nest_playtime_daily group by day) d),'[]'::jsonb), 'median',(select row_to_json(m) from public.snake_nest_playtime_median m), 'release',(select jsonb_build_object('latest_version',latest_version,'download_url',download_url) from public.snake_nest_release where singleton))
$$;
