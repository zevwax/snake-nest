-- A service-only, transactionally enforced budget for custom signup emails.
-- It protects the shared Resend quota, independently of Auth's SMTP limits.
create table public.snake_nest_registration_attempts (
  email_digest bytea not null,
  created_at timestamptz not null default now()
);
create index snake_nest_registration_attempts_time on public.snake_nest_registration_attempts (created_at);
create index snake_nest_registration_attempts_email on public.snake_nest_registration_attempts (email_digest, created_at);
alter table public.snake_nest_registration_attempts enable row level security;
revoke all on public.snake_nest_registration_attempts from public, anon, authenticated;

create function public.snake_nest_reserve_registration(email_address text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  hashed_email bytea;
begin
  if email_address is null or length(email_address) > 254 or length(email_address) < 3 then
    return false;
  end if;
  -- Serialize the budget check and reservation, including concurrent requests.
  perform pg_catalog.pg_advisory_xact_lock(1677730011);
  hashed_email := pg_catalog.sha256(pg_catalog.convert_to(lower(trim(email_address)), 'UTF8'));
  delete from public.snake_nest_registration_attempts where created_at < now() - interval '24 hours';
  if (select count(*) from public.snake_nest_registration_attempts) >= 30
     or exists (select 1 from public.snake_nest_registration_attempts
                where email_digest = hashed_email and created_at > now() - interval '5 minutes') then
    return false;
  end if;
  insert into public.snake_nest_registration_attempts(email_digest) values (hashed_email);
  return true;
end;
$$;
revoke all on function public.snake_nest_reserve_registration(text) from public, anon, authenticated;
grant execute on function public.snake_nest_reserve_registration(text) to service_role;
