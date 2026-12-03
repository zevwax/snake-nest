-- Existing accounts already have a password. Newly registered name-only
-- accounts will be marked passwordless by the registration service.
alter table public.snake_nest_profiles add column passwordless boolean not null default false;

-- Auth is the source of truth: any password change (even directly through the
-- Auth API) closes passwordless access in the same database transaction.
create function public.snake_nest_password_was_set() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password then
    update public.snake_nest_profiles set passwordless=false where id=new.id;
  end if;
  return new;
end $$;
revoke all on function public.snake_nest_password_was_set() from public,anon,authenticated;
create trigger snake_nest_password_was_set after update of encrypted_password on auth.users
  for each row execute function public.snake_nest_password_was_set();
