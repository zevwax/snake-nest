-- Account identity is assigned by the server from the verified JWT, never
-- from an account ID supplied by the client. Session tokens still authorise
-- the existing duel operations. Both columns are private behind table RLS.
alter table public.snake_nest_matches
  add column account1 uuid references auth.users(id) on delete set null,
  add column account2 uuid references auth.users(id) on delete set null;

create or replace function public.snake_nest_join_v2(selected jsonb, client_version integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb; caller uuid := auth.uid(); secret text;
begin
  if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton), 10000) then
    return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton));
  end if;
  result := public.snake_nest_join_impl(selected);
  secret := result->>'token';
  if caller is not null and secret is not null then
    if result->>'status' = 'waiting' then
      update public.snake_nest_matches set account1=caller where p1=pg_catalog.md5(secret);
    elsif result->>'status' = 'matched' then
      update public.snake_nest_matches set account2=caller where p2=pg_catalog.md5(secret);
    end if;
  end if;
  return result;
end $$;
