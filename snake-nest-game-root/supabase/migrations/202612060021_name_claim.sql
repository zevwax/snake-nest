-- Registration is name-first; preserve every existing name and claim new names
-- using the unique index as the concurrency arbiter. Not exposed to clients.
alter table public.snake_nest_profiles drop constraint snake_nest_profiles_username_check;
alter table public.snake_nest_profiles add constraint snake_nest_profiles_username_check
  check (username ~ '^[a-z0-9_]+$' and octet_length(username) <= 2048);

create function public.snake_nest_claim_name(target uuid, requested text) returns text
language plpgsql security definer set search_path = '' as $$
declare base text; candidate text; suffix text; changed integer;
begin
  if requested is null or length(requested) > 1024 then raise exception 'Invalid name'; end if;
  base := lower(requested);
  if base <> '' and base !~ '^[a-z0-9_]+$' then raise exception 'Invalid name'; end if;
  if not exists(select 1 from public.snake_nest_profiles where id=target) then raise exception 'Profile not found'; end if;
  if base <> '' then
    begin
      update public.snake_nest_profiles set username=base where id=target;
      get diagnostics changed = row_count;
      if changed <> 1 then raise exception 'Profile not found'; end if;
      return base;
    exception when unique_violation then null;
    end;
  else
    base := 'snake';
  end if;
  select string_agg(digit, '') into suffix from
    (select n::text as digit from generate_series(0,9) as n order by random() limit 4) digits;
  candidate := base || '_' || suffix;
  loop
    begin
      update public.snake_nest_profiles set username=candidate where id=target;
      get diagnostics changed = row_count;
      if changed <> 1 then raise exception 'Profile not found'; end if;
      return candidate;
    exception when unique_violation then
      candidate := candidate || floor(random() * 10)::integer::text;
      if length(candidate) > 2048 then raise exception 'Unable to assign name'; end if;
    end;
  end loop;
end $$;
revoke all on function public.snake_nest_claim_name(uuid,text) from public,anon,authenticated;
grant execute on function public.snake_nest_claim_name(uuid,text) to service_role;
