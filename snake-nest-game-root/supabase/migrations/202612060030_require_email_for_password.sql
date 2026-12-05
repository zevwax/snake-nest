-- Apply to Auth itself so direct Auth API calls cannot bypass the profile UI.
-- Name-only accounts are created with an internal random password on INSERT;
-- this trigger governs subsequent password changes, not initial account creation.
create function public.snake_nest_require_email_for_password() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password
     and (old.email is null or old.email = '' or lower(old.email) like '%@snake-nest.invalid' or old.email_confirmed_at is null) then
    raise exception 'Confirm an email before setting a password' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.snake_nest_require_email_for_password() from public, anon, authenticated;
create trigger snake_nest_require_email_for_password before update of encrypted_password on auth.users
  for each row execute function public.snake_nest_require_email_for_password();
