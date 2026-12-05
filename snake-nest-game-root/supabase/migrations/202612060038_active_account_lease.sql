-- Infrastructure only. Do not deploy/enforce until every sign-in and game RPC
-- is integrated and the client renews its lease and stops on loss of it.
-- The Auth session ID is issued and signed by Supabase, never a client nonce.
create table public.snake_nest_active_account_leases (
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_id uuid not null,
  lease_hash bytea not null,
  expires_at timestamptz not null
);
alter table public.snake_nest_active_account_leases enable row level security;
revoke all on public.snake_nest_active_account_leases from public, anon, authenticated;

create function public.snake_nest_claim_active_account(target uuid, auth_session uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare holder uuid; deadline timestamptz; secret text;
begin
  if target is null or auth_session is null then return jsonb_build_object('claimed',false); end if;
  -- Every caller is service-only, but still require a real session owned by
  -- the account. Serialize both initial insert and replacement for the user.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(target::text, 8341129));
  if not exists (select 1 from auth.sessions s where s.id=auth_session and s.user_id=target and (s.not_after is null or s.not_after > pg_catalog.clock_timestamp())) then return jsonb_build_object('claimed',false); end if;
  select session_id,expires_at into holder,deadline from public.snake_nest_active_account_leases where user_id=target for update;
  if holder is not null and deadline > pg_catalog.clock_timestamp() then return jsonb_build_object('claimed',false); end if;
  secret:=pg_catalog.encode(extensions.gen_random_bytes(32),'hex');
  insert into public.snake_nest_active_account_leases(user_id,session_id,lease_hash,expires_at)
    values(target,auth_session,extensions.digest(secret,'sha256'),pg_catalog.clock_timestamp()+interval '90 seconds')
    on conflict (user_id) do update set session_id=excluded.session_id,lease_hash=excluded.lease_hash,expires_at=excluded.expires_at;
  return jsonb_build_object('claimed',true,'lease_token',secret);
end $$;

-- A heartbeat cannot acquire or revive an expired lease; the client must
-- reauthenticate instead. This prevents a stale client returning after expiry.
create function public.snake_nest_heartbeat_active_account(target uuid, auth_session uuid, lease_token text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare changed integer;
begin
  update public.snake_nest_active_account_leases l set expires_at=pg_catalog.clock_timestamp()+interval '90 seconds'
  where l.user_id=target and l.session_id=auth_session and l.lease_hash=extensions.digest(lease_token,'sha256') and l.expires_at>pg_catalog.clock_timestamp()
    and exists(select 1 from auth.sessions s where s.id=auth_session and s.user_id=target and (s.not_after is null or s.not_after>pg_catalog.clock_timestamp()));
  get diagnostics changed = row_count;
  return changed=1;
end $$;

create function public.snake_nest_release_active_account(target uuid, auth_session uuid, lease_token text)
returns void language sql security definer set search_path = '' as $$
  delete from public.snake_nest_active_account_leases where user_id=target and session_id=auth_session and lease_hash=extensions.digest(lease_token,'sha256');
$$;

create function public.snake_nest_has_active_account_lease()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.snake_nest_active_account_leases l
    join auth.sessions s on s.id=l.session_id and s.user_id=l.user_id
    where l.user_id=auth.uid() and l.session_id::text=auth.jwt()->>'session_id'
      and l.lease_hash=extensions.digest(coalesce((nullif(current_setting('request.headers',true),'')::jsonb)->>'x-snake-lease',''),'sha256')
      and l.expires_at>pg_catalog.statement_timestamp()
      and (s.not_after is null or s.not_after>pg_catalog.statement_timestamp()));
$$;
revoke all on function public.snake_nest_claim_active_account(uuid,uuid), public.snake_nest_heartbeat_active_account(uuid,uuid,text), public.snake_nest_release_active_account(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.snake_nest_claim_active_account(uuid,uuid), public.snake_nest_heartbeat_active_account(uuid,uuid,text), public.snake_nest_release_active_account(uuid,uuid,text) to service_role;
revoke all on function public.snake_nest_has_active_account_lease() from public,anon;
grant execute on function public.snake_nest_has_active_account_lease() to authenticated;
