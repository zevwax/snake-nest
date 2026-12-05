-- Activate only together with the new client and device service. Old clients
-- cannot provide the per-process lease token and must be told to update.
create function public.snake_nest_require_active_account_lease() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); sid text := auth.jwt()->>'session_id'; headers jsonb; supplied text; row_data public.snake_nest_active_account_leases%rowtype;
begin
  begin headers:=coalesce(nullif(current_setting('request.headers',true),'')::jsonb,'{}'::jsonb); exception when others then headers:='{}'::jsonb; end;
  supplied:=headers->>'x-snake-lease';
  if uid is null or sid is null or supplied is null or supplied !~ '^[a-f0-9]{64}$' then raise exception 'Session expired' using errcode='28000'; end if;
  -- Holding the lock until commit prevents lease replacement while a protected
  -- operation is still writing state, even at the expiry boundary.
  select * into row_data from public.snake_nest_active_account_leases where user_id=uid for update;
  if not found or row_data.session_id::text<>sid or row_data.lease_hash<>extensions.digest(supplied,'sha256') or row_data.expires_at<=pg_catalog.clock_timestamp()
     or not exists(select 1 from auth.sessions where id=row_data.session_id and user_id=uid and (not_after is null or not_after>pg_catalog.clock_timestamp())) then
    raise exception 'Session expired' using errcode='28000';
  end if;
end $$;
revoke all on function public.snake_nest_require_active_account_lease() from public,anon;
grant execute on function public.snake_nest_require_active_account_lease() to authenticated;

-- Add the guard to the existing authoritative routines without forking their
-- long implementations. Refuse migration if any expected body has changed.
do $$
declare signature text; definition text; source text; guarded text;
begin
 foreach signature in array array[
  'public.snake_nest_progress_load()',
  'public.snake_nest_progress_save(bigint,jsonb)',
  'public.snake_nest_playtime_report(uuid,bigint)',
  'public.snake_nest_report_vouchers(jsonb)',
  'public.snake_nest_join_v3(jsonb,integer,bigint)',
  'public.snake_nest_duel_v3(text,integer,text,integer,integer,bigint)'
 ] loop
  select pg_catalog.pg_get_functiondef(p.oid),p.prosrc into definition,source from pg_catalog.pg_proc p where p.oid=signature::regprocedure;
  guarded:=pg_catalog.regexp_replace(source,E'\\mbegin\\M','begin perform public.snake_nest_require_active_account_lease();','i');
  if definition is null or source=guarded or position(source in definition)=0 then raise exception 'Unexpected function definition: %',signature; end if;
  execute replace(definition,source,guarded);
 end loop;
end $$;

-- Profile changes and reads made directly through PostgREST need the same
-- lease, not just the edge function's cooperative check.
create policy snake_nest_profile_active_lease on public.snake_nest_profiles
  as restrictive for all to authenticated using (public.snake_nest_has_active_account_lease())
  with check (public.snake_nest_has_active_account_lease());

-- V3 history must be tied to both the account and the live process lease.
create or replace function public.snake_nest_history_v2(token text,client_version integer,after_id bigint default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.snake_nest_matches%rowtype;
begin
 perform public.snake_nest_require_active_account_lease();
 if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton),10000) then return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton)); end if;
 if token is null or length(token)<>64 then return jsonb_build_object('error','Invalid session'); end if;
 select * into m from public.snake_nest_matches where match_protocol=3 and ((p1=pg_catalog.md5(token) and account1=auth.uid()) or (p2=pg_catalog.md5(token) and account2=auth.uid()));
 if not found then return jsonb_build_object('error','Invalid session'); end if;
 return public.snake_nest_history_impl(token,after_id);
end $$;
-- Legacy matchmaking and public wrappers cannot bypass account lease checks.
revoke execute on function public.snake_nest_join_v2(jsonb,integer),public.snake_nest_duel_v2(text,integer,text,integer,integer),public.snake_nest_join(jsonb),public.snake_nest_duel(text,text,integer,integer),public.snake_nest_history(text,bigint) from anon,authenticated;
revoke execute on function public.snake_nest_history_v2(text,integer,bigint) from anon;
