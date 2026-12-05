-- New-account flow: show the address to anyone who knows the username until
-- the first successful password login. This intentionally reveals that email
-- before authentication, as requested; it is personal information.
alter table public.snake_nest_profiles
  add column password_email_notice_pending boolean not null default false;
