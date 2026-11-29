-- Public identity data only: credentials and email stay in Supabase Auth.
create table public.snake_nest_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,32}$')
);

alter table public.snake_nest_profiles enable row level security;
revoke all on public.snake_nest_profiles from public, anon, authenticated;
grant select on public.snake_nest_profiles to authenticated;
grant update (username) on public.snake_nest_profiles to authenticated;
create policy snake_nest_profile_select on public.snake_nest_profiles
  for select to authenticated using (id = auth.uid());
create policy snake_nest_profile_update on public.snake_nest_profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create function public.snake_nest_create_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- UUID randomness makes names unique without relying on player input.
  loop
    begin
      insert into public.snake_nest_profiles (id, username)
      values (new.id, 'snake_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 26));
      exit;
    exception when unique_violation then
      if exists (select 1 from public.snake_nest_profiles where id = new.id) then
        raise;
      end if;
    end;
  end loop;
  return new;
end;
$$;
revoke all on function public.snake_nest_create_profile() from public, anon, authenticated;
create trigger snake_nest_create_profile_after_signup
  after insert on auth.users for each row execute function public.snake_nest_create_profile();
