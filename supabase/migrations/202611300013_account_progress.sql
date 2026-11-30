-- Account-scoped game state. The client never supplies the owner ID.
create table public.snake_nest_progress (
  user_id uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null default 0 check (revision >= 0),
  state jsonb not null,
  updated_at timestamptz not null default now(),
  check (jsonb_typeof(state) = 'object'),
  check (octet_length(state::text) <= 524288)
);
alter table public.snake_nest_progress enable row level security;
revoke all on public.snake_nest_progress from public, anon, authenticated;

create function public.snake_nest_progress_load() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); result jsonb;
begin
  if uid is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  select jsonb_build_object('revision', revision, 'state', state) into result
    from public.snake_nest_progress where user_id = uid;
  return coalesce(result, jsonb_build_object('revision', 0, 'state', null));
end $$;

create function public.snake_nest_progress_save(expected_revision bigint, new_state jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); current_revision bigint; next_revision bigint;
begin
  if uid is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if expected_revision is null or expected_revision < 0 or new_state is null
     or jsonb_typeof(new_state) <> 'object' or octet_length(new_state::text) > 524288 then
    raise exception 'Invalid progress' using errcode = '22023';
  end if;
  -- Lock even when the account does not yet have a progress row.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(uid::text, 754821));
  select revision into current_revision from public.snake_nest_progress where user_id = uid;
  current_revision := coalesce(current_revision, 0);
  if current_revision <> expected_revision then
    return jsonb_build_object('ok', false, 'revision', current_revision);
  end if;
  next_revision := current_revision + 1;
  insert into public.snake_nest_progress(user_id, revision, state, updated_at)
  values (uid, next_revision, new_state, now())
  on conflict (user_id) do update set revision = excluded.revision, state = excluded.state, updated_at = excluded.updated_at;
  return jsonb_build_object('ok', true, 'revision', next_revision);
end $$;
revoke all on function public.snake_nest_progress_load() from public, anon;
revoke all on function public.snake_nest_progress_save(bigint, jsonb) from public, anon;
grant execute on function public.snake_nest_progress_load() to authenticated;
grant execute on function public.snake_nest_progress_save(bigint, jsonb) to authenticated;
